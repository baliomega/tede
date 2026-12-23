import SwiftUI

/// Archived tasks for one day.
struct ArchiveGroup: Identifiable {
    let day: Date
    let items: [TodoItem]
    var id: Date { day }
}

// MARK: - Archive sheet

@MainActor
struct ArchiveView: View {
    @EnvironmentObject var store: TedeStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmEmpty = false

    private var subtitle: String {
        let count = store.archivedItems.count
        if count == 0 { return "Finished tasks you've tidied away" }
        return count == 1 ? "1 archived task" : "\(count) archived tasks"
    }

    private var groups: [ArchiveGroup] {
        let calendar = Calendar.current
        let byDay = Dictionary(grouping: store.archivedItems) { item in
            calendar.startOfDay(for: item.archivedAt ?? Date.distantPast)
        }
        return byDay.keys.sorted(by: >).map { day in
            ArchiveGroup(day: day, items: byDay[day] ?? [])
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Archive")
                        .font(.system(size: 15, weight: .semibold))
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(16)

            Divider()

            if store.archivedItems.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "archivebox")
                        .font(.system(size: 28))
                        .foregroundStyle(.tertiary)
                    Text("No archived tasks")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Click Archive on the Done section to tidy away finished tasks. They'll be kept here.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 280)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(groups) { group in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(dayLabel(for: group.day))
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 8)
                                    .padding(.bottom, 2)
                                ForEach(group.items) { item in
                                    ArchiveRow(item: item)
                                }
                            }
                        }
                    }
                    .padding(12)
                }

                Divider()

                HStack {
                    Text(footerNote)
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                    Spacer()
                    Button("Empty Archive…", role: .destructive) {
                        confirmEmpty = true
                    }
                }
                .padding(12)
            }
        }
        .frame(width: 460, height: 520)
        .confirmationDialog("Delete all archived tasks?", isPresented: $confirmEmpty) {
            Button("Delete All", role: .destructive) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    store.emptyArchive()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can still undo this with ⌘Z after closing the archive.")
        }
    }

    private var footerNote: String { "Right-click a task to restore or delete it" }

    private func dayLabel(for day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(date: .abbreviated, time: .omitted)
    }
}

// MARK: - Archived row

@MainActor
struct ArchiveRow: View {
    @EnvironmentObject var store: TedeStore
    let item: TodoItem
    @State private var isHovering = false

    private var restoreHelp: String { "Put back in Done" }

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: TaskStatus.done.symbol)
                .font(.system(size: 15))
                .foregroundStyle(TaskStatus.done.color)
                .frame(width: 18, height: 18)
            Text(item.title)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 1)
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    store.restore(item.id)
                }
            } label: {
                Label("Restore", systemImage: "arrow.uturn.backward")
                    .font(.system(size: 12))
            }
            .buttonStyle(.borderless)
            .opacity(isHovering ? 1 : 0)
            .allowsHitTesting(isHovering)
            .help(restoreHelp)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isHovering ? Color.primary.opacity(0.055) : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
        }
        .contextMenu {
            Button("Restore to Done") {
                withAnimation(.easeInOut(duration: 0.2)) {
                    store.restore(item.id)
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
}
