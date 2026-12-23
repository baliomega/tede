import Foundation
import AppKit
import Combine

// MARK: - Tasks model

enum TaskStatus: String, Codable, CaseIterable, Identifiable {
    case done
    case inProgress
    case notYet
    case new

    var id: String { rawValue }

    var title: String {
        switch self {
        case .done: return "Done"
        case .inProgress: return "In Progress"
        case .notYet: return "Not Yet"
        case .new: return "New"
        }
    }

    /// Dashed → empty → half → check: each status reads as a step towards done.
    var symbol: String {
        switch self {
        case .done: return "checkmark.circle.fill"
        case .inProgress: return "circle.lefthalf.filled"
        case .notYet: return "circle"
        case .new: return "circle.dashed"
        }
    }
}

struct TodoItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var status: TaskStatus
    var previousStatus: TaskStatus? = nil
    var createdAt: Date = Date()
    /// Set when a done task is archived; archived tasks are hidden from the main list.
    var archivedAt: Date? = nil
    /// The meeting this task was created from, if any.
    var meetingID: UUID? = nil
}

// MARK: - Notes model

struct Meeting: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var date: Date
    /// The notes, one point per line ("- " bullets).
    var body: String
    var createdAt: Date = Date()

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "Untitled meeting" : trimmed
    }

    var noteCount: Int {
        body.split(separator: "\n").filter { !cleanNoteLine(String($0)).isEmpty }.count
    }
}

enum AppMode: String {
    case tasks
    case notes
}

enum NotesLayout: String {
    case list
    case calendar
}

// MARK: - Helpers

func firstOfMonth(_ date: Date) -> Date {
    let calendar = Calendar.current
    return calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
}

/// The full line of text around a character position.
func noteLine(in text: String, at index: Int) -> String {
    let ns = text as NSString
    guard ns.length > 0 else { return "" }
    let location = max(0, min(index, ns.length - 1))
    var line = ns.substring(with: ns.lineRange(for: NSRange(location: location, length: 0)))
    if line.hasSuffix("\n") { line.removeLast() }
    return line
}

/// A note line without its bullet ("- Copilot agent" → "Copilot agent").
func cleanNoteLine(_ line: String) -> String {
    var text = line.trimmingCharacters(in: .whitespaces)
    for marker in ["- ", "• ", "* ", "– "] where text.hasPrefix(marker) {
        text = String(text.dropFirst(marker.count))
        break
    }
    if text == "-" || text == "•" || text == "*" { return "" }
    return text.trimmingCharacters(in: .whitespaces)
}

/// Boxed copy of the task list, handed to the undo manager.
final class UndoSnapshot: NSObject {
    let items: [TodoItem]
    let actionName: String

    init(items: [TodoItem], actionName: String) {
        self.items = items
        self.actionName = actionName
        super.init()
    }
}

/// Boxed meeting, handed to the undo manager.
final class MeetingBox: NSObject {
    let meeting: Meeting

    init(meeting: Meeting) {
        self.meeting = meeting
        super.init()
    }
}

// MARK: - Store

@MainActor
final class TedeStore: NSObject, ObservableObject {
    // Tasks
    @Published private(set) var items: [TodoItem] = []
    @Published private(set) var lastAddedID: UUID? = nil
    @Published var isArchiveShown = false

    // Notes
    @Published private(set) var meetings: [Meeting] = []
    @Published var selectedMeetingID: UUID? = nil {
        didSet {
            if let selected = meeting(selectedMeetingID) {
                let day = Calendar.current.startOfDay(for: selected.date)
                if day != selectedDay { selectedDay = day }
            }
        }
    }
    @Published var selectedDay: Date = Calendar.current.startOfDay(for: Date())
    @Published var notesLayout: NotesLayout = .list {
        didSet { UserDefaults.standard.set(notesLayout.rawValue, forKey: "notesLayout") }
    }

