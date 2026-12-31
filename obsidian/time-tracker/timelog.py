#!/usr/bin/env python3
"""Sorts what the tracker recorded into categories, for the journals and Home in Obsidian.

  timelog update            write finished days into the journals and redraw Reference/Time.md, Timetable.md and Time days/
  timelog report [DAY]      totals for a day (default today), what each is made of, and what is unsorted
  timelog check             is it recording, and were there gaps today

Rules: rules.toml, next to this file. A day runs 05:00 to 05:00, like the journal job.
Only category totals go into the vault, never window titles or addresses.
"""
import fcntl, fnmatch, glob, html, json, os, re, socket, subprocess, sys, time, tomllib, urllib.parse, urllib.request
from collections import Counter, defaultdict
from datetime import date, datetime, timedelta

HERE = os.path.dirname(os.path.realpath(__file__))
API = os.environ.get("TIMELOG_API", "http://127.0.0.1:5600/api/0")
HOME = os.path.expanduser("~")
JOB_LOCK = os.path.join(HOME, ".local/share/claude-journal/.lock")
DAY_START = 5
REDO_DAYS = 30

with open(os.environ.get("TIMELOG_RULES") or os.path.join(HERE, "rules.toml"), "rb") as f:
    R = tomllib.load(f)
VAULT = os.path.expanduser(os.environ.get("TIMELOG_VAULT") or R["vault"])
START = date.fromisoformat(R["start"])
CATS = R["categories"]
GROUPS = R["groups"]  # the calendar's colours, g1 g2... in home.css, in this order; "unsorted" is g0
HALVES = os.path.join(HERE, "half-hours.json")  # the same days by half hour: {day: {half hour since 05:00: {category: seconds}}}
DAYS = os.path.join(HERE, "days.json")  # seconds per category for every day; before START that is Claude time only


# ---------- reading what was recorded

def get(path, **q):
    with urllib.request.urlopen(f"{API}/{path}" + ("?" + urllib.parse.urlencode(q) if q else ""), timeout=20) as r:
        return json.load(r)


def events(bucket, a, b):
    """(start, end, data) in seconds, cut to a..b, oldest first."""
    iso = lambda t: datetime.fromtimestamp(t).astimezone().isoformat()
    out = []
    for e in get(f"buckets/{bucket}/events", start=iso(a), end=iso(b), limit=-1):
        s = datetime.fromisoformat(e["timestamp"].replace("Z", "+00:00")).timestamp()
        s, t = max(s, a), min(s + e["duration"], b)
        if t > s:
            out.append((s, t, e["data"]))
    return sorted(out, key=lambda e: e[:2])


def minus(spans, cuts):
    for a, b in cuts:
        spans = [p for s, e in spans for p in ((s, min(e, a)), (max(s, b), e)) if p[1] > p[0]]
    return spans


def matches(name, patterns):
    return any(fnmatch.fnmatchcase(name.lower(), p.lower()) for p in patterns)


def has_words(text, table):
    for cat, words in table.items():
        for w in words:
            if re.search(rf"(?<!\w){re.escape(w)}(?!\w)", text, re.I):
                return cat


# ---------- Claude sessions: window title -> session -> folder

