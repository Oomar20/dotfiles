"""islandd: helper daemon for the Island shell.

Serves newline-delimited JSON on $XDG_RUNTIME_DIR/island/islandd.sock.

Requests are objects with a "cmd" field; each gets one reply object with
"re" set to the cmd. A client that sends {"cmd": "subscribe"} also gets every
topic's current state at once and then each update as it happens:
{"topic": "<name>", "data": {...}}.

Topics: screentime, github, usage, claude, calendar, localsend.
Events (sent once, not kept): localsend.event.

Commands:
  ping                         version and uptime
  subscribe                    start receiving topics
  hello {hypr}                 the shell tells us the Hyprland instance
  idle {idle: bool}            the shell's idle monitor (pauses screen time)
  refresh {topic?}             fetch now (all topics without one)
  calendar.login               sign in to Google (opens the browser)
  calendar.logout              forget the Google token
  calendar.add {title, start, end}   create an event (ms since epoch)
  screentime.day {day?}        per-app totals for a day (ms, default today)
  localsend.config {on, name, folder}   receive files from LocalSend devices
  localsend.accept|decline|cancel {id?}, localsend.status

Only the Python standard library is used.
"""

import asyncio
import json
import os
import signal
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from integrations import gcal, github, localsend, screentime, usage  # noqa: E402

VERSION = "0.7.0"
RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")) / "island"
SOCKET = RUNTIME / "islandd.sock"
STATE = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state")) / "island"
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "island"
STARTED = time.time()


def log(*args) -> None:
    print(time.strftime("%H:%M:%S"), *args, flush=True)


class Hub:
    """Keeps the latest data per topic and pushes updates to subscribers."""

    def __init__(self) -> None:
        self.state: dict[str, dict] = {}
        self.subscribers: set[asyncio.StreamWriter] = set()

    def publish(self, topic: str, data: dict) -> None:
        self.state[topic] = data
        line = json.dumps({"topic": topic, "data": data}).encode() + b"\n"
        for w in list(self.subscribers):
            if w.is_closing():
                self.subscribers.discard(w)
                continue
            w.write(line)

    def event(self, topic: str, data: dict) -> None:
        """Tells whoever is listening now; later subscribers don't get it."""
        line = json.dumps({"topic": topic, "data": data}).encode() + b"\n"
        for w in list(self.subscribers):
            if not w.is_closing():
                w.write(line)

    def subscribe(self, w: asyncio.StreamWriter) -> None:
        self.subscribers.add(w)
        for topic, data in self.state.items():
            w.write(json.dumps({"topic": topic, "data": data}).encode() + b"\n")


class Daemon:
    def __init__(self) -> None:
        STATE.mkdir(parents=True, exist_ok=True)
        self.hub = Hub()
        self.clients: set[asyncio.StreamWriter] = set()
        self.screen = screentime.ScreenTime(STATE / "screentime.db", self.hub, log)
        self.github = github.GitHub(self.hub, log)
        self.usage = usage.Usage(self.hub, log)
        self.cal = gcal.Calendar(CONFIG / "google-oauth.json", STATE / "google-token.json", self.hub, log)
        self.receive = localsend.LocalSend(self.hub, log, STATE)

    async def handle(self, req: dict, writer: asyncio.StreamWriter) -> dict:
        cmd = req.get("cmd")
        if cmd == "ping":
            return {"ok": True, "version": VERSION, "uptime": round(time.time() - STARTED, 1)}
        if cmd == "subscribe":
            self.hub.subscribe(writer)
            return {"ok": True}
        if cmd == "hello":
            if req.get("hypr"):
                self.screen.set_instance(req["hypr"])
            return {"ok": True}
        if cmd == "idle":
            self.screen.set_idle(bool(req.get("idle")))
            return {"ok": True}
        if cmd == "refresh":
            topic = req.get("topic")
            for name, part in (("github", self.github), ("usage", self.usage), ("calendar", self.cal), ("screentime", self.screen)):
                if topic in (None, "", name):
                    # the Claude panel opening asks for fresh limits
                    asyncio.create_task(part.refresh(force=True) if name == "usage" and topic == "usage" else part.refresh())
            return {"ok": True}
        if cmd == "calendar.login":
            return await self.cal.login()
        if cmd == "calendar.logout":
            return self.cal.logout()
        if cmd == "calendar.add":
            return await self.cal.add(str(req.get("title", "")), float(req.get("start", 0)), float(req.get("end", 0)))
        if cmd == "screentime.day":
            return {"ok": True, "data": self.screen.day(req.get("day"))}
        if isinstance(cmd, str) and cmd.startswith("localsend."):
            return await self.receive.command(cmd[10:], req)
        return {"ok": False, "error": f"unknown cmd: {cmd!r}"}

    async def client(self, reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
        self.clients.add(writer)
        try:
            while line := await reader.readline():
                req: dict = {}
                try:
                    req = json.loads(line)
                    reply = await self.handle(req, writer)
                except json.JSONDecodeError as e:
                    reply = {"ok": False, "error": f"bad json: {e}"}
                except Exception as e:  # keep the connection alive on handler bugs
                    log("error handling", line[:200], repr(e))
                    reply = {"ok": False, "error": str(e)}
                reply["re"] = req.get("cmd") if isinstance(req, dict) else None
                writer.write(json.dumps(reply).encode() + b"\n")
                await writer.drain()
        except (ConnectionResetError, BrokenPipeError):
            pass
        finally:
            self.hub.subscribers.discard(writer)
            self.clients.discard(writer)
            writer.close()

    async def run(self) -> None:
        RUNTIME.mkdir(mode=0o700, parents=True, exist_ok=True)
        SOCKET.unlink(missing_ok=True)
        server = await asyncio.start_unix_server(self.client, path=str(SOCKET))
        SOCKET.chmod(0o600)
        stop = asyncio.Event()
        loop = asyncio.get_running_loop()
        for sig in (signal.SIGTERM, signal.SIGINT):
            loop.add_signal_handler(sig, stop.set)
        log(f"islandd {VERSION} listening on {SOCKET}")
        self.receive.start()
        tasks = [asyncio.create_task(t) for t in (self.screen.run(), self.github.run(), self.usage.run(), self.usage.watch(), self.cal.run())]
        await stop.wait()
        self.receive.stop()
        # close client connections first: wait_closed() waits for them, and
        # the shell keeps its connection open
        server.close()
        for w in list(self.hub.subscribers) + list(self.clients):
            w.close()
        try:
            await asyncio.wait_for(server.wait_closed(), 3)
        except asyncio.TimeoutError:
            pass
        for t in tasks:
            t.cancel()
        self.screen.close()
        SOCKET.unlink(missing_ok=True)


if __name__ == "__main__":
    asyncio.run(Daemon().run())
