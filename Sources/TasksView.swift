import SwiftUI
import AppKit

extension TaskStatus {
    var color: Color {
        switch self {
        case .done: return .green
        case .inProgress: return .orange
        case .notYet: return .gray
        case .new: return .blue
        }
    }
}

// MARK: - Tasks view

@MainActor
struct TasksView: View {
    @EnvironmentObject var store: TedeStore
    @AppStorage("collapsedSections") private var collapsedRaw = ""

    private var query: String { store.searchText.trimmingCharacters(in: .whitespaces) }
    private var isSearching: Bool { !query.isEmpty }

    /// While searching, only sections with matching tasks are shown.
    private var visibleStatuses: [TaskStatus] {
        if !isSearching { return TaskStatus.allCases }
        return TaskStatus.allCases.filter { !store.tasks(in: $0, matching: query).isEmpty }
    }

    private var noMatchText: String { "No tasks match \u{201C}\(query)\u{201D}" }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if isSearching && visibleStatuses.isEmpty {
                            Text(noMatchText)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 40)
                        }
                        ForEach(visibleStatuses) { status in
                            StatusSection(
                                status: status,
                                query: query,
                                isCollapsed: !isSearching && isCollapsed(status),
                                onToggleCollapse: { toggleCollapsed(status) }
                            )
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 12)
                    .padding(.bottom, 20)
                }
                .onChange(of: store.lastAddedID) { newID in
                    guard let newID = newID else { return }
                    DispatchQueue.main.async {
                        withAnimation(.easeOut(duration: 0.25)) {
                            proxy.scrollTo(newID, anchor: .bottom)
                        }
                    }
                }
            }
            Divider()
            AddTaskBar()
        }
    }

    private var collapsedSet: Set<String> {
        Set(collapsedRaw.split(separator: ",").map { String($0) })
    }

    private func isCollapsed(_ status: TaskStatus) -> Bool {
        collapsedSet.contains(status.rawValue)
    }

    private func toggleCollapsed(_ status: TaskStatus) {
        var set = collapsedSet
        if set.contains(status.rawValue) {
            set.remove(status.rawValue)
        } else {
            set.insert(status.rawValue)
        }
        withAnimation(.easeInOut(duration: 0.2)) {
            collapsedRaw = set.sorted().joined(separator: ",")
        }
    }
}

// MARK: - Section

@MainActor
struct StatusSection: View {
    @EnvironmentObject var store: TedeStore
    let status: TaskStatus
    let query: String
    let isCollapsed: Bool
    let onToggleCollapse: () -> Void

    @State private var headerTargeted = false
    @State private var endTargeted = false

    var body: some View {
        let tasks = store.tasks(in: status, matching: query)
        VStack(alignment: .leading, spacing: 2) {
            header(count: tasks.count)
            if !isCollapsed {
                if tasks.isEmpty {
                    emptyDropZone
                } else {
                    ForEach(tasks) { item in
                        TaskRow(item: item)
                            .id(item.id)
                    }
                    endDropZone
                }
            }
        }
    }

    private var collapseHelp: String {
        isCollapsed ? "Show \(status.title)" : "Hide \(status.title)"
    }

    private var archiveButtonHelp: String { "Move done tasks to the archive (⇧⌘A)" }

