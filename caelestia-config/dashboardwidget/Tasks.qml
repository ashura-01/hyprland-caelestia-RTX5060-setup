#!/usr/bin/env python3
import datetime as dt, json, os, sys, time
from pathlib import Path
from PySide6.QtWidgets import (QApplication, QButtonGroup, QDialog, QHBoxLayout,
                               QLabel, QLineEdit, QMessageBox, QPushButton, QVBoxLayout)

STATE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
FILE = STATE / "caelestia/tasks.json"
DUE = (("No date", None), ("Today", 0), ("Tomorrow", 1))


def add(text, days):
    data = json.loads(FILE.read_text()) if FILE.exists() else {}
    due = "" if days is None else str(dt.date.today() + dt.timedelta(days=days))
    data.setdefault("tasks", []).append(
        {"id": str(time.time_ns()), "text": text, "done": False, "due": due})
    FILE.parent.mkdir(parents=True, exist_ok=True)
    tmp = FILE.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, indent=2))
    tmp.replace(FILE)


def style():
    c = {"primary": "cfbcff", "onPrimary": "381e72", "surface": "141218",
         "surfaceContainerHigh": "2b2930", "onSurface": "e6e0e9",
         "onSurfaceVariant": "cac4d0", "outlineVariant": "49454f"}
    try:  # follow the current Caelestia scheme if there is one
        c.update(json.loads((STATE / "caelestia/scheme.json").read_text())["colours"])
    except (OSError, ValueError, KeyError):
        pass
    css = """
    QDialog { background: #surface; }
    QLabel { color: #onSurface; font-size: 20px; font-weight: 600; }
    QLineEdit { background: #surfaceContainerHigh; color: #onSurface; font-size: 14px;
        border: 2px solid transparent; border-radius: 16px; padding: 11px 14px; }
    QLineEdit:focus { border-color: #primary; }
    QPushButton { border-radius: 16px; padding: 7px 16px; font-size: 13px;
        background: transparent; color: #primary; border: 1px solid transparent; }
    QPushButton:hover, QPushButton:focus { background: #surfaceContainerHigh; }
    QPushButton#chip { color: #onSurfaceVariant; border-color: #outlineVariant; }
    QPushButton#chip:checked { background: #primary; color: #onPrimary; border-color: #primary; }
    QPushButton#save, QPushButton#save:hover { background: #primary; color: #onPrimary; padding: 7px 24px; }
    """
    for name in sorted(c, key=len, reverse=True):
        css = css.replace("#" + name + ";", "#" + c[name] + ";").replace("#" + name + " ", "#" + c[name] + " ")
    return css


def main():
    app = QApplication(sys.argv)
    app.setDesktopFileName("add-task")  # window class for Hyprland rules
    app.setStyleSheet(style())
    win = QDialog()
    win.setWindowTitle("Add task")
    win.setMinimumWidth(380)
    box = QVBoxLayout(win)
    box.setContentsMargins(22, 20, 22, 18)
    box.setSpacing(14)
    text = QLineEdit(placeholderText="What needs doing?")
    box.addWidget(QLabel("New task"))
    box.addWidget(text)

    chips = QHBoxLayout()
    due = QButtonGroup(win)  # button id = index in DUE
    for i, (label, _) in enumerate(DUE):
        chip = QPushButton(label, objectName="chip", checkable=True, autoDefault=False)
        due.addButton(chip, i)
        chips.addWidget(chip)
    due.button(0).setChecked(True)
    chips.addStretch()
    box.addLayout(chips)

    cancel = QPushButton("Cancel", autoDefault=False)
    ok = QPushButton("Save", objectName="save", default=True)
    actions = QHBoxLayout()
    actions.addStretch()
    actions.addWidget(cancel)
    actions.addWidget(ok)
    box.addLayout(actions)
    text.setFocus()

    def save():
        if not text.text().strip():
            return
        try:
            add(text.text().strip(), DUE[due.checkedId()][1])
        except (OSError, ValueError) as e:
            QMessageBox.critical(win, "Not saved", str(e))
            return
        win.accept()

    ok.clicked.connect(save)
    cancel.clicked.connect(win.reject)
    win.show()
    app.exec()


if __name__ == "__main__":
    main()