def scan_sessions():
    """Titles, folder and touched folders of every session, kept in a cache by file size and time."""
    cache_path = os.path.join(HERE, "sessions.json")
    try:
        with open(cache_path) as f:
            old = json.load(f)
    except (OSError, ValueError):
        old = {}
    new = {}
    for p in glob.glob(os.path.join(HOME, ".claude/projects/*/*.jsonl")):
        if "-tmp-" in p or "scratchpad" in p:
            continue
        st = os.stat(p)
        stamp = f"{st.st_size}-{int(st.st_mtime)}"
        if old.get(p, {}).get("stamp") == stamp:
            new[p] = old[p]
            continue
        titles, cwd, touched, first, last = [], None, Counter(), None, None
        with open(p, encoding="utf-8", errors="ignore") as f:
            for line in f:
                if '-title"' not in line and '"cwd"' not in line:
                    continue
                try:
                    d = json.loads(line)
                except ValueError:
                    continue
                if d.get("type") in ("custom-title", "ai-title"):
                    name = d.get("customTitle") or d.get("aiTitle")
                    if name and name not in titles:
                        titles.append(name)
                    continue
                cwd = cwd or d.get("cwd")
                if d.get("timestamp"):
                    first, last = first or d["timestamp"], d["timestamp"]
                content = (d.get("message") or {}).get("content")
                for b in content if isinstance(content, list) else []:
                    if isinstance(b, dict) and b.get("type") == "tool_use":
                        text = json.dumps(b.get("input"), ensure_ascii=False).replace(HOME + "/", "~/")
                        touched.update({c for c in (touched_folder(m) for m in re.findall(r"~/[^\"'`;|&<>\\]+", text)) if c})
        iso = lambda t: datetime.fromisoformat(t.replace("Z", "+00:00")).timestamp() if t else 0
        new[p] = {"stamp": stamp, "titles": titles, "cwd": cwd, "touched": dict(touched), "first": iso(first), "last": iso(last)}
    tmp = cache_path + ".tmp"
    with open(tmp, "w") as f:
        json.dump(new, f)
    os.replace(tmp, cache_path)
    return with_app_titles(new)


def with_app_titles(sessions):
    """Adds the titles the Claude app shows in its window. It keeps them apart from the session logs."""
    by_id = {os.path.basename(p)[:-6]: s for p, s in sessions.items()}
    for p in glob.glob(os.path.join(HOME, ".config/Claude/claude-code-sessions/**/*.json"), recursive=True):
        try:
            with open(p, encoding="utf-8") as f:
                d = json.load(f)
        except (OSError, ValueError):
            continue
        if not isinstance(d, dict) or not d.get("title"):
            continue
        s = by_id.get(d.get("cliSessionId"))
        if s is None:
            ms = lambda k: d[k] / 1000 if isinstance(d.get(k), (int, float)) else 0
            s = sessions[p] = {"titles": [], "cwd": d.get("originCwd") or d.get("cwd"), "touched": {}, "first": ms("createdAt"), "last": ms("lastActivityAt")}
        if d["title"] not in s["titles"]:
            s["titles"].append(d["title"])
    return sessions


def touched_folder(path):
    """The ~/Code/<name> (or vault, config...) a path is in; names may hold spaces, so real folders are matched."""
    for name in code_folders():
        if path == f"~/Code/{name}" or path.startswith(f"~/Code/{name}/") or path.startswith(f"~/Code/{name} "):
            return f"~/Code/{name}"
    m = re.match(r"~/(Obsidian|\.config/[\w.-]+|\.local/(?:share|bin)/[\w.-]+|Claude/design-workflow/[\w-]+|Claude/cv)", path)
    return m and m[0]


_code = None
def code_folders():
    global _code
    if _code is None:
        root = os.path.join(HOME, "Code")
        _code = sorted((n for n in os.listdir(root) if os.path.isdir(os.path.join(root, n))), key=len, reverse=True)
    return _code


def folder_category(path):
    """The most exact [folders] rule for a path, or None."""
    path = path.replace(HOME, "~", 1) if path.startswith(HOME) else path
    best = None
    for pat, cat in R["folders"].items():
        if fnmatch.fnmatchcase(path, pat) or fnmatch.fnmatchcase(path, pat.rstrip("*").rstrip("/") + "/*"):
            if best is None or len(pat.rstrip("*")) > best[0]:
                best = (len(pat.rstrip("*")), cat)
    return best and best[1]


def is_mixed(cwd):
    p = cwd.replace(HOME, "~", 1)
    return any(p == m or (m != "~" and p.startswith(m + "/") and folder_category(p) in (None, "setup")) for m in R["mixed"]["folders"])