    private func header(count: Int) -> some View {
        HStack(spacing: 8) {
            Button(action: onToggleCollapse) {
                HStack(spacing: 7) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isCollapsed ? 0 : 90))
                        .frame(width: 10)
                    Text(status.title.uppercased())
                        .font(.system(size: 14, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                    Text("\(count)")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.primary.opacity(0.07)))
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(collapseHelp)

            if status == .done && count > 0 {
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        store.archiveDone()
                    }
                } label: {
                    Label("Archive", systemImage: "archivebox")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(archiveButtonHelp)
            }
        }
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(headerTargeted ? status.color.opacity(0.14) : Color.clear)
        )
        .dropDestination(for: String.self) { ids, _ in
            handleDrop(ids)
        } isTargeted: { targeted in
            headerTargeted = targeted
        }
    }

    private var emptyDropZone: some View {
        Text("Nothing here yet — drag a task in")
            .font(.callout)
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 9)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        endTargeted ? status.color : Color.secondary.opacity(0.3),
                        style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                    )
            )
            .padding(.leading, 4)
            .dropDestination(for: String.self) { ids, _ in
                handleDrop(ids)
            } isTargeted: { targeted in
                endTargeted = targeted
            }
    }

    private var endDropZone: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 14)
            .contentShape(Rectangle())
            .overlay(alignment: .top) {
                if endTargeted {
                    InsertionLine(color: status.color)
                }
            }
            .dropDestination(for: String.self) { ids, _ in
                handleDrop(ids)
            } isTargeted: { targeted in
                endTargeted = targeted
            }
    }

    private func handleDrop(_ ids: [String]) -> Bool {
        guard let raw = ids.first, let id = UUID(uuidString: raw) else { return false }
        withAnimation(.easeInOut(duration: 0.2)) {
            store.move(id, toEndOf: status)
        }
        return true
    }
}

// MARK: - Row

@MainActor
struct TaskRow: View {
    @EnvironmentObject var store: TedeStore
    let item: TodoItem

    @State private var isHovering = false
    @State private var isDropTarget = false
    @State private var isEditing = false
    @State private var draft = ""
    @FocusState var fieldFocused: Bool

    private var showsActions: Bool { isHovering && !isEditing }

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            StatusToggle(item: item)
            titleView
            TaskActionsMenu(store: store, item: item, onEdit: { beginEdit() })
                .opacity(showsActions ? 1 : 0)
                .allowsHitTesting(showsActions)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isHovering || isEditing ? Color.primary.opacity(0.055) : Color.clear)
        )
        .overlay(alignment: .top) {
            if isDropTarget {
                InsertionLine(color: item.status.color)
                    .offset(y: -2)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
        }
        .contextMenu {
            TaskMenuContent(store: store, item: item, onEdit: { beginEdit() })
        }
        .modifier(DraggableTask(item: item, enabled: !isEditing))
        .dropDestination(for: String.self) { ids, _ in
            guard let raw = ids.first, let id = UUID(uuidString: raw) else { return false }
            withAnimation(.easeInOut(duration: 0.2)) {
                store.move(id, before: item.id)
            }
            return true
        } isTargeted: { targeted in
            isDropTarget = targeted
        }
    }

    @ViewBuilder
    private var titleView: some View {
        if isEditing {
            TextField("Task name", text: $draft)
                .textFieldStyle(.plain)
                .focused($fieldFocused)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 1)
                .onSubmit { commitEdit() }
                .onExitCommand { cancelEdit() }
                .onChange(of: fieldFocused) { focused in
                    if !focused { commitEdit() }
                }
                .onAppear {
                    DispatchQueue.main.async {
                        fieldFocused = true
                    }
                }
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .strikethrough(item.status == .done, color: .secondary)
                    .foregroundStyle(item.status == .done ? Color.secondary : Color.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { beginEdit() }
                    .help(editHelp)
                if let meetingID = item.meetingID, let caption = store.meetingCaption(meetingID) {
                    Button {
                        store.openMeeting(meetingID)
                    } label: {
                        Label(caption, systemImage: "note.text")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(openMeetingHelp)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 1)
        }
    }

    private var editHelp: String { "Double-click to edit" }
    private var openMeetingHelp: String { "Open the meeting notes this task came from" }

    private func beginEdit() {
        draft = item.title
        isEditing = true
    }

    private func commitEdit() {
        guard isEditing else { return }
        isEditing = false
        store.rename(item.id, to: draft)
    }

    private func cancelEdit() {
        guard isEditing else { return }
        isEditing = false
    }
}

/// Rows can be dragged, except while their name is being edited (so text selection still works).
struct DraggableTask: ViewModifier {
    let item: TodoItem
    let enabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.draggable(item.id.uuidString) {
                DragPreview(item: item)
            }
        } else {
            content
        }
    }
}

