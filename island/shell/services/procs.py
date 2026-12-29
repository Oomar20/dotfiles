"""Running processes for the task manager panel (services/Procs.qml).

Runs only while the panel is open. Every 2 s it prints one JSON line with the
processes grouped by app. On stdin it takes one JSON command per line:
  {"pids": [[pid, start], ...], "force": false}    end these processes
"""
import glob
import json
import os
import re
import select
import signal
import subprocess
import sys
import time

HZ = os.sysconf("SC_CLK_TCK")
PAGE = os.sysconf("SC_PAGE_SIZE")
CORES = os.cpu_count() or 1
ME = os.getuid()
HOME = os.path.expanduser("~")
# ending these would take the whole session down
PROTECTED = {"Hyprland", "start-hyprland", "Xwayland", "qs", "quickshell", "systemd", "(sd-pam)",
             "dbus-broker", "dbus-broker-launch", "dbus-daemon", "island-session"}
SHELLS = {"bash", "sh", "dash", "zsh", "fish"}
# programs that run other programs: named after the script instead
RUNTIMES = re.compile(r"^(python[\d.]*|node(-\d+)?|bun|deno|perl|ruby|java|bash|sh|dash|zsh|fish)$")
# a Flatpak app's wrappers; the app itself is what gets asked to quit
WRAPPERS = {"bwrap", "xdg-dbus-proxy"}
# they start apps, which are not part of them
STARTERS = {"systemd", "Hyprland"}
BUILDERS = {"make", "ninja", "just", "cargo", "gradle"}
# script names that say nothing: the folder of their project does
VAGUE = re.compile(r"^(server|index|main|cli|app|run|start|__main__|manage)\.\w+$")
# folders many programs share, so being in one says nothing
SHARED = {"/usr/bin", "/usr/sbin", "/usr/lib", "/usr/lib64", "/usr/libexec", "/usr/local/bin",
          "/bin", "/opt", "/tmp", HOME, HOME + "/.local/bin", HOME + "/Applications", ""}
# what a Chromium/Electron process does, by its --type and --utility-sub-type
CHROMIUM = {"renderer": "Window or tab", "gpu-process": "Graphics", "zygote": "Helper starter",
            "utility": "Helper", "network": "Network", "audio": "Audio", "video_capture": "Camera"}
# this much (of the machine, bytes) three times in a row earns a row of its own
LOUD_CPU, LOUD_MEM = 0.05, 300 << 20

def installed():
    """Program names of the apps in the menu."""
    out = set()
    for folder in ("/usr/share", "/usr/local/share", HOME + "/.local/share"):
        for file in glob.glob(folder + "/applications/*.desktop"):
            try:
                entry = read(file).split("\n[", 1)[0]
            except OSError:
                continue
            m = re.search(r'^Exec="?([^\s"]+)', entry, re.M)
            if m and not re.search(r"^NoDisplay=true", entry, re.M):
                out.add(os.path.basename(m[1]))
    return {x for x in out if not RUNTIMES.match(x)} - {"env", "flatpak", "gio", "pkexec", "sudo", "xdg-open"}


known = {}      # pid -> (start, comm, info), what doesn't change between samples
loud = {}       # pid or unit -> samples in a row it was loud; 3 stays 3
menu = set()    # program names of the installed apps
abouts = {}     # (kind, unit) -> what systemd says it is
projects = {}   # folder -> name of the project it's in


def read(path):
    with open(path, "rb") as f:
        return f.read().decode("utf-8", "replace")


def link(path):
    try:
        return os.readlink(path).removesuffix(" (deleted)")
    except OSError:     # someone else's process
        return ""


def project(folder):
    """Name of the git repository a folder is in, or ""."""
    if folder not in projects:
        at, name = folder, ""
        while at.startswith("/") and at not in ("/", HOME):
            if os.path.exists(at + "/.git"):
                name = os.path.basename(at)
                break
            at = os.path.dirname(at)
        projects[folder] = name
    return projects[folder]


