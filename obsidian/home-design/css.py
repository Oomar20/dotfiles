"""Puts home.css in place of the old Home rules in the notes-look snippet. Usage: css.py <vault>. Safe to run twice."""
import os, sys
p = os.path.join(sys.argv[1], ".obsidian/snippets/notes-look.css"); t = open(p, encoding="utf-8").read()
new = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "home.css"), encoding="utf-8").read().rstrip() + "\n\n"
a, b = t.index("/* ---------- Home page (cssclasses: home)"), t.index("/* ---------- Sidebar: folder icons")
t = t[:a] + new + t[b:]
c = t.index("/* ---------- Phone ---------- */")
t = t[:c] + "/* ---------- Phone ---------- */\n" + "\n".join(l for l in t[c:].splitlines()[1:] if ".home" not in l) + "\n"
open(p, "w", encoding="utf-8").write(t)
