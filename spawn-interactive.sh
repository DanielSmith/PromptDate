#!/bin/bash
#
# Generic interactive command spawner
# Runs any command in a new iTerm2 window and captures stdout to a file
#

set -e

COMMAND="${1:-echo 'No command provided'}"
OUTPUT_FILE="${2:-/tmp/interactive-result-$$.txt}"
WINDOW_TITLE="${3:-Interactive Command}"
TIMEOUT="${4:-300}"

# Create a temporary script to run in the new terminal
RUNNER_SCRIPT=$(mktemp)
cat > "$RUNNER_SCRIPT" << 'RUNNER_EOF'
#!/bin/bash
COMMAND="$1"
OUTPUT_FILE="$2"

echo "═══════════════════════════════════════════════════════════"
echo "  Running command..."
echo "═══════════════════════════════════════════════════════════"
echo ""

# Run the command and capture output
# Use script command to capture output from interactive commands
script -q "$OUTPUT_FILE" bash -c "$COMMAND"
EXIT_CODE=$?

echo ""
echo "═══════════════════════════════════════════════════════════"
echo "  Command completed with exit code: $EXIT_CODE"
echo "  Output saved to: $OUTPUT_FILE"
echo "═══════════════════════════════════════════════════════════"

# Create metadata file
cat > "${OUTPUT_FILE}.meta" << METAEOF
{
  "exit_code": $EXIT_CODE,
  "timestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "command": $(echo "$COMMAND" | jq -Rs .)
}
METAEOF

echo "done" > "${OUTPUT_FILE}.done"
sleep 2
RUNNER_EOF

chmod +x "$RUNNER_SCRIPT"

# Remove any previous result/done files
rm -f "$OUTPUT_FILE" "${OUTPUT_FILE}.done" "${OUTPUT_FILE}.meta"

# Escape for AppleScript
escaped_script=$(printf '%s' "$RUNNER_SCRIPT" | sed "s/'/'\\\\''/g")
escaped_command=$(printf '%s' "$COMMAND" | sed "s/'/'\\\\''/g")
escaped_output=$(printf '%s' "$OUTPUT_FILE" | sed "s/'/'\\\\''/g")
escaped_title=$(printf '%s' "$WINDOW_TITLE" | sed "s/'/'\\\\''/g")

# Spawn iTerm2 window
osascript <<EOF
tell application "iTerm2"
    create window with default profile
    tell current session of current window
        set name to "⚡ $escaped_title"
        write text "'$escaped_script' '$escaped_command' '$escaped_output'"
    end tell
end tell
EOF

echo "Running interactive command..." >&2
echo "Waiting for completion..." >&2

# Wait for completion
elapsed=0
while [ ! -f "${OUTPUT_FILE}.done" ]; do
    sleep 0.5
    elapsed=$((elapsed + 1))
    if [ $elapsed -gt $((TIMEOUT * 2)) ]; then
        echo "Timeout waiting for command" >&2
        rm -f "$RUNNER_SCRIPT"
        exit 1
    fi
done

# Output combined result
if [ -f "$OUTPUT_FILE" ] && [ -f "${OUTPUT_FILE}.meta" ]; then
    # Combine output and metadata
    CONTENT=$(cat "$OUTPUT_FILE")
    META=$(cat "${OUTPUT_FILE}.meta")
    jq -n --arg content "$CONTENT" --argjson meta "$META" \
        '{status: "completed", output: $content} + $meta'
else
    echo '{"status": "error", "message": "No result file found"}'
fi

# Cleanup
rm -f "$RUNNER_SCRIPT" "${OUTPUT_FILE}.done" "${OUTPUT_FILE}.meta"
