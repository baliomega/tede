import SwiftUI

struct Tip: Identifiable {
    let symbol: String
    let title: String
    let detail: String
    var id: String { title }
}

/// Help › Tede Tips — every gesture and shortcut on one card.
struct TipsView: View {
    private static let taskTips: [Tip] = [
        Tip(symbol: "square.and.pencil", title: "Add a task",
            detail: "Type in the bar at the bottom and press Return. ⌘N jumps straight there."),
        Tip(symbol: "list.bullet", title: "Choose the section",
            detail: "Use the picker at the left of the add bar."),
        Tip(symbol: "checkmark.circle", title: "Mark as done",
            detail: "Click the circle. Click again to send it back."),
        Tip(symbol: "arrow.up.arrow.down", title: "Move or reorder",
            detail: "Drag a task onto a section header, or onto another task."),
        Tip(symbol: "pencil", title: "Rename",
            detail: "Double-click the task. Return saves, Esc cancels."),
        Tip(symbol: "ellipsis.circle", title: "More options",
            detail: "Right-click a task, or use the ••• button on hover."),
        Tip(symbol: "archivebox", title: "Archive finished tasks",
            detail: "Archive on the Done header (⇧⌘A). See them again with ⌥⌘A."),
        Tip(symbol: "doc.on.doc", title: "Copy as text",
            detail: "⇧⌘C copies the list as a plain numbered list."),
    ]

    private static let noteTips: [Tip] = [
        Tip(symbol: "square.and.pencil", title: "New meeting",
            detail: "⇧⌘N. Type the title, press Return, then write your points."),
        Tip(symbol: "list.dash", title: "Write notes",
            detail: "Return starts the next \u{201C}- \u{201D} point. Return on an empty point ends the list."),
        Tip(symbol: "checklist", title: "Turn a line into a task",
            detail: "Right-click it › Add Line to Tasks, or ⇧⌘T. The task links back to the meeting."),
        Tip(symbol: "link", title: "Links",
            detail: "Web addresses become links — one click opens them."),
        Tip(symbol: "calendar", title: "Calendar",
            detail: "⌘3, then click a day. Days with notes have a dot."),
        Tip(symbol: "doc.on.doc", title: "Copy a meeting",
            detail: "⌥⌘C copies it as \u{201C}Title - date\u{201D} plus the points."),
    ]

    private static let generalTips: [Tip] = [
        Tip(symbol: "magnifyingglass", title: "Search",
            detail: "Use the search field at the top right. It searches whichever view is showing."),
        Tip(symbol: "rectangle.split.2x1", title: "Switch views",
            detail: "⌘1 Tasks · ⌘2 Notes · ⌘3 Calendar."),
        Tip(symbol: "arrow.uturn.backward", title: "Undo",
            detail: "⌘Z undoes changes, including deletes. ⇧⌘Z redoes."),
    ]

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            TipColumn(heading: "Tasks", tips: TipsView.taskTips)
            VStack(alignment: .leading, spacing: 22) {
                TipColumn(heading: "Notes", tips: TipsView.noteTips)
                TipColumn(heading: "Everywhere", tips: TipsView.generalTips)
            }
        }
        .padding(24)
        .frame(width: 660)
    }
}

struct TipColumn: View {
    let heading: String
    let tips: [Tip]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(heading.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
            ForEach(tips) { tip in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: tip.symbol)
                        .font(.system(size: 14))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 20, alignment: .center)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tip.title)
                            .font(.system(size: 13, weight: .semibold))
                        Text(tip.detail)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The Help menu item; a view so it can reach the openWindow action.
struct TipsMenuButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Tede Tips") {
            openWindow(id: "tips")
        }
        .keyboardShortcut("?", modifiers: .command)
    }
}
