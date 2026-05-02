#!/bin/bash
set -euo pipefail

DATA_DIR="/data"
COOKIE_FILE="$DATA_DIR/udemy-cookies.txt"
LOG_FILE="$DATA_DIR/download.log"

# 1. Login (if needed)
if [[ ! -f "$COOKIE_FILE" ]] || ! udemy-dl --cookies "$COOKIE_FILE" --list-courses >/dev/null 2>&1; then
    echo "⏳ Logging in..."
    udemy-dl \
        --username "${UDEMY_EMAIL}" \
        --password "${UDEMY_PASSWORD}" \
        --save-cookies "$COOKIE_FILE" \
        --quiet
    echo "✅ Login successful"
fi

# 2. Determine which courses to download
declare -a COURSES=()

if [[ -n "${COURSE_URLS:-}" ]]; then
    # Parse comma-separated URLs (handle spaces, empty entries)
    IFS=',' read -ra URLS <<< "$COURSE_URLS"
    for url in "${URLS[@]}"; do
        url=$(echo "$url" | xargs)  # trim whitespace
        [[ -n "$url" ]] && COURSES+=("$url")
    done
    echo "📚 Found ${#COURSES[@]} course(s) to download."
elif [[ -n "${COURSE_URL:-}" ]]; then
    # Legacy single URL support (backward compatibility)
    COURSES=("$COURSE_URL")
else
    # Interactive: show course list + prompt for selection
    echo "📋 Available courses:"
    udemy-dl --cookies "$COOKIE_FILE" --list-courses 2>/dev/null | nl -w2 -s'. ' | head -20

    echo -n "Enter course number(s) separated by commas (e.g., 1,3), or 'all': "
    read -r INPUT

    if [[ "$INPUT" == "all" ]]; then
        COURSES=($(udemy-dl --cookies "$COOKIE_FILE" --list-courses 2>/dev/null | grep -o 'https://[^ ]*'))
    else
        # Parse numbers → extract URLs by line number
        IFS=',' read -ra NUMS <<< "$INPUT"
        while IFS= read -r num; do
            [[ -n "$num" ]] && COURSES+=($(udemy-dl --cookies "$COOKIE_FILE" --list-courses 2>/dev/null | awk -v n="$num" 'NR==n' | grep -o 'https://[^ ]*'))
        done <<< "${NUMS[*]}"
    fi
fi

# 3. Download each course
for url in "${COURSES[@]}"; do
    echo -e "\n🚀 Downloading: $url"
    udemy-dl \
        --cookies "$COOKIE_FILE" \
        --quality "${QUALITY:-1080p}" \
        --sub-lang en \
        --write-srt \
        --max-retries "${MAX_RETRIES:-3}" \
        --output-template "%(chapter_index)02d - %(lecture_title)s.%(ext)s" \
        "$url" >> "$LOG_FILE" 2>&1 || true

    # Embed subtitles + create playlist (optional)
    if [[ "${EMBED_SUBTITLES:-true}" == "true" ]]; then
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

    # Create playlist for this course
    playlist=$(basename "$(dirname "$url")" .html).m3u
    echo "#EXTM3U" > "$DATA_DIR/$playlist"
    for f in "$DATA_DIR"/*/*.mp4; do
        [[ -e "$f" ]] || continue
        echo "#EXTINF:0,$(basename "$f")"
        echo "file://$(realpath "$f")"
    done >> "$DATA_DIR/$playlist"
done

echo -e "\n✅ Done! Files in /data"