def after(argv, flag):
    """The value given to an option, or ""."""
    return argv[argv.index(flag) + 1] if flag in argv[:-1] else ""


def script_of(argv):
    """The script a runtime was started with, or ""."""
    skip = False
    for i, a in enumerate(argv[1:], 1):
        if skip:
            skip = False
        elif a in ("-c", "-e"):
            return ""
        elif a in ("-C", "--init-command", "--rcfile", "--init-file", "--import", "--require", "-r", "-jar", "-cp"):
            if a == "-jar" and i + 1 < len(argv):
                return argv[i + 1]
            skip = True
        elif not a.startswith("-"):
            return "" if " " in os.path.basename(a) else a
    return ""


def script_name(script, cwd):
    """A script's name, or its project's when it has one like server.js."""
    base = os.path.basename(script)
    if VAGUE.match(base):
        at = os.path.dirname(os.path.join(cwd, script))
        while at not in ("/", HOME, ""):
            if any(os.path.exists(f"{at}/{f}") for f in ("package.json", "pyproject.toml", ".git")):
                return os.path.basename(at)
            at = os.path.dirname(at)
    return base


def special(exe, argv, cmd):
    """(name, detail, game) of programs whose own name doesn't say what they are."""
    if exe.startswith("qemu-system"):
        if avd := after(argv, "-avd"):
            return "Android emulator", avd, False
        guest = re.search(r"guest=([^,]+)", after(argv, "-name"))
        return "Virtual machine", guest[1] if guest else "", False
    if exe == "java":
        if "GradleDaemon" in cmd:
            return "Gradle build daemon", "", False
        if "KotlinCompileDaemon" in cmd:
            return "Kotlin compiler", "", False
        if "minecraft" in cmd.lower():
            return "Minecraft", "", True
    if exe in ("qs", "quickshell"):
        return (after(argv, "-c") or "Quickshell").capitalize(), "desktop shell", False
    if exe == "claude":
        return "Claude Code", "", False
    if exe == "start-hyprland":
        return "Hyprland", "", False
    # a game started by Steam, named after the folder it's installed in
    if "SteamLaunch" in argv:
        folders = re.findall(r"/steamapps/common/([^/\0]+)", "\0".join(argv))
        return next((f for f in folders if not re.match(r"Proton|SteamLinuxRuntime", f)), "Steam game"), "", True
    # a Windows program in Wine, not one of Wine's own
    if argv and (m := re.search(r"([^\\/]+)\.exe$", argv[0], re.I)) and not re.match(r"c:\\windows\\", argv[0], re.I):
        return m[1], "", True
    return None


def describe(pid, comm, ppid):
    """What a process is: its name, what it does in its app, its command line."""
    base = f"/proc/{pid}/"
    uid = os.stat(base).st_uid
    if pid == 2 or ppid == 2:
        return {"kernel": True, "name": "Linux kernel", "label": re.split(r"[/:]", comm)[0], "cmd": comm, "exe": comm, "path": "",
                "uid": uid, "cwd": "", "detail": "", "game": False, "argv": [], "script": ""}
    argv = [a for a in read(base + "cmdline").split("\0") if a]
    path, cwd = link(base + "exe"), link(base + "cwd")
    exe = os.path.basename(path)
    if not exe:
        first = os.path.basename(argv[0].split(" ")[0].rstrip(":")) if argv else ""
        exe = first if first.startswith(comm) else comm
    name, script = exe, ""
    if RUNTIMES.match(exe):
        title = argv[0] if argv and " " in argv[0] else ""
        script = script_of(argv)
        if title:           # a title the program gave itself
            name = title.split(" --")[0][:48]
        elif "-m" in argv[1:3]:
            name = after(argv, "-m") or exe
        elif script:
            name = script_name(script, cwd)
            # a tool of a project: `expo start`, `vite build`
            rest = argv[argv.index(script) + 1:]
            if "/node_modules/.bin/" in script and rest and re.match(r"^[a-z][\w:-]*$", rest[0]):
                name += " " + rest[0]
        elif not RUNTIMES.match(comm) and comm != "MainThread":
            name = comm
    name = re.sub(r"(-bin|\.bin|-wrapped|\.AppImage)$", "", name)
    cmd = " ".join(argv)
    label, detail, game = name, "", False
    if s := special(exe, argv, cmd):
        name, detail, game = s
        label = name
    # Chromium separates its options with spaces in some processes
    if m := re.search(r" --type=([\w-]+)", cmd):
        sub = re.search(r" --utility-sub-type=(\w+)", cmd)
        label = CHROMIUM.get(sub[1] if sub else m[1], CHROMIUM.get(m[1], name))
    elif "crashpad" in exe:
        label = "Crash reporter"
    return {"kernel": False, "name": name, "label": label, "cmd": cmd[:400] or comm, "exe": exe, "path": path,
            "uid": uid, "cwd": cwd, "detail": detail, "game": game, "argv": argv[:4], "script": script}


