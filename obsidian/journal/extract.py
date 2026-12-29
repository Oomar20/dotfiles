#!/usr/bin/env python3
"""Collect Claude Code activity for each finished day the journal hasn't covered yet.

Usage:
  extract.py prepare   writes work/<day>.md files + work/days.json, prints the days
  extract.py context   prints the logical date, the weekly review that is due and the pages over budget
  extract.py finish    checks the written journals, fills their summary/hours properties,
                       points Today.md at the newest brief and marks the finished days as done
A "day" runs from 05:00 to 05:00 local time, so late-night work counts toward the day before.
"""
import glob, json, os, re, sys, tarfile
from collections import defaultdict
from datetime import datetime, timedelta, date

BASE = os.environ.get("JOURNAL_BASE") or os.path.expanduser("~/.local/share/claude-journal")
VAULT = os.environ.get("JOURNAL_VAULT") or os.path.expanduser("~/Obsidian/Notes")
WORK = os.path.join(BASE, "work")
STATE = os.path.join(BASE, "state.json")
PROJECTS = os.path.expanduser("~/.claude/projects")
SKIP_PROJECTS = ("scratchpad", "-tmp-")  # test runs
JOB_PROJECT = "Obsidian-Notes"  # `claude -p` runs in here are this job; sessions the user opens there count
OWN_SECTIONS = ("## Morning brief", "## From Claude", "## From my chats")
BUDGETS = [  # (path prefix in the vault, words); the first match wins
    ("Projects/Master's 2027/Archive.md", None), ("Projects/Master's 2027/Master's Overview.md", 1200),
    ("Projects/Master's 2027/", 1500), ("Projects/", 750), ("Life/", 600), ("Reference/Ideas.md", 600),
    ("Reference/Decision Log.md", 1500), ("Reference/Fixes That Worked.md", 1500),
]
SECRETS = re.compile(
    r"sk-[\w-]{16,}|GOCSPX-[\w-]+|AIza[\w-]{20,}|gh[pousr]_\w{20,}|github_pat_\w{20,}|glpat-[\w-]{16,}|AKIA\w{12,}"
    r"|xox[abp]-[\w-]{10,}|eyJ[\w-]{15,}\.[\w-]+\.[\w-]+|-----BEGIN[^-]*PRIVATE KEY-----.*?(?:-----END[^-]*-----|$)"
    r"|(?i:(?<=password)|(?<=passwd)|(?<=secret)|(?<=token)|(?<=api_key)|(?<=api key)|(?<=apikey))[\"']?\s*[:=]\s*[\"']?(?=\S*\d)(?=\S*[A-Za-z])[^\s\"']{10,}",
    re.S)
DAY_START_HOUR = 5
MAX_DAYS = 10
LIMITS = (700, 900)  # characters kept per (my message, Claude's reply)
PROJECT_LIMITS = {"masters-2027": (4000, 8000)}  # keep requirements, fees and links


def load_state():
    try:
        return json.load(open(STATE))
    except Exception:
        return {"last_done_day": "2026-11-15"}


def day_of(t):
    return (t - timedelta(hours=DAY_START_HOUR)).date()


def text_of(content):
    if isinstance(content, str):
        return content
    return "\n".join(c.get("text", "") for c in content or [] if isinstance(c, dict) and c.get("type") == "text")


def clean_user(t):
    t = re.sub(r"<system-reminder>.*?</system-reminder>", "", t, flags=re.S)
    t = re.sub(r"<(command|local-command)[^>]*>.*?</(command|local-command)[^>]*>", "", t, flags=re.S)
    t = re.sub(r"<task-notification>.*?</task-notification>", "", t, flags=re.S)
    t = re.sub(r'<scheduled-task name="([^"]*)".*', r"(scheduled task \1 ran)", t, flags=re.S)
    t = re.sub(r"<!-- reply \d+ -->", "", t)
    t = t.strip()
    if not t or t.startswith(("[Request interrupted", "Caveat:", "This session is being continued")):
        return ""
    return tidy(t)


def tidy(t):
    """One line, with anything that looks like a key or password removed before it reaches the model."""
    return re.sub(r"\s+", " ", SECRETS.sub(" [secret removed]", t)).strip()


def from_user(d):
    """False for messages other agents, background tasks or timers put in the session."""
    kind = (d.get("origin") or {}).get("kind")
    return kind in (None, "human")


def project_name(d):
    name = d.replace("-home-Omar-Code-", "").replace("-home-Omar", "home")
    return "desktop-app" if "config-Claude" in name else name


