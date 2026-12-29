#!/bin/bash

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
. "$SCRIPT_DIR/ytmusic.conf.sh"

socket_responsive() {
    local result
    result=$(printf '{"command":["get_property","idle-active"]}\n' | socat -T 1 - "UNIX-CONNECT:$SOCKET" 2>/dev/null) || return 1
    printf '%s\n' "$result" | jq -e '.error == "success"' >/dev/null 2>&1
}

cleanup_stale_state() {
    if [ -f "$PIDFILE" ]; then
        OLD_PID="$(cat "$PIDFILE")"
        if [ -n "$OLD_PID" ] && ! kill -0 "$OLD_PID" 2>/dev/null; then
            rm -f "$PIDFILE"
        fi
    fi

    if [ -S "$SOCKET" ] && ! socket_responsive; then
        pgrep -f -- "mpv .*--input-ipc-server=$SOCKET" | xargs -r kill 2>/dev/null || true
        rm -f "$SOCKET"
    fi
}

stop_managed_player() {
    systemctl --user stop ytmusic-mpv.service 2>/dev/null || true
    pgrep -f -- "mpv .*--input-ipc-server=$SOCKET" | xargs -r kill 2>/dev/null || true
    rm -f "$SOCKET" "$PIDFILE"
}

ensure_daemon() {
    cleanup_stale_state

    if [ -S "$SOCKET" ] && socket_responsive; then
        return 0
    fi

    "$SCRIPT_DIR/ytmusic-daemon.sh" >/dev/null 2>&1 &

    for _ in 1 2 3 4 5 6 7 8 9 10; do
        if [ -S "$SOCKET" ] && socket_responsive; then
            return 0
        fi
        sleep 0.2
    done

    return 1
}

# Send a JSON command to mpv and return the response
mpv_cmd() {
    printf '%s\n' "$1" | socat -T 1 - "UNIX-CONNECT:$SOCKET" 2>/dev/null
}

mpv_get_property() {
    mpv_cmd "{\"command\":[\"get_property\",\"$1\"]}" | jq -r '.data // empty' 2>/dev/null
}

play_after_change() {
    mpv_cmd '{"command":["set_property","pause",false]}'
}

transport_guard() {
    local guard_file guard_ms now_ms last_ms delta_ms

    guard_file="${YTMUSIC_TRANSPORT_GUARD:-/tmp/ytmusic-transport-guard}"
    guard_ms="${YTMUSIC_TRANSPORT_GUARD_MS:-400}"
    now_ms=$(date +%s%3N 2>/dev/null) || return 0

    if [ -f "$guard_file" ]; then
        read -r last_ms < "$guard_file" 2>/dev/null || last_ms=""
        if [[ "$last_ms" =~ ^[0-9]+$ ]]; then
            delta_ms=$((now_ms - last_ms))
            if [ "$delta_ms" -ge 0 ] && [ "$delta_ms" -lt "$guard_ms" ]; then
                return 1
            fi
        fi
    fi

    printf '%s\n' "$now_ms" > "$guard_file"
    return 0
}

playlist_step() {
    local step current_pos playlist_count target_pos

    step=$1
    current_pos=$(mpv_get_property "playlist-pos")
    playlist_count=$(mpv_get_property "playlist-count")

    [[ "$current_pos" =~ ^-?[0-9]+$ ]] || return 1
    [[ "$playlist_count" =~ ^[0-9]+$ ]] || return 1
    [ "$playlist_count" -gt 0 ] || return 1

    target_pos=$((current_pos + step))
    if [ "$target_pos" -lt 0 ]; then
        target_pos=0
    elif [ "$target_pos" -ge "$playlist_count" ]; then
        target_pos=$((playlist_count - 1))
    fi

    if [ "$target_pos" -eq "$current_pos" ]; then
        return 0
    fi

    mpv_cmd "{\"command\":[\"playlist-play-index\",$target_pos]}"
}

ensure_playlist_cache() {
    bash "$SCRIPT_DIR/ytmusic-refresh-playlist.sh" --if-stale >/dev/null 2>&1
    [ -s "$PLAYLIST_CACHE_FILE" ]
}