def session_category(s, title):
    cwd = s["cwd"] or HOME
    if not is_mixed(cwd):
        cat = folder_category(cwd)
        if cat:
            return cat
    code = Counter()
    for folder, n in s["touched"].items():
        cat = folder_category(folder)
        if cat:
            code[cat] += n
    if code:
        cat, n = code.most_common(1)[0]
        # a session that only looked at a config or two is not about it: ask the title first
        if n >= 5 and n / sum(code.values()) >= 0.6:
            return cat
    return has_words(title, R["claude_words"]) or (code and code.most_common(1)[0][1] >= 3 and code.most_common(1)[0][0]) or None


class Claude:
    def __init__(self):
        self.by_title = defaultdict(list)
        for s in scan_sessions().values():
            for t in s["titles"]:
                self.by_title[t].append(s)

    def category(self, title, when):
        found = self.by_title.get(title)
        if found:
            # same title twice: the session that was active closest to this moment
            s = min(found, key=lambda s: max(s["first"] - when, when - s["last"], 0))
            return session_category(s, title)
        return has_words(title, R["words"]) or has_words(title, R["claude_words"])


# ---------- sorting one stretch of time

_masters = None
def masters_sites():
    """Sites linked from the Master's 2027 pages count as Master's (after every rule above them)."""
    global _masters
    if _masters is None:
        _masters = set()
        for p in glob.glob(os.path.join(glob.escape(os.path.join(VAULT, R["masters_pages"])), "**", "*.md"), recursive=True):
            with open(p, encoding="utf-8", errors="ignore") as f:
                _masters.update(h.lower().removeprefix("www.") for h in re.findall(r"https?://([\w.-]+\.\w+)", f.read()))
    return _masters


_repos = None
def own_repos():
    """{owner/name: folder} for the projects in ~/Code that are on GitHub."""
    global _repos
    if _repos is None:
        _repos = {}
        for name in code_folders():
            try:
                with open(os.path.join(HOME, "Code", name, ".git", "config"), encoding="utf-8") as f:
                    for r in re.findall(r"github\.com[:/]([^/\s]+/[^/\s]+?)(?:\.git)?/?\s*$", f.read(), re.M):
                        _repos.setdefault(r.lower(), f"~/Code/{name}")
            except OSError:
                continue
    return _repos


def site_category(url):
    u = urllib.parse.urlsplit(url)
    if (u.hostname or "").lower() == "github.com":  # one of the user's projects, or else just reading
        repo = "/".join(u.path.lower().strip("/").split("/")[:2])
        if repo in own_repos():
            return folder_category(own_repos()[repo])
    host, where = (u.hostname or "").lower().removeprefix("www."), None
    full, best = host + u.path, (0, None)
    for cat, sites in R["sites"].items():
        for s in sites:
            h, _, path = s.partition("/")
            if (host == h or host.endswith("." + h)) and full[full.index(h):].startswith(s) and len(s) > best[0]:
                best = (len(s), cat)
    if best[1]:
        return best[1]
    if any(host == h or host.endswith("." + h) for h in masters_sites()):
        return "masters"
    return None


