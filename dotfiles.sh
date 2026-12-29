#!/usr/bin/env bash
# Copies configs between this repo and the home folder. The list is in files.txt.
#
#   ./dotfiles.sh save             home -> repo
#   ./dotfiles.sh diff             what differs between the two
#   ./dotfiles.sh restore [group]  repo -> home, e.g. "restore terminal"
#
# restore keeps every file it replaces in ~/.local/state/dotfiles-backup/<time>/.
set -euo pipefail
repo="$(cd "$(dirname "$0")" && pwd)"
saved_home=/home/Omar   # paths inside the saved files point here

entries() { # [group] -> "repo path<TAB>home path" (home paths may contain spaces)
    sed -E '/^[[:space:]]*(#|$)/d; s/^([^[:space:]]+)[[:space:]]+/\1\t/' "$repo/files.txt" |
        awk -F'\t' -v g="${1:-}" 'g == "" || index($1, g "/") == 1 || (g == "island" && $1 == "island-settings.json")'
}

# Private or machine-made values never reach the repo.
clean() { # <repo path> <file>
    case "$1" in
        island-settings.json)
            jq 'del(.location)' "$2" >"$2.tmp" && mv "$2.tmp" "$2" ;;
        hyprland/ytmusic/ytmusic.conf.sh)
            sed -i -E 's/(playlist\?list=)[A-Za-z0-9_-]+/\1YOUR_PLAYLIST_ID/' "$2" ;;
        apps/rustyfiles/settings.toml)
            python3 -I - "$2" <<'PY'
import re, sys
p = sys.argv[1]
t = open(p, encoding="utf-8").read()
for key in ("session_tabs", "session_panes", "session_tab_marks", "saved_sessions", "search_history", "window_display", "window"):
    t = re.sub(rf"^{key} = \[(?:[^\n]*\]|.*?^\])\n", "", t, flags=re.S | re.M)
open(p, "w", encoding="utf-8").write(t)
PY
            ;;
    esac
}

collect() { # <target folder>: a clean copy of everything in files.txt
    local src dst
    while IFS=$'\t' read -r dst src; do
        if [ ! -e "$HOME/$src" ]; then echo "missing  ~/$src" >&2; continue; fi
        mkdir -p "$1/$(dirname "$dst")"
        if [[ "$dst" == */ ]]; then
            rsync -a --delete --exclude=.git/ --exclude=__pycache__/ "$HOME/$src" "$1/$dst"
        else
            cp -pL "$HOME/$src" "$1/$dst"
            clean "$dst" "$1/$dst"
        fi
    done < <(entries)
    if command -v dconf >/dev/null; then dconf dump / >"$1/desktop/dconf.ini"; fi
}

put() { # <file in repo> <path under home>
    local from="$1" to="$HOME/$2" tmp
    tmp="$(mktemp)"
    cp -p "$from" "$tmp"
    if [ "$HOME" != "$saved_home" ] && grep -qI . "$tmp"; then sed -i "s#$saved_home#$HOME#g" "$tmp"; fi
    if [ -e "$to" ] && cmp -s "$tmp" "$to"; then rm "$tmp"; return; fi
    if [ -e "$to" ] || [ -L "$to" ]; then
        mkdir -p "$backup/$(dirname "$2")"
        cp -pL "$to" "$backup/$2" 2>/dev/null || true
    fi
    mkdir -p "$(dirname "$to")"
    cp -p --remove-destination "$tmp" "$to"
    rm "$tmp"
    echo "wrote    ~/$2"
}

case "${1:-}" in
    save)
        collect "$repo"
        git -C "$repo" status --short
        ;;
    diff)
        tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
        collect "$tmp"
        while IFS=$'\t' read -r dst _; do
            diff -ruN --label "repo/$dst" --label "home/$dst" "$repo/$dst" "$tmp/$dst" || true
        done < <(entries)
        ;;
    restore)
        backup="$HOME/.local/state/dotfiles-backup/$(date +%F-%H%M%S)"
        [ -n "$(entries "${2:-}")" ] || { echo "No group called '$2' in files.txt" >&2; exit 1; }
        while IFS=$'\t' read -r src dst; do
            if [[ "$src" == */ ]]; then
                while IFS= read -r -d '' f; do put "$repo/$src$f" "$dst$f"; done \
                    < <(cd "$repo/$src" && find . -type f -printf '%P\0')
            else
                put "$repo/$src" "$dst"
            fi
        done < <(entries "${2:-}")
        if [ -d "$backup" ]; then echo "Replaced files are in $backup"; fi
        echo "Next: the steps after 'restore' in README.md"
        ;;
    *) sed -n '2,8s/^# \{0,1\}//p' "$0"; exit 1 ;;
esac