def place(cgroup):
    """(kind, id) of the systemd unit a process runs in."""
    parts = cgroup.strip().split("::", 1)[-1].split("/")
    unit = next((s for s in reversed(parts) if s.endswith((".service", ".scope"))), "")
    unit = re.sub(r"\\x([0-9a-f]{2})", lambda m: chr(int(m[1], 16)), unit)
    if m := re.match(r"libpod-(?:conmon-)?([0-9a-f]{12})", unit):
        return "container", m[1]
    if m := re.match(r"app-flatpak-(.+?)-\d+\.scope", unit):
        return "flatpak", m[1]
    if m := re.match(r"app-(.+?)(?:-\d+\.scope|(?:@.*)?\.service)$", unit):
        return "app", m[1]
    if not any(s.startswith("user@") for s in parts):
        return ("", "") if "user.slice" in parts else ("system", unit)
    return ("service", unit) if unit.endswith(".service") and not unit.startswith("user@") else \
           ("service", "init.scope") if unit == "init.scope" or unit.startswith("user@") else ("", "")


def parse_stat(text):
    """comm, ppid, cpu ticks, start time, terminal; comm may hold spaces and brackets."""
    comm = text[text.index("(") + 1:text.rindex(")")]
    f = text[text.rindex(")") + 2:].split()
    return comm, int(f[1]), int(f[11]) + int(f[12]), int(f[19]), int(f[4])


def sample():
    out = {}
    for d in os.listdir("/proc"):
        if not d.isdigit() or int(d) == os.getpid():
            continue
        pid = int(d)
        try:
            comm, ppid, ticks, start, tty = parse_stat(read(f"/proc/{d}/stat"))
            old = known.get(pid)
            if not old or old[:2] != (start, comm):     # new, or it ran something else
                known[pid] = old = (start, comm, describe(pid, comm, ppid))
            m = read(f"/proc/{d}/statm").split()
            # an app moves to a unit of its own just after it starts
            where = ("", "") if old[2]["kernel"] else place(read(f"/proc/{d}/cgroup"))
        except (OSError, ValueError, IndexError):       # it ended meanwhile
            continue
        # memory of its own: shared libraries would count once per process
        out[pid] = dict(old[2], pid=pid, ppid=ppid, start=start, ticks=ticks, tty=tty, place=where,
                        mem=max(0, int(m[1]) - int(m[2])) * PAGE)
    for pid in known.keys() - out.keys():
        del known[pid]
    return out


# ---- which app a process belongs to ----
#
# There is no list of apps. A process belongs to whatever started it, followed
# up through its parents until something that isn't part of the same app:
#   - systemd or the compositor started it
#   - it was typed into a terminal (the terminal is only where it runs)
#   - it's in a different systemd service, Flatpak or container than its parent
#   - it's an installed app itself (something else only opened it)
#   - it's a game (its launcher is only where it was started)
#   - an app ran it as a command and it became a hog itself, like a dev server
# Then the unit, the installed app (Procs.qml) or the project's folder names it.

