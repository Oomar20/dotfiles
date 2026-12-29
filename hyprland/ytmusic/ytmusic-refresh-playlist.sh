#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
. "$SCRIPT_DIR/ytmusic.conf.sh"

mkdir -p "$PLAYLIST_CACHE_DIR"

find "$PLAYLIST_CACHE_DIR" -maxdepth 1 -type f \
    \( -name 'playlist.*.json' -o -name 'playlist.*.m3u8' -o -name 'playlist-meta.*.json' \) \
    -mmin +10 -delete 2>/dev/null || true

cache_is_fresh() {
    [ -s "$PLAYLIST_CACHE_FILE" ] || return 1
    [ -f "$PLAYLIST_CACHE_META" ] || return 1

    local refreshed_at now age
    refreshed_at=$(jq -r '.refreshed_at // 0' "$PLAYLIST_CACHE_META" 2>/dev/null) || return 1
    now=$(date +%s)
    age=$((now - refreshed_at))
    [ "$age" -lt "$PLAYLIST_CACHE_TTL" ]
}

if [ "${1:-}" = "--if-stale" ] && cache_is_fresh; then
    exit 0
fi

tmp_json="$(mktemp "$PLAYLIST_CACHE_DIR/playlist.XXXXXX.json")"
tmp_m3u="$(mktemp "$PLAYLIST_CACHE_DIR/playlist.XXXXXX.m3u8")"
tmp_meta="$(mktemp "$PLAYLIST_CACHE_DIR/playlist-meta.XXXXXX.json")"

cleanup() {
    rm -f "$tmp_json" "$tmp_m3u" "$tmp_meta"
}

trap cleanup EXIT

yt-dlp --flat-playlist --dump-single-json "$PLAYLIST_URL" > "$tmp_json"

printf '#EXTM3U\n' > "$tmp_m3u"

count=0
while IFS= read -r entry; do
    id=$(printf '%s\n' "$entry" | jq -r '.id // empty')
    title=$(printf '%s\n' "$entry" | jq -r '.title // "Unknown track"')

    [ -n "$id" ] || continue

    watch_url="https://www.youtube.com/watch?v=$id"
    stream_url=$(yt-dlp --no-playlist --format "$YTDLP_AUDIO_FORMAT" --get-url "$watch_url" 2>/dev/null || true)
    [ -n "$stream_url" ] || continue

    safe_title=$(printf '%s' "$title" | tr '\n' ' ' | sed 's/\r//g')
    printf '#EXTINF:-1,%s\n#YTMUSIC-ID:%s\n%s\n' "$safe_title" "$id" "$stream_url" >> "$tmp_m3u"
    count=$((count + 1))
done < <(jq -c '.entries[]?' "$tmp_json")

if [ "$count" -eq 0 ]; then
    echo "ytmusic: failed to resolve any playable entries" >&2
    exit 1
fi

jq -cn \
    --arg playlist_url "$PLAYLIST_URL" \
    --arg cache_file "$PLAYLIST_CACHE_FILE" \
    --argjson refreshed_at "$(date +%s)" \
    --argjson entry_count "$count" \
    '{
        playlist_url: $playlist_url,
        cache_file: $cache_file,
        refreshed_at: $refreshed_at,
        entry_count: $entry_count
    }' > "$tmp_meta"

mv "$tmp_m3u" "$PLAYLIST_CACHE_FILE"
mv "$tmp_meta" "$PLAYLIST_CACHE_META"