def classify(app, title, url, when, claude):
    """(category or None, what it was) for one stretch."""
    if matches(app, R["claude_app"]["apps"]):
        t = re.sub(r"\s+[—–-]\s+Claude$", "", title)
        return claude.category(t, when), f"Claude: {t}"
    if matches(app, R["browsers"]["apps"]):
        t = re.sub(r"\s+[—–-]\s+(Zen Browser|Mozilla Firefox|Google Chrome|Chromium)$", "", title)
        if url:
            host = (urllib.parse.urlsplit(url).hostname or "").removeprefix("www.")
            if not re.match(r"https?:", url):
                return "browsing", "browser page"
            if any(host == s or host.endswith("." + s) for s in R["claude_app"]["sites"]):
                return claude.category(re.sub(r"\s+[—–-]\s+Claude$", "", t), when), f"Claude: {t}"
            return has_words(t, R["words"]) or site_category(url), host
        cat = has_words(t, R["words"])
        if not cat:
            ends = [(len(e), c) for c, es in R["title_endings"].items() for e in es if fnmatch.fnmatchcase(t.lower(), "*" + e.lower())]
            cat = max(ends)[1] if ends else None
        if not cat and t.endswith(" - Claude"):
            cat = claude.category(t[:-9], when)
        return cat, f"page: {t}"
    if matches(app, R["titled_by_folder"]["apps"]):
        for name in code_folders():
            if len(name) > 3 and re.search(rf"(?<![\w-]){re.escape(name)}(?![\w-])", title, re.I):
                return folder_category(f"~/Code/{name}"), f"{app}: {name}"
    for cat, apps in R["apps"].items():
        if matches(app, apps):
            by_word = has_words(title, R["words"]) if cat == "setup" else None
            return by_word or cat, app
    return None, f"{app}: {title}"


# ---------- one day

def bounds(day):
    a = datetime(day.year, day.month, day.day, DAY_START)
    n = day + timedelta(days=1)
    return a.timestamp(), datetime(n.year, n.month, n.day, DAY_START).timestamp()


def buckets():
    out = defaultdict(list)
    for name, b in get("buckets/").items():
        out[b["type"]].append(name)
    return out


def day_segments(day, found):
    """[(seconds, app, title, url, start)] while someone was at the computer."""
    a, b = bounds(day)
    windows = [e for n in found["currentwindow"] for e in events(n, a, b)]
    web = sorted((e for n in found["web.tab.current"] for e in events(n, a, b)), key=lambda e: e[0])
    away = [(s, t) for n in found["afkstatus"] for s, t, d in events(n, a, b) if d.get("status") == "afk"]
    out, last = [], 0
    for s, t, d in sorted(windows, key=lambda e: e[0]):
        s = max(s, last)  # never count a second twice
        if t <= s:
            continue
        last = t
        app, title = d.get("app") or "", d.get("title") or ""
        if not app:
            continue
        rest = [(s, t)]
        if matches(app, R["browsers"]["apps"]):
            pages = [(max(s, x), min(t, y), w) for x, y, w in web if x < t and y > s]
            upto = s
            for x, y, w in pages:
                x = max(x, upto)
                if y <= x:
                    continue
                upto = y
                rest = minus(rest, [(x, y)])
                url = w.get("url") or ""
                watching = w.get("audible") and site_category(url) == "video"  # a video needs no keys or mouse
                for p, q in [(x, y)] if watching else minus([(x, y)], away):
                    out.append((q - p, app, w.get("title") or title, url, p))
        for p, q in minus(rest, away):
            out.append((q - p, app, title, None, p))
    return out


def sorted_segments(day, found, claude):
    """[(start, seconds, category, what it was)]"""
    out, unknown = [], Counter()
    for sec, app, title, url, when in day_segments(day, found):
        cat, what = classify(app, title, url, when, claude)
        page = bool(url) or what.startswith("page:")
        out.append((when, sec, cat, what, page))
        if not cat:
            unknown[what, page] += sec
    small = lambda what, page: page and unknown[what, page] < R["small_site_minutes"] * 60
    return [(when, sec, cat or ("browsing" if small(what, page) else "unsorted"), what) for when, sec, cat, what, page in out]


def sort_day(day, found, claude):
    """({category: seconds}, {category: Counter of what it was})"""
    total, detail = Counter(), defaultdict(Counter)
    for _, sec, cat, what in sorted_segments(day, found, claude):
        total[cat] += sec
        detail[cat][what] += sec
    return total, detail


