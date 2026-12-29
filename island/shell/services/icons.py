"""Draws app icons at the exact pixel size the bar shows them.

usage: icons.py <pixels>:<icon name or path> ...

Prints one JSON line per icon: {"key": the argument, "path": a PNG, or "" when
no file was found}. Each icon is made from its largest file: the empty margin
is cut off, so all icons look the same size, its edges land on whole pixels,
and it's sharpened a little, which small icons need. Results are kept in
~/.cache/island/icons and made again when the original changes.
"""
import hashlib
import io
import json
import os
import re
import sys
from pathlib import Path

from PIL import Image, ImageFilter

VERSION = 1       # change it when the drawing changes
SHARPEN = 60      # percent
MARGIN = 24       # alpha up to this (of 255) counts as empty

HOME = Path.home()
CACHE = Path(os.environ.get("XDG_CACHE_HOME") or HOME / ".cache") / "island/icons"
THEMES = ("hicolor", "breeze-dark", "breeze")


def folders():
    data = [os.environ.get("XDG_DATA_HOME") or str(HOME / ".local/share"),
            *(os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":"),
            str(HOME / ".local/share/flatpak/exports/share"), "/var/lib/flatpak/exports/share"]
    return [Path(d) for d in dict.fromkeys(data) if d]


def rank(path):
    """Drawings first, then the largest picture."""
    if path.suffix == ".svg":
        return 1 << 20
    m = re.search(r"/(\d+)(?:x\d+)?(?:@\d+x?)?/", str(path))
    return int(m[1]) if m else 0


def find(name):
    if name.startswith("file://"):
        name = name[7:]
    if name.startswith("/"):
        return Path(name) if os.path.isfile(name) else None
    if not name or "/" in name:
        return None
    for theme in THEMES:
        found = []
        for d in folders():
            for size in (d / "icons" / theme).glob("*"):
                # <size>/apps, or apps/<size> in Breeze
                for at in (size / "apps", *(size.glob("[0-9]*") if size.name == "apps" else ())):
                    found += [f for e in (".svg", ".png") if (f := at / (name + e)).is_file()]
        if found:
            return max(found, key=rank)
    for d in folders():
        for e in (".svg", ".png"):
            if (f := d / "pixmaps" / (name + e)).is_file():
                return f
    return None


def load(path):
    if path.suffix != ".svg":
        return Image.open(path).convert("RGBA")
    import gi
    gi.require_version("GdkPixbuf", "2.0")
    from gi.repository import GdkPixbuf
    ok, png = GdkPixbuf.Pixbuf.new_from_file_at_size(str(path), 512, 512).save_to_bufferv("png", [], [])
    return Image.open(io.BytesIO(png)).convert("RGBA")


def draw(path, px):
    im = load(path)
    box = im.getchannel("A").point(lambda a: 255 if a > MARGIN else 0).getbbox()
    if not box:
        raise ValueError("empty picture")
    im = im.crop(box)
    k = px / max(im.size)
    size = [max(1, round(s * k)) for s in im.size]
    # premultiplied, so see-through pixels don't darken the edges
    im = im.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")
    alpha = im.getchannel("A")
    im = im.filter(ImageFilter.UnsharpMask(0.6, SHARPEN, 0))
    im.putalpha(alpha)
    out = Image.new("RGBA", (px, px))
    out.paste(im, ((px - size[0]) // 2, (px - size[1]) // 2))
    return out


def icon(key):
    px, name = key.split(":", 1)
    path = find(name)
    if not path:
        return ""
    st = path.stat()
    tag = hashlib.sha1(f"{VERSION}:{px}:{path}:{st.st_mtime_ns}:{st.st_size}".encode()).hexdigest()[:20]
    out = CACHE / f"{tag}.png"
    if not out.exists():
        CACHE.mkdir(parents=True, exist_ok=True)
        tmp = out.with_suffix(f".{os.getpid()}.tmp")
        draw(path, int(px)).save(tmp, "PNG")
        tmp.replace(out)
    return str(out)


for key in sys.argv[1:]:
    try:
        made = icon(key)
    except Exception as e:      # one bad icon must not stop the others
        print(f"{key}: {e}", file=sys.stderr)
        made = ""
    print(json.dumps({"key": key, "path": made}), flush=True)
