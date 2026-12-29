"""Claude Code usage. No tokens or credentials are read.

Activity: messages and tokens in the current 5-hour block, today and over
the week, read from ~/.claude/projects/*/*.jsonl.

Working right now: every running Claude Code keeps a "busy" / "idle" status in
~/.claude/sessions/<pid>.json. It's checked every second and published as its
own topic, "claude" ({working: sessions at work}), only when it changes.

Plan limits (5-hour and weekly percentages) come from Claude Code itself: it's
started without a prompt and asked for its usage (the get_usage control
request), the same numbers Claude's own usage screen shows. No model runs, so
it costs nothing. Asked every 2 min while a session works, right after one
finishes, every 15 min otherwise (usage on other devices counts too) and when
the panel opens. The last answer is kept in
~/.local/state/island/claude-limits.json.
"""

import asyncio
import json
import os
import shutil
import time
from datetime import datetime, timedelta
from pathlib import Path

EVERY = 60
WATCH = 1
HOME = Path.home()
CONFIG = Path(os.environ.get("CLAUDE_CONFIG_DIR", HOME / ".claude"))
CLAUDE = CONFIG / "projects"
SESSIONS = CONFIG / "sessions"
LIMITS = Path(os.environ.get("XDG_STATE_HOME", HOME / ".local/state")) / "island" / "claude-limits.json"
BLOCK = 5 * 3600
ASK_WORKING = 110           # age (s) at which the limits are asked for again while a session works
ASK_IDLE = 15 * 60          # ... and otherwise
ASK_NOW = 20                # ... and when a session finishes or the panel opens
ASK_RETRY = 5 * 60          # wait after a failed try
TRUST = 3600                # limits older than this don't say whether a window is open


def parse_ts(s: str) -> float:
    return datetime.fromisoformat(s.replace("Z", "+00:00")).timestamp()


def is_running(pid: int, start: str) -> bool:
    """Whether `pid` is still the process that started at `start` (clock ticks,
    from /proc): a crashed session leaves its file behind."""
    try:
        stat = Path(f"/proc/{pid}/stat").read_text()
    except OSError:
        return False
    # the command name may hold spaces, so count fields after its ")"
    return not start or stat.rpartition(")")[2].split()[19] == start


