"""Prints the theme's colours for a wallpaper as one JSON line.

usage: palette.py <image>

matugen (--dry-run: it writes nothing) finds the wallpaper's main colours,
most important first. The first one makes the base scheme. The two others
whose hues are furthest from it become the second and third accents, each
brought to the same lightness by a scheme of its own, so they read equally
well. A wallpaper with a single hue gets Material's matching accents.
"""
import json
import math
import re
import subprocess
import sys

MIN_CHROMA = 9    # below this a colour is a grey: no use as an accent
MIN_HUE = 32      # degrees between two accents, or they look the same


def matugen(*args):
    r = subprocess.run(["matugen", *args], stdin=subprocess.DEVNULL,
                       capture_output=True, text=True, timeout=30)
    if r.returncode or not r.stdout.strip():
        sys.exit("matugen failed: " + r.stderr.strip()[:300])
    return r.stdout


def scheme(colour):
    out = matugen("color", "hex", colour, "--dry-run", "-q", "-j", "hex", "-m", "dark")
    return {k: v["dark"]["color"] for k, v in json.loads(out)["colors"].items()}


def chroma_hue(colour):
    """CIELAB chroma and hue (degrees) of "#rrggbb"."""
    r, g, b = (int(colour[i:i + 2], 16) / 255 for i in (1, 3, 5))
    r, g, b = (c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in (r, g, b))
    xyz = ((0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.9505,
           0.2126 * r + 0.7152 * g + 0.0722 * b,
           (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.089)
    x, y, z = (c ** (1 / 3) if c > 0.008856 else 7.787 * c + 16 / 116 for c in xyz)
    a, b = 500 * (x - y), 200 * (y - z)
    return math.hypot(a, b), math.degrees(math.atan2(b, a)) % 360


def apart(a, b):
    d = abs(chroma_hue(a)[1] - chroma_hue(b)[1])
    return min(d, 360 - d)


def main(image):
    found = re.findall(r"#[0-9a-fA-F]{6}", matugen("image", image, "--dry-run", "--show-source-colors"))
    if not found:
        sys.exit("matugen found no colours in " + image)
    base = scheme(found[0])

    # (accent, its dark container) for each, the main colour first
    accents = [(base["primary"], base["primary_container"])]
    pool = [c for c in found[1:] if chroma_hue(c)[0] >= MIN_CHROMA]
    pool = [(s["primary"], s["primary_container"]) for s in map(scheme, pool)]
    own = [(base[k], base[k + "_container"]) for k in ("tertiary", "secondary")]
    for choices in (pool, own):
        while choices and len(accents) < 3:
            best = max(choices, key=lambda c: min(apart(c[0], a[0]) for a in accents))
            if min(apart(best[0], a[0]) for a in accents) < MIN_HUE:
                break
            accents.append(best)
            choices.remove(best)
    accents += own[:3 - len(accents)]

    out = {k: base[k] for k in ("surface", "surface_container_lowest", "on_surface", "on_surface_variant", "outline")}
    for name, (accent, container) in zip(("primary", "tertiary", "secondary"), accents):
        out[name], out[name + "_container"] = accent, container
    print(json.dumps(out))


if __name__ == "__main__":
    main(sys.argv[1])
