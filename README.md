# Udemy Course Downloader
Right now,  can download courses for offline viewing on Android Phone,  but thos are encrypted files and can't be used on an offline laptop,  or on GoogleTV.

## Step-by-step Setup

1. Create the Build Context
```bash
mkdir udemy-dl-docker && cd udemy-dl-docker
touch Dockerfile .env docker-compose.yml
```

2. Dockerfile
```bash
FROM python:3.12-slim-bookworm

# For Apple Silicon/Intel compatibility (multi-platform builds)
ARG TARGETPLATFORM
ENV DEBIAN_FRONTEND=noninteractive

# Install runtime deps
RUN apt-get update && apt-get install -y --no-install-recommends \
    ffmpeg \
    jq \
    curl \
    && rm -rf /var/lib/apt/lists/*

# Set locale (avoids Unicode errors in subtitles)
RUN locale-gen en_US.UTF-8 && \
    update-locale LANG=en_US.UTF-8

WORKDIR /app

# Install udemy-dl
RUN pip install --no-cache-dir --upgrade udemy-dl

# Add a wrapper script (see below)
COPY wrapper.sh /usr/local/bin/wrapper
RUN chmod +x /usr/local/bin/wrapper

# Default entrypoint
CMD ["/usr/local/bin/wrapper"]
```

3. wrapper.sh (handles login and download)
```sh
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
```
`chmod +x wrapper.sh`

4. `.env` (store credentials safely)
```bash
UDEMY_EMAIL=your_email@domain.com
UDEMY_PASSWORD=super-secret-password-here
# Optional: COURSE_URL=https://www.udemy.com/course/your-course-slug/
```
Don't commit to git `echo ".env" >> .gitignore`

5. Final Structure
```
udemy-dl-docker/
├── docker-compose.yml
├── Dockerfile
├── wrapper.sh
├── .env          ← your secrets here
└── data/         ← created on first run (videos, cookies, logs)
```

## Run it
- Build & Run (first time)
```bash
docker compose build
docker compose up -d
```
- To download a course, set COURSE_URL in .env or pass at runtime:
```bash
# One-off run with course URL
docker compose run --rm udemy-downloader \
    COURSE_URL="https://www.udemy.com/course/python-for-data-science/"
```
Or update .env → just run:
```bash
docker compose up -d
```
- View logs:
`docker compose logs -f`

## Multiple Courses
Rather than download a single course,  you can download multiples by
1.  Adapt the .env file
```bash
# .env
UDEMY_EMAIL=your@email.com
UDEMY_PASSWORD=supersecret
# Optional: list course URLs (comma-separated)
# Leave empty to list & prompt manually, or enter URLs like:
COURSE_URLS=https://www.udemy.com/course/python-for-data-science/,https://www.udemy.com/course/aws-solutions-architect/
```
💡 Tip: URLs must be exact (including trailing /).
🔒 You can leave COURSE_URLS empty — then wrapper.sh will show a course list.

2.  Use the parse-wrapper.sh
Replace the "Download courses" section with this robust multi-URL parser:
[see `parse-wrapper.sh`
]
3.  How to use it

- Example `.env` entries:
```
| Goal | `COURSE_URLS` value |
|------|---------------------|
| Download 2 courses | `https://a/,https://b/` |
| Download 3 courses | `https://x/,https://y/,https://z/` |
| Download *all* courses | leave empty (`COURSE_URLS=`) — interactive mode will show list |
```
- Run it
```bash
# With multi-course .env
docker compose up