def typed_into(p):
    """An interactive shell in a terminal?"""
    return p["exe"] in SHELLS and p["tty"] and not p["script"] and "-c" not in p["argv"]


def runs_command(p, up):
    """A shell an app runs a command in? (npm or make running their own steps don't count)"""
    return p["exe"] in SHELLS and "-c" in p["argv"] and up and up["exe"] not in BUILDERS \
        and not RUNTIMES.match(up["exe"])


def ancestors(cur, p):
    seen = {p["pid"]}
    while (p := cur.get(p["ppid"])) and p["pid"] not in seen:
        seen.add(p["pid"])
        yield p


def leader(cur, p):
    """The process at the top of the app that p belongs to."""
    line = [p, *ancestors(cur, p)]
    game = next((x for x in line if "SteamLaunch" in x["argv"]), None)
    if game:
        return game
    return next((x for x, up in zip(line, line[1:]) if separate(x, up)), line[-1])


def separate(x, up):
    """Is x something else than the process that started it?"""
    here, there = x["place"], up["place"]
    if x["game"] or typed_into(up) or loud.get((x["pid"], x["start"])) == 3:
        return True
    if up["uid"] != ME == x["uid"]:       # the login screen started the session
        return True
    if up["exe"] in STARTERS and x["exe"] != "Xwayland" or there[0] == "system" != here[0]:
        return True
    if here[0] and there[0] and here != there:
        return True
    # another app; a script that starts an app is part of it, though
    return up["exe"] not in SHELLS and x["exe"] != up["exe"] and \
        (here[0] == "app" != there[0] or x["exe"] in menu and here[0] in ("", "app"))


def steady(key, is_loud):
    """Count how long something has been loud; from 3 on it stays so."""
    n = loud.get(key, 0)
    if n < 3:
        loud[key] = n + 1 if is_loud else 0
    return loud[key] == 3


def distro_unit(unit):
    """A desktop service that came with the system, not one the user set up."""
    if unit == "init.scope" or unit.startswith("dbus-"):
        return True
    file = re.sub(r"@.*\.", "@.", unit)
    return os.path.exists("/usr/lib/systemd/user/" + file) and \
        not glob.glob(f"{HOME}/.config/systemd/user/*.wants/{glob.escape(unit)}")


def look_up(units):
    """Fill `abouts` for services it doesn't have yet."""
    for kind in ("system", "service"):
        new = [u for k, u in units - abouts.keys() if k == kind]
        if not new:
            continue
        abouts.update({(kind, u): "" for u in new})
        try:
            text = subprocess.run(["systemctl", *(["--user"] if kind == "service" else []), "show", "-p", "Id",
                                   "-p", "Description", "--", *new], stdin=subprocess.DEVNULL, timeout=3,
                                  capture_output=True, text=True).stdout
        except (OSError, subprocess.TimeoutExpired):
            continue
        for block in text.split("\n\n"):
            d = dict(line.split("=", 1) for line in block.splitlines() if "=" in line)
            unit, about = d.get("Id", ""), d.get("Description", "")
            if about and about != unit:
                abouts[kind, unit] = about[0].upper() + about[1:]
    abouts["service", "init.scope"] = "Session manager"
    abouts["system", "init.scope"] = "System manager"


def pretty(unit):
    s = re.sub(r"[-_@]+", " ", unit.rsplit(".", 1)[0]).strip()
    return s[:1].upper() + s[1:]


