"""Receives files over the LocalSend protocol (v2), so phones and other
computers running the LocalSend app can send here without it being open.

The shell shows each request in the pill and answers it. While the real app
runs it needs the same port: on startup it asks whoever holds the port to
show itself (/show), which is our cue to let go. We take the port back once
the app has closed.

Runs in its own thread with its own event loop, so a big transfer never
holds up the rest of islandd (or the other way round).

Topic "localsend":
  status    off | ready | app (the LocalSend app is open) | error
  offer     a request waiting for an answer, or null
  transfer  what's being received right now, or null
Event "localsend.event" (sent once, not kept): done, failed or text.
"""

import asyncio
import fcntl
import hashlib
import json
import os
import re
import shutil
import socket
import ssl
import struct
import threading
import time
import uuid
from datetime import datetime
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

GROUP = "224.0.0.167"
PORT = int(os.environ.get("ISLAND_LOCALSEND_PORT", 53317))
VERSION = "2.1"
APP_ID = "org.localsend.localsend_app"

MAX_HEAD = 32 * 1024
MAX_JSON = 8 * 1024 * 1024
MAX_FILES = 10000
MAX_CONNECTIONS = 128
CHUNK = 256 * 1024
OFFER_LIFE = 600        # an unanswered request is declined after this long
STALL = 60              # an upload that sends nothing for this long is dropped
IDLE = 30               # accepted files that never arrive
SKIP_IFACES = re.compile(r"^(lo|docker|podman|veth|virbr|br-|cni|tun|tap|wg|tailscale)")


class HttpError(Exception):
    def __init__(self, status: int, message: str = "") -> None:
        super().__init__(message)
        self.status = status
        self.message = message


REASONS = {200: "OK", 204: "No Content", 400: "Bad Request", 403: "Forbidden", 404: "Not Found",
           409: "Conflict", 413: "Content Too Large", 422: "Unprocessable Content",
           429: "Too Many Requests", 500: "Internal Server Error", 503: "Service Unavailable"}


def clean(text, limit: int = 200) -> str:
    """One printable line: no control or direction-changing characters."""
    text = "".join(c if c.isprintable() else " " for c in str(text or ""))
    return " ".join(text.split())[:limit]


def safe_parts(name: str) -> list[str]:
    """A sender's file name (may contain folders) as safe path components."""
    parts = []
    for p in re.split(r"[/\\]+", str(name)):
        p = "".join(c for c in p if c.isprintable()).strip()
        if p in ("", ".", ".."):
            continue
        stem, dot, ext = p.rpartition(".")
        while len(p.encode()) > 200:        # room for " (2)" and ".part"
            if dot and len(ext) <= 12 and len(stem) > 1:
                stem = stem[:-1]
                p = f"{stem}.{ext}"
            else:
                p = p[:-1]
        parts.append(p)
    return parts[-8:] or ["file"]


def app_running() -> bool:
    for d in Path("/proc").iterdir():
        if d.name.isdigit():
            try:
                if (d / "comm").read_text().strip() in ("localsend", "localsend_app"):
                    return True
            except OSError:
                pass
    return False


def app_alias() -> str:
    """The name the LocalSend app shows for this computer, if it's installed."""
    home = Path.home()
    for base in (home / ".var/app" / APP_ID / "data", home / ".local/share"):
        try:
            prefs = json.loads((base / APP_ID / "shared_preferences.json").read_text())
            return clean(prefs.get("flutter.ls_alias"), 60)
        except (OSError, ValueError):
            pass
    return ""


