#!/bin/bash
#
# Spawn an interactive TUI in a new iTerm2 window
# Waits for completion and returns the result
#

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUTPUT_FILE="${1:-/tmp/tui-result-$$.json}"
FIELDS_JSON="${2:-}"
TIMEOUT="${3:-300}"  # 5 minute default timeout

# Create a temporary script to run in the new terminal
RUNNER_SCRIPT=$(mktemp)
cat > "$RUNNER_SCRIPT" << 'RUNNER_EOF'
#!/bin/bash
OUTPUT_FILE="$1"
SCRIPT_DIR="$2"
FIELDS_JSON="$3"

cd "$SCRIPT_DIR"

# Run the TUI
if [ -n "$FIELDS_JSON" ]; then
    python3 tui-form.py "$OUTPUT_FILE" "$FIELDS_JSON"
else
    python3 tui-form.py "$OUTPUT_FILE"
fi

# Signal completion
echo "done" > "${OUTPUT_FILE}.done"

# Brief pause so user can see any final output
sleep 1
RUNNER_EOF

chmod +x "$RUNNER_SCRIPT"

# Remove any previous result/done files
rm -f "$OUTPUT_FILE" "${OUTPUT_FILE}.done"

# Escape for AppleScript
escaped_script=$(printf '%s' "$RUNNER_SCRIPT" | sed "s/'/'\\\\''/g")
escaped_output=$(printf '%s' "$OUTPUT_FILE" | sed "s/'/'\\\\''/g")
escaped_dir=$(printf '%s' "$SCRIPT_DIR" | sed "s/'/'\\\\''/g")
escaped_fields=$(printf '%s' "$FIELDS_JSON" | sed "s/'/'\\\\''/g")

# Spawn iTerm2 window with the TUI
osascript <<EOF
tell application "iTerm2"
    create window with default profile
    tell current session of current window
        set name to "📝 Interactive Form"
        write text "'$escaped_script' '$escaped_output' '$escaped_dir' '$escaped_fields'"
    end tell
end tell
EOF

echo "Waiting for form completion..." >&2

# Wait for completion (poll for .done file)
elapsed=0
while [ ! -f "${OUTPUT_FILE}.done" ]; do
    sleep 0.5
    elapsed=$((elapsed + 1))
    if [ $elapsed -gt $((TIMEOUT * 2)) ]; then
        echo "Timeout waiting for form completion" >&2
        rm -f "$RUNNER_SCRIPT"
        exit 1
    fi
done

# Read and output the result
if [ -f "$OUTPUT_FILE" ]; then
    cat "$OUTPUT_FILE"
else
    echo '{"status": "error", "message": "No result file found"}'
fi

# Cleanup
rm -f "$RUNNER_SCRIPT" "${OUTPUT_FILE}.done"
