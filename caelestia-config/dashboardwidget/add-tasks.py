#!/usr/bin/env python3
import datetime as dt, json, os, sys, time
from pathlib import Path
from PySide6.QtWidgets import (QApplication, QComboBox, QDialog, QDialogButtonBox,
                               QLineEdit, QMessageBox, QVBoxLayout)

STATE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
FILE = STATE / "caelestia/tasks.json"


def add(text, days):
    data = json.loads(FILE.read_text()) if FILE.exists() else {}
    due = "" if days is None else str(dt.date.today() + dt.timedelta(days=days))
    data.setdefault("tasks", []).append(
        {"id": str(time.time_ns()), "text": text, "done": False, "due": due})
    FILE.parent.mkdir(parents=True, exist_ok=True)
    tmp = FILE.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, indent=2))
    tmp.replace(FILE)


def main():
    app = QApplication(sys.argv)
    app.setDesktopFileName("add-task")  # window class for Hyprland rules
    win = QDialog()
    win.setWindowTitle("Add task")
    win.setMinimumWidth(360)
    box = QVBoxLayout(win)
    text = QLineEdit(placeholderText="What needs doing?")
    due = QComboBox()
    for label, days in (("No due date", None), ("Today", 0), ("Tomorrow", 1)):
        due.addItem(label, days)
    buttons = QDialogButtonBox(QDialogButtonBox.Save | QDialogButtonBox.Cancel)
    for w in (text, due, buttons):
        box.addWidget(w)

    def save():
        if not text.text().strip():
            return
        try:
            add(text.text().strip(), due.currentData())
        except (OSError, ValueError) as e:
            QMessageBox.critical(win, "Not saved", str(e))
            return
        win.accept()

    buttons.accepted.connect(save)
    buttons.rejected.connect(win.reject)
    win.show()
    app.exec()


if __name__ == "__main__":
    main()
