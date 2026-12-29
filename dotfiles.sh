#!/usr/bin/env bash
# Copies configs between this repo and the home folder. The list is in files.txt.
#
#   ./dotfiles.sh save             home -> repo
#   ./dotfiles.sh diff             what differs between the two
#   ./dotfiles.sh sync             save, check for private data, commit and push
#   ./dotfiles.sh restore [group]  repo -> home, e.g. "restore terminal"
#
# dotfiles-sync.timer runs sync every evening.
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
        apps/claude/settings.json)
            jq 'del(.env)' "$2" >"$2.tmp" && mv "$2.tmp" "$2" ;;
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
    mkdir -p "$1/desktop" "$1/packages"
    listing "$1/desktop/dconf.ini" dconf dump /
    listing "$1/packages/flatpak.txt" flatpak list --app --columns=application
}

listing() { # <file> <command...>: keeps the old file if the command fails or prints nothing
    local file="$1" out; shift
    out="$("$@" 2>/dev/null)" && [ -n "$out" ] || return 0
    if [ "$1" = flatpak ]; then out="$(sort <<<"$out")"; fi
    printf '%s\n' "$out" >"$file"
}

notify() { echo "$1"; notify-send -a Dotfiles "Dotfiles" "$1" 2>/dev/null || true; }

sync() {
    local f why held=0 groups ahead
    local -a paths changed=() good=()
    cd "$repo"
    exec 9>"$repo/.git/dotfiles-sync.lock"
    flock -n 9 || { echo "another sync is running"; exit 0; }
    [ "$(git branch --show-current)" = main ] || { notify "Not saved: the repo is not on the main branch"; exit 1; }
    collect "$repo"

    # Only what this script manages is committed; edits to the README and so on are left alone.
    mapfile -t paths < <(entries | cut -f1; printf '%s\n' files.txt desktop/dconf.ini packages/flatpak.txt)
    mapfile -d '' -t changed < <(git diff --name-only --no-renames -z HEAD -- "${paths[@]}"; git ls-files -z --others --exclude-standard -- "${paths[@]}")
    if [ ${#changed[@]} -gt 0 ]; then
        local -A hold=()
        local report
        report="$(printf '%s\0' "${changed[@]}" | python3 -I "$repo/private-check.py")" || { notify "Not saved: the privacy check failed to run"; exit 1; }
        while IFS=$'\t' read -r f why; do
            [ -n "$f" ] || continue
            hold[$f]=1; held=$((held + 1))
            echo "held back  $f: $why"
            # Put the last public version back. The real file under home is not touched.
            if [ "$f" != files.txt ]; then
                if git cat-file -e "HEAD:$f" 2>/dev/null; then git restore --staged --worktree -- "$f"; else rm -f -- "$f"; fi
            fi
        done <<<"$report"
        for f in "${changed[@]}"; do [ -n "${hold[$f]:-}" ] || good+=("$f"); done
    fi
    if [ ${#good[@]} -gt 0 ]; then
        groups="$(printf '%s\n' "${good[@]}" | cut -d/ -f1 | sort -u | paste -sd, | sed 's/,/, /g')"
        git add -- "${good[@]}"
        git commit -q -m "Update $groups" -- "${good[@]}"
        echo "committed ${#good[@]} file(s): $groups"
    fi

    for _ in 1 2 3 4 5 6; do git fetch -q origin main 2>/dev/null && break; sleep "${SYNC_WAIT:-10}"; done
    ahead="$(git rev-list --count origin/main..HEAD)"
    if [ "$ahead" -gt 0 ]; then
        git push -q origin main || { notify "Saved here, but the push to GitHub failed. It tries again tomorrow."; exit 1; }
        echo "pushed $ahead commit(s)"
    elif [ "$held" -eq 0 ]; then
        echo "nothing new"
    fi
    if [ "$held" -gt 0 ]; then notify "$held changed file(s) may be private and were not published. Run ./dotfiles.sh sync in $repo to see which."; fi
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
    sync) sync ;;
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
            elif [ -e "$repo/$src" ]; then
                put "$repo/$src" "$dst"
            else
                echo "not in the repo: $src" >&2
            fi
        done < <(entries "${2:-}")
        if [ -d "$backup" ]; then echo "Replaced files are in $backup"; fi
        echo "Next: the steps after 'restore' in README.md"
        ;;
    *) sed -n '2,10s/^# \{0,1\}//p' "$0"; exit 1 ;;
esac