    // Window
    @Published var mode: AppMode = .tasks {
        didSet {
            if oldValue != mode { searchText = "" }
            UserDefaults.standard.set(mode.rawValue, forKey: "mode")
        }
    }
    @Published var searchText = ""
    @Published private(set) var toast: String? = nil

    /// Fired by ⌘N to put the cursor in the "Add a task" field.
    let focusAddField = PassthroughSubject<Void, Never>()
    var wantsAddFieldFocus = false
    var wantsTitleFocus = false
    weak var windowUndoManager: UndoManager?
    weak var notesTextView: NSTextView?

    private let tasksURL: URL
    private let meetingsURL: URL

    init(folder: URL) {
        tasksURL = folder.appendingPathComponent("tasks.json")
        meetingsURL = folder.appendingPathComponent("meetings.json")
        super.init()
        loadTasks()
        loadMeetings()
        if let raw = UserDefaults.standard.string(forKey: "mode"), let saved = AppMode(rawValue: raw) {
            mode = saved
        }
        if let raw = UserDefaults.standard.string(forKey: "notesLayout"), let saved = NotesLayout(rawValue: raw) {
            notesLayout = saved
        }
        if let latest = sortedMeetings.first {
            selectedMeetingID = latest.id
            selectedDay = Calendar.current.startOfDay(for: latest.date)
        }
    }

    /// ~/Library/Application Support/Tede — tasks from the earlier "Todo" app are copied over once.
    nonisolated static func defaultFolder() -> URL {
        let fileManager = FileManager.default
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let folder = base.appendingPathComponent("Tede", isDirectory: true)
        try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let newTasks = folder.appendingPathComponent("tasks.json")
        let oldTasks = base.appendingPathComponent("Todo", isDirectory: true).appendingPathComponent("tasks.json")
        if !fileManager.fileExists(atPath: newTasks.path) && fileManager.fileExists(atPath: oldTasks.path) {
            try? fileManager.copyItem(at: oldTasks, to: newTasks)
        }
        return folder
    }