def collect(days):
    """Return {day: {project: [(time, who, text)]}} for the wanted days."""
    out = {d: defaultdict(list) for d in days}
    seen = set()  # forked and moved sessions repeat earlier messages under the same uuid
    # oldest file first, so a repeated message is counted in the session it came from
    for path in sorted(glob.glob(os.path.join(PROJECTS, "*", "*.jsonl")), key=os.path.getmtime):
        proj_dir = os.path.basename(os.path.dirname(path))
        if any(s in proj_dir for s in SKIP_PROJECTS):
            continue
        if datetime.fromtimestamp(os.path.getmtime(path)).date() < min(days):
            continue
        proj = project_name(proj_dir)
        me_max, reply_max = PROJECT_LIMITS.get(proj, LIMITS)
        pending_reply = None  # last assistant text since the previous user message
        for line in open(path, encoding="utf-8", errors="ignore"):
            try:
                d = json.loads(line)
            except Exception:
                continue
            if d.get("isSidechain") or not d.get("timestamp"):
                continue
            if JOB_PROJECT in proj_dir and d.get("entrypoint") == "sdk-cli":
                break
            if d.get("type") in ("user", "assistant") and d.get("uuid"):
                if d["uuid"] in seen:
                    continue
                seen.add(d["uuid"])
            t = datetime.fromisoformat(d["timestamp"].replace("Z", "+00:00")).astimezone()
            msg = d.get("message") or {}
            if d.get("type") == "assistant":
                txt = text_of(msg.get("content")).strip()
                if txt:
                    pending_reply = (t, txt)
            elif d.get("type") == "user" and not d.get("isMeta") and msg.get("role") == "user":
                txt = clean_user(text_of(msg.get("content")))
                if JOB_PROJECT in proj_dir and txt.startswith("You are the morning journal job"):
                    break  # this job, started by hand from inside another session
                if not txt:
                    continue
                if pending_reply and day_of(pending_reply[0]) in out:
                    out[day_of(pending_reply[0])][proj].append((pending_reply[0], "Claude", tidy(pending_reply[1])[:reply_max]))
                pending_reply = None
                if day_of(t) in out and from_user(d):
                    out[day_of(t)][proj].append((t, "Me", txt[:me_max]))
        if pending_reply and day_of(pending_reply[0]) in out:
            out[day_of(pending_reply[0])][proj].append((pending_reply[0], "Claude", tidy(pending_reply[1])[:reply_max]))
    return out


def merge_ranges(times):
    times = sorted(times)
    if not times:
        return []
    ranges = [[times[0], times[0]]]
    for t in times[1:]:
        if (t - ranges[-1][1]).total_seconds() > 5400:
            ranges.append([t, t])
        else:
            ranges[-1][1] = t
    return ranges


def time_ranges(times):
    return ", ".join(f"{a:%H:%M}–{b:%H:%M}" for a, b in merge_ranges(times)) or "no sessions"


def prepare():
    os.makedirs(WORK, exist_ok=True)
    for f in glob.glob(os.path.join(WORK, "*")):
        os.remove(f)
    last = date.fromisoformat(load_state()["last_done_day"])
    newest = day_of(datetime.now().astimezone()) - timedelta(days=1)
    days = [last + timedelta(days=i) for i in range(1, (newest - last).days + 1)][:MAX_DAYS]  # oldest first; the rest wait for the next run
    if not days:
        json.dump([], open(os.path.join(WORK, "days.json"), "w"))
        return
    data = collect(days)
    for d in days:
        with open(os.path.join(WORK, f"{d}.md"), "w") as f:
            all_times = [e[0] for entries in data[d].values() for e in entries if e[1] == "Me"]
            f.write(f"# Activity for {d}\nSession time: {time_ranges(all_times)}\n")
            if not all_times:
                f.write("\nNo Claude Code sessions this day.\n")
            for proj, entries in sorted(data[d].items()):
                f.write(f"\n## Project: {proj}\n")
                for t, who, txt in sorted(entries, key=lambda e: e[0]):
                    f.write(f"- {t:%H:%M} {who}: {txt}\n")
    json.dump([str(d) for d in days], open(os.path.join(WORK, "days.json"), "w"))
    print(" ".join(str(d) for d in days))


def logical_today():
    return day_of(datetime.now().astimezone())


