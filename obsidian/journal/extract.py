#!/usr/bin/env python3
"""Collect Claude Code activity for each finished day the journal hasn't covered yet.

Usage:
  extract.py prepare   writes work/<day>.md files + work/days.json, prints the days
  extract.py context   prints the logical date, the weekly review that is due and the pages over budget
  extract.py finish    checks the written journals, fills their summary/hours properties, writes the brief
                       from Reference/Open items.md, updates Today.md and marks the finished days as done
  extract.py today     only redraws Today.md (runs when the user ticks something on Open items)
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
OPEN_ITEMS = os.path.join(VAULT, "Reference", "Open items.md")  # the standing list; the brief only shows what is new on it
SNAPSHOT = os.path.join(BASE, "open-items.json")  # the list as the last run left it, to see what the user ticked or deleted
QUIET_DAYS, OFF_DAYS = 7, 14  # days without work: asked about once, then taken off the list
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
    done, gone, off = closed_items()
    print(" | ".join(f"{label}: {'; '.join(x)}" for label, x in (("ticked as done", done), ("deleted by the user", gone), ("taken off before", off)) if x) or "none")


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


def link_target(link):
    return re.sub(r"^\[\[([^\]|#]+).*$", r"\1", link).split("/")[-1]


def full_date(dd, mm, today):
    """The newest dd-mm that isn't after today."""
    for year in (today.year, today.year - 1):
        try:
            d = date(year, int(mm), int(dd))
        except ValueError:
            continue
        if d <= today:
            return d
    return today


def open_items(text, today):
    """The checkbox lines of Open items.md."""
    out = []
    for m in re.finditer(r"^[-*] \[(.)\] (.+?)[ \t]*$", text, re.M):
        since = re.search(r"\(since (\d\d)-(\d\d)\)", m[2])
        body = re.sub(r"\s*\(since \d\d-\d\d\)", "", m[2]).strip()
        title, sep, rest = body.partition(": ")
        if not sep or (len(title) > 40 and "[[" not in title):
            title, rest = "Open", body
        out.append({"line": m[0], "id": m[2], "done": m[1] != " ", "title": title, "text": rest, "body": body,
                    "page": link_target(title) if title.startswith("[[") else None,
                    "since": full_date(since[1], since[2], today) if since else today})
    return out


def load_snapshot():
    try:
        return json.load(open(SNAPSHOT))
    except Exception:
        return {"items": [], "off": {}}


def closed_items():
    """What the user ticked and deleted since the last run, and what left the list in the last month."""
    today, snap = logical_today(), load_snapshot()
    now = open_items(read(OPEN_ITEMS), today)
    here = {i["id"] for i in now}
    done = [i["id"] for i in now if i["done"]]
    edited = {(i["title"], i["since"]) for i in now}  # same item with other words: not deleted
    was = open_items("\n".join(f"- [ ] {i}" for i in snap["items"]), today)
    gone = [i["id"] for i in was if i["id"] not in here and (i["title"], i["since"]) not in edited] if read(OPEN_ITEMS) else []
    off = [i for i, d in snap["off"].items() if (today - date.fromisoformat(d)).days <= 30]
    return done, gone, off


def last_work(item, today):
    """The newest of: the day the item came up, the day its page last changed."""
    days = [item["since"]]
    m = re.match(r"\d{4}-\d\d-\d\d", page_property(item["page"], "updated") or "") if item["page"] else None
    if m and date.fromisoformat(m[0]) <= today:
        days.append(date.fromisoformat(m[0]))
    return max(days)