def identify(cur, lead, members):
    """id, name, detail and names to look the installed app up by, of one app's processes."""
    def app(key, name, detail="", names=(), **more):
        return dict({"id": key, "name": name, "detail": detail, "names": [n for n in names if n],
                     "typed": False, "fold": False}, **more)

    if lead["kernel"]:
        return app("kernel", "Linux kernel", fold=True)
    members = sorted(members, key=lambda p: (p["start"], p["pid"]))
    real = [p for p in members if p["exe"] not in SHELLS | WRAPPERS | {"conmon", "sudo", "doas", "pkexec"} and not p["name"].startswith("npm ")]
    main = real[0] if real else lead
    if lead["exe"] in ("sudo", "doas", "pkexec"):
        lead = dict(lead, name=main["name"]) if main is not lead else lead
    if lead["game"]:
        steam = next((a[6:] for a in lead["argv"] if a.startswith("AppId=")), "")
        return app("game:" + lead["name"], lead["name"], "game", ["steam_app_" + steam if steam else "", lead["name"]])
    kind, unit = lead["place"]
    up = cur.get(lead["ppid"])
    typed = up and typed_into(up)
    if not kind and not typed and not any(p["place"][0] for p in members):
        # part of the session, but not of anything in the menu
        if lead["uid"] != ME:
            kind, unit = "system", lead["name"]
        elif up and up["exe"] == "systemd" and lead["path"].startswith("/usr/") and main["exe"] not in menu \
                and main["exe"] not in PROTECTED and lead["name"] == main["name"]:
            kind, unit = "helper", lead["name"]
    if kind == "flatpak":
        return app("flatpak:" + unit, main["name"], names=[unit])
    if kind == "container":
        return app("container:" + unit, main["name"], "container", typed=True)
    if kind in ("system", "helper") or kind == "service" and distro_unit(unit):
        if not steady(unit, sum(p["cpu"] for p in members) > LOUD_CPU or sum(p["mem"] for p in members) > LOUD_MEM):
            return app("system", "System services", fold=True) if kind == "system" else \
                app("desktop", "Desktop services", fold=True)
        return app("unit:" + unit, main["name"], kind + " service" if kind == "system" else "desktop service", fold=True)
    if kind == "service":
        big = max(members, key=lambda p: p["mem"])
        where = project(big["cwd"])
        what = main["name"] if main["name"].split(".")[0].lower() not in unit.lower() else ""
        return app("unit:" + unit, pretty(unit), where or what, [unit.rsplit(".", 1)[0]], typed=True)

    if typed or loud.get((lead["pid"], lead["start"])) == 3:
        where = lead["detail"] or project(lead["cwd"])
        return app(f"run:{lead['name']}:{where}", lead["name"], where, [lead["name"]], typed=True)
    inside = next((p for p in members if p["place"][0] == "app"), None)
    main = inside or main
    unit = inside["place"][1] if inside else ""
    name = main["name"]
    return app("app:" + (unit or name).lower(), name, main["detail"],
               [unit, unit.partition("-")[2], name, lead["name"], main["exe"]])


def group(cur):
    teams = {}
    for p in cur.values():
        teams.setdefault(leader(cur, p)["pid"], []).append(p)
    apps, homes = {}, []
    for pid, members in teams.items():
        who = identify(cur, cur[pid], members)
        a = apps.setdefault(who["id"], dict(who, members=[]))
        a["members"] += members
        a.setdefault("leads", []).append(cur[pid])
    # a helper that let go of its app is still in the app's folder
    for a in apps.values():
        if a["id"].startswith("app:"):
            for p in a["members"]:
                folder = os.path.dirname(p["path"])
                if folder not in SHARED and p["exe"] in a["names"]:
                    homes.append((folder + "/", a))
    homes.sort(key=lambda h: -len(h[1]["members"]))
    for a in list(apps.values()):
        alone = a["id"].startswith("app:") and len(a["leads"]) == len(a["members"])
        for p in list(a["members"]) if alone else ():
            home = next((h for f, h in homes if p["path"].startswith(f) and h is not a), None) \
                if not p["place"][0] and p["exe"] not in menu else None
            if home:
                home["members"].append(p)
                a["members"].remove(p)
        if not a["members"]:
            del apps[a["id"]]
    return apps


