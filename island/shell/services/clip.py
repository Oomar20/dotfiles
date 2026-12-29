"""Puts received files on the clipboard: clip.py /full/path...

One picture is copied as a picture (PNG, turned upright), so it pastes into
chats, documents and image editors. Anything else is copied as files, which
paste into file managers and upload boxes.
"""
import subprocess
import sys
from pathlib import Path

PICTURES = {".jpg", ".jpeg", ".png", ".webp", ".bmp", ".heic", ".heif", ".avif"}


def copy(mime: str, data: bytes) -> None:
    # wl-copy stays behind to serve the clipboard; it must not hold our output
    subprocess.run(["wl-copy", "--type", mime], input=data, check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def as_png(path: Path) -> bytes | None:
    data = path.read_bytes()
    if data.startswith(b"\x89PNG\r\n"):
        return data
    try:
        # through stdin: magick gives special meaning to some file names
        r = subprocess.run(["magick", "-[0]", "-auto-orient", "-define", "png:compression-level=1", "png:-"],
                           input=data, capture_output=True, timeout=30)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return r.stdout if r.returncode == 0 and r.stdout else None


def main() -> None:
    files = [p for p in map(Path, sys.argv[1:]) if p.is_absolute() and p.is_file()]
    if not files:
        sys.exit("nothing to copy")
    if len(files) == 1 and files[0].suffix.lower() in PICTURES:
        png = as_png(files[0])
        if png:
            return copy("image/png", png)
    copy("text/uri-list", "".join(p.as_uri() + "\r\n" for p in files).encode())


main()
