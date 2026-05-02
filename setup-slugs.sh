#!/bin/bash
# setup-slugs.sh: Install scripts and create starter files

mkdir -p udemy-dl-scripts && cd udemy-dl-scripts

# 1. Create converter script
cat > convert-slugs-to-urls.sh <<'SCRIPT'
#!/bin/bash
if [[ $# -eq 0 ]]; then
    while IFS= read -r slug || [[ -n "$slug" ]]; do
        [[ -z "$slug" || "$slug" =~ ^# ]] && continue
        slug=$(echo "$slug" | xargs)
        echo "https://www.udemy.com/course/$slug/"
    done
else
    while IFS= read -r slug; do
        [[ -z "$slug" || "$slug" =~ ^# ]] && continue
        slug=$(echo "$slug" | xargs)
        echo "https://www.udemy.com/course/$slug/"
    done < "$1"
fi
SCRIPT
chmod +x convert-slugs-to-urls.sh

# 2. Create checksum helper
cat > calculate-course-checksum.sh <<'SCRIPT'
#!/bin/bash
COURSE_URL="$1"
COOKIE_FILE="$2"
udemy-dl --cookies "$COOKIE_FILE" --dump-json "$COURSE_URL" 2>/dev/null | \
    jq -r '[.title, .lectures | length] | @json' 2>/dev/null | \
    md5sum | cut -d' ' -f1
SCRIPT
chmod +x calculate-course-checksum.sh

# 3. Create starter course_slugs.txt
cat > course_slugs.txt <<'EOF'
# Paste your Udemy course slugs here (one per line)
# Example: python-for-data-science-and-machine-learning
# (get slugs from: https://www.udemy.com/course/YOUR-SLUG/ → copy text after /course/)
EOF

# 4. Create .env example
cat > .env.example <<'EOF'
UDEMY_EMAIL=you@example.com
UDEMY_PASSWORD=your_password
COURSE_URLS=$(./convert-slugs-to-urls.sh < course_slugs.txt | tr '\n' ',' | sed 's/,$//')
EOF

echo "✅ Setup complete! Run:"
echo "   - ./convert-slugs-to-urls.sh < course_slugs.txt  # verify URLs"
echo "   - cp .env.example .env && edit .env"