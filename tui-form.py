#!/usr/bin/env python3
"""
Simple TUI form using textual library.
Writes results to a JSON file when submitted.
"""

import sys
import json
from pathlib import Path

try:
    from textual.app import App, ComposeResult
    from textual.widgets import Header, Footer, Input, Button, Label, Static
    from textual.containers import Vertical, Horizontal
except ImportError:
    print("textual not installed. Install with: pip install textual")
    sys.exit(1)


class FormApp(App):
    """A simple form TUI."""

    CSS = """
    Screen {
        align: center middle;
    }

    #form-container {
        width: 60;
        height: auto;
        border: solid green;
        padding: 1 2;
    }

    .form-label {
        margin-top: 1;
    }

    Input {
        margin-bottom: 1;
    }

    #buttons {
        margin-top: 2;
        align: center middle;
    }

    Button {
        margin: 0 2;
    }
    """

    BINDINGS = [
        ("ctrl+q", "quit", "Cancel"),
        ("ctrl+s", "submit", "Submit"),
    ]

    def __init__(self, output_file: str, fields: list[dict]):
        super().__init__()
        self.output_file = Path(output_file)
        self.fields = fields
        self.result = None

    def compose(self) -> ComposeResult:
        yield Header()
        with Vertical(id="form-container"):
            yield Static("Fill out the form below:", id="title")
            for field in self.fields:
                yield Label(field["label"], classes="form-label")
                yield Input(
                    placeholder=field.get("placeholder", ""),
                    id=field["id"],
                    password=field.get("password", False),
                )
            with Horizontal(id="buttons"):
                yield Button("Submit", id="submit", variant="primary")
                yield Button("Cancel", id="cancel", variant="error")
        yield Footer()

    def on_button_pressed(self, event: Button.Pressed) -> None:
        if event.button.id == "submit":
            self.action_submit()
        elif event.button.id == "cancel":
            self.action_quit()

    def action_submit(self) -> None:
        """Collect form data and save to file."""
        self.result = {}
        for field in self.fields:
            input_widget = self.query_one(f"#{field['id']}", Input)
            self.result[field["id"]] = input_widget.value

        # Write results to file
        self.output_file.write_text(json.dumps({
            "status": "submitted",
            "data": self.result
        }, indent=2))

        self.exit(self.result)

    def action_quit(self) -> None:
        """Cancel and exit."""
        self.output_file.write_text(json.dumps({
            "status": "cancelled",
            "data": None
        }, indent=2))
        self.exit(None)


def main():
    if len(sys.argv) < 2:
        print("Usage: tui-form.py <output_file> [fields_json]")
        sys.exit(1)

    output_file = sys.argv[1]

    # Default fields if none provided
    if len(sys.argv) > 2:
        fields = json.loads(sys.argv[2])
    else:
        fields = [
            {"id": "name", "label": "Name:", "placeholder": "Enter your name"},
            {"id": "email", "label": "Email:", "placeholder": "Enter your email"},
            {"id": "message", "label": "Message:", "placeholder": "Enter a message"},
        ]

    app = FormApp(output_file, fields)
    app.run()


if __name__ == "__main__":
    main()
