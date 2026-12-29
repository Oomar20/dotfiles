#!/bin/bash

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
. "$SCRIPT_DIR/ytmusic.conf.sh"

mpv_get() {
    local result
    result=$(printf '{"command":["get_property","%s"]}\n' "$1" | socat -T 1 - "UNIX-CONNECT:$SOCKET" 2>/dev/null)
    printf '%s\n' "$result" | jq -r 'if has("data") then (.data | tostring) else empty end' 2>/dev/null
}

mpv_snapshot() {
    local raw
    raw=$(
        printf '%s\n' \
            '{"command":["get_property","idle-active"]}' \
            '{"command":["get_property","media-title"]}' \
            '{"command":["get_property","pause"]}' \
            '{"command":["get_property","time-pos"]}' \
            '{"command":["get_property","duration"]}' \
            '{"command":["get_property","volume"]}' \
            '{"command":["get_property","playlist-pos"]}' \
            '{"command":["get_property","playlist-count"]}' |
            socat -T 1 - "UNIX-CONNECT:$SOCKET" 2>/dev/null
    ) || return 1

    printf '%s\n' "$raw" | jq -r -s '
        def val(i):
            if (length > i and .[i].error == "success" and .[i].data != null)
            then .[i].data | tostring
            else ""
            end;
        [
            val(0),
            val(1),
            val(2),
            val(3),
            val(4),
            val(5),
            val(6),
            val(7)
        ] | join("\u001f")
    ' 2>/dev/null
}

format_time() {
    local secs=${1%.*}
    [ -z "$secs" ] && echo "--:--" && return
    printf "%02d:%02d" $((secs / 60)) $((secs % 60))
}

emit_status() {
    local snapshot
    local IDLE TITLE PAUSED POSITION DURATION VOLUME PLAYLIST_POS PLAYLIST_COUNT

    if [ ! -S "$SOCKET" ]; then
        jq -cn --arg text "󰝛 Stopped" --arg tooltip "Player not running" --arg class "stopped" \
            '{text: $text, tooltip: $tooltip, class: $class}'
        return 0
    fi

    snapshot=$(mpv_snapshot)
    if [ -z "$snapshot" ]; then
        jq -cn --arg text "󰝛 Stopped" --arg tooltip "Player not responding" --arg class "stopped" \
            '{text: $text, tooltip: $tooltip, class: $class}'
        return 0
    fi

    IFS=$'\x1f' read -r IDLE TITLE PAUSED POSITION DURATION VOLUME PLAYLIST_POS PLAYLIST_COUNT <<< "$snapshot"

    if [ "$IDLE" = "true" ]; then
        jq -cn --arg text "󰝛 No music" --arg tooltip "Right-click to search" --arg class "stopped" \
            '{text: $text, tooltip: $tooltip, class: $class}'
        return 0
    fi

    [ -z "$TITLE" ] && TITLE="Loading..."

    if [ ${#TITLE} -gt 40 ]; then
        TITLE="${TITLE:0:37}..."
    fi

    POS_FMT=$(format_time "$POSITION")
    DUR_FMT=$(format_time "$DURATION")

    if [ "$PAUSED" = "true" ]; then
        ICON=""
        CLASS="paused"
    else
        ICON=""
        CLASS="playing"
    fi

    VOL_INT=${VOLUME%.*}
    [ -z "$VOL_INT" ] && VOL_INT="0"
    TRACK_POS=$(( ${PLAYLIST_POS:-0} + 1 ))
    TRACK_COUNT=${PLAYLIST_COUNT:-0}
    TOOLTIP=$(printf '%s\n%s / %s\nVol: %s%%\nTrack %s/%s' \
        "$TITLE" "$POS_FMT" "$DUR_FMT" "$VOL_INT" "$TRACK_POS" "$TRACK_COUNT")

    jq -cn \
        --arg text "$ICON  $TITLE" \
        --arg tooltip "$TOOLTIP" \
        --arg class "$CLASS" \
        '{text: $text, tooltip: $tooltip, class: $class}'
}

if [ "${1:-}" = "--watch" ]; then
    while true; do
        emit_status
        sleep 0.5
    done
else
    emit_status
fi