playlist_records() {
    awk '
        /^#EXTM3U$/ { next }
        /^#EXTINF:/ {
            meta = $0
            track_id = ""
            next
        }
        /^#YTMUSIC-ID:/ {
            if (meta != "") {
                track_id = substr($0, 13)
            }
            next
        }
        /^#/ { next }
        meta != "" {
            printf "%s\034%s\034%s\n", meta, track_id, $0
            meta = ""
            track_id = ""
        }
    ' "$1"
}

record_signature() {
    local record meta track_id url

    IFS=$'\034' read -r meta track_id url <<< "$1"
    if [ -n "$track_id" ]; then
        printf '%s' "$track_id"
    else
        printf '%s' "$meta"
    fi
}

order_signature() {
    local record signature=""

    for record in "$@"; do
        signature+=$(record_signature "$record")
        signature+=$'\036'
    done

    printf '%s' "$signature"
}

build_candidate_signature() {
    local -n indices_ref=$1
    local -n records_ref=$2
    local idx signature=""

    for idx in "${indices_ref[@]}"; do
        signature+=$(record_signature "${records_ref[$idx]}")
        signature+=$'\036'
    done

    printf '%s' "$signature"
}

is_acceptable_shuffle() {
    local candidate_signature=$1
    local source_signature=$2
    local previous_signature=$3

    if [ -n "$previous_signature" ]; then
        [ "$candidate_signature" != "$previous_signature" ]
        return
    fi

    [ "$candidate_signature" != "$source_signature" ]
}

