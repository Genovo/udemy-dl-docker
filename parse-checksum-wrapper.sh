# ... (previous login code) ...

# === CHECKSUM CACHE ===
CHECKSUM_DIR="$DATA_DIR/.udemy-checksums"
mkdir -p "$CHECKSUM_DIR"

# === COURSE DOWNLOAD LOOP (with skip logic) ===
for url in "${COURSES[@]}"; do
    # Extract safe name for cache file
    slug=$(echo "$url" | sed -E 's|.*/course/||; s|/.*||')
    checksum_file="$CHECKSUM_DIR/$slug.md5"
    
    echo -e "\n🚀 Processing: $url"
    
    # 1. Calculate current checksum
    current_hash=$(calculate-course-checksum.sh "$url" "$COOKIE_FILE")
    
    # 2. Compare with cached checksum
    if [[ -f "$checksum_file" ]]; then
        cached_hash=$(cat "$checksum_file")
        if [[ "$current_hash" == "$cached_hash" ]]; then
            echo "✅ Skipped: Course unchanged (checksum matches)"
            continue  # skip download
        else
            echo "🔄 Detected changes (lecture count/title updated) — re-downloading..."
        fi
    else
        echo "📥 New course — will download"
    fi
    
    # 3. Download (only if needed)
    udemy-dl \
        --cookies "$COOKIE_FILE" \
        --quality "${QUALITY:-1080p}" \
        --sub-lang en \
        --write-srt \
        --max-retries "${MAX_RETRIES:-3}" \
        --output-template "%(chapter_index)02d - %(lecture_title)s.%(ext)s" \
        "$url" >> "$LOG_FILE" 2>&1 || true
    
    # 4. Update cached checksum
    echo "$current_hash" > "$checksum_file"
    
    # 5. Optional: embed subtitles + create playlist (same as before)
    if [[ "${EMBED_SUBTITLES:-true}" == "true" ]]; then
        # [existing subtitle embedding code here]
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
done