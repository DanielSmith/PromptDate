# PromptDate

Spawn interactive TUI forms from Claude Code (or any non-TTY environment), collect user input, and return structured results.

> **prompt** (v): to cause or bring about
> **date** (n): information, especially data for computing

## The Problem

Claude Code runs bash commands non-interactively (no TTY). This means you can't use interactive tools like `dialog`, `fzf`, or any TUI that requires user input.

## The Solution

Use AppleScript to spawn a new iTerm2 window, run the interactive process there, and communicate results back via temp files.

```
Claude Code Session
    │
    ├──[AppleScript]──► New iTerm2 Window
    │                      │
    │                      ▼
    │                   Interactive TUI
    │                      │
    │    ◄──[file]────────┘  writes result.json
    │    ◄──[file]────────┘  writes .done flag
    ▼
Claude reads result
```

## Usage

### Basic Form

```bash
./interactive-form "Name" "Email" "Message"
```

This will:
1. Open a new iTerm2 window with a `dialog` form (or simple prompts as fallback)
2. Wait for user to fill out and submit
3. Return JSON result:

```json
{
  "status": "submitted",
  "data": {
    "name": "John",
    "email": "john@example.com",
    "message": "Hello world"
  }
}
```

If the user cancels:
```json
{
  "status": "cancelled",
  "data": null
}
```

### From Claude Code

Add to your `CLAUDE.md`:

```markdown
## INTERACTIVE FORM

When the user asks for "a form" or to "fill out" something, run:
/path/to/interactive-form [field1] [field2] ...

Example: interactive-form "Name" "Age" "Email"
```

Then just say: "give me a form with name and email"

## Other Tools

| Script | Purpose |
|--------|---------|
| `interactive-form` | Dynamic form with custom fields |
| `spawn-dialog.sh` | Fixed 4-field dialog form |
| `spawn-watcher.sh` | Watch a file for changes |
| `spawn-progress.sh` | Run command with progress + cancel |
| `spawn-interactive.sh` | Run any interactive command |
| `tui-form.py` | Rich TUI form (requires `textual`) |

### File Watcher

```bash
./spawn-watcher.sh /path/to/file.txt /tmp/result.json
```

Opens a window that watches a file for changes. Press Enter to capture current state and return.

### Progress Monitor

```bash
./spawn-progress.sh "npm install" /tmp/result.json "Installing dependencies"
```

Runs a command with a spinner, allows Ctrl+C to cancel, returns output when done.

## Requirements

- macOS with iTerm2
- `dialog` (optional, for nicer forms): `brew install dialog`
- `jq` (for JSON handling): `brew install jq`
- `fswatch` (optional, for file watcher): `brew install fswatch`

## How It Works

1. **Launcher script** creates a temp runner script with the interactive logic
2. **AppleScript** opens iTerm2 and executes the runner
3. **Runner** displays the TUI, collects input, writes JSON to output file
4. **Runner** writes `.done` flag file when complete
5. **Launcher** polls for `.done` file, then reads and returns the JSON
6. **Cleanup** removes temp files

## Extending

To create your own interactive tool:

```bash
#!/bin/bash
OUTPUT_FILE="${1:-/tmp/my-result.json}"

# Create runner script
RUNNER=$(mktemp)
cat > "$RUNNER" << 'EOF'
#!/bin/bash
OUTPUT_FILE="$1"

# Your interactive code here
echo "Enter something:"
read -r VALUE

# Write result
echo "{\"value\": \"$VALUE\"}" > "$OUTPUT_FILE"
echo "done" > "${OUTPUT_FILE}.done"
EOF

chmod +x "$RUNNER"
rm -f "$OUTPUT_FILE" "${OUTPUT_FILE}.done"

# Spawn iTerm2
osascript <<APPLESCRIPT
tell application "iTerm2"
    create window with default profile
    tell current session of current window
        write text "'$RUNNER' '$OUTPUT_FILE'"
    end tell
end tell
APPLESCRIPT

# Wait and return result
while [ ! -f "${OUTPUT_FILE}.done" ]; do sleep 0.2; done
cat "$OUTPUT_FILE"
rm -f "$RUNNER" "${OUTPUT_FILE}.done" "$OUTPUT_FILE"
```

## Limitations

- macOS only (uses AppleScript + iTerm2)
- Requires iTerm2 (could be adapted for Terminal.app)
- Small delay for window spawn (~200ms)
- User must interact in separate window

## Future Ideas

- Terminal.app support
- tmux pane instead of new window
- Named pipes for streaming output
- WebSocket bridge for remote sessions
