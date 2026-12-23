# Tede

A small native Mac app (SwiftUI) for your **tasks** and your **meeting notes**.
Tasks live in four sections (Done · In Progress · Not Yet · New);
Notes hold each meeting's title, date and points, with a calendar to find them by day.

## Install / update

1. Clone this repo, or use **Code › Download ZIP** and unzip it (anywhere is fine).
2. Open **Terminal**, type `bash ` (with a space), drag **Install Tede.command** into the window, press **Return**.

It compiles the app, puts `Tede.app` in Applications and opens it (about a minute).
Installing over the old **Todo** app removes it — your tasks are carried over into Tede automatically.

## Tasks

| Do this | How |
|---|---|
| Add a task | Type in the bar at the bottom, press **Return** (⌘N jumps there). The picker on the left chooses the section. |
| Mark done / undone | Click the circle |
| Move or reorder | Drag a task onto a section header or onto another task |
| Rename | Double-click the text. Return saves, Esc cancels |
| More options | Right-click a task, or the ••• button on hover |
| Archive finished tasks | **Archive** on the Done header, or ⇧⌘A |
| See or restore archived tasks | Archive button in the toolbar, or ⌥⌘A |
| Copy the list as text | ⇧⌘C — a plain numbered list |

## Notes

| Do this | How |
|---|---|
| New meeting | ⇧⌘N or the pencil button. Type the title, press Return, write your points |
| Bullets | Return continues a `- ` point; Return on an empty point ends the list |
| Turn a line into a task | Right-click › **Add Line to Tasks**, or ⇧⌘T. The task shows which meeting it came from — click that to jump back |
| Links | Web addresses become clickable links |
| Calendar | ⌘3 (or the calendar button). Days with notes have a dot; click a day to open its notes |
| Copy a meeting | ⌥⌘C — "Title - date" followed by the points |
| Delete a meeting | Trash button or right-click › Delete Meeting (⌘Z to undo) |

## Everywhere

- **Search** — the search field at the top right searches the view that's showing (tasks, or all meeting notes with matches highlighted).
- **Switch views** — ⌘1 Tasks · ⌘2 Notes · ⌘3 Calendar
- **Undo** — ⌘Z
- **All tips** — Help › Tede Tips (⌘?)

Everything is saved automatically to `~/Library/Application Support/Tede/` (`tasks.json`, `meetings.json`).

## Files

- `Sources/TedeStore.swift` — data, saving and undo
- `Sources/RootView.swift` — the window, toolbar and search
- `Sources/TasksView.swift` — tasks
- `Sources/NotesView.swift` — meeting list, calendar and editor
- `Sources/NotesTextView.swift` — the notes text area (links, bullets, highlight)
- `Sources/ArchiveView.swift`, `Sources/TipsView.swift`, `Sources/TedeApp.swift` — archive, tips, menus

## Licence

[MIT](LICENSE) © 2026 baliomega
