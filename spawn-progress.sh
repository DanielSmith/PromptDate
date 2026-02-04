#!/bin/bash
#
# Spawn a progress monitor in a new iTerm2 window
# Runs a command and shows progress with optional cancellation
#

set -e

COMMAND="${1:-sleep 10}"
OUTPUT_FILE="${2:-/tmp/progress-result-$$.json}"
WINDOW_TITLE="${3:-Running Task}"
TIMEOUT="${4:-600}"

# Create a temporary script to run in the new terminal
RUNNER_SCRIPT=$(mktemp)
cat > "$RUNNER_SCRIPT" << 'RUNNER_EOF'
#!/bin/bash
COMMAND="$1"
OUTPUT_FILE="$2"
TITLE="$3"

# Track start time
START_TIME=$(date +%s)

echo ""
echo "╔═══════════════════════════════════════════════════════════╗"
echo "║  $TITLE"
echo "╠═══════════════════════════════════════════════════════════╣"
echo "║  Press Ctrl+C to cancel                                   ║"
echo "╚═══════════════════════════════════════════════════════════╝"
echo ""

# Temp file for command output
CMD_OUTPUT=$(mktemp)
CMD_PID_FILE=$(mktemp)

# Handle cancellation
CANCELLED=false
trap 'CANCELLED=true; kill $(cat "$CMD_PID_FILE" 2>/dev/null) 2>/dev/null || true' INT TERM

# Run command in background, capturing output
(
    bash -c "$COMMAND" > "$CMD_OUTPUT" 2>&1
    echo $? > "${CMD_OUTPUT}.exit"
) &
echo $! > "$CMD_PID_FILE"

# Show spinner while waiting
SPINNER="⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏"
SPINNER_LEN=${#SPINNER}
i=0

while kill -0 $(cat "$CMD_PID_FILE" 2>/dev/null) 2>/dev/null; do
    if [ "$CANCELLED" = true ]; then
        break
    fi

    ELAPSED=$(($(date +%s) - START_TIME))
    CHAR="${SPINNER:$((i % SPINNER_LEN)):1}"
    printf "\r  %s Running... (%ds elapsed)  " "$CHAR" "$ELAPSED"

    i=$((i + 1))
    sleep 0.1
done

echo ""
echo ""

END_TIME=$(date +%s)
DURATION=$((END_TIME - START_TIME))

if [ "$CANCELLED" = true ]; then
    echo "╔═══════════════════════════════════════════════════════════╗"
    echo "║  ❌ CANCELLED                                             ║"
    echo "╚═══════════════════════════════════════════════════════════╝"

    cat > "$OUTPUT_FILE" << JSONEOF
{
  "status": "cancelled",
  "duration_seconds": $DURATION,
  "output": $(cat "$CMD_OUTPUT" 2>/dev/null | jq -Rs . || echo '""')
}
JSONEOF
else
    EXIT_CODE=$(cat "${CMD_OUTPUT}.exit" 2>/dev/null || echo "1")

    if [ "$EXIT_CODE" = "0" ]; then
        echo "╔═══════════════════════════════════════════════════════════╗"
        echo "║  ✅ COMPLETED SUCCESSFULLY                                ║"
        echo "╚═══════════════════════════════════════════════════════════╝"
    else
        echo "╔═══════════════════════════════════════════════════════════╗"
        echo "║  ⚠️  COMPLETED WITH ERRORS (exit code: $EXIT_CODE)          ║"
        echo "╚═══════════════════════════════════════════════════════════╝"
    fi

    echo ""
    echo "Output:"
    echo "───────────────────────────────────────────────────────────────"
    cat "$CMD_OUTPUT" 2>/dev/null || echo "(no output)"
    echo "───────────────────────────────────────────────────────────────"

    cat > "$OUTPUT_FILE" << JSONEOF
{
  "status": "completed",
  "exit_code": $EXIT_CODE,
  "duration_seconds": $DURATION,
  "output": $(cat "$CMD_OUTPUT" 2>/dev/null | jq -Rs . || echo '""')
}
JSONEOF
fi

rm -f "$CMD_OUTPUT" "${CMD_OUTPUT}.exit" "$CMD_PID_FILE"

echo ""
echo "Press Enter to close this window..."
read -r

echo "done" > "${OUTPUT_FILE}.done"
RUNNER_EOF

chmod +x "$RUNNER_SCRIPT"

# Remove any previous result/done files
rm -f "$OUTPUT_FILE" "${OUTPUT_FILE}.done"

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
        set name to "🚀 $escaped_title"
        write text "'$escaped_script' '$escaped_command' '$escaped_output' '$escaped_title'"
    end tell
end tell
EOF

echo "Task started: $WINDOW_TITLE" >&2
echo "Waiting for completion (or cancellation)..." >&2

# Wait for completion
elapsed=0
while [ ! -f "${OUTPUT_FILE}.done" ]; do
    sleep 0.5
    elapsed=$((elapsed + 1))
    if [ $elapsed -gt $((TIMEOUT * 2)) ]; then
        echo "Timeout waiting for task" >&2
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