def report(prev, cur, seconds):
    hogs = set()
    for p in cur.values():
        was = prev.get(p["pid"])
        before = was["ticks"] if was and was["start"] == p["start"] else p["ticks"]
        p["cpu"] = max(0, p["ticks"] - before) / (HZ * seconds * CORES)
        # a command an app ran in a shell: on its own once it's a hog
        if not p["kernel"] and p["place"][0] in ("app", "") and (p["cpu"] > LOUD_CPU or p["mem"] > LOUD_MEM):
            line = [p, *ancestors(cur, p)]
            top = [x for x, up, over in zip(line, line[1:], line[2:]) if runs_command(up, over)]
            if top:
                hogs.add((top[-1]["pid"], top[-1]["start"]))
    for key in hogs | {k for k in loud if isinstance(k, tuple)}:
        if key[0] in cur and cur[key[0]]["start"] == key[1]:
            steady(key, key in hogs)
        else:
            loud.pop(key, None)
    out = []
    apps = group(cur).values()
    look_up({p["place"] for a in apps if a["fold"] for p in a["members"] if p["place"][0] in ("system", "service")})
    for a in apps:
        procs = [{"pid": p["pid"], "start": p["start"], "name": p["name"], "cmd": p["cmd"],
                  # inside the shared rows, the service it's part of says more
                  "label": a["fold"] and abouts.get(p["place"]) or p["label"],
                  "unit": p["place"][1] if a["fold"] else "",
                  "cpu": p["cpu"], "mem": p["mem"],
                  "can": p["uid"] == ME and not p["kernel"] and p["exe"] not in PROTECTED
                  and p["name"] not in PROTECTED} for p in a["members"]]
        if any(" --type=" in p["cmd"] for p in procs):      # Chromium: the one its helpers belong to
            for p in procs:
                if p["label"] == a["name"]:
                    p["label"] = "Main process"
        procs.sort(key=lambda p: (-p["cpu"], -p["mem"]))
        # asking the app's first process is enough, and lets it close its
        # helpers itself instead of seeing them crash. A script that started
        # an app isn't the app; one that was typed is what should stop.
        skip = WRAPPERS if a["typed"] else WRAPPERS | SHELLS
        core = {p["pid"] for p in a["members"] if p["exe"] not in skip} or {p["pid"] for p in a["members"]}
        roots = [[x, cur[x]["start"]] for x in core if not any(up["pid"] in core for up in ancestors(cur, cur[x]))]
        out.append({"id": a["id"], "name": a["name"], "detail": a["detail"], "names": a["names"],
                    "cpu": sum(p["cpu"] for p in procs), "mem": sum(p["mem"] for p in procs),
                    "can": not a["fold"] and all(p["can"] for p in procs), "roots": roots, "procs": procs})
    print(json.dumps({"total": len(cur), "apps": out}), flush=True)


def end(pids, force):
    for pid, start in pids:
        try:
            fd = os.pidfd_open(pid)
        except OSError:
            continue
        try:
            # the pid may belong to another process by now
            comm, _, _, now, _ = parse_stat(read(f"/proc/{pid}/stat"))
            if now == start and os.stat(f"/proc/{pid}").st_uid == ME and comm not in PROTECTED:
                signal.pidfd_send_signal(fd, signal.SIGKILL if force else signal.SIGTERM)
        except OSError:
            pass
        finally:
            os.close(fd)


def main():
    menu.update(installed())
    prev, at = sample(), time.monotonic()
    wait, buf = 0.5, b""      # the first reading comes quickly
    while True:
        due = at + wait
        while (left := due - time.monotonic()) > 0:
            if select.select([0], [], [], left)[0]:
                data = os.read(0, 65536)
                if not data:        # the shell is gone
                    return
                *lines, buf = (buf + data).split(b"\n")
                for line in lines:
                    if line.strip():
                        c = json.loads(line)
                        end(c["pids"], c.get("force", False))
                        due = min(due, time.monotonic() + 0.6)
        cur, now = sample(), time.monotonic()
        report(prev, cur, now - at)
        prev, at, wait = cur, now, 2


try:
    main()
except (BrokenPipeError, KeyboardInterrupt):
    sys.exit(0)
