#!/bin/bash

export PATH="$HOME/.deno/bin:$PATH"

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
. "$SCRIPT_DIR/ytmusic.conf.sh"

mkdir -p "$WATCH_LATER_DIR"
mkdir -p "$PLAYLIST_CACHE_DIR"

cache_is_fresh() {
    [ -s "$PLAYLIST_CACHE_FILE" ] || return 1
    [ -f "$PLAYLIST_CACHE_META" ] || return 1

    local refreshed_at now age
    refreshed_at=$(jq -r '.refreshed_at // 0' "$PLAYLIST_CACHE_META" 2>/dev/null) || return 1
    [[ "$refreshed_at" =~ ^[0-9]+$ ]] || return 1

    now=$(date +%s)
    age=$((now - refreshed_at))
    [ "$age" -ge 0 ] && [ "$age" -lt "$PLAYLIST_CACHE_TTL" ]
}

cleanup_player_processes() {
    local pids
    systemctl --user stop ytmusic-mpv.service 2>/dev/null || true
    pids="$(pgrep -f -- "mpv .*--input-ipc-server=$SOCKET" || true)"
    [ -n "$pids" ] || return 0
    printf '%s\n' "$pids" | xargs -r kill 2>/dev/null || true
    sleep 0.2
    printf '%s\n' "$pids" | xargs -r kill -9 2>/dev/null || true
}

start_player() {
    if command -v systemd-run >/dev/null 2>&1; then
        systemd-run --user --unit=ytmusic-mpv --collect --quiet \
            mpv \
            --no-video \
            --no-terminal \
            --input-ipc-server="$SOCKET" \
            --prefetch-playlist=yes \
            --cache=yes \
            --cache-pause=no \
            --demuxer-readahead-secs=30 \
            --volume="$START_VOLUME" \
            --save-position-on-quit=yes \
            --watch-later-options-remove=volume,mute \
            --watch-later-directory="$WATCH_LATER_DIR" \
            --ytdl-format="$YTDLP_AUDIO_FORMAT" \
            --really-quiet \
            --force-window=no \
            "$1" >/dev/null
    else
        setsid mpv \
            --no-video \
            --no-terminal \
            --input-ipc-server="$SOCKET" \
            --prefetch-playlist=yes \
            --cache=yes \
            --cache-pause=no \
            --demuxer-readahead-secs=30 \
            --volume="$START_VOLUME" \
            --save-position-on-quit=yes \
            --watch-later-options-remove=volume,mute \
            --watch-later-directory="$WATCH_LATER_DIR" \
            --ytdl-format="$YTDLP_AUDIO_FORMAT" \
            --really-quiet \
            --force-window=no \
            "$1" \
            >/dev/null 2>&1 </dev/null &
    fi
}

# Kill any existing instance
if [ -f "$PIDFILE" ]; then
    OLD_PID="$(cat "$PIDFILE")"
    if kill -0 "$OLD_PID" 2>/dev/null; then
        kill "$OLD_PID" 2>/dev/null
    fi
    rm -f "$PIDFILE"
fi

cleanup_player_processes

# Remove stale socket
rm -f "$SOCKET"

PLAYLIST_SOURCE="$PLAYLIST_URL"
if [ -n "$PLAYLIST_URL" ]; then
    if cache_is_fresh; then
        PLAYLIST_SOURCE="$PLAYLIST_CACHE_FILE"
    fi
fi

# Start mpv with the playlist configured for this player.
if [ -n "$PLAYLIST_URL" ]; then
    start_player "$PLAYLIST_SOURCE"
else
    # Fallback to an idle daemon if no playlist URL is configured.
    if command -v systemd-run >/dev/null 2>&1; then
        systemd-run --user --unit=ytmusic-mpv --collect --quiet \
            mpv \
            --idle=yes \
            --no-video \
            --no-terminal \
            --input-ipc-server="$SOCKET" \
            --prefetch-playlist=yes \
            --cache=yes \
            --cache-pause=no \
            --demuxer-readahead-secs=30 \
            --volume="$START_VOLUME" \
            --save-position-on-quit=yes \
            --watch-later-options-remove=volume,mute \
            --watch-later-directory="$WATCH_LATER_DIR" \
            --ytdl-format="$YTDLP_AUDIO_FORMAT" \
            --really-quiet \
            --force-window=no >/dev/null
    else
        setsid mpv \
            --idle=yes \
            --no-video \
            --no-terminal \
            --input-ipc-server="$SOCKET" \
            --prefetch-playlist=yes \
            --cache=yes \
            --cache-pause=no \
            --demuxer-readahead-secs=30 \
            --volume="$START_VOLUME" \
            --save-position-on-quit=yes \
            --watch-later-options-remove=volume,mute \
            --watch-later-directory="$WATCH_LATER_DIR" \
            --ytdl-format="$YTDLP_AUDIO_FORMAT" \
            --really-quiet \
            --force-window=no \
            >/dev/null 2>&1 </dev/null &
    fi
fi

sleep 0.2
pgrep -n -f -- "mpv .*--input-ipc-server=$SOCKET" > "$PIDFILE" 2>/dev/null || true

if [ -n "$PLAYLIST_URL" ]; then
    bash "$SCRIPT_DIR/ytmusic-refresh-playlist.sh" --if-stale >/dev/null 2>&1 &
fi