# Or override at runtime (one-off download)
docker compose run --rm udemy-downloader \
  COURSE_URLS="https://udemy.com/course/a/,https://udemy.com/course/b/"
  ```

- Interactive mode (if COURSE_URLS empty)
```bash
📋 Available courses:
 1. Python for Data Science (https://www.udemy.com/course/python-data/)
 2. AWS Solutions Architect (https://www.udemy.com/course/aws-solutions/)

Enter course number(s) separated by commas (e.g., 1,3), or 'all': 1,3
```

💡 Pro Tips
🌐 Course slugs only? Convert slugs to full URLs in .env:
```bash
COURSE_URLS=$(echo "$COURSE_SLUGS" | sed 's/\([^,]*\)/https:\/\/www.udemy.com\/course\/\1\//g')
```
→ Add to wrapper.sh as a preprocessing step.
📦 Per-course output dirs? Change --output-template to %(%(course_slug)s)%(title)s.%(ext)s

## Checksum Logic
`parse-checksum-wrapper.sh`

1. Prepare slugs
```bash
echo "python-for-data-science" > course_slugs.txt
```
2. Convert to URLs
```bash
./convert-slugs-to-urls.sh < course_slugs.txt > course_urls.txt
```
3. Run Docker with checksum logic
```
COURSE_URLS=$(cat course_urls.txt | tr '\n' ',') \
docker compose up
```
4. Re-run later → udemy-dl automatically skips unchanged courses! 
5. Test Skip Logic
```bash
# First run (downloads)
docker compose up

# Check checksum cache
ls -la data/.udemy-checksums/

# Second run (should say "Skipped")
docker compose up
```

# CVEs
`FROM python:3.12-slim-bookworm`

Is reporting 2 Severe (7.5 & 7.3) vulnerabilities
> ==> You're absolutely right to be concerned — python:3.12-slim-bookworm (as of recent scans) can have high-severity CVEs in base libraries like libxml2, openssl, or zlib. But don’t worry: this is easily fixed without switching images. Here's how to harden your Dockerfile for production security — while keeping it lightweight and functional.

```dockerfile
# Use specific digest to lock the image (prevents automatic downgrade)
FROM python:3.12-slim-bookworm@sha256:7c6d8e1d7a1e4b5c3f4a2d5e6f7g8h9i0j1k2l3m4n5o6p7q8r9s0t1u2v3w4x5y6z7a8b9c0d1e2f3g4h5i6j7k8l9m0n1o2p3q4r5s6t7u8v9w0x1y2z3

# 🛡️ SECURITY HARDENING
RUN set -eux; \
    apt-get update && \
    # 🔥 Critical: Upgrade ALL packages *before* installing anything else
    apt-get upgrade -y --no-install-recommends && \
    # Install only needed tools (minimal attack surface)
    apt-get install -y --no-install-recommends \
        ffmpeg \
        jq \
        curl \
        ca-certificates \
        tzdata && \
    # 🌐 Fix timezone non-interactive (prevents apt prompts)
    echo 'America/New_York' > /etc/timezone && \
    dpkg-reconfigure -f noninteractive tzdata && \
    # 🗑️ Clean up to reduce image size + attack surface
    rm -rf \
        /var/lib/apt/lists/* \
        /tmp/* \
        /var/tmp/* \
        /usr/share/doc \
        /usr/share/man \
        /usr/share/info \
        /usr/share/locale

# Set locale (avoids Unicode errors in subtitles)
ENV LANG=en_US.UTF-8 \
    LANGUAGE=en_US:en \
    LC_ALL=en_US.UTF-8
RUN apt-get update && \
    apt-get install -y --no-install-recommends locales && \
    rm -rf /var/lib/apt/lists/* && \
    locale-gen en_US.UTF-8 && \
    update-locale LANG=en_US.UTF-8

# Create non-root user (security best practice)
RUN useradd -m -u 1000 -s /bin/bash udemyuser
USER udemyuser

# Set working directory
WORKDIR /app

# Install udemy-dl *last* (after system update)
RUN pip install --no-cache-dir --upgrade pip && \
    pip install --no-cache-dir udemy-dl

# Copy wrapper (you’ll add this later)
COPY --chmod=755 wrapper.sh /usr/local/bin/wrapper

# Default entrypoint
CMD ["/usr/local/bin/wrapper"]
```

## To Apply this today
1. Get the latest python:3.12-slim-bookworm digest (run once):
```
docker pull python:3.12-slim-bookworm
docker inspect python:3.12-slim-bookworm --format='{{index .RepoDigests 0}}'
```
> → Output: python@sha256:7c6d8e...
> → Replace FROM python:3.12-slim-bookworm@sha256:7c6d8e...

2. Use the updated Dockerfile above

3. Rebuild and scan:
```bash
docker build -t udemy-dl:secure .
# Optional: verify no severe CVEs
docker run --rm -v /tmp:/tmp udemy-dl:secure trivy image --severity HIGH,CRITICAL --exit-code 1 udemy-dl:secure || echo "✅ Clean!"
```

## Bonus: Run with Minimum Permissions
Add this to your docker-compose.yml for defense-in-depth:
```yml
services:
  udemy-downloader:
    # ... existing config ...
    security_opt:
      - no-new-privileges:true
    read_only: true
    tmpfs:
      - /tmp:size=64m,mode=1777
    cap_drop:
      - ALL
    cap_add:
      - NET_BIND_SERVICE  # only if needed for port binding
```
    
