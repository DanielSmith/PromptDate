#!/bin/bash
#
# Spawn a file watcher in a new iTerm2 window
# Shows live updates and returns final content when user presses Enter
#

set -e

WATCH_FILE="${1:-/tmp/watched-file.txt}"
OUTPUT_FILE="${2:-/tmp/watcher-result-$$.json}"
TIMEOUT="${3:-600}"  # 10 minute default

# Create a temporary script to run in the new terminal
RUNNER_SCRIPT=$(mktemp)
cat > "$RUNNER_SCRIPT" << 'RUNNER_EOF'
#!/bin/bash
WATCH_FILE="$1"
OUTPUT_FILE="$2"

# Ensure watched file exists
touch "$WATCH_FILE"

echo "═══════════════════════════════════════════════════════════"
echo "  📂 Watching: $WATCH_FILE"
echo "═══════════════════════════════════════════════════════════"
echo ""
echo "  File contents will appear below as they change."
echo "  Press Enter to capture current state and exit."
echo ""
echo "═══════════════════════════════════════════════════════════"

# Start watching file in background
(
    # Use fswatch if available, otherwise fall back to polling
    if command -v fswatch &> /dev/null; then
        fswatch -o "$WATCH_FILE" | while read; do
            clear
            echo "═══════════════════════════════════════════════════════════"
            echo "  📂 Watching: $WATCH_FILE"
            echo "  Last update: $(date '+%Y-%m-%d %H:%M:%S')"
            echo "═══════════════════════════════════════════════════════════"
            echo ""
            cat "$WATCH_FILE" 2>/dev/null || echo "(empty)"
            echo ""
            echo "═══════════════════════════════════════════════════════════"
            echo "  Press Enter to capture and exit"
            echo "═══════════════════════════════════════════════════════════"
        done
    else
        # Fallback: poll every second
        LAST_HASH=""
        while true; do
            CURRENT_HASH=$(md5 -q "$WATCH_FILE" 2>/dev/null || echo "")
            if [ "$CURRENT_HASH" != "$LAST_HASH" ]; then
                clear
                echo "═══════════════════════════════════════════════════════════"
                echo "  📂 Watching: $WATCH_FILE"
                echo "  Last update: $(date '+%Y-%m-%d %H:%M:%S')"
                echo "═══════════════════════════════════════════════════════════"
                echo ""
                cat "$WATCH_FILE" 2>/dev/null || echo "(empty)"
                echo ""
                echo "═══════════════════════════════════════════════════════════"
                echo "  Press Enter to capture and exit"
                echo "═══════════════════════════════════════════════════════════"
                LAST_HASH="$CURRENT_HASH"
            fi
            sleep 1
        done
    fi
) &
WATCHER_PID=$!

# Wait for user to press Enter
read -r

# Kill the watcher
kill $WATCHER_PID 2>/dev/null || true

# Capture final state
CONTENT=$(cat "$WATCH_FILE" 2>/dev/null || echo "")
LINES=$(echo "$CONTENT" | wc -l | tr -d ' ')

cat > "$OUTPUT_FILE" << JSONEOF
{
  "status": "captured",
  "file": "$WATCH_FILE",
  "timestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "lines": $LINES,
  "content": $(echo "$CONTENT" | jq -Rs .)
}
JSONEOF

echo "done" > "${OUTPUT_FILE}.done"
RUNNER_EOF

chmod +x "$RUNNER_SCRIPT"

# Remove any previous result/done files
rm -f "$OUTPUT_FILE" "${OUTPUT_FILE}.done"

# Escape for AppleScript
escaped_script=$(printf '%s' "$RUNNER_SCRIPT" | sed "s/'/'\\\\''/g")
escaped_watch=$(printf '%s' "$WATCH_FILE" | sed "s/'/'\\\\''/g")
escaped_output=$(printf '%s' "$OUTPUT_FILE" | sed "s/'/'\\\\''/g")

# Spawn iTerm2 window
osascript <<EOF
tell application "iTerm2"
    create window with default profile
    tell current session of current window
        set name to "👁️ File Watcher"
        write text "'$escaped_script' '$escaped_watch' '$escaped_output'"
    end tell
end tell
EOF

echo "File watcher started. Watching: $WATCH_FILE" >&2
echo "Waiting for user to press Enter in watcher window..." >&2

# Wait for completion
elapsed=0
while [ ! -f "${OUTPUT_FILE}.done" ]; do
    sleep 0.5
    elapsed=$((elapsed + 1))
    if [ $elapsed -gt $((TIMEOUT * 2)) ]; then
        echo "Timeout waiting for watcher" >&2
        rm -f "$RUNNER_SCRIPT"
        exit 1
    fi
done

# Output result
if [ -f "$OUTPUT_FILE" ]; then
    cat "$OUTPUT_FILE"
else
    echo '{"status": "error", "message": "No result file found"}'
fi

# Cleanup
rm -f "$RUNNER_SCRIPT" "${OUTPUT_FILE}.done"
