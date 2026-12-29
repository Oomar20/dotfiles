#!/bin/bash

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"

emit_status() {
    local volume rounded text class

    volume="$("$SCRIPT_DIR/ytmusic-ctl.sh" get-volume)"
    if [ -z "$volume" ]; then
        jq -cn --arg text "  --" --arg tooltip "Player volume unavailable" --arg class "stopped" \
            '{text: $text, tooltip: $tooltip, class: $class}'
        return 0
    fi

    rounded="$(printf '%.0f' "$volume" 2>/dev/null)"
    [ -z "$rounded" ] && rounded="0"

    text="  ${rounded}%"
    class="active"

    jq -cn \
        --arg text "$text" \
        --arg tooltip "YT Music volume: ${rounded}%" \
        --arg class "$class" \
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