def half_hours(day, segments):
    """{half hour since 05:00: {category: seconds}}"""
    out, base = defaultdict(Counter), bounds(day)[0]
    for start, sec, cat, _ in segments:
        at, end = start, start + sec
        while end - at > 0.001:
            i = int((at - base) // 1800)
            upto = min(end, base + (i + 1) * 1800)
            out[min(i, 47)][cat] += upto - at
            at = upto
    return out


# ---------- writing

def write(path, text):
    tmp = os.path.join(os.path.dirname(path), f".{os.path.basename(path)}.tmp")
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)


def with_times(text, total):
    """The note with its time_ properties replaced; everything else stays as it is."""
    m = re.match(r"---\n(.*?)\n---\n", text, flags=re.S)
    lines = [l for l in m[1].split("\n") if not l.startswith("time_")] if m else ["tags: [journal]"]
    lines += [f"time_{c}: {round(total[c] / 3600, 1)}" for c in CATS if round(total[c] / 3600, 1)]
    if sum(total.values()) >= 180:  # the square beside the day in Home's journal list
        lines += [f"time_total: {round(sum(total.values()) / 3600, 1)}", f"time_look: g{main_group(total)} l{level(sum(total.values()))}"]
    return "---\n" + "\n".join(lines) + "\n---\n" + (text[m.end():] if m else text)


def write_journals(days):
    """Finished days only. Waits its turn: the morning job edits the same files."""
    try:
        lock = open(JOB_LOCK, "a")
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        return
    except FileNotFoundError:
        lock = None
    try:
        for day, total in days.items():
            path = os.path.join(VAULT, "Journals", f"{day}.md")
            if not os.path.exists(path) or sum(total.values()) < 180:
                continue
            with open(path, encoding="utf-8") as f:
                old = f.read()
            new = with_times(old, total)
            if new != old:
                write(path, new)
    finally:
        if lock:
            lock.close()


def amount(sec):
    return f"{round(sec / 60)} min" if sec < 3570 else f"{sec / 3600:.1f} h"


def group_of(cat):
    return next((i for i, g in enumerate(GROUPS, 1) if cat in g["of"]), 0)


def main_group(total):
    """The group most of the day went to; unsorted (0) only when nothing else is known."""
    t = Counter()
    for c, sec in total.items():
        t[group_of(c)] += sec
    known = {g: sec for g, sec in t.items() if g and sec > 0}
    return max(known, key=known.get) if known else 0


def level(sec):
    return 4 if sec >= 5 * 3600 else 3 if sec >= 3 * 3600 else 2 if sec >= 3600 else 1


def card(name, total, note=""):
    """What a square shows when you point at it."""
    rows = sorted((c for c in total if total[c] >= 30), key=lambda c: (c == "unsorted", -total[c]))
    split = sorted(rows, key=lambda c: (group_of(c) or 99, -total[c]))
    return (f'<span class="tc-card"><b>{name}<span>{amount(sum(total.values()))}</span></b><span class="tc-split">'
            + "".join(f'<i class="g{group_of(c)}" style="flex-grow:{total[c]:.0f}"></i>' for c in split) + "</span>"
            + "".join(f'<span class="tc-row"><i class="g{group_of(c)}"></i>{html.escape(CATS[c])}<span>{amount(total[c])}</span></span>' for c in rows)
            + (f'<span class="tc-note">{note}</span>' if note else "") + "</span>")


def has_journal(day):
    return os.path.exists(os.path.join(VAULT, "Journals", f"{day}.md"))


def link(page, text):
    return f'<a class="internal-link" data-href="{page}" href="{page}">{text}</a>'


def only_claude(day):
    return "Claude time only" if day < START else ""


def calendar(today, by_day, weeks=53):
    """A square per day: its colour is the main group, stronger for a longer day. Home hides the weeks that don't fit."""
    first = today - timedelta(days=(today.weekday() + 1) % 7 + 7 * (weeks - 1))
    out = ['<div class="tc"><div class="tc-days"><span>Mon</span><span>Wed</span><span>Fri</span></div><div class="tc-weeks">']
    for w in range(weeks):
        days = [d for d in (first + timedelta(days=7 * w + i) for i in range(7)) if d <= today]
        month = next((f"{d:%b}" for d in days if d.day == 1), "")
        out.append(f'<div class="tc-week"><em>{month}</em>')
        for d in days:
            total = by_day.get(d) or {}
            sec = sum(total.values())
            look = "tc-day" + (f" g{main_group(total)} l{level(sec)}" if sec >= 60 else "") + (" now" if d == today else "")
            inside = card(f"{d:%A} {d.day} {d:%b}", total, only_claude(d)) if sec >= 60 else ""
            page = f"Time {d}" if inside else str(d) if has_journal(d) else ""
            out.append(f'<a class="internal-link {look}" data-href="{page}" href="{page}">{inside}</a>' if page else f'<span class="{look}"></span>')
        out.append("</div>")
    return "".join(out) + f'</div>{key("Stronger colour, longer day")}</div>'


def key(how):
    names = "".join(f'<span><i class="g{i}"></i>{html.escape(g["name"])}</span>' for i, g in enumerate(GROUPS, 1))
    return f'<div class="tc-key">{names}<span><i class="g0"></i>{html.escape(CATS["unsorted"])}</span><span class="tc-how">{how}</span></div>'


def clock(half):
    return f"{(DAY_START + half // 2) % 24:02d}:{half % 2 * 30:02d}"


