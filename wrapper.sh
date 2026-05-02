#!/bin/bash
set -euo pipefail

# Paths
DATA_DIR="/data"
COOKIE_FILE="$DATA_DIR/udemy-cookies.txt"
LOG_FILE="$DATA_DIR/download.log"

# Login (only if no cookie or expired)
if [[ ! -f "$COOKIE_FILE" ]] || ! udemy-dl --cookies "$COOKIE_FILE" --list-courses >/dev/null 2>&1; then
    echo "⏳ Logging in..."
    udemy-dl \
        --username "${UDEMY_EMAIL}" \
        --password "${UDEMY_PASSWORD}" \
        --save-cookies "$COOKIE_FILE" \
        --quiet
    echo "✅ Login successful"
fi

# Download courses (if COURSE_URL provided, else list & prompt)
if [[ -n "${COURSE_URL:-}" ]]; then
    echo "🚀 Downloading course: $COURSE_URL"
    udemy-dl \
        --cookies "$COOKIE_FILE" \
        --quality "${QUALITY:-1080p}" \
        --sub-lang en \
        --write-srt \
        --max-retries "${MAX_RETRIES:-3}" \
        --output-template "%(chapter_index)02d - %(lecture_title)s.%(ext)s" \
        "${COURSE_URL}" >> "$LOG_FILE" 2>&1 || true

    # Optional: embed subtitles & make playlist
    if [[ "${EMBED_SUBTITLES:-true}" == "true" ]]; then
        echo "🎬 Embedding subtitles..."
        for srt in "$DATA_DIR"/*.srt; do
            [[ -f "$srt" ]] || continue
            mp4="${srt%.srt}.mp4"
            if [[ -f "$mp4" ]]; then
                ffmpeg -y -i "$mp4" -i "$srt" \
                       -c:v copy -c:a copy -c:s mov_text \
                       "${mp4%.mp4}_subs.mp4" 2>/dev/null && \
                mv "${mp4%.mp4}_subs.mp4" "$mp4" && rm "$srt"
            fi
        done
    fi

    # Create playlist
    playlist="$DATA_DIR/Course Playlist.m3u"
    echo "#EXTM3U" > "$playlist"
    for f in "$DATA_DIR"/*.mp4; do
        [[ -e "$f" ]] || continue
        echo "#EXTINF:0,$(basename "$f")"
        echo "file://$(realpath "$f")"
    done >> "$playlist"
fi

echo "✅ Done. Files in /data"