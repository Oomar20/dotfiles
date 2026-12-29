#!/usr/bin/env bash
# Link the Island profile into place. Only creates new paths; refuses to
# replace anything that already exists and is not one of its own links.
set -euo pipefail
repo="$(cd "$(dirname "$0")" && pwd)"

link() { # link <target-in-repo> <path>
    local src="$repo/$1" dst="$2"
    if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
        echo "ok      $dst"; return
    fi
    if [ -e "$dst" ] || [ -L "$dst" ]; then
        echo "SKIP    $dst exists and is not an Island link" >&2; return 1
    fi
    mkdir -p "$(dirname "$dst")"
    ln -s "$src" "$dst"
    echo "linked  $dst -> $src"
}

link hypr                         "$HOME/.config/hypr-island"
link shell                        "$HOME/.config/quickshell/island"
for f in island-session island-nested island-autostart islandctl island-claude-status island-screenshot; do
    link "session/$f"             "$HOME/.local/bin/$f"
done
link systemd/island-session.target "$HOME/.config/systemd/user/island-session.target"
link systemd/islandd.service       "$HOME/.config/systemd/user/islandd.service"
link systemd/mako-island.conf      "$HOME/.config/systemd/user/mako.service.d/island.conf"
systemctl --user daemon-reload

if [ ! -e /usr/share/wayland-sessions/island.desktop ]; then
    echo
    echo "To add Island to the login screen, run once:"
    echo "  sudo install -m 644 $repo/session/island.desktop /usr/share/wayland-sessions/island.desktop"
fi
