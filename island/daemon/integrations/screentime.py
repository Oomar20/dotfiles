"""Screen time: which app has focus, from Hyprland's event socket.

Spans of focused time per window class go into SQLite. Time while the shell
reports you idle (or the screen is locked) isn't counted.
"""

import asyncio
import os
import sqlite3
import time
from datetime import datetime, timedelta
from pathlib import Path

FLUSH = 60  # seconds between writes of the open span


def day_start(t: float) -> float:
    d = datetime.fromtimestamp(t)
    return datetime(d.year, d.month, d.day).timestamp()


class ScreenTime:
    def __init__(self, db_path: Path, hub, log) -> None:
        self.hub = hub
        self.log = log
        self.db = sqlite3.connect(db_path)
        self.db.execute("CREATE TABLE IF NOT EXISTS spans (id INTEGER PRIMARY KEY, cls TEXT NOT NULL, start REAL NOT NULL, end REAL NOT NULL)")
        self.db.execute("CREATE INDEX IF NOT EXISTS spans_start ON spans(start)")
        self.db.commit()
        # set by the shell's hello, so a daemon started from another session
        # never records that session's windows
        self.instance = ""
        self.cls = ""          # focused class right now
        self.span_id = None    # open span row
        self.idle = False
        self._instance_changed = asyncio.Event()

    # ---------- spans ----------

    def _close(self) -> None:
        if self.span_id is not None:
            self.db.execute("UPDATE spans SET end = ? WHERE id = ?", (time.time(), self.span_id))
            self.db.commit()
            self.span_id = None

    def _open(self) -> None:
        if self.cls and not self.idle and self.span_id is None:
            now = time.time()
            cur = self.db.execute("INSERT INTO spans (cls, start, end) VALUES (?, ?, ?)", (self.cls, now, now))
            self.db.commit()
            self.span_id = cur.lastrowid

    def focus(self, cls: str) -> None:
        if cls == self.cls and self.span_id is not None:
            return
        self._close()
        self.cls = cls
        self._open()

    def set_idle(self, idle: bool) -> None:
        if idle == self.idle:
            return
        self.idle = idle
        if idle:
            self._close()
        else:
            self._open()
        self.publish()

    def set_instance(self, sig: str) -> None:
        if sig and sig != self.instance:
            self.instance = sig
            self._instance_changed.set()

    def close(self) -> None:
        self._close()
        self.db.close()

    # ---------- summaries ----------

    def _totals(self, a: float, b: float) -> dict[str, float]:
        out: dict[str, float] = {}
        for cls, s, e in self.db.execute("SELECT cls, start, end FROM spans WHERE end > ? AND start < ?", (a, b)):
            d = min(e, b) - max(s, a)
            if d > 0:
                out[cls] = out.get(cls, 0) + d
        return out

    def day(self, day_ms=None) -> dict:
        a = day_start(day_ms / 1000 if day_ms else time.time())
        b = a + 86400
        totals = self._totals(a, b)
        first = self.db.execute("SELECT MIN(start) FROM spans WHERE end > ? AND start < ?", (a, b)).fetchone()[0]
        last = self.db.execute("SELECT MAX(end) FROM spans WHERE end > ? AND start < ?", (a, b)).fetchone()[0]
        # 24 hourly buckets (seconds of focused time) for a timeline strip
        hours = [0.0] * 24
        for s, e in self.db.execute("SELECT start, end FROM spans WHERE end > ? AND start < ?", (a, b)):
            s, e = max(s, a), min(e, b)
            while s < e:
                h = int((s - a) // 3600)
                nxt = min(e, a + (h + 1) * 3600)
                hours[min(h, 23)] += nxt - s
                s = nxt
        apps = sorted(({"cls": c, "secs": round(v)} for c, v in totals.items()), key=lambda x: -x["secs"])
        return {
            "day": a * 1000,
            "total": round(sum(totals.values())),
            "apps": apps[:12],
            "first": first * 1000 if first else 0,
            "last": last * 1000 if last else 0,
            "hours": [round(h) for h in hours],
        }

    def publish(self) -> None:
        today = self.day()
        week = []
        t0 = day_start(time.time())
        for i in range(6, -1, -1):
            a = (datetime.fromtimestamp(t0) - timedelta(days=i)).timestamp()
            week.append({"day": a * 1000, "total": round(sum(self._totals(a, a + 86400).values()))})
        avg = [d["total"] for d in week[:-1] if d["total"] > 0]
        self.hub.publish("screentime", {
            "ok": True,
            "tracking": bool(self.instance),
            "idle": self.idle,
            "current": self.cls,
            "today": today,
            "week": week,
            "average": round(sum(avg) / len(avg)) if avg else 0,
        })

    async def refresh(self) -> None:
        self.publish()

    # ---------- Hyprland events ----------

    async def _listen(self) -> None:
        runtime = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
        path = Path(runtime) / "hypr" / self.instance / ".socket2.sock"
        reader, writer = await asyncio.open_unix_connection(str(path))
        self.log("screentime: following", self.instance[:24])
        # current focus, so the first span starts right away
        try:
            proc = await asyncio.create_subprocess_exec(
                "hyprctl", "-i", self.instance, "activewindow", "-j",
                stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.DEVNULL)
            out, _ = await proc.communicate()
            import json
            self.focus((json.loads(out or b"{}") or {}).get("class", "") or "")
        except Exception:
            pass
        try:
            while line := await reader.readline():
                ev, _, data = line.decode(errors="replace").rstrip("\n").partition(">>")
                if ev == "activewindow":
                    self.focus(data.split(",", 1)[0])
        finally:
            writer.close()

    async def run(self) -> None:
        async def flush():
            while True:
                await asyncio.sleep(FLUSH)
                if self.span_id is not None:
                    self.db.execute("UPDATE spans SET end = ? WHERE id = ?", (time.time(), self.span_id))
                    self.db.commit()
                self.publish()

        asyncio.create_task(flush())
        self.publish()
        while True:
            if not self.instance:
                await self._instance_changed.wait()
            self._instance_changed.clear()
            listen = asyncio.create_task(self._listen())
            changed = asyncio.create_task(self._instance_changed.wait())
            done, _ = await asyncio.wait({listen, changed}, return_when=asyncio.FIRST_COMPLETED)
            for t in (listen, changed):
                t.cancel()
            if listen in done and listen.exception() is not None:
                self.log("screentime:", repr(listen.exception()))
            self._close()
            self.cls = ""
            await asyncio.sleep(3)
