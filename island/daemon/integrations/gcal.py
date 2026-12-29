"""Google Calendar: read your calendars and add events.

Needs your own OAuth client (Google Cloud console → APIs & Services →
Credentials → Create OAuth client ID → Desktop app), downloaded as
~/.config/island/google-oauth.json. `islandctl calendar login` then opens
Google's sign-in in the browser; the token is kept in
~/.local/state/island/google-token.json (readable only by you).
"""

import asyncio
import base64
import hashlib
import json
import os
import secrets
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone
from pathlib import Path

EVERY = 300
SCOPE = "https://www.googleapis.com/auth/calendar.readonly https://www.googleapis.com/auth/calendar.events"
AUTH = "https://accounts.google.com/o/oauth2/v2/auth"
TOKEN = "https://oauth2.googleapis.com/token"
API = "https://www.googleapis.com/calendar/v3"


def _http(method: str, url: str, data: dict | None = None, form: dict | None = None, bearer: str = "") -> dict:
    headers = {"Accept": "application/json"}
    body = None
    if form is not None:
        body = urllib.parse.urlencode(form).encode()
        headers["Content-Type"] = "application/x-www-form-urlencoded"
    elif data is not None:
        body = json.dumps(data).encode()
        headers["Content-Type"] = "application/json"
    if bearer:
        headers["Authorization"] = "Bearer " + bearer
    req = urllib.request.Request(url, data=body, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        try:
            detail = json.loads(e.read())
        except Exception:
            detail = {}
        err = detail.get("error")
        msg = err.get("message") if isinstance(err, dict) else detail.get("error_description") or err or str(e)
        raise RuntimeError(f"{e.code}: {msg}") from None


class Calendar:
    def __init__(self, client_path: Path, token_path: Path, hub, log) -> None:
        self.client_path = client_path
        self.token_path = token_path
        self.hub = hub
        self.log = log
        self._login: asyncio.Task | None = None

    # ---------- credentials ----------

    def _client(self) -> dict | None:
        try:
            j = json.loads(self.client_path.read_text())
        except (OSError, json.JSONDecodeError):
            return None
        c = j.get("installed") or j.get("web") or j
        return c if c.get("client_id") else None

    def _token(self) -> dict | None:
        try:
            return json.loads(self.token_path.read_text())
        except (OSError, json.JSONDecodeError):
            return None

    def _save_token(self, tok: dict) -> None:
        self.token_path.parent.mkdir(parents=True, exist_ok=True)
        tmp = self.token_path.with_suffix(".tmp")
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as f:
            json.dump(tok, f)
        os.replace(tmp, self.token_path)

    def _access(self) -> str:
        tok = self._token()
        c = self._client()
        if not tok or not c:
            raise RuntimeError("signed out")
        if tok.get("expires_at", 0) > time.time() + 60:
            return tok["access_token"]
        r = _http("POST", TOKEN, form={
            "client_id": c["client_id"], "client_secret": c.get("client_secret", ""),
            "refresh_token": tok["refresh_token"], "grant_type": "refresh_token"})
        tok["access_token"] = r["access_token"]
        tok["expires_at"] = time.time() + r.get("expires_in", 3600)
        self._save_token(tok)
        return tok["access_token"]

    def status(self) -> str:
        if not self._client():
            return "no-client"
        if not self._token():
            return "signed-out"
        return "ok"

    # ---------- sign in (loopback + PKCE) ----------

    async def login(self) -> dict:
        c = self._client()
        if not c:
            return {"ok": False, "error": f"put your OAuth client JSON at {self.client_path} first"}
        if self._login and not self._login.done():
            return {"ok": True, "pending": True}
        verifier = secrets.token_urlsafe(64)
        challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
        state = secrets.token_urlsafe(16)
        got: asyncio.Future = asyncio.get_running_loop().create_future()

        async def on_request(reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
            line = (await reader.readline()).decode(errors="replace")
            path = line.split(" ")[1] if " " in line else "/"
            q = urllib.parse.parse_qs(urllib.parse.urlparse(path).query)
            ok = q.get("state", [""])[0] == state and "code" in q
            page = "Signed in to Google. You can close this tab." if ok else "Sign-in didn't work. Try again from Island."
            body = f"<!doctype html><meta charset=utf-8><title>Island</title><body style='font:16px sans-serif;padding:3em'>{page}</body>".encode()
            writer.write(b"HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: " + str(len(body)).encode() + b"\r\nConnection: close\r\n\r\n" + body)
            await writer.drain()
            writer.close()
            if not got.done() and (ok or "error" in q):
                got.set_result(q.get("code", [""])[0] if ok else "")

        server = await asyncio.start_server(on_request, "127.0.0.1", 0)
        port = server.sockets[0].getsockname()[1]
        redirect = f"http://127.0.0.1:{port}"
        url = AUTH + "?" + urllib.parse.urlencode({
            "client_id": c["client_id"], "redirect_uri": redirect, "response_type": "code",
            "scope": SCOPE, "access_type": "offline", "prompt": "consent",
            "code_challenge": challenge, "code_challenge_method": "S256", "state": state})

        async def finish() -> None:
            try:
                code = await asyncio.wait_for(got, 300)
                if not code:
                    raise RuntimeError("sign-in was cancelled")
                r = await asyncio.get_running_loop().run_in_executor(None, lambda: _http("POST", TOKEN, form={
                    "client_id": c["client_id"], "client_secret": c.get("client_secret", ""),
                    "code": code, "code_verifier": verifier, "grant_type": "authorization_code",
                    "redirect_uri": redirect}))
                if "refresh_token" not in r:
                    raise RuntimeError("Google sent no refresh token")
                self._save_token({"refresh_token": r["refresh_token"], "access_token": r["access_token"],
                                  "expires_at": time.time() + r.get("expires_in", 3600)})
                self.log("calendar: signed in")
                await self.refresh()
            except Exception as e:
                self.log("calendar login:", e)
                self.hub.publish("calendar", {"ok": False, "status": self.status(), "error": str(e), "events": []})
            finally:
                server.close()

        self._login = asyncio.create_task(finish())
        await asyncio.create_subprocess_exec("xdg-open", url, stdout=asyncio.subprocess.DEVNULL, stderr=asyncio.subprocess.DEVNULL)
        return {"ok": True, "url": url}

    def logout(self) -> dict:
        self.token_path.unlink(missing_ok=True)
        self.hub.publish("calendar", {"ok": True, "status": self.status(), "events": []})
        return {"ok": True}

    # ---------- reading ----------

    def _fetch(self) -> list:
        access = self._access()
        cals = _http("GET", API + "/users/me/calendarList?fields=items(id,summary,backgroundColor,selected,primary,accessRole)", bearer=access)
        now = datetime.now(timezone.utc)
        t_min = (now - timedelta(days=7)).isoformat()
        t_max = (now + timedelta(days=35)).isoformat()
        events = []
        for cal in cals.get("items", []):
            if not cal.get("selected") and not cal.get("primary"):
                continue
            q = urllib.parse.urlencode({
                "timeMin": t_min, "timeMax": t_max, "singleEvents": "true", "orderBy": "startTime",
                "maxResults": 250,
                "fields": "items(id,summary,start,end,htmlLink,location,hangoutLink,status)"})
            r = _http("GET", f"{API}/calendars/{urllib.parse.quote(cal['id'], safe='')}/events?{q}", bearer=access)
            for e in r.get("items", []):
                if e.get("status") == "cancelled":
                    continue
                s, en = e.get("start", {}), e.get("end", {})
                all_day = "date" in s
                if all_day:
                    start = datetime.fromisoformat(s["date"]).timestamp()
                    end = datetime.fromisoformat(en.get("date", s["date"])).timestamp()
                else:
                    start = datetime.fromisoformat(s["dateTime"]).timestamp()
                    end = datetime.fromisoformat(en.get("dateTime", s["dateTime"])).timestamp()
                events.append({
                    "id": "g:" + e["id"], "title": e.get("summary") or "(no title)",
                    "start": start * 1000, "end": end * 1000, "allDay": all_day,
                    "calendar": cal.get("summary", ""), "color": cal.get("backgroundColor", ""),
                    "link": e.get("htmlLink", ""), "meet": e.get("hangoutLink", ""),
                    "location": e.get("location", ""), "source": "google",
                })
        events.sort(key=lambda e: e["start"])
        return events

    async def refresh(self) -> None:
        st = self.status()
        if st != "ok":
            self.hub.publish("calendar", {"ok": True, "status": st, "events": []})
            return
        try:
            events = await asyncio.get_running_loop().run_in_executor(None, self._fetch)
            self.hub.publish("calendar", {"ok": True, "status": "ok", "events": events, "synced": time.time() * 1000})
        except Exception as e:
            self.log("calendar:", e)
            prev = self.hub.state.get("calendar", {})
            self.hub.publish("calendar", {"ok": False, "status": st, "error": str(e), "events": prev.get("events", [])})

    # ---------- writing ----------

    async def add(self, title: str, start_ms: float, end_ms: float) -> dict:
        if self.status() != "ok":
            return {"ok": False, "error": "not signed in to Google"}
        start = datetime.fromtimestamp(start_ms / 1000).astimezone()
        end = datetime.fromtimestamp((end_ms or start_ms + 3600000) / 1000).astimezone()
        body = {"summary": title, "start": {"dateTime": start.isoformat()}, "end": {"dateTime": end.isoformat()}}

        def post():
            return _http("POST", API + "/calendars/primary/events", data=body, bearer=self._access())

        try:
            r = await asyncio.get_running_loop().run_in_executor(None, post)
        except Exception as e:
            return {"ok": False, "error": str(e)}
        asyncio.create_task(self.refresh())
        return {"ok": True, "id": r.get("id"), "link": r.get("htmlLink", "")}

    async def run(self) -> None:
        while True:
            await self.refresh()
            await asyncio.sleep(EVERY)