def write_brief(today, closed):
    """The brief: what the model wrote for Yesterday, plus only the open items with a reason to come up today.
    An item comes up when it is new, 3 days before its date and on the last two days, and once after a quiet week."""
    path = os.path.join(VAULT, "Journals", f"{today}.md")
    text = read(path)
    old = section(text, "## Morning brief")
    earlier = [os.path.basename(p)[:-3] for p in glob.glob(os.path.join(VAULT, "Journals", "????-??-??.md"))]
    earlier = [d for d in earlier if d < str(today) and section(read(os.path.join(VAULT, "Journals", d + ".md")), "## Morning brief")]
    last = date.fromisoformat(max(earlier)) if earlier else today - timedelta(days=1)
    reached = lambda d: last < d <= today  # so a day the laptop was off doesn't skip anything
    snap = {"asked": {}, "quiet_off": {}, "seen": {}, **load_snapshot()}

    page, items = read(OPEN_ITEMS), []
    dated = due_soon(str(today), OFF_DAYS)
    for i in open_items(page, today):
        quiet = last_work(i, today)
        dates = [d for d in dated if i["page"] and link_target(d[2]) == i["page"]]
        key = f"{i['title']} {i['since']}"
        asked = date.fromisoformat(snap["asked"][key]) if key in snap["asked"] else None
        if asked and quiet > asked:
            asked = snap["asked"].pop(key) and None
        if i["id"] in closed:
            page = page.replace(i["line"] + "\n", "", 1)
            snap["off"][i["id"]] = str(today)
        elif not i["done"] and not dates and asked and (today - asked).days >= OFF_DAYS - QUIET_DAYS:  # never without asking first
            page = page.replace(i["line"] + "\n", "", 1)
            snap["off"][i["id"]] = str(today)
            snap["quiet_off"][i["id"]] = str(today)
        elif not i["done"]:
            items.append((i, dates, not dates and (today - quiet).days >= QUIET_DAYS and asked in (None, today)))
    if page != read(OPEN_ITEMS):
        write(OPEN_ITEMS, page)

    due, new, ask, shown = [], [], [], set()
    near = lambda d: reached(d - timedelta(days=3)) or 0 <= (d - today).days <= 1
    for i, dates, ask_now in items:
        hit = next((d for d in dates if near(d[0])), None)
        if hit:
            snap["seen"].setdefault(f"{i['title']} {i['since']}", str(today - timedelta(days=1)))
        if hit:
            due.append((hit[0], f"\t- {i['body']} (due {hit[0]:%d-%m})"))
            shown.update(dates)
        elif snap["seen"].setdefault(f"{i['title']} {i['since']}", str(today)) == str(today):
            new.append(f"\t- {i['body']} (since {i['since']:%d-%m})")
        elif ask_now:
            snap["asked"][f"{i['title']} {i['since']}"] = str(today)
            ask.append(f"\t- {i['body']} (since {i['since']:%d-%m})")
        shown.update(d for d in dates if hit)
    for d in dated:
        if d not in shown and near(d[0]) and not any(d in dates for _, dates, _ in items):
            due.append((d[0], f"\t- {d[2] + ': ' if d[2] else ''}{d[1]} (due {d[0]:%d-%m})"))
    off = [re.sub(r"\s*\(since [\d-]+\)", "", i) for i, d in snap["quiet_off"].items() if d == str(today)]

    out = [l for l in old.splitlines() if l.startswith("- **Yesterday:**")][:1]
    if due:
        out += ["- **Due:**"] + [l for _, l in sorted(due)]
    if new:
        out += ["- **New:**"] + new
    if ask:
        out += ["- **Quiet for a week:** tick or delete on [[Open items]], or it comes off by itself in a week"] + ask
    if off:
        out.append(f"- **Taken off:** two quiet weeks: {'; '.join(off)}")
    sync = os.environ.get("SYNC_INFO", "")
    age = re.search(r"^(\d\d-\d\d), (\d+) days", sync)
    monday = today - timedelta(days=today.weekday())
    if sync and reached(monday) and (not age or int(age[2]) > 3):
        out.append(f"- **Chat sync:** last run {age[1] if age else 'never'}. Run the chat-sync prompt in the app so phone and web chats reach the notes.")
    rest = len(items) - len(new) - len(ask) - sum(1 for i, dates, _ in items if any(near(d[0]) for d in dates))
    if rest:
        out.append(f"- **Also open:** {rest} {'item' if rest == 1 else 'items'} with nothing new, on [[Open items]]")
    # Anything the user typed in the section stays, under the brief.
    label = re.compile(r"- \*\*(Yesterday|Due|New|Quiet for a week|Taken off|Chat sync|Also open|Left open|Stale|Suggested next):\*\*")
    listed = re.compile(r"\s+(- .*\((since|due) \d\d-\d\d\)|\d\. .*)$")
    notes = [l for l in old.splitlines() if l.strip() and not label.match(l) and not listed.match(l)]
    body = "\n".join(out + notes)
    if body != old:
        write(path, re.sub(r"^## Morning brief[ \t]*\n.*?(?=^#{1,2} |\Z)", lambda m: f"## Morning brief\n{body}\n\n", text, count=1, flags=re.S | re.M))

    left = open_items(read(OPEN_ITEMS), today)
    snap["items"] = [i["id"] for i in left]
    snap["seen"] = {k: d for k, d in snap["seen"].items() if k in {f"{i['title']} {i['since']}" for i in left}}
    for key in ("off", "quiet_off", "asked"):
        snap[key] = {i: d for i, d in snap[key].items() if (today - date.fromisoformat(d)).days <= 30}
    write(SNAPSHOT, json.dumps(snap, ensure_ascii=False, indent=1))


