#!/usr/bin/env python3
"""Prints the changed files that look private, with the reason. Used by `dotfiles.sh sync`.

Reads file names from stdin, separated by NUL. Only new and changed lines are checked.
Extra words to hold back go in ~/.config/dotfiles/private-words.txt, one per line.
"""
import ipaddress, os, re, subprocess, sys

MAX_MB = 10
NAMES = re.compile(r"(^|/)(\.env.*|id_(rsa|ed25519|ecdsa).*|prompt\.md|rules\.toml|CLAUDE\.md|.*(credential|oauth|cookie|token)[^/]*\.(json|txt|toml|ya?ml)|.*\.(pem|key|p12|pfx|kdbx|db|sqlite\d?|log))$", re.I)
RULES = [
    ("a key or token", re.compile(r"sk-[A-Za-z0-9_-]{20,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_\w{20,}|glpat-[\w-]{16,}|GOCSPX-[\w-]{10,}|AIza[\w-]{30,}|AKIA[A-Z0-9]{12,}|xox[abp]-[\w-]{10,}|eyJ[\w-]{15,}\.[\w-]+\.[\w-]+")),
    ("a private key", re.compile(r"BEGIN [A-Z ]*PRIVATE KEY")),
    ("a password or secret", re.compile(r"(?:passw(?:or)?d|secret|token|api[_-]?key|authorization)[\w-]*[\"']?\s*[:=]\s*[\"']?(?:Bearer\s+)?(?=[^\s\"']*\d)(?=[^\s\"']*[A-Za-z])[A-Za-z0-9+/_.=-]{12,}", re.I)),
    ("a login in a link", re.compile(r"\w+://[^/\s:@\"']+:[^/\s@\"'$]+@")),
    ("an email address", re.compile(r"[\w.+-]+@(?!users\.noreply\.github\.com)(?:[\w-]+\.)*(?:gmail|outlook|hotmail|proton|protonmail|icloud|yahoo)\.\w+", re.I)),
]
IP = re.compile(r"(?<![\d.])(?:\d{1,3}\.){3}\d{1,3}(?![\d.])")


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, check=True).stdout.decode("utf-8", "replace")


def words():
    try:
        with open(os.path.expanduser("~/.config/dotfiles/private-words.txt"), encoding="utf-8") as f:
            return [w.strip().lower() for w in f if w.strip() and not w.startswith("#")]
    except FileNotFoundError:
        return []


def new_lines(path):
    if git("ls-tree", "--name-only", "HEAD", "--", path):
        return [l[1:] for l in git("diff", "HEAD", "--text", "-U0", "--", path).splitlines() if l.startswith("+") and not l.startswith("+++ ")]
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read().splitlines()


def public_ip(line):
    for m in IP.findall(line):
        try:
            a = ipaddress.ip_address(m)
        except ValueError:
            continue
        if a.is_global and not a.is_multicast:
            return True
    return False


def reason(path, private):
    if NAMES.search(path):
        return "the file name looks private"
    if not os.path.isfile(path):
        return None  # deleted
    if os.path.getsize(path) > MAX_MB * 2**20:
        return f"it is over {MAX_MB} MB"
    for line in new_lines(path):
        for what, rule in RULES:
            if rule.search(line):
                return f"it may contain {what}"
        if public_ip(line):
            return "it may contain a server address"
        if any(re.search(rf"(?<!\w){re.escape(w)}(?!\w)", line, re.I) for w in private):
            return "it contains one of your private words"
    return None


private = words()
for path in filter(None, sys.stdin.read().split("\0")):
    why = reason(path, private)
    if why:
        print(f"{path}\t{why}")
