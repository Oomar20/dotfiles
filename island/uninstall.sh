#!/usr/bin/env bash
# Remove the Island links (the repo and ~/.local/state/island are kept).
set -uo pipefail
repo="$(cd "$(dirname "$0")" && pwd)"
for dst in "$HOME/.config/hypr-island" "$HOME/.config/quickshell/island" \
           "$HOME/.local/bin/"{island-session,island-nested,island-autostart,islandctl,island-claude-status,island-screenshot} \
           "$HOME/.config/systemd/user/"{island-session.target,islandd.service,mako.service.d/island.conf}; do
    if [ -L "$dst" ] && [[ "$(readlink "$dst")" == "$repo"/* ]]; then
        rm "$dst" && echo "removed $dst"
    fi
done
rmdir "$HOME/.config/quickshell" 2>/dev/null || true
rmdir "$HOME/.config/systemd/user/mako.service.d" 2>/dev/null || true
systemctl --user daemon-reload
[ -e /usr/share/wayland-sessions/island.desktop ] && \
    echo "Also run: sudo rm /usr/share/wayland-sessions/island.desktop"
exit 0