build_shuffled_playlist() {
    local shuffle_file tmp_shuffle record previous_signature=""
    local source_signature candidate_signature attempts=0
    local -a records previous_records shuffled_indices

    ensure_playlist_cache || return 1
    if ! grep -q '^#YTMUSIC-ID:' "$PLAYLIST_CACHE_FILE" 2>/dev/null; then
        PLAYLIST_CACHE_TTL=0 bash "$SCRIPT_DIR/ytmusic-refresh-playlist.sh" --if-stale >/dev/null 2>&1 || true
        ensure_playlist_cache || return 1
    fi

    shuffle_file="$PLAYLIST_CACHE_DIR/playlist-shuffled.m3u8"
    tmp_shuffle="$(mktemp "$PLAYLIST_CACHE_DIR/playlist-shuffled.XXXXXX.m3u8")"
    trap 'rm -f "$tmp_shuffle"' RETURN

    mapfile -t records < <(playlist_records "$PLAYLIST_CACHE_FILE")
    [ "${#records[@]}" -gt 0 ] || return 1

    source_signature=$(order_signature "${records[@]}")
    if [ -s "$shuffle_file" ]; then
        mapfile -t previous_records < <(playlist_records "$shuffle_file")
        if [ "${#previous_records[@]}" -eq "${#records[@]}" ]; then
            previous_signature=$(order_signature "${previous_records[@]}")
        fi
    fi

    if [ "${#records[@]}" -le 1 ]; then
        shuffled_indices=(0)
    else
        while [ "$attempts" -lt 8 ]; do
            mapfile -t shuffled_indices < <(seq 0 $((${#records[@]} - 1)) | shuf)
            candidate_signature=$(build_candidate_signature shuffled_indices records)
            if is_acceptable_shuffle "$candidate_signature" "$source_signature" "$previous_signature"; then
                break
            fi
            attempts=$((attempts + 1))
        done

        if ! is_acceptable_shuffle "$candidate_signature" "$source_signature" "$previous_signature"; then
            mapfile -t shuffled_indices < <(seq 0 $((${#records[@]} - 1)))
            shuffled_indices=("${shuffled_indices[@]:1}" "${shuffled_indices[0]}")
            candidate_signature=$(build_candidate_signature shuffled_indices records)
            if ! is_acceptable_shuffle "$candidate_signature" "$source_signature" "$previous_signature" &&
                [ -n "$previous_signature" ] &&
                [ "$source_signature" != "$previous_signature" ]; then
                mapfile -t shuffled_indices < <(seq 0 $((${#records[@]} - 1)))
            fi
        fi
    fi

    {
        printf '#EXTM3U\n'
        for idx in "${shuffled_indices[@]}"; do
            IFS=$'\034' read -r meta track_id url <<< "${records[$idx]}"
            [ -n "$meta" ] || continue
            [ -n "$url" ] || continue
            printf '%s\n' "$meta"
            if [ -n "$track_id" ]; then
                printf '#YTMUSIC-ID:%s\n' "$track_id"
            fi
            printf '%s\n' "$url"
        done
    } > "$tmp_shuffle"

    [ -s "$tmp_shuffle" ] || return 1
    mv "$tmp_shuffle" "$shuffle_file"
    trap - RETURN
    printf '%s\n' "$shuffle_file"
}

case "$1" in
    play-pause)
        if ! ensure_daemon; then
            echo "ytmusic: unable to start daemon"
            exit 1
        fi
        mpv_cmd '{"command":["cycle","pause"]}'
        ;;
    next)
        ensure_daemon || exit 1
        transport_guard || exit 0
        playlist_step 1
        play_after_change
        ;;
    prev)
        ensure_daemon || exit 1
        transport_guard || exit 0
        playlist_step -1
        play_after_change
        ;;
    shuffle)
        ensure_daemon || exit 1
        if shuffle_file="$(build_shuffled_playlist 2>/dev/null)"; then
            mpv_cmd "$(jq -cn --arg url "$shuffle_file" '{command:["loadfile",$url,"replace"]}')"
        else
            mpv_cmd '{"command":["playlist-shuffle"]}'
            mpv_cmd '{"command":["playlist-next"]}'
            bash "$SCRIPT_DIR/ytmusic-refresh-playlist.sh" --if-stale >/dev/null 2>&1 &
        fi
        play_after_change
        ;;
    volume-up)
        ensure_daemon || exit 1
        mpv_cmd '{"command":["add","volume",5]}'
        ;;
    volume-down)
        ensure_daemon || exit 1
        mpv_cmd '{"command":["add","volume",-5]}'
        ;;
    get-volume)
        if [ -S "$SOCKET" ] && socket_responsive; then
            mpv_get_property "volume"
        fi
        ;;
    set-volume)
        ensure_daemon || exit 1
        if [[ "${2:-}" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
            mpv_cmd "{\"command\":[\"set_property\",\"volume\",$2]}"
        else
            echo "Usage: ytmusic-ctl.sh set-volume N"
            exit 1
        fi
        ;;
    play-index)
        if [[ "$2" =~ ^[0-9]+$ ]]; then
            ensure_daemon || exit 1
            mpv_cmd "{\"command\":[\"playlist-play-index\",$2]}"
            play_after_change
        else
            echo "Usage: ytmusic-ctl.sh play-index N"
            exit 1
        fi
        ;;
    add)
        if [ -n "${2:-}" ]; then
            ensure_daemon || exit 1
            mpv_cmd "$(jq -cn --arg url "$2" '{command:["loadfile",$url,"append-play"]}')"
        else
            echo "Usage: ytmusic-ctl.sh add URL"
            exit 1
        fi
        ;;
    play)
        if [ -n "${2:-}" ]; then
            ensure_daemon || exit 1
            mpv_cmd "$(jq -cn --arg url "$2" '{command:["loadfile",$url,"replace"]}')"
            play_after_change
        else
            ensure_daemon || exit 1
            mpv_cmd "$(jq -cn --arg url "$PLAYLIST_URL" '{command:["loadfile",$url,"replace"]}')"
            play_after_change
        fi
        ;;
    load-playlist)
        ensure_daemon || exit 1
        mpv_cmd "$(jq -cn --arg url "$PLAYLIST_URL" '{command:["loadfile",$url,"replace"]}')"
        play_after_change
        ;;
    refresh-playlist)
        bash "$SCRIPT_DIR/ytmusic-refresh-playlist.sh"
        if ensure_daemon && [ -s "$PLAYLIST_CACHE_FILE" ]; then
            mpv_cmd "$(jq -cn --arg url "$PLAYLIST_CACHE_FILE" '{command:["loadfile",$url,"replace"]}')"
            play_after_change
        fi
        ;;
    restart)
        "$SCRIPT_DIR/ytmusic-daemon.sh" >/dev/null 2>&1 &
        for _ in 1 2 3 4 5 6 7 8 9 10; do
            [ -S "$SOCKET" ] && break
            sleep 0.2
        done
        ;;
    stop)
        stop_managed_player
        ;;
    *)
        echo "Usage: ytmusic-ctl.sh {play-pause|next|prev|shuffle|volume-up|volume-down|get-volume|set-volume N|play-index N|add URL|play [URL]|load-playlist|refresh-playlist|restart|stop}"
        ;;
esac

pkill -RTMIN+8 waybar 2>/dev/null