def page_property(name, key):
    """A frontmatter value of a page under Projects/."""
    for p in glob.glob(os.path.join(VAULT, "Projects", "**", glob.escape(name) + ".md"), recursive=True):
        m = re.search(rf"^{key}:\s*(.+)$", read(p).split("\n---", 1)[0], re.M)
        if m:
            return m[1].strip().strip('"')
    return None


def page_flag(name):
    """The flag of a project page: y (needs you), g (moving) or w (waiting)."""
    flag = page_property(name, "flag")
    return flag and {"needs you": "y", "moving": "g"}.get(flag, "w")


def due_soon(today, days=7):
    """Deadlines.md lines with one exact date in the next days: (date, text, page)."""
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
            if 0 <= (day - now).days <= days:
                text, _, page = m[4].partition(" → ")
                out.append((day, text.replace("#verify", "").strip(), page.strip()))
                break
    return sorted(out)


def strips(today):
    """Today.md: the open items as strips for Home. The brief itself stays in the journal."""
    today = str(today)
    brief = section(read(os.path.join(VAULT, "Journals", f"{today}.md")), "## Morning brief")
    short = lambda d: f"{d.day} {d:%b}"
    when = lambda d: "due " + short(d)  # never "today": Home may still show this file tomorrow
    cap = lambda s: s if re.match(r"\S*\d", s) else s[:1].upper() + s[1:]  # leaves names like t4bor alone
    strip = lambda title, colour, label, text: f'- **{title}** <span class="tag {colour}">{label}</span> <span class="txt">{cap(text)}</span>'
    due, used, out, notes = due_soon(today), set(), [], []
    for i in open_items(read(OPEN_ITEMS), date.fromisoformat(today)):
        if i["done"]:
            continue
        dated = [d for d in due if i["page"] and link_target(d[2]) == i["page"]]
        used.update(dated)
        label = when(dated[0][0]) if dated else "since " + short(i["since"])
        out.append(strip(i["title"], "y" if dated else i["page"] and page_flag(i["page"]) or "y", label, i["text"]))
    for d in due:
        if d not in used:
            out.append(strip(d[2] or "Deadline", "y", when(d[0]), d[1]))
    m = re.search(r"^- \*\*Chat sync:\*\* (.+)$", brief, re.M)
    if m:
        out.append(strip(f"[[{today}|Chat sync]]", "y", "to do", m[1]))
    m = re.search(r"^- \*\*Yesterday:\*\* (.+)$", brief, re.M)
    if m:
        notes.append(f"Yesterday: {m[1]}")
    notes.append(f"[[Open items|Tick items off]] · [[{today}|Brief, {short(date.fromisoformat(today))}]]")
    return "---\ncssclasses: [brief]\n---\n" + "\n".join(out) + "\n\n" + "\n\n".join(notes) + "\n"


def redraw_today():
    """Today.md from the newest brief and the open items."""
    briefs = [p for p in glob.glob(os.path.join(VAULT, "Journals", "????-??-??.md")) if section(read(p), "## Morning brief")]
    if briefs:
        note = strips(max(os.path.basename(p)[:-3] for p in briefs))
        if read(os.path.join(VAULT, "Today.md")) != note:
            write(os.path.join(VAULT, "Today.md"), note)


def finish(backup=None):
    """Exit 1 when a day wasn't written; that day and later ones stay in the queue."""
    problems, closed = [], set()
    if backup:
        with tarfile.open(backup) as tar:  # the list as the user left it before the run
            before = next((tar.extractfile(m).read().decode("utf-8", "replace") for m in tar if m.name == "Reference/Open items.md"), None)
        if before is not None:
            was = open_items(before, logical_today())
            closed = {i["id"] for i in was if i["done"]} | (set(load_snapshot()["items"]) - {i["id"] for i in was})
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
            if backup:
                write_brief(today, closed)
            redraw_today()
        except Exception as err:
            problems.append(f"the brief's open items failed: {err!r}")
    else:
        missing.append("brief")
        problems.append("today's brief is missing")
    print("\n".join(problems))
    sys.exit(1 if missing else 0)


if __name__ == "__main__":
    {"prepare": prepare, "context": context, "finish": finish, "today": redraw_today}[sys.argv[1]](*sys.argv[2:])
