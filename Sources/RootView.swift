import SwiftUI
import AppKit

/// The main window: Tasks | Notes switch, search, toolbar and the little confirmation toast.
@MainActor
struct ContentView: View {
    @EnvironmentObject var store: TedeStore
    @Environment(\.undoManager) private var undoManager
    @State private var justCopied = false

    var body: some View {
        Group {
            switch store.mode {
            case .tasks:
                TasksView()
            case .notes:
                NotesView()
            }
        }
        .frame(minWidth: store.mode == .notes ? 660 : 400, minHeight: 420)
        .navigationTitle("Tede")
        .navigationSubtitle(subtitle)
        .searchable(text: $store.searchText, placement: .toolbar, prompt: searchPrompt)
        .toolbar {
            toolbarContent
        }
        .sheet(isPresented: $store.isArchiveShown) {
            ArchiveView()
                .environmentObject(store)
        }
        .overlay(alignment: .bottom) {
            toastView
        }
        .onAppear {
            store.windowUndoManager = undoManager
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Picker("View", selection: $store.mode) {
                Text("Tasks").tag(AppMode.tasks)
                Text("Notes").tag(AppMode.notes)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 150)
            .help(modeHelp)
        }
        ToolbarItemGroup(placement: .primaryAction) {
            if store.mode == .tasks {
                Button {
                    store.isArchiveShown = true
                } label: {
                    Label("Archive", systemImage: "archivebox")
                }
                .help(archiveHelp)

                Button {
                    copyList()
                } label: {
                    Label(copyLabel, systemImage: justCopied ? "checkmark" : "doc.on.doc")
                }
                .help(copyHelp)
            } else {
                Picker("Layout", selection: $store.notesLayout) {
                    Label("List", systemImage: "list.bullet")
                        .labelStyle(.iconOnly)
                        .tag(NotesLayout.list)
                    Label("Calendar", systemImage: "calendar")
                        .labelStyle(.iconOnly)
                        .tag(NotesLayout.calendar)
                }
                .pickerStyle(.segmented)
                .help(layoutHelp)

                Button {
                    store.newMeeting()
                } label: {
                    Label("New Meeting", systemImage: "square.and.pencil")
                }
                .help(newMeetingHelp)
            }
        }
    }

    @ViewBuilder
    private var toastView: some View {
        if let message = store.toast {
            Text(message)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Capsule().fill(Color(nsColor: .windowBackgroundColor)))
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.12)))
                .shadow(color: Color.black.opacity(0.15), radius: 8, x: 0, y: 2)
                .padding(.bottom, 64)
                .allowsHitTesting(false)
        }
    }

    private var subtitle: String {
        switch store.mode {
        case .tasks:
            let total = store.activeCount
            if total == 0 { return "No tasks yet" }
            return "\(store.doneCount) of \(total) done"
        case .notes:
            let count = store.meetings.count
            return count == 1 ? "1 meeting" : "\(count) meetings"
        }
    }

    private var searchPrompt: String { store.mode == .tasks ? "Search tasks" : "Search notes" }
    private var modeHelp: String { "Tasks (⌘1) · Notes (⌘2)" }
    private var layoutHelp: String { "List (⌘2) or calendar (⌘3)" }
    private var newMeetingHelp: String { "New meeting (⇧⌘N)" }
    private var copyLabel: String { justCopied ? "Copied" : "Copy as Text" }
    private var copyHelp: String { "Copy the whole list as plain text (⇧⌘C)" }

    private var archiveHelp: String {
        let count = store.archivedItems.count
        return count == 0 ? "Show archive (⌥⌘A)" : "Show archive — \(count) tasks (⌥⌘A)"
    }

    private func copyList() {
        store.copyToPasteboard()
        withAnimation { justCopied = true }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            withAnimation { justCopied = false }
        }
    }
}