class Usage:
    def __init__(self, hub, log) -> None:
        self.hub = hub
        self.log = log
        # Claude: per file, how far we've read and what we found
        self._files: dict[Path, tuple[int, list]] = {}
        self._seen: set[str] = set()
        self._asking = asyncio.Lock()
        self._failed_at = 0.0
        self._working = 0
        self._after: asyncio.Task | None = None

    # ---------- Claude Code ----------

    def working(self) -> int:
        """How many Claude Code sessions are working right now."""
        n = 0
        for f in SESSIONS.glob("*.json"):
            try:
                j = json.loads(f.read_text())
                # our own question about the limits runs in the state folder
                if j.get("status") == "busy" and j.get("cwd") != str(LIMITS.parent) \
                        and is_running(int(j["pid"]), str(j.get("procStart") or "")):
                    n += 1
            except (OSError, ValueError, KeyError, TypeError, AttributeError):
                continue  # gone, or half-written: the next look gets it
        return n

    async def watch(self) -> None:
        last = None
        while True:
            try:
                n = self._working = self.working()
                if n != last:
                    self.hub.publish("claude", {"working": n})
                    if last is not None and n < last:
                        # a session finished: count what it used
                        self._after = asyncio.create_task(self._refresh_soon())
                    last = n
            except Exception as e:
                self.log("claude sessions:", repr(e))
            await asyncio.sleep(WATCH)

    async def _refresh_soon(self) -> None:
        await asyncio.sleep(2)
        try:
            await self.refresh(force=True)
        except Exception as e:
            self.log("usage:", repr(e))

    def _read_claude(self) -> list:
        """(timestamp, output tokens, all tokens) per assistant message, last 8 days."""
        cutoff = time.time() - 8 * 86400
        if not CLAUDE.is_dir():
            return []
        out = []
        for f in CLAUDE.glob("*/*.jsonl"):
            try:
                st = f.stat()
            except OSError:
                continue
            if st.st_mtime < cutoff:
                continue
            offset, rows = self._files.get(f, (0, []))
            if st.st_size < offset:  # rewritten
                offset, rows = 0, []
            if st.st_size > offset:
                with f.open("rb") as fh:
                    fh.seek(offset)
                    for line in fh:
                        if not line.endswith(b"\n"):
                            break  # half-written; read it next time
                        offset += len(line)
                        if b'"usage"' not in line:
                            continue
                        try:
                            j = json.loads(line)
                        except json.JSONDecodeError:
                            continue
                        m = j.get("message") or {}
                        u = m.get("usage") if isinstance(m, dict) else None
                        if not u or not j.get("timestamp"):
                            continue
                        key = f'{m.get("id")}:{j.get("requestId")}'
                        if key in self._seen:
                            continue  # the same reply logged twice
                        self._seen.add(key)
                        total = sum(u.get(k, 0) or 0 for k in ("input_tokens", "output_tokens", "cache_creation_input_tokens", "cache_read_input_tokens"))
                        rows.append((parse_ts(j["timestamp"]), u.get("output_tokens", 0) or 0, total))
                self._files[f] = (offset, rows)
            out.extend(r for r in rows if r[0] >= cutoff)
        out.sort()
        return out

    def limits(self) -> dict | None:
        """The last plan limits Claude Code reported, or None."""
        try:
            j = json.loads(LIMITS.read_text())
        except (OSError, json.JSONDecodeError):
            return None
        now = time.time()

        def window(w):
            if not isinstance(w, dict) or w.get("used_percentage") is None:
                return None
            resets = w.get("resets_at") or 0
            if isinstance(resets, str):
                resets = parse_ts(resets)
            used = float(w["used_percentage"])
            if resets and resets < now:  # rolled over since: nothing used yet
                used, resets = 0.0, 0
            return {"used": used, "resetsAt": resets * 1000}

        lim = j.get("limits") or {}
        out = {"asOf": (j.get("asOf") or 0) * 1000,
               "session": window(lim.get("five_hour")), "weekly": window(lim.get("seven_day"))}
        return out if out["session"] or out["weekly"] else None

    def claude(self) -> dict:
        rows = self._read_claude()
        if not rows:
            return {"ok": False, "error": "no Claude Code activity"}
        now = time.time()
        limits = self.limits()
        session = (limits or {}).get("session") or {}
        if session.get("resetsAt", 0) / 1000 > now:
            # the real 5-hour window, as Claude reported it
            block_start = session["resetsAt"] / 1000 - BLOCK
        elif session and now - limits["asOf"] / 1000 < TRUST:
            block_start = 0     # Claude says no window is open
        else:
            # a guess: a block starts at the hour of the first message after a gap
            block_start = None
            for t, _, _ in rows:
                if block_start is None or t >= block_start + BLOCK:
                    block_start = t - t % 3600
        in_block = [r for r in rows if block_start <= r[0] < block_start + BLOCK]
        active = now < block_start + BLOCK

        today0 = datetime.now().replace(hour=0, minute=0, second=0, microsecond=0)
        days = []
        for i in range(6, -1, -1):
            a = (today0 - timedelta(days=i)).timestamp()
            sel = [r for r in rows if a <= r[0] < a + 86400]
            days.append({"day": a * 1000, "messages": len(sel), "output": sum(r[1] for r in sel)})
        return {
            "ok": True,
            "block": {
                "active": active,
                "start": block_start * 1000,
                "end": (block_start + BLOCK) * 1000,
                "messages": len(in_block) if active else 0,
                "output": sum(r[1] for r in in_block) if active else 0,
                "tokens": sum(r[2] for r in in_block) if active else 0,
            },
            "today": days[-1],
            "week": days,
            "last": rows[-1][0] * 1000,
            "limits": limits,
        }

    # ---------- asking for the limits ----------

    def _snapshot_age(self) -> float:
        try:
            return time.time() - (json.loads(LIMITS.read_text()).get("asOf") or 0)
        except (OSError, json.JSONDecodeError):
            return float("inf")

    @staticmethod
    def _claude_bin() -> str | None:
        return shutil.which("claude", path=os.pathsep.join([str(HOME / ".local/bin"), os.environ.get("PATH", "")]))

    @staticmethod
    def _parse(out: bytes) -> dict | None:
        """The limits in Claude Code's answer, as kept in LIMITS; None if there are none."""
        for line in out.splitlines():
            if b"control_response" not in line:
                continue
            try:
                got = json.loads(line)["response"]["response"]["rate_limits"]
            except (json.JSONDecodeError, KeyError, TypeError):
                continue
            if not isinstance(got, dict) or "five_hour" not in got:
                continue
            limits = {}
            for key in ("five_hour", "seven_day"):
                w = got.get(key) or {}      # null: no window open, nothing used
                # (utilization_precise exists too, but this is the figure Claude shows)
                used, resets = w.get("utilization") or 0, w.get("resets_at")
                limits[key] = {"used_percentage": float(used), "resets_at": int(parse_ts(resets)) if resets else 0}
            return limits
        return None

    async def ask(self) -> bool:
        """Get the current limits from Claude Code and save them."""
        exe = self._claude_bin()
        if not exe or self._asking.locked():
            return False
        async with self._asking:
            LIMITS.parent.mkdir(parents=True, exist_ok=True)
            request = {"type": "control_request", "request_id": "usage",
                       "request": {"subtype": "get_usage", "skip_behaviors": True}}
            proc = None
            try:
                proc = await asyncio.create_subprocess_exec(
                    exe, "-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose",
                    "--no-session-persistence", "--tools", "", "--setting-sources", "", "--strict-mcp-config",
                    cwd=str(LIMITS.parent), stdin=asyncio.subprocess.PIPE,
                    stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.DEVNULL)
                # it answers, then exits because there's no prompt
                out, _ = await asyncio.wait_for(proc.communicate(json.dumps(request).encode() + b"\n"), 45)
                limits = self._parse(out)
            except (OSError, ValueError, asyncio.TimeoutError) as e:
                self.log("usage limits:", repr(e))
                limits = None
            finally:
                if proc and proc.returncode is None:
                    proc.kill()
            if not limits:
                self._failed_at = time.time()
                self.log("usage limits: no answer from Claude Code")
                return False
            self._failed_at = 0.0
            tmp = LIMITS.with_suffix(".tmp")
            tmp.write_text(json.dumps({"asOf": int(time.time()), "limits": limits}))
            os.replace(tmp, LIMITS)
            return True

    def _should_ask(self, force: bool) -> bool:
        if time.time() - self._failed_at < ASK_RETRY:
            return False
        return self._snapshot_age() > (ASK_NOW if force else ASK_WORKING if self._working else ASK_IDLE)

    async def refresh(self, force: bool = False) -> None:
        loop = asyncio.get_running_loop()
        self.hub.publish("usage", {"ok": True, "claude": await loop.run_in_executor(None, self.claude)})
        if self._should_ask(force) and await self.ask():
            self.hub.publish("usage", {"ok": True, "claude": await loop.run_in_executor(None, self.claude)})

    async def run(self) -> None:
        while True:
            try:
                await self.refresh()
            except Exception as e:
                self.log("usage:", repr(e))
            await asyncio.sleep(EVERY)