def context():
    """Values run.sh puts into the prompt, one per line."""
    today = logical_today()
    print(today)
    # A missed Monday must not lose the review, so ask for it until its heading exists.
    monday = today - timedelta(days=today.weekday() + 7)
    week = f"{monday:%d-%m} → {monday + timedelta(days=6):%d-%m-%Y}"
    print("no" if f"Week {week}" in read(os.path.join(VAULT, "Reference", "Weekly Review.md")) else week)
    over = []
    for path in sorted(glob.glob(os.path.join(VAULT, "**", "*.md"), recursive=True)):
        rel = os.path.relpath(path, VAULT)
        cap = next((c for prefix, c in BUDGETS if rel.startswith(prefix)), None)
        words = len(read(path).split()) if cap else 0
        if cap and words > cap:
            over.append(f"{rel} ({words} words, budget {cap})")
    print("; ".join(over) or "none")


def read(path):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except FileNotFoundError:
        return ""


def write(path, text):
    """Replace the file in one step, so Syncthing and Obsidian never see half of it."""
    tmp = os.path.join(os.path.dirname(path), f".{os.path.basename(path)}.tmp")
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)


def section(text, heading):
    m = re.search(rf"^{re.escape(heading)}[ \t]*\n(.*?)(?=^#{{1,2}} |\Z)", text, flags=re.S | re.M)
    return m.group(1).strip() if m else ""


def user_lines(text):
    """Journal lines outside this job's own sections and the frontmatter."""
    text = re.sub(r"\A---\n.*?\n---\n", "", text, flags=re.S)
    out, own = [], False
    for line in text.splitlines():
        if re.match(r"#{1,2} ", line):
            own = line.strip() in OWN_SECTIONS
        if not own and line.strip():
            out.append(line.strip())
    return out


def plain(md):
    md = re.sub(r"\[\[(?:[^\]|]*\|)?([^\]|]*)\]\]", r"\1", md)
    return re.sub(r"\s+", " ", re.sub(r"[*`]", "", md)).strip()


def hours(text):
    """Hours at the computer, from the Session time line."""
    m = re.search(r"\*\*Session time:\*\*(.*)", text)
    total = 0
    for a, b, c, d in re.findall(r"(\d\d):(\d\d)\s*[–-]\s*(\d\d):(\d\d)", m.group(1) if m else ""):
        total += ((int(c) * 60 + int(d)) - (int(a) * 60 + int(b))) % 1440
    return round(total / 60, 1)


def set_properties(text, props):
    m = re.match(r"---\n(.*?)\n---\n", text, flags=re.S)
    lines = m.group(1).split("\n") if m else ["tags: [journal]"]
    body = text[m.end():] if m else text
    lines = [l for l in lines if l.split(":")[0] not in props]
    lines += [f"{k}: {json.dumps(v, ensure_ascii=False)}" for k, v in props.items()]
    return "---\n" + "\n".join(lines) + "\n---\n" + body


def add_properties(day):
    path = os.path.join(VAULT, "Journals", f"{day}.md")
    text = read(path)
    mine = section(text, "## From Claude")
    m = re.search(r"\*\*Summary:\*\*(.*)", mine)
    if not m or not plain(m.group(1)):
        return False
    new = set_properties(text, {"summary": plain(m.group(1)), "hours": hours(mine)})
    if new != text:
        write(path, new)
    return True


def page_flag(name):
    """The flag of a project page: y (needs you), g (moving) or w (waiting)."""
    for p in glob.glob(os.path.join(VAULT, "Projects", "**", glob.escape(name) + ".md"), recursive=True):
        m = re.search(r"^flag:\s*(.+)$", read(p).split("\n---", 1)[0], re.M)
        if m:
            return {"needs you": "y", "moving": "g"}.get(m[1].strip().strip('"'), "w")
    return None


def due_soon(today):
    """Deadlines.md lines with one exact date in the next 7 days: (date, text, page)."""
    now, out = date.fromisoformat(today), []
    for line in read(os.path.join(VAULT, "Deadlines.md")).splitlines():
        m = re.match(r"- \*\*(?:Before )?(\d\d)-(\d\d)(?:-(\d{4}))?\*\* (.+)$", line)
        if not m:
            continue
        for year in [int(m[3])] if m[3] else [now.year, now.year + 1]:
            try:
                day = date(year, int(m[2]), int(m[1]))
            except ValueError:
                continue
            if 0 <= (day - now).days <= 7:
                text, _, page = m[4].partition(" → ")
                out.append((day, text.replace("#verify", "").strip(), page.strip()))
                break
    return sorted(out)