def timetable(today, by_day, halves, days=14):
    """A row per day, a square per half hour. On a narrow page the CSS turns it: a column per day."""
    out = [f'<div class="tt-page"><div class="tt-title">Time</div><div class="tt-panel"><div class="tt-head">Last {days} days<span>One square is half an hour</span></div>'
           f'<div class="tt" style="--days:{days}"><b></b>' + "".join(f"<em>{clock(h)}</em>" for h in range(0, 48, 6)) + "<b></b>"]
    for d in (today - timedelta(days=i) for i in range(days)):
        total, slots = sum((by_day.get(d) or {}).values()), halves.get(d) or {}
        name = f'<span>{d:%a} </span>{d.day}<span> {d:%b}</span>'
        out.append("<b>" + (link(f"Time {d}", name) if total >= 60 else name) + "</b>")
        for h in range(48):
            t = slots.get(h) or {}
            sec = sum(t.values())
            if sec < 60:
                out.append("<s></s>")
                continue
            look = f"g{main_group(t)} l{2 if sec < 600 else 3 if sec < 1200 else 4}"
            side = ("tt-left " if h >= 24 else "") + ("tt-up " if (today - d).days >= days // 2 else "")
            out.append(f'<s class="{side}{look}" tabindex="0">{card(f"{d:%a} {d.day} {d:%b}, {clock(h)}", t, only_claude(d))}</s>')
        out.append(f'<b>{amount(total) if total >= 60 else ""}</b>')
    return "".join(out) + f'</div>{key("Stronger colour, more of the half hour")}</div></div>'


def logical_today():
    return (datetime.now() - timedelta(hours=DAY_START)).date()


def wait_for_tracker(seconds=30):
    """At login the timer fires a few seconds before the tracker is up."""
    end = time.time() + seconds
    while time.time() < end:
        try:
            return get("buckets/")
        except OSError:
            time.sleep(1)


def day_chart(day, total, slots, before=None, after=None):
    """One day like the timetable, with a row per category. On a narrow page the CSS turns it."""
    rows = sorted((c for c in total if total[c] >= 30), key=lambda c: (c == "unsorted", -total[c]))
    links = [link(f"Time {before}", "Previous day") if before else "", link(f"Time {after}", "Next day") if after else "",
             link(str(day), "Journal") if has_journal(day) else "", link("Time breakdown", "Last 14 days")]
    out = [f'<div class="tt-page"><div class="tt-title">{day:%A} {day.day} {day:%B}</div><div class="tt-nav">{"".join(links)}</div>'
           f'<div class="tt-panel"><div class="tt-head">{amount(sum(total.values()))}<span>One square is half an hour</span></div>'
           f'<div class="tt tt-day" style="--days:{len(rows)}"><b></b>' + "".join(f"<em>{clock(h)}</em>" for h in range(0, 48, 6)) + "<b></b>"]
    for n, c in enumerate(rows):
        name = html.escape(CATS[c])
        out.append(f'<b>{name}<span>{amount(total[c])}</span></b>')
        for h in range(48):
            sec = (slots.get(h) or {}).get(c, 0)
            if sec < 30:
                out.append("<s></s>")
                continue
            look = f"g{group_of(c)} l{1 if sec < 300 else 2 if sec < 600 else 3 if sec < 1200 else 4}"
            side = ("tt-left " if h >= 24 else "") + ("tt-up " if n and n >= len(rows) / 2 else "")
            out.append(f'<s class="{side}{look}" tabindex="0"><span class="tc-card"><b>{name}, {clock(h)}<span>{amount(sec)}</span></b></span></s>')
        out.append(f"<b>{amount(total[c])}</b>")
    unknown = sum(total.values()) - sum(sum(t.values()) for t in slots.values())
    notes = [only_claude(day)] + ([f"{amount(unknown)} has no time of day, because the old chat is gone"] if unknown > 360 else [])
    return "".join(out) + f'</div><div class="tc-key"><span>{". ".join(n for n in notes if n)}</span><span class="tc-how">Stronger colour, more of the half hour</span></div></div></div>'


def write_days(by_day, halves):
    """A page per day that only shows its part of the month's note, so a click can't open the chart as raw text."""
    folder = os.path.join(VAULT, "Reference", "Time days")
    os.makedirs(folder, exist_ok=True)
    days, months = sorted(d for d, t in by_day.items() if sum(t.values()) >= 60), defaultdict(list)
    for i, d in enumerate(days):
        chart = day_chart(d, by_day[d], halves.get(d) or {}, days[i - 1] if i else None, days[i + 1] if i + 1 < len(days) else None)
        months[f"{d:%Y-%m}"].append(f"## {d}\n\n{chart}\n")
        page = os.path.join(folder, f"Time {d}.md")
        if not os.path.exists(page):
            write(page, f"---\ncssclasses: [home]\n---\n![[Time data {d:%Y-%m}#{d}]]\n")
    for month, parts in months.items():
        write_note(f"Time days/Time data {month}.md", "\n".join(parts))


def saved(path):
    try:
        with open(path) as f:
            return json.load(f)
    except FileNotFoundError:
        return {}


def remember(by_day):
    """Adds these days to days.json and returns all of them. A day the tracker has lost keeps what was saved."""
    old = saved(DAYS)
    old.update({str(d): {c: round(s) for c, s in t.items() if s >= 1} for d, t in by_day.items() if sum(t.values()) >= 60})
    write(DAYS, json.dumps(dict(sorted(old.items())), indent=0))
    return {date.fromisoformat(d): t for d, t in old.items()}


def remember_halves(by_day):
    """The same for half-hours.json."""
    old = saved(HALVES)
    for d, slots in by_day.items():
        if sum(sum(t.values()) for t in slots.values()) >= 60:
            old[str(d)] = {str(h): {c: round(s) for c, s in t.items() if s >= 1} for h, t in sorted(slots.items())}
    write(HALVES, json.dumps(dict(sorted(old.items())), separators=(",", ":")))
    return {date.fromisoformat(d): {int(h): t for h, t in slots.items()} for d, slots in old.items()}


def write_note(name, text):
    path, new = os.path.join(VAULT, "Reference", name), f"---\ncssclasses: [timelog]\n---\n{text}\n"
    if not os.path.exists(path) or open(path, encoding="utf-8").read() != new:
        write(path, new)


def update():
    wait_for_tracker()
    watch()
    found, claude, today = buckets(), Claude(), logical_today()
    first = max(START, today - timedelta(days=REDO_DAYS))
    by_day, halves = {}, {}
    for d in (first + timedelta(days=i) for i in range((today - first).days + 1)):
        segments = sorted_segments(d, found, claude)
        by_day[d], halves[d] = Counter(), half_hours(d, segments)
        for _, sec, cat, _ in segments:
            by_day[d][cat] += sec
    everything = remember(by_day)
    write_note("Time.md", calendar(today, everything))
    halves = remember_halves(halves)
    write_note("Timetable.md", timetable(today, everything, halves))
    write_days(everything, halves)
    write_journals({d: t for d, t in by_day.items() if d < today})


# ---------- is it still recording

def last_seen():
    b = f"aw-watcher-window_{socket.gethostname()}"
    e = get(f"buckets/{b}/events", limit=1)
    return time.time() - (datetime.fromisoformat(e[0]["timestamp"].replace("Z", "+00:00")).timestamp() + e[0]["duration"]) if e else 1e9


def focused():
    try:
        return bool(json.loads(subprocess.run(["hyprctl", "activewindow", "-j"], capture_output=True, text=True, timeout=5).stdout).get("class"))
    except Exception:
        return False


def watch():
    """Restart the tracker when a window is open but nothing was recorded for 5 minutes, and say so."""
    def silent():
        try:
            return last_seen() > 300
        except OSError:
            return True
    if not focused() or not silent():
        return
    time.sleep(30)  # just woke from sleep, or just logged in
    if not silent():
        return
    print("no recording for 5 minutes, restarting the tracker")
    subprocess.run(["systemctl", "--user", "restart", "awatcher.service"], timeout=60)
    time.sleep(20)
    if silent():
        subprocess.run(["notify-send", "-a", "Time tracker", "Time tracker", "It stopped recording and a restart did not help. Run: timelog check"])


def report(day=None):
    day = date.fromisoformat(day) if day else logical_today()
    total, detail = sort_day(day, buckets(), Claude())
    whole = sum(total.values()) or 1
    print(f"{day}  {amount(sum(total.values()))}")
    for c, sec in sorted(total.items(), key=lambda x: -x[1]):
        print(f"\n{CATS[c]:<16} {amount(sec):>8}  {sec / whole:4.0%}")
        for what, s in detail[c].most_common(12 if c == "unsorted" else 5):
            print(f"    {amount(s):>8}  {what[:90]}")


def check():
    found, day = buckets(), logical_today()
    print(f"last recorded {last_seen():.0f} s ago")
    print("browser add-on:", ", ".join(found["web.tab.current"]) or "not connected")
    a, b = bounds(day)
    win = sorted(e[:2] for n in found["currentwindow"] for e in events(n, a, b))
    away = [e[:2] for n in found["afkstatus"] for e in events(n, a, b) if e[2].get("status") == "afk"]
    at, gaps = (win[0][1] if win else 0), []
    for s, t in win:
        gaps += [g for g in minus([(at, s)], away) if g[1] - g[0] > 60] if s > at else []
        at = max(at, t)
    for s, t in gaps:
        print(f"gap {datetime.fromtimestamp(s):%H:%M} to {datetime.fromtimestamp(t):%H:%M} (asleep, off, or an empty desktop)")
    print(f"{len(gaps)} gaps over a minute today")


if __name__ == "__main__":
    cmd = {"update": update, "report": report, "check": check}.get(sys.argv[1] if len(sys.argv) > 1 else "")
    if not cmd:
        sys.exit(__doc__)
    try:
        cmd(*sys.argv[2:])
    except urllib.error.URLError as e:
        sys.exit(f"the tracker is not answering ({e.reason}). Try: systemctl --user restart awatcher")
