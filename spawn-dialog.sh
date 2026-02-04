#!/bin/bash
#
# Spawn an interactive dialog in a new iTerm2 window
# Uses 'dialog' (install via: brew install dialog)
#

set -e

OUTPUT_FILE="${1:-/tmp/dialog-result-$$.json}"
TITLE="${2:-Interactive Form}"
TIMEOUT="${3:-300}"

# Create a temporary script to run in the new terminal
RUNNER_SCRIPT=$(mktemp)
cat > "$RUNNER_SCRIPT" << 'RUNNER_EOF'
#!/bin/bash
OUTPUT_FILE="$1"
TITLE="$2"

# Check if dialog is available
if ! command -v dialog &> /dev/null; then
    echo "dialog not installed. Install with: brew install dialog"
    echo '{"status": "error", "message": "dialog not installed"}' > "$OUTPUT_FILE"
    echo "done" > "${OUTPUT_FILE}.done"
    sleep 2
    exit 1
fi

# Temporary file for dialog output
TEMP_OUTPUT=$(mktemp)

# Run a multi-field form dialog
dialog --title "$TITLE" \
    --form "Please fill out the form:" 15 50 4 \
    "Name:"     1 1 "" 1 15 30 100 \
    "Email:"    2 1 "" 2 15 30 100 \
    "Project:"  3 1 "" 3 15 30 100 \
    "Notes:"    4 1 "" 4 15 30 100 \
    2>"$TEMP_OUTPUT"

EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    # Parse the output (one value per line)
    NAME=$(sed -n '1p' "$TEMP_OUTPUT")
    EMAIL=$(sed -n '2p' "$TEMP_OUTPUT")
    PROJECT=$(sed -n '3p' "$TEMP_OUTPUT")
    NOTES=$(sed -n '4p' "$TEMP_OUTPUT")

    # Write JSON result
    cat > "$OUTPUT_FILE" << JSONEOF
{
  "status": "submitted",
  "data": {
    "name": "$NAME",
    "email": "$EMAIL",
    "project": "$PROJECT",
    "notes": "$NOTES"
  }
}
JSONEOF
else
    echo '{"status": "cancelled", "data": null}' > "$OUTPUT_FILE"
fi

rm -f "$TEMP_OUTPUT"
echo "done" > "${OUTPUT_FILE}.done"
sleep 1
RUNNER_EOF

chmod +x "$RUNNER_SCRIPT"

# Remove any previous result/done files
rm -f "$OUTPUT_FILE" "${OUTPUT_FILE}.done"

# Escape for AppleScript
escaped_script=$(printf '%s' "$RUNNER_SCRIPT" | sed "s/'/'\\\\''/g")
escaped_output=$(printf '%s' "$OUTPUT_FILE" | sed "s/'/'\\\\''/g")
escaped_title=$(printf '%s' "$TITLE" | sed "s/'/'\\\\''/g")

# Spawn iTerm2 window
osascript <<EOF
tell application "iTerm2"
    create window with default profile
    tell current session of current window
        set name to "📝 $escaped_title"
        write text "'$escaped_script' '$escaped_output' '$escaped_title'"
    end tell
end tell
EOF

echo "Waiting for dialog completion..." >&2

# Wait for completion
elapsed=0
while [ ! -f "${OUTPUT_FILE}.done" ]; do
    sleep 0.5
    elapsed=$((elapsed + 1))
    if [ $elapsed -gt $((TIMEOUT * 2)) ]; then
        echo "Timeout waiting for dialog" >&2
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