def strips(today):
    """Today.md: the brief's open items as strips for Home. The brief itself stays in the journal."""
    today = str(today)
    brief = section(read(os.path.join(VAULT, "Journals", f"{today}.md")), "## Morning brief")
    target = lambda link: re.sub(r"^\[\[([^\]|#]+).*$", r"\1", link).split("/")[-1]
    short = lambda d: f"{d.day} {d:%b}"
    when = lambda d: "due " + short(d)  # never "today": Home may still show this file tomorrow
    cap = lambda s: s if re.match(r"\S*\d", s) else s[:1].upper() + s[1:]  # leaves names like t4bor alone
    strip = lambda title, colour, label, text: f'- **{title}** <span class="tag {colour}">{label}</span> <span class="txt">{cap(text)}</span>'
    due, used, out, notes = due_soon(today), set(), [], []
    for item in re.findall(r"^\t- (.+)$", brief.partition("**Left open:**")[2].partition("\n- **")[0], re.M):
        since = re.search(r"\s*\(since (\d\d)-(\d\d)\)", item)
        item = re.sub(r"\s*\(since \d\d-\d\d\)", "", item).strip()
        title, sep, text = item.partition(": ")
        if not sep or (len(title) > 40 and "[[" not in title):
            title, text = "Open", item
        page = target(title) if title.startswith("[[") else None
        dated = [d for d in due if page and target(d[2]) == page]
        used.update(d for d in dated)
        if dated:
            out.append(strip(title, "y", when(dated[0][0]), text))
        else:
            label = "open"
            if since:
                label = f"since {int(since[1])} {date(2000, int(since[2]), 1):%b}"
            out.append(strip(title, page and page_flag(page) or "y", label, text))
    for d in due:
        if d not in used:
            out.append(strip(d[2] or "Deadline", "y", when(d[0]), d[1]))
    for key, title in (("Stale", "Keep or drop?"), ("Chat sync", "Chat sync")):
        m = re.search(rf"^- \*\*{key}:\*\* (.+)$", brief, re.M)
        if m:
            text = re.sub(r"^still want these\?[^:]*: ", "", m[1])
            out.append(strip(f"[[{today}|{title}]]", "y", "answer" if key == "Stale" else "to do", text))
    m = re.search(r"^- \*\*Yesterday:\*\* (.+)$", brief, re.M)
    if m:
        notes.append(f"Yesterday: {m[1]}")
    notes.append(f"[[{today}|Open the full brief, {short(date.fromisoformat(today))}]]")
    return "---\ncssclasses: [brief]\n---\n" + "\n".join(out) + "\n\n" + "\n\n".join(notes) + "\n"


def finish(backup=None):
    """Exit 1 when a day wasn't written; that day and later ones stay in the queue."""
    problems = []
    if backup:
        with tarfile.open(backup) as tar:
            for m in tar:
                if m.isfile() and m.name.startswith("Journals/") and m.name.endswith(".md"):
                    now = set(user_lines(read(os.path.join(VAULT, m.name))))
                    gone = [l for l in user_lines(tar.extractfile(m).read().decode("utf-8", "replace")) if l not in now]
                    if gone:  # only reported: it may be the user's own edit made during the run
                        problems.append(f"{m.name}: {len(gone)} of your own lines changed, old copy in {backup}")
    days = json.loads(read(os.path.join(WORK, "days.json")) or "[]")
    done, missing = [], []
    for d in days:
        (missing if missing or not add_properties(d) else done).append(d)
    if done:
        write(STATE, json.dumps({"last_done_day": max(done)}))
    if missing:
        problems.append(f"not written yet: {', '.join(missing)}")
    today = logical_today()
    if section(read(os.path.join(VAULT, "Journals", f"{today}.md")), "## Morning brief"):
        try:
            note = strips(today)
        except Exception as err:  # Home still gets the plain brief
            problems.append(f"Today strips failed: {err!r}")
            note = f"---\ncssclasses: [brief]\n---\n![[{today}#Morning brief]]\n"
        if read(os.path.join(VAULT, "Today.md")) != note:
            write(os.path.join(VAULT, "Today.md"), note)
    else:
        missing.append("brief")
        problems.append("today's brief is missing")
    print("\n".join(problems))
    sys.exit(1 if missing else 0)


if __name__ == "__main__":
    {"prepare": prepare, "context": context, "finish": finish}[sys.argv[1]](*sys.argv[2:])