class LocalSend:
    def __init__(self, hub, log, state: Path) -> None:
        self.hub = hub
        self.log = log
        self.dir = state / "localsend"
        self.main = None                     # islandd's loop
        self.loop = None                     # ours
        self.thread = None
        self.on = False
        self.alias = ""
        self.folder = Path.home() / "Downloads"
        self.status = "off"
        self.server = None
        self.udp = None
        self.aside_until = 0.0
        self.connections: set = set()
        self.session = None                  # one at a time, like the app
        self.replied: dict[str, float] = {}
        self.texts: dict[str, float] = {}
        self.tasks: set = set()
        self.opening = asyncio.Lock()
        self.fingerprint = ""
        self.sctx = self.cctx = None

    # ---- called from islandd's loop

    def start(self) -> None:
        self.main = asyncio.get_running_loop()
        self.loop = asyncio.new_event_loop()
        # peers scanning the network hang up mid-handshake all the time
        self.loop.set_exception_handler(lambda loop, ctx: None if isinstance(
            ctx.get("exception"), (OSError, ssl.SSLError)) else self.log("localsend:", ctx.get("message"), repr(ctx.get("exception"))))
        self.thread = threading.Thread(target=self._thread, name="localsend", daemon=True)
        self.thread.start()
        self._publish()

    def _thread(self) -> None:
        asyncio.set_event_loop(self.loop)
        self._spawn(self._watch())
        self.loop.run_forever()

    def stop(self) -> None:
        if not self.thread:
            return
        asyncio.run_coroutine_threadsafe(self._shutdown(), self.loop)
        self.thread.join(3)

    async def _shutdown(self) -> None:
        self._close()
        for w in list(self.connections):
            w.transport.abort()
        for t in list(self.tasks):
            t.cancel()
        await asyncio.sleep(0.05)            # let uploads remove their .part files
        self.loop.stop()

    async def command(self, name: str, req: dict) -> dict:
        fut = asyncio.run_coroutine_threadsafe(self._command(name, req), self.loop)
        return await asyncio.wrap_future(fut)

    # ---- everything below runs in our own thread

    def _spawn(self, coro) -> None:
        t = self.loop.create_task(coro)
        self.tasks.add(t)
        t.add_done_callback(self.tasks.discard)

    async def _command(self, name: str, req: dict) -> dict:
        if name == "config":
            alias = clean(req.get("name"), 60) or app_alias() or socket.gethostname()
            folder = Path(os.path.expanduser(str(req.get("folder") or "~/Downloads")))
            if not folder.is_absolute():
                return {"ok": False, "error": "the folder must be a full path"}
            self.folder = folder
            renamed = alias != self.alias
            self.alias = alias
            on = bool(req.get("on"))
            if on != self.on:
                self.on = on
                if on:
                    self.aside_until = 0
                    await self._open()
                else:
                    self._end("off")
                    self._close()
                    self._set("off")
            elif on and renamed and self.udp:
                self._spawn(self._announce())
            return {"ok": True, "status": self.status, "name": self.alias, "folder": str(self.folder)}
        s = self.session
        if name == "status":
            return {"ok": True, "status": self.status, "name": self.alias, "folder": str(self.folder)}
        if not s or (req.get("id") and req["id"] != s["id"]):
            return {"ok": False, "error": "nothing to answer"}
        if name in ("accept", "decline"):
            if s["answer"].done():
                return {"ok": False, "error": "already answered"}
            s["answer"].set_result(name)
            return {"ok": True}
        if name == "cancel":
            if not s["answer"].done():
                s["answer"].set_result("decline")
            else:
                self._spawn(self._tell_cancelled(s))
                self._end("cancelled")
            return {"ok": True}
        return {"ok": False, "error": "unknown command"}

    def _set(self, status: str) -> None:
        if status != self.status:
            self.status = status
            self.log("localsend:", status)
        self._publish()

    def _publish(self) -> None:
        s = self.session
        offer = transfer = None
        if s:
            base = {"id": s["id"], "sender": s["sender"], "device": s["device"],
                    "count": len(s["files"]), "size": s["size"], "names": s["names"], "kinds": s["kinds"]}
            if s["active"]:
                transfer = base | {"received": s["received"], "done": sum(f["state"] == "done" for f in s["files"].values())}
            else:
                offer = base
        data = {"status": self.status, "name": self.alias, "offer": offer, "transfer": transfer}
        self.main.call_soon_threadsafe(self.hub.publish, "localsend", data)

    def _event(self, data: dict) -> None:
        self.main.call_soon_threadsafe(self.hub.event, "localsend.event", data)

    # ---- identity: a certificate of our own; its hash is what peers know us by

    def _identity(self) -> None:
        if self.sctx:
            return
        import subprocess
        self.dir.mkdir(mode=0o700, parents=True, exist_ok=True)
        cert, key = self.dir / "cert.pem", self.dir / "key.pem"
        if not (cert.exists() and key.exists()):
            old = os.umask(0o077)
            try:
                subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-sha256", "-days", "36500",
                                "-subj", "/CN=LocalSend User", "-keyout", str(key), "-out", str(cert)],
                               check=True, stdin=subprocess.DEVNULL, capture_output=True, timeout=60)
            finally:
                os.umask(old)
        self.fingerprint = hashlib.sha256(ssl.PEM_cert_to_DER_cert(cert.read_text())).hexdigest().upper()
        self.cctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
        self.cctx.check_hostname = False
        self.cctx.verify_mode = ssl.CERT_NONE    # peers are self-signed by design
        self.cctx.load_cert_chain(cert, key)
        sctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        sctx.load_cert_chain(cert, key)
        self.sctx = sctx

    def _info(self) -> dict:
        return {"alias": self.alias, "version": VERSION, "deviceModel": "Linux", "deviceType": "desktop",
                "fingerprint": self.fingerprint, "download": False}

    # ---- listening

    async def _open(self) -> None:
        async with self.opening:
            if self.on and not self.server:
                await self._listen()

    async def _listen(self) -> None:
        socks = []
        try:
            self._identity()
            for family, addr in ((socket.AF_INET, "0.0.0.0"), (socket.AF_INET6, "::")):
                try:
                    s = socket.socket(family, socket.SOCK_STREAM)
                except OSError:
                    continue                     # no IPv6 here
                socks.append(s)
                s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
                if family == socket.AF_INET6:
                    s.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 1)
                s.bind((addr, PORT))
            started = [await asyncio.start_server(self._client, sock=s, ssl=self.sctx, limit=1024 * 1024,
                                                  ssl_handshake_timeout=10) for s in socks]
        except Exception as e:
            for s in socks:
                s.close()
            busy = isinstance(e, OSError) and e.errno == 98
            if not busy and self.status != "error":
                self.log("localsend: can't start:", repr(e))
            self._set("app" if busy else "error")
            return
        self.server = started
        self._open_udp()
        self._set("ready")
        self._spawn(self._announce())

    def _close(self) -> None:
        for s in self.server or []:
            s.close()
        self.server = None
        if self.udp:
            self.loop.remove_reader(self.udp.fileno())
            self.udp.close()
            self.udp = None

    async def _watch(self) -> None:
        """Takes the port back when the app closes; follows network changes."""
        known: set = set()
        while True:
            await asyncio.sleep(3)
            try:
                if self.on and not self.server and time.monotonic() >= self.aside_until and not app_running():
                    await self._open()
                if self.udp:
                    now = set(self._join())
                    if now - known and known:
                        self._spawn(self._announce())
                    known = now
            except Exception as e:
                self.log("localsend:", repr(e))

    # ---- discovery

    @staticmethod
    def _ifaces() -> list[tuple[int, str]]:
        """(index, address) of the network interfaces that have an IPv4 address."""
        out = []
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            for i, name in socket.if_nameindex():
                if SKIP_IFACES.match(name):
                    continue
                try:
                    r = fcntl.ioctl(s.fileno(), 0x8915, struct.pack("256s", name.encode()[:15]))  # SIOCGIFADDR
                    out.append((i, socket.inet_ntoa(r[20:24])))
                except OSError:
                    pass
        return out

    def _open_udp(self) -> None:
        u = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        try:
            u.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            u.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEPORT, 1)
            u.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_TTL, 1)
            u.setblocking(False)
            u.bind(("0.0.0.0", PORT))
        except OSError as e:
            # still reachable: phones also look by trying every address
            self.log("localsend: no multicast:", repr(e))
            u.close()
            return
        self.udp = u
        self._join()
        self.loop.add_reader(u.fileno(), self._datagram)

    def _join(self) -> list[tuple[int, str]]:
        ifaces = self._ifaces()
        for i, _ in ifaces:
            try:
                self.udp.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP,
                                    struct.pack("4s4si", socket.inet_aton(GROUP), b"\0" * 4, i))
            except OSError:
                pass                             # already joined
        return ifaces

    def _multicast(self, announce: bool) -> None:
        if not self.udp:
            return
        msg = json.dumps(self._info() | {"port": PORT, "protocol": "https", "announce": announce, "announcement": announce}).encode()
        for i, _ in self._ifaces():
            try:
                self.udp.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_IF, struct.pack("4s4si", b"\0" * 4, b"\0" * 4, i))
                self.udp.sendto(msg, (GROUP, PORT))
            except OSError:
                pass

    async def _announce(self) -> None:
        for delay in (0.1, 0.5, 2):
            await asyncio.sleep(delay)
            self._multicast(True)

    def _datagram(self) -> None:
        for _ in range(50):
            try:
                data, (ip, _port) = self.udp.recvfrom(65535)
            except OSError:
                return
            try:
                m = json.loads(data)
                if m.get("fingerprint") == self.fingerprint or not (m.get("announce") or m.get("announcement")):
                    continue
                port, https = int(m.get("port", PORT)), m.get("protocol", "https") == "https"
            except (ValueError, AttributeError, TypeError):
                continue
            # they announce in bursts: one answer is enough
            now = time.monotonic()
            if now - self.replied.get(ip, -9) < 1 or not 0 < port < 65536:
                continue
            if len(self.replied) > 500:
                self.replied.clear()
            self.replied[ip] = now
            self._spawn(self._answer(ip, port, https))

    async def _answer(self, ip: str, port: int, https: bool) -> None:
        body = self._info() | {"port": PORT, "protocol": "https"}
        if not await self._post(ip, port, https, "/api/localsend/v2/register", body):
            self._multicast(False)

    async def _post(self, ip: str, port: int, https: bool, path: str, body: dict | None = None) -> bool:
        writer = None
        try:
            async with asyncio.timeout(3):
                reader, writer = await asyncio.open_connection(ip, port, ssl=self.cctx if https else None)
                data = json.dumps(body).encode() if body is not None else b""
                host = f"[{ip}]" if ":" in ip else ip
                writer.write(f"POST {path} HTTP/1.1\r\nHost: {host}:{port}\r\nContent-Type: application/json\r\n"
                             f"Content-Length: {len(data)}\r\nConnection: close\r\n\r\n".encode() + data)
                await writer.drain()
                return b" 200" in (await reader.readline())[:16]
        except (OSError, ssl.SSLError, TimeoutError, ValueError, asyncio.IncompleteReadError):
            return False
        finally:
            if writer:
                writer.transport.abort()

    # ---- HTTP

    async def _client(self, reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
        if len(self.connections) >= MAX_CONNECTIONS:
            writer.transport.abort()
            return
        self.connections.add(writer)
        ip = writer.get_extra_info("peername")[0].removeprefix("::ffff:")
        try:
            while True:
                async with asyncio.timeout(60):
                    head = await reader.readuntil(b"\r\n\r\n")
                if len(head) > MAX_HEAD:
                    break
                lines = head.decode("latin-1").split("\r\n")
                try:
                    method, target, _ = lines[0].split(" ", 2)
                    headers = {k.strip().lower(): v.strip() for k, _, v in (h.partition(":") for h in lines[1:] if h)}
                    url = urlsplit(target)
                    query = {k: v[0] for k, v in parse_qs(url.query).items()}
                    body = Body(reader, writer, headers)
                except ValueError:
                    break
                try:
                    status, reply = await self._request(method, url.path, query, body, ip)
                except HttpError as e:
                    status, reply = e.status, {"message": e.message}
                data = b"" if reply is None else json.dumps(reply).encode()
                # an unread body would be taken for the next request
                keep = body.finished and headers.get("connection", "").lower() != "close" and bool(self.server)
                writer.write(f"HTTP/1.1 {status} {REASONS.get(status, 'Error')}\r\n".encode()
                             + (b"" if status == 204 else f"Content-Type: application/json\r\nContent-Length: {len(data)}\r\n".encode())
                             + (b"" if keep else b"Connection: close\r\n") + b"\r\n" + data)
                await writer.drain()
                if not keep:
                    break
        except (OSError, ssl.SSLError, TimeoutError, asyncio.IncompleteReadError, asyncio.LimitOverrunError):
            pass
        except Exception as e:
            self.log("localsend: request failed:", repr(e))
        finally:
            self.connections.discard(writer)
            writer.close()

    async def _request(self, method: str, path: str, query: dict, body: "Body", ip: str) -> tuple[int, dict | None]:
        m = re.fullmatch(r"/api/localsend/v([12])/([a-z-]+)", path)
        route = (method, m[2]) if m else None
        if route == ("GET", "info"):
            return 200, self._info()
        if route == ("POST", "register"):
            await body.json()
            return 200, self._info()
        if route == ("POST", "show") and ip in ("127.0.0.1", "::1"):
            # the LocalSend app is starting and wants the port
            self.aside_until = time.monotonic() + 20
            self._close()
            self._set("app")
            return 503, {"message": "making room"}
        if not m or m[1] != "2":
            raise HttpError(404, "Not found")
        if route == ("POST", "prepare-upload"):
            return await self._prepare(await body.json(), body, ip)
        if route == ("POST", "upload"):
            return await self._upload(query, body, ip)
        if route == ("POST", "cancel"):
            await body.drain()
            s = self.session
            if s and s["ip"] == ip:
                sid = query.get("sessionId")
                if not s["active"] and sid in (None, s["id"]):
                    s["gone"].set()
                elif s["active"] and sid == s["id"]:
                    self._end("sender")
            return 200, None
        raise HttpError(404, "Not found")

    # ---- receiving

    async def _prepare(self, req: dict, body: "Body", ip: str) -> tuple[int, dict | None]:
        try:
            info, files, wanted = req["info"], {}, req["files"]
            if not wanted or len(wanted) > MAX_FILES:
                raise ValueError
            for fid, f in wanted.items():
                size = int(f["size"])
                if size < 0:
                    raise ValueError
                files[str(fid)] = {"name": "/".join(safe_parts(f["fileName"])), "size": size, "type": str(f.get("fileType") or ""),
                                   "sha256": f.get("sha256"), "modified": (f.get("metadata") or {}).get("modified"),
                                   "preview": f.get("preview"), "token": uuid.uuid4().hex, "state": "waiting", "tries": 0, "got": 0}
            sender = clean(info["alias"], 60) or ip
            port, https = int(info.get("port") or PORT), info.get("protocol", "https") == "https"
        except (KeyError, TypeError, ValueError, AttributeError):
            raise HttpError(400, "Invalid body") from None

        # a message, not a file: nothing to download, just show it
        only = next(iter(files.values()))
        if len(files) == 1 and isinstance(only["preview"], str) and re.match(r"text(/|$)", only["type"], re.I):
            now = time.monotonic()
            if now - self.texts.get(ip, -9) < 1:
                raise HttpError(429, "Too many requests")
            self.texts = {k: v for k, v in self.texts.items() if now - v < 60} | {ip: now}
            self._event({"kind": "text", "sender": sender, "text": only["preview"][:100000]})
            return 204, None

        if self.session:
            raise HttpError(409, "Blocked by another session")
        kinds: dict[str, int] = {}
        for f in files.values():
            k = f["type"].split("/")[0].lower()
            k = k if k in ("image", "video", "audio") else "file"
            kinds[k] = kinds.get(k, 0) + 1
        s = self.session = {
            "id": str(uuid.uuid4()), "ip": ip, "port": port, "https": https, "sender": sender,
            "device": str(info.get("deviceType") or "desktop").lower(), "files": files,
            "size": sum(f["size"] for f in files.values()), "names": [f["name"] for f in list(files.values())[:3]],
            "kinds": kinds, "active": False, "received": 0, "saved": [], "touched": time.monotonic(), "error": "",
            "answer": self.loop.create_future(), "gone": asyncio.Event(), "writers": set(), "folder": self.folder,
        }
        self.log(f"localsend: request for {len(files)} file(s)")
        self._publish()
        # wait for the answer, unless the sender gives up first
        hangup = asyncio.ensure_future(body.reader.read(1))
        gone = asyncio.ensure_future(s["gone"].wait())
        try:
            await asyncio.wait({s["answer"], hangup, gone}, timeout=OFFER_LIFE, return_when=asyncio.FIRST_COMPLETED)
            accepted = self.session is s and s["answer"].done() and s["answer"].result() == "accept" and not hangup.done()
        finally:
            if not s["active"] and not (s["answer"].done() and s["answer"].result() == "accept"):
                self._drop(s)
            gone.cancel()
            if not hangup.done():
                hangup.cancel()
                try:
                    await hangup
                except asyncio.CancelledError:
                    pass
        if not accepted:
            body.finished = False                # close this connection
            self._drop(s)
            raise HttpError(403, "Rejected")
        try:
            s["folder"].mkdir(parents=True, exist_ok=True)
            if shutil.disk_usage(s["folder"]).free < s["size"] + 100 * 1024 * 1024:
                raise OSError("Not enough free space")
        except OSError as e:
            s["error"] = e.strerror or str(e)
            s["active"] = True
            self._end("failed")
            raise HttpError(500, "Can't save here") from None
        s["active"] = True
        s["touched"] = time.monotonic()
        self._publish()
        self._spawn(self._follow(s))
        return 200, {"sessionId": s["id"], "files": {fid: f["token"] for fid, f in files.items()}}

    def _drop(self, s: dict) -> None:
        if self.session is s:
            self.session = None
            self._publish()

    async def _follow(self, s: dict) -> None:
        """Progress a few times a second; gives up on files that never come."""
        last = -1
        while self.session is s:
            await asyncio.sleep(0.2)
            if self.session is s and s["received"] != last:
                last = s["received"]
                self._publish()
            busy = any(f["state"] == "busy" for f in s["files"].values())
            if self.session is s and not busy and time.monotonic() - s["touched"] > IDLE:
                s["error"] = s["error"] or "The sender stopped"
                self._end("failed")

    async def _upload(self, query: dict, body: "Body", ip: str) -> tuple[int, dict | None]:
        s = self.session
        f = s["files"].get(query.get("fileId", "")) if s and s["active"] else None
        if not f or s["id"] != query.get("sessionId") or s["ip"] != ip or f["token"] != query.get("token") or f["state"] != "waiting":
            raise HttpError(403, "Invalid token or IP address")
        f["state"] = "busy"
        f["tries"] += 1
        s["writers"].add(body.writer)
        part = None
        try:
            *dirs, name = f["name"].split("/")
            folder = s["folder"].joinpath(*dirs)
            folder.mkdir(parents=True, exist_ok=True)
            if not folder.resolve().is_relative_to(s["folder"].resolve()):
                raise OSError("Unsafe path")
            part = folder / f".{uuid.uuid4().hex[:12]}.part"
            digest = hashlib.sha256() if f["sha256"] else None
            with open(part, "xb") as out:
                async for data in body.chunks():
                    if self.session is not s:
                        raise HttpError(403, "Cancelled")
                    f["got"] += len(data)
                    if f["got"] > f["size"]:
                        raise HttpError(400, "More data than announced")
                    s["received"] += len(data)
                    s["touched"] = time.monotonic()
                    out.write(data)
                    if digest:
                        digest.update(data)
            if f["got"] != f["size"]:
                raise HttpError(400, "Incomplete file")
            if digest and digest.hexdigest().lower() != str(f["sha256"]).lower():
                raise HttpError(422, "Checksum mismatch")
            if self.session is not s:
                raise HttpError(403, "Cancelled")
            self._times(part, f["modified"])
            s["saved"].append(str(self._place(part, folder, name)))
            part = None
            f["state"] = "done"
        except BaseException as e:
            s["received"] -= f["got"]
            f["got"] = 0
            # the sender may try again: after a checksum mismatch it does so itself
            f["state"] = "waiting" if f["tries"] < 3 and isinstance(e, HttpError) and e.status == 422 else "failed"
            if isinstance(e, OSError) and not isinstance(e, (ConnectionError, ssl.SSLError, TimeoutError)):
                s["error"] = e.strerror or str(e)
                self.log("localsend: can't save:", s["error"])
                raise HttpError(500, "Can't save the file") from None
            s["error"] = s["error"] or (e.message if isinstance(e, HttpError) else "The connection was lost")
            raise
        finally:
            s["writers"].discard(body.writer)
            s["touched"] = time.monotonic()
            if part:
                part.unlink(missing_ok=True)
            if self.session is s and all(x["state"] in ("done", "failed") for x in s["files"].values()):
                self._end("failed" if any(x["state"] == "failed" for x in s["files"].values()) else "done")
        return 200, None

    @staticmethod
    def _times(path: Path, modified) -> None:
        try:
            t = datetime.fromisoformat(str(modified)).timestamp()
            os.utime(path, (t, t))
        except (ValueError, OSError, OverflowError):
            pass

    @staticmethod
    def _place(part: Path, folder: Path, name: str) -> Path:
        """Gives the finished file its name, never replacing another one."""
        stem, dot, ext = name.rpartition(".")
        if not stem:
            stem, dot, ext = name, "", ""
        for n in range(1, 10000):
            to = folder / (name if n == 1 else f"{stem} ({n}){dot}{ext}")
            try:
                os.link(part, to)
            except FileExistsError:
                continue
            except OSError:                      # a disk without hard links
                if to.exists():
                    continue
                part.rename(to)
                return to
            part.unlink()
            return to
        raise OSError("Too many files with this name")

    def _end(self, how: str) -> None:
        """The session is over: done | failed | sender | cancelled | off."""
        s = self.session
        if not s:
            return
        self.session = None
        if not s["answer"].done():
            s["answer"].set_result("decline")
        if how != "done":
            for w in list(s["writers"]):
                if how != "failed":
                    w.transport.abort()
        self.log(f"localsend: {how}, saved {len(s['saved'])} of {len(s['files'])}")
        self._publish()
        if how in ("done", "failed", "sender") and s["active"]:
            self._event({"kind": "done" if how == "done" else "failed", "sender": s["sender"], "device": s["device"],
                         "count": len(s["files"]), "saved": len(s["saved"]), "paths": s["saved"][:1000], "size": s["size"],
                         "folder": str(s["folder"]), "kinds": s["kinds"],
                         "error": "Cancelled by the sender" if how == "sender" else s["error"]})

    async def _tell_cancelled(self, s: dict) -> None:
        await self._post(s["ip"], s["port"], s["https"], f"/api/localsend/v2/cancel?sessionId={s['id']}")


class Body:
    """A request's body: a known length, chunked, or none."""

    def __init__(self, reader, writer, headers: dict) -> None:
        self.reader = reader
        self.writer = writer
        self.chunked = "chunked" in headers.get("transfer-encoding", "").lower()
        self.left = 0 if self.chunked else int(headers.get("content-length") or 0)
        if self.left < 0:
            raise ValueError
        self.expect = "100-continue" in headers.get("expect", "").lower()
        self.finished = not self.chunked and self.left == 0

    async def _read(self, n: int) -> bytes:
        async with asyncio.timeout(STALL):
            data = await self.reader.read(min(n, CHUNK))
        if not data:
            raise ConnectionResetError("closed early")
        return data

    async def chunks(self):
        if self.expect:
            self.expect = False
            self.writer.write(b"HTTP/1.1 100 Continue\r\n\r\n")
        if not self.chunked:
            while self.left:
                data = await self._read(self.left)
                self.left -= len(data)
                yield data
        else:
            while True:
                async with asyncio.timeout(STALL):
                    line = await self.reader.readuntil(b"\r\n")
                try:
                    size = int(line.split(b";")[0].strip(), 16)
                except ValueError:
                    raise HttpError(400, "Bad chunk") from None
                if size < 0:
                    raise HttpError(400, "Bad chunk")
                if size == 0:
                    async with asyncio.timeout(STALL):
                        while await self.reader.readuntil(b"\r\n") != b"\r\n":
                            pass
                    break
                while size:
                    data = await self._read(size)
                    size -= len(data)
                    yield data
                async with asyncio.timeout(STALL):
                    await self.reader.readexactly(2)
        self.finished = True

    async def drain(self) -> bytes:
        out = bytearray()
        async for data in self.chunks():
            out += data
            if len(out) > MAX_JSON:
                raise HttpError(413, "Too large")
        return bytes(out)

    async def json(self) -> dict:
        try:
            v = json.loads(await self.drain())
        except ValueError:
            raise HttpError(400, "Invalid body") from None
        if not isinstance(v, dict):
            raise HttpError(400, "Invalid body")
        return v