    nonisolated static func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated))
    }

    func showToast(_ message: String) {
        toast = message
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            if self?.toast == message { self?.toast = nil }
        }
    }

    // MARK: Tasks — reading

    /// Tasks shown in the main window (everything not archived).
    var activeItems: [TodoItem] {
        items.filter { $0.archivedAt == nil }
    }

    /// Archived tasks, most recently archived first.
    var archivedItems: [TodoItem] {
        items
            .filter { $0.archivedAt != nil }
            .sorted { ($0.archivedAt ?? Date.distantPast) > ($1.archivedAt ?? Date.distantPast) }
    }

    func tasks(in status: TaskStatus) -> [TodoItem] {
        items.filter { $0.archivedAt == nil && $0.status == status }
    }

    func tasks(in status: TaskStatus, matching query: String) -> [TodoItem] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        let all = tasks(in: status)
        if trimmed.isEmpty { return all }
        return all.filter { $0.title.localizedCaseInsensitiveContains(trimmed) }
    }

    var activeCount: Int {
        activeItems.count
    }

    var doneCount: Int {
        activeItems.filter { $0.status == .done }.count
    }

    /// Plain text by section, numbered straight through (archived tasks left out).
    var plainText: String {
        var lines: [String] = []
        var number = 1
        for status in TaskStatus.allCases {
            let group = tasks(in: status)
            if group.isEmpty { continue }
            if !lines.isEmpty { lines.append("") }
            lines.append(status.title.uppercased())
            for item in group {
                lines.append("\(number). \(item.title)")
                number += 1
            }
        }
        return lines.joined(separator: "\n")
    }

    /// "Weekly Meeting · 8 Sep" under tasks that came from a meeting.
    func meetingCaption(_ id: UUID?) -> String? {
        guard let source = meeting(id) else { return nil }
        return "\(source.displayTitle) · \(TedeStore.shortDate(source.date))"
    }

    // MARK: Tasks — changing

    func startNewTask() {
        if mode == .tasks {
            focusAddField.send()
        } else {
            wantsAddFieldFocus = true
            mode = .tasks
        }
    }

    func add(_ title: String, status: TaskStatus, meetingID: UUID? = nil) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let item = TodoItem(title: trimmed, status: status, meetingID: meetingID)
        var updated = items
        updated.append(item)
        apply(updated, actionName: "Add Task")
        lastAddedID = item.id
    }

    func rename(_ id: UUID, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let i = position(of: id), items[i].title != trimmed else { return }
        var updated = items
        updated[i].title = trimmed
        apply(updated, actionName: "Edit Task")
    }

    /// Moves the task to the end of another section.
    func setStatus(_ id: UUID, to status: TaskStatus) {
        guard let i = position(of: id), items[i].status != status else { return }
        var updated = items
        var item = updated.remove(at: i)
        item.previousStatus = item.status
        item.status = status
        updated.append(item)
        apply(updated, actionName: "Move to \(status.title)")
    }

    /// The circle button: done ↔ wherever it was before.
    func toggleDone(_ id: UUID) {
        guard let i = position(of: id) else { return }
        let item = items[i]
        if item.status == .done {
            var back: TaskStatus = .inProgress
            if let previous = item.previousStatus, previous != .done {
                back = previous
            }
            setStatus(id, to: back)
        } else {
            setStatus(id, to: .done)
        }
    }

    /// Drag and drop onto a task: lands just above it, in its section.
    func move(_ id: UUID, before targetID: UUID) {
        guard id != targetID,
              let from = position(of: id),
              let targetIndex = position(of: targetID) else { return }
        let targetStatus = items[targetIndex].status
        var updated = items
        var item = updated.remove(at: from)
        if item.status != targetStatus {
            item.previousStatus = item.status
            item.status = targetStatus
        }
        guard let insertAt = updated.firstIndex(where: { $0.id == targetID }) else { return }
        updated.insert(item, at: insertAt)
        apply(updated, actionName: "Move Task")
    }

    /// Drag and drop onto a section header or its empty space.
    func move(_ id: UUID, toEndOf status: TaskStatus) {
        guard let from = position(of: id) else { return }
        var updated = items
        var item = updated.remove(at: from)
        if item.status != status {
            item.previousStatus = item.status
            item.status = status
        }
        updated.append(item)
        apply(updated, actionName: "Move Task")
    }

    func delete(_ id: UUID) {
        apply(items.filter { $0.id != id }, actionName: "Delete Task")
    }

    /// Tucks every done task into the archive (kept, just hidden from the main list).
    func archiveDone() {
        let now = Date()
        let updated = items.map { item -> TodoItem in
            guard item.archivedAt == nil, item.status == .done else { return item }
            var archived = item
            archived.archivedAt = now
            return archived
        }
        apply(updated, actionName: "Archive Done Tasks")
    }

    /// Brings an archived task back to the end of the Done section.
    func restore(_ id: UUID) {
        guard let i = position(of: id), items[i].archivedAt != nil else { return }
        var updated = items
        var item = updated.remove(at: i)
        item.archivedAt = nil
        item.status = .done
        updated.append(item)
        apply(updated, actionName: "Restore Task")
    }

    func emptyArchive() {
        apply(items.filter { $0.archivedAt == nil }, actionName: "Empty Archive")
    }

    func copyToPasteboard() {
        copyText(plainText)
    }

    // MARK: Notes — reading

    /// Newest first.
    var sortedMeetings: [Meeting] {
        meetings.sorted { a, b in
            a.date != b.date ? a.date > b.date : a.createdAt > b.createdAt
        }
    }

    func meeting(_ id: UUID?) -> Meeting? {
        guard let id = id else { return nil }
        return meetings.first { $0.id == id }
    }

    func meetingsOnDay(_ day: Date) -> [Meeting] {
        let calendar = Calendar.current
        return sortedMeetings.filter { calendar.isDate($0.date, inSameDayAs: day) }
    }

    var meetingDays: Set<Date> {
        let calendar = Calendar.current
        return Set(meetings.map { calendar.startOfDay(for: $0.date) })
    }

    func searchMeetings(_ query: String) -> [Meeting] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return sortedMeetings }
        return sortedMeetings.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed) || $0.body.localizedCaseInsensitiveContains(trimmed)
        }
    }

    /// The first note line that contains the search term.
    func snippet(for meeting: Meeting, matching query: String) -> String? {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return nil }
        return meeting.body
            .split(separator: "\n")
            .map { cleanNoteLine(String($0)) }
            .first { $0.localizedCaseInsensitiveContains(trimmed) }
    }

    /// "Weekly Meeting - 8 Sep" followed by the notes.
    func meetingPlainText(_ meeting: Meeting) -> String {
        let header = "\(meeting.displayTitle) - \(TedeStore.shortDate(meeting.date))"
        let body = meeting.body.trimmingCharacters(in: .whitespacesAndNewlines)
        return body.isEmpty ? header : header + "\n\n" + body
    }

    // MARK: Notes — changing

    func newMeeting(on day: Date? = nil) {
        let created = Meeting(title: "Weekly Meeting", date: day ?? Date(), body: "- ")
        wantsTitleFocus = true
        insertMeeting(created, actionName: "New Meeting")
    }

    func selectDay(_ day: Date) {
        selectedDay = Calendar.current.startOfDay(for: day)
        selectedMeetingID = meetingsOnDay(day).first?.id
    }

    func openMeeting(_ id: UUID) {
        guard meeting(id) != nil else { return }
        mode = .notes
        selectedMeetingID = id
    }

    func updateTitle(_ id: UUID, to title: String) {
        guard let i = meetings.firstIndex(where: { $0.id == id }), meetings[i].title != title else { return }
        meetings[i].title = title
        saveMeetings()
    }

    func updateDate(_ id: UUID, to date: Date) {
        guard let i = meetings.firstIndex(where: { $0.id == id }), meetings[i].date != date else { return }
        meetings[i].date = date
        saveMeetings()
        selectedDay = Calendar.current.startOfDay(for: date)
    }

    func updateBody(_ id: UUID, to body: String) {
        guard let i = meetings.firstIndex(where: { $0.id == id }), meetings[i].body != body else { return }
        meetings[i].body = body
        saveMeetings()
    }

    /// Delete from the UI: can be undone with ⌘Z.
    func removeMeeting(_ id: UUID) {
        deleteMeeting(id, actionName: "Delete Meeting")
        showToast("Meeting deleted — ⌘Z to undo")
    }

    func removeCurrentMeeting() {
        if let id = selectedMeetingID { removeMeeting(id) }
    }

    func copyMeeting(_ id: UUID) {
        guard let source = meeting(id) else { return }
        copyText(meetingPlainText(source))
        showToast("Meeting copied as text")
    }

    func copyCurrentMeeting() {
        if let id = selectedMeetingID { copyMeeting(id) }
    }

    /// Turns a note line into a task in New, linked back to its meeting.
    func addTaskFromNote(_ line: String, meetingID: UUID?) {
        let title = cleanNoteLine(line)
        guard !title.isEmpty else {
            showToast("Put the cursor on a line with text first")
            return
        }
        add(title, status: .new, meetingID: meetingID)
        showToast("Added to Tasks › New")
    }

    func addCurrentNoteLineToTasks() {
        guard mode == .notes, let textView = notesTextView, let id = selectedMeetingID else { return }
        addTaskFromNote(noteLine(in: textView.string, at: textView.selectedRange().location), meetingID: id)
    }

    func focusNotesBody() {
        guard let textView = notesTextView else { return }
        textView.window?.makeFirstResponder(textView)
    }

    private func insertMeeting(_ newMeeting: Meeting, actionName: String) {
        meetings.append(newMeeting)
        saveMeetings()
        if mode != .notes { mode = .notes }
        selectedMeetingID = newMeeting.id
        registerUndo(#selector(undoRemoveMeeting(_:)), object: MeetingBox(meeting: newMeeting), actionName: actionName)
    }

    private func deleteMeeting(_ id: UUID, actionName: String) {
        guard let removed = meeting(id) else { return }
        meetings.removeAll { $0.id == id }
        saveMeetings()
        if selectedMeetingID == id { selectedMeetingID = nil }
        registerUndo(#selector(undoReinsertMeeting(_:)), object: MeetingBox(meeting: removed), actionName: actionName)
    }

    @objc private func undoRemoveMeeting(_ box: MeetingBox) {
        deleteMeeting(box.meeting.id, actionName: "New Meeting")
    }

    @objc private func undoReinsertMeeting(_ box: MeetingBox) {
        wantsTitleFocus = false
        insertMeeting(box.meeting, actionName: "Delete Meeting")
    }

    // MARK: Undo + saving

    private func position(of id: UUID) -> Int? {
        items.firstIndex { $0.id == id }
    }

    private func copyText(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private func registerUndo(_ selector: Selector, object: Any, actionName: String) {
        guard let manager = windowUndoManager ?? NSApp?.keyWindow?.undoManager else { return }
        manager.registerUndo(withTarget: self, selector: selector, object: object)
        manager.setActionName(actionName)
    }

    /// Every task change goes through here, so each one can be undone with ⌘Z and is saved at once.
    private func apply(_ newItems: [TodoItem], actionName: String) {
        let oldItems = items
        guard oldItems != newItems else { return }
        registerUndo(
            #selector(undoRestore(_:)),
            object: UndoSnapshot(items: oldItems, actionName: actionName),
            actionName: actionName
        )
        items = newItems
        saveTasks()
    }

    @objc private func undoRestore(_ snapshot: UndoSnapshot) {
        apply(snapshot.items, actionName: snapshot.actionName)
    }

    private func loadTasks() {
        if let loaded: [TodoItem] = readJSON(from: tasksURL) {
            items = loaded
        } else if !FileManager.default.fileExists(atPath: tasksURL.path) {
            items = TedeStore.starterItems
            saveTasks()
        }
    }

    private func loadMeetings() {
        if let loaded: [Meeting] = readJSON(from: meetingsURL) {
            meetings = loaded
        }
    }

    private func saveTasks() {
        writeJSON(items, to: tasksURL)
    }

    private func saveMeetings() {
        writeJSON(meetings, to: meetingsURL)
    }

    /// Reads a JSON file; an unreadable file is copied aside instead of being written over.
    private func readJSON<T: Decodable>(from url: URL) -> T? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(T.self, from: data)
        } catch {
            let stamp = Int(Date().timeIntervalSince1970)
            let name = url.deletingPathExtension().lastPathComponent
            let backup = url.deletingLastPathComponent().appendingPathComponent("\(name)-unreadable-\(stamp).json")
            try? FileManager.default.moveItem(at: url, to: backup)
            return nil
        }
    }

    private func writeJSON<T: Encodable>(_ value: T, to url: URL) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        do {
            let data = try encoder.encode(value)
            try data.write(to: url, options: .atomic)
        } catch {
            print("Tede: could not save \(url.lastPathComponent): \(error)")
        }
    }

    /// Sample tasks, loaded only the very first time (if there is no saved list).
    static let starterItems: [TodoItem] = [
        TodoItem(title: "Download Tede", status: .done),
        TodoItem(title: "Try dragging this task to another section", status: .inProgress),
        TodoItem(title: "Write notes for your next meeting (⇧⌘N)", status: .notYet),
        TodoItem(title: "Double-click a task to rename it", status: .new),
        TodoItem(title: "See every shortcut in Help › Tede Tips", status: .new),
    ]
}