struct DragPreview: View {
    let item: TodoItem

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: item.status.symbol)
                .foregroundStyle(item.status.color)
            Text(item.title)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .windowBackgroundColor))
        )
        .frame(maxWidth: 320)
    }
}

struct InsertionLine: View {
    let color: Color

    var body: some View {
        Capsule()
            .fill(color)
            .frame(height: 2.5)
            .padding(.horizontal, 6)
            .allowsHitTesting(false)
    }
}

// MARK: - Status circle

@MainActor
struct StatusToggle: View {
    @EnvironmentObject var store: TedeStore
    let item: TodoItem
    @State private var isHovering = false

    private var isDone: Bool { item.status == .done }
    private var showsCheckPreview: Bool { isHovering && !isDone }
    private var helpText: String { isDone ? "Mark as not done" : "Mark as done" }
    private var accessibilityText: String { "\(item.status.title). \(helpText)" }

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                store.toggleDone(item.id)
            }
        } label: {
            Image(systemName: showsCheckPreview ? "checkmark.circle" : item.status.symbol)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(showsCheckPreview ? TaskStatus.done.color : item.status.color)
                .frame(width: 18, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
        .help(helpText)
        .accessibilityLabel(accessibilityText)
    }
}

// MARK: - Menus

@MainActor
struct TaskActionsMenu: View {
    let store: TedeStore
    let item: TodoItem
    let onEdit: () -> Void

    private var helpText: String { "Move, edit or delete" }

    var body: some View {
        Menu {
            TaskMenuContent(store: store, item: item, onEdit: onEdit)
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(helpText)
    }
}

@MainActor
struct TaskMenuContent: View {
    let store: TedeStore
    let item: TodoItem
    let onEdit: () -> Void

    private var doneTitle: String {
        item.status == .done ? "Mark as Not Done" : "Mark as Done"
    }

    var body: some View {
        Button(doneTitle) {
            withAnimation(.easeInOut(duration: 0.2)) {
                store.toggleDone(item.id)
            }
        }
        Button("Edit") {
            onEdit()
        }
        Divider()
        Section("Move to") {
            ForEach(TaskStatus.allCases) { status in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        store.setStatus(item.id, to: status)
                    }
                } label: {
                    Label(status.title, systemImage: status.symbol)
                }
                .disabled(status == item.status)
            }
        }
        Divider()
        Button(role: .destructive) {
            withAnimation(.easeInOut(duration: 0.2)) {
                store.delete(item.id)
            }
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }
}

// MARK: - Add bar

@MainActor
struct AddTaskBar: View {
    @EnvironmentObject var store: TedeStore
    @AppStorage("collapsedSections") private var collapsedRaw = ""
    @State private var text = ""
    @State private var target: TaskStatus = .new
    @FocusState var isFocused: Bool

    private var targetHelp: String { "Section new tasks go into" }

    var body: some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(TaskStatus.allCases) { status in
                    Button {
                        target = status
                    } label: {
                        Label(status.title, systemImage: status.symbol)
                    }
                }
            } label: {
                Label(target.title, systemImage: target.symbol)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(targetHelp)

            Divider()
                .frame(height: 16)

            TextField("Add a task, then press Return", text: $text)
                .textFieldStyle(.plain)
                .focused($isFocused)
                .onSubmit { addTask() }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(.bar)
        .onReceive(store.focusAddField) { _ in
            isFocused = true
        }
        .onAppear {
            // ⌘N pressed while Notes was showing.
            if store.wantsAddFieldFocus {
                store.wantsAddFieldFocus = false
                DispatchQueue.main.async {
                    isFocused = true
                }
            }
        }
    }

    private func addTask() {
        let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        expandSection(target)
        withAnimation(.easeOut(duration: 0.2)) {
            store.add(title, status: target)
        }
        text = ""
        isFocused = true
    }

    /// If the target section is folded away, open it so the new task is visible.
    private func expandSection(_ status: TaskStatus) {
        let remaining = collapsedRaw
            .split(separator: ",")
            .map { String($0) }
            .filter { $0 != status.rawValue }
        collapsedRaw = remaining.joined(separator: ",")
    }
}
