import SwiftUI
import AppKit

// MARK: - Notes view

@MainActor
struct NotesView: View {
    @EnvironmentObject var store: TedeStore

    var body: some View {
        HStack(spacing: 0) {
            NotesSidebar()
                .frame(width: 270)
            Divider()
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let meeting = store.meeting(store.selectedMeetingID) {
            MeetingEditor(meeting: meeting)
                .id(meeting.id)
        } else {
            NotesEmptyState()
        }
    }
}

struct MeetingMonthGroup: Identifiable {
    let month: Date
    let meetings: [Meeting]
    var id: Date { month }
}

// MARK: - Sidebar (list or calendar)

@MainActor
struct NotesSidebar: View {
    @EnvironmentObject var store: TedeStore
    @State private var displayedMonth = firstOfMonth(Date())

    private var query: String { store.searchText.trimmingCharacters(in: .whitespaces) }
    private var isSearching: Bool { !query.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            if store.notesLayout == .calendar && !isSearching {
                MonthCalendar(month: $displayedMonth)
                    .padding(12)
                Divider()
                dayList
            } else {
                meetingList
            }
        }
        .onAppear {
            displayedMonth = firstOfMonth(store.selectedDay)
        }
        .onChange(of: store.selectedDay) { day in
            displayedMonth = firstOfMonth(day)
        }
    }

    // List layout (and search results)

    private var monthGroups: [MeetingMonthGroup] {
        let grouped = Dictionary(grouping: store.sortedMeetings) { firstOfMonth($0.date) }
        return grouped.keys.sorted(by: >).map { month in
            MeetingMonthGroup(month: month, meetings: grouped[month] ?? [])
        }
    }

    private var emptyListText: String {
        isSearching ? "No notes match \u{201C}\(query)\u{201D}" : "No meetings yet"
    }

    @ViewBuilder
    private var meetingList: some View {
        let results = store.searchMeetings(query)
        if results.isEmpty {
            VStack(spacing: 10) {
                Text(emptyListText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if !isSearching {
                    Button("New Meeting") {
                        store.newMeeting()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(selection: $store.selectedMeetingID) {
                if isSearching {
                    ForEach(results) { meeting in
                        MeetingRow(meeting: meeting, detail: store.snippet(for: meeting, matching: query))
                    }
                } else {
                    ForEach(monthGroups) { group in
                        Section(monthTitle(group.month)) {
                            ForEach(group.meetings) { meeting in
                                MeetingRow(meeting: meeting, detail: nil)
                            }
                        }
                    }
                }
            }
            .listStyle(.sidebar)
        }
    }

    private func monthTitle(_ month: Date) -> String {
        month.formatted(.dateTime.month(.wide).year())
    }

    // Calendar layout: the selected day's meetings under the month grid

    private var dayTitle: String {
        store.selectedDay.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    private var newOnDayTitle: String { "New meeting on this day" }

    private var dayList: some View {
        let dayMeetings = store.meetingsOnDay(store.selectedDay)
        return ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                Text(dayTitle)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 2)
                if dayMeetings.isEmpty {
                    Text("No notes on this day")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 8)
                }
                ForEach(dayMeetings) { meeting in
                    DayMeetingRow(meeting: meeting)
                }
                Button {
                    store.newMeeting(on: store.selectedDay)
                } label: {
                    Label(newOnDayTitle, systemImage: "plus")
                        .font(.system(size: 12))
                }
                .buttonStyle(.borderless)
                .padding(.horizontal, 8)
                .padding(.top, 6)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Rows

@MainActor
struct MeetingRow: View {
    @EnvironmentObject var store: TedeStore
    let meeting: Meeting
    let detail: String?

    private var defaultDetail: String {
        let date = meeting.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        let count = meeting.noteCount
        return "\(date) · \(count) \(count == 1 ? "note" : "notes")"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(meeting.displayTitle)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)
            Text(detail ?? defaultDetail)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 3)
        .contextMenu {
            MeetingMenuItems(store: store, meetingID: meeting.id)
        }
    }
}

@MainActor
struct DayMeetingRow: View {
    @EnvironmentObject var store: TedeStore
    let meeting: Meeting

    private var isSelected: Bool { store.selectedMeetingID == meeting.id }
    private var countText: String {
        let count = meeting.noteCount
        return count == 1 ? "1 note" : "\(count) notes"
    }

    var body: some View {
        Button {
            store.selectedMeetingID = meeting.id
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(meeting.displayTitle)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Text(countText)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.18) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            MeetingMenuItems(store: store, meetingID: meeting.id)
        }
    }
}

@MainActor
struct MeetingMenuItems: View {
    let store: TedeStore
    let meetingID: UUID

    var body: some View {
        Button("Copy as Text") {
            store.copyMeeting(meetingID)
        }
        Divider()
        Button("Delete Meeting", role: .destructive) {
            store.removeMeeting(meetingID)
        }
    }
}

// MARK: - Month calendar

struct CalendarCell: Identifiable {
    let id: Int
    let date: Date?
}

@MainActor
struct MonthCalendar: View {
    @EnvironmentObject var store: TedeStore
    @Binding var month: Date

    private var columns: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: 2), count: 7) }

    private var monthTitle: String {
        month.formatted(.dateTime.month(.wide).year())
    }

    private var weekdaySymbols: [String] {
        let calendar = Calendar.current
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let start = max(0, min(symbols.count - 1, calendar.firstWeekday - 1))
        return Array(symbols[start...]) + Array(symbols[..<start])
    }

    private var cells: [CalendarCell] {
        let calendar = Calendar.current
        let first = firstOfMonth(month)
        let weekday = calendar.component(.weekday, from: first)
        let offset = (weekday - calendar.firstWeekday + 7) % 7
        let dayCount = calendar.range(of: .day, in: .month, for: first)?.count ?? 30
        var result: [CalendarCell] = (0..<offset).map { CalendarCell(id: $0, date: nil) }
        for day in 0..<dayCount {
            result.append(CalendarCell(id: offset + day, date: calendar.date(byAdding: .day, value: day, to: first)))
        }
        return result
    }

    private var previousHelp: String { "Previous month" }
    private var nextHelp: String { "Next month" }

    var body: some View {
        let meetingDays = store.meetingDays
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Text(monthTitle)
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Button {
                    shiftMonth(by: -1)
                } label: {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(.borderless)
                .help(previousHelp)
                Button("Today") {
                    store.selectDay(Date())
                    month = firstOfMonth(Date())
                }
                .buttonStyle(.borderless)
                .font(.system(size: 12))
                Button {
                    shiftMonth(by: 1)
                } label: {
                    Image(systemName: "chevron.right")
                }
                .buttonStyle(.borderless)
                .help(nextHelp)
            }
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(weekdaySymbols.indices, id: \.self) { index in
                    Text(weekdaySymbols[index])
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity)
                }
                ForEach(cells) { cell in
                    if let date = cell.date {
                        DayCell(
                            date: date,
                            isSelected: Calendar.current.isDate(date, inSameDayAs: store.selectedDay),
                            hasMeeting: meetingDays.contains(Calendar.current.startOfDay(for: date))
                        ) {
                            store.selectDay(date)
                        }
                    } else {
                        Color.clear
                            .frame(height: 32)
                    }
                }
            }
        }
    }

    private func shiftMonth(by value: Int) {
        if let shifted = Calendar.current.date(byAdding: .month, value: value, to: month) {
            month = firstOfMonth(shifted)
        }
    }
}

struct DayCell: View {
    let date: Date
    let isSelected: Bool
    let hasMeeting: Bool
    let action: () -> Void

    private var dayNumber: String { String(Calendar.current.component(.day, from: date)) }
    private var isToday: Bool { Calendar.current.isDateInToday(date) }

    private var numberColor: Color {
        if isSelected { return Color.white }
        if isToday { return Color.accentColor }
        return Color.primary
    }

    private var dotColor: Color {
        if !hasMeeting { return Color.clear }
        return isSelected ? Color.accentColor : Color.secondary
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(dayNumber)
                    .font(.system(size: 12, weight: isToday ? .bold : .regular))
                    .foregroundStyle(numberColor)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(isSelected ? Color.accentColor : Color.clear))
                Circle()
                    .fill(dotColor)
                    .frame(width: 4, height: 4)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Editor

@MainActor
struct MeetingEditor: View {
    @EnvironmentObject var store: TedeStore
    let meeting: Meeting
    @FocusState var titleFocused: Bool

    private var titleBinding: Binding<String> {
        Binding(
            get: { store.meeting(meeting.id)?.title ?? "" },
            set: { store.updateTitle(meeting.id, to: $0) }
        )
    }

    private var dateBinding: Binding<Date> {
        Binding(
            get: { store.meeting(meeting.id)?.date ?? Date() },
            set: { store.updateDate(meeting.id, to: $0) }
        )
    }

    private var countText: String {
        let count = meeting.noteCount
        return count == 1 ? "1 note" : "\(count) notes"
    }

    private var addLineHelp: String { "Add the line with the cursor to Tasks › New (⇧⌘T)" }
    private var copyHelp: String { "Copy this meeting as text (⌥⌘C)" }
    private var deleteHelp: String { "Delete meeting (⌘Z to undo)" }
    private var footerText: String { "Right-click a line to add it to Tasks  ·  Links open with a click" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 10) {
                    TextField("Meeting title", text: titleBinding)
                        .textFieldStyle(.plain)
                        .font(.system(size: 20, weight: .semibold))
                        .focused($titleFocused)
                        .onSubmit { store.focusNotesBody() }
                    Spacer(minLength: 0)
                    Button {
                        store.addCurrentNoteLineToTasks()
                    } label: {
                        Image(systemName: "checklist")
                    }
                    .buttonStyle(.borderless)
                    .help(addLineHelp)
                    Button {
                        store.copyMeeting(meeting.id)
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .buttonStyle(.borderless)
                    .help(copyHelp)
                    Button {
                        store.removeMeeting(meeting.id)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .help(deleteHelp)
                }
                HStack(spacing: 10) {
                    DatePicker("Date", selection: dateBinding, displayedComponents: .date)
                        .labelsHidden()
                        .datePickerStyle(.compact)
                        .fixedSize()
                    Text(countText)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 10)

            Divider()
                .padding(.horizontal, 20)

            NotesTextView(
                meetingID: meeting.id,
                text: meeting.body,
                highlight: store.searchText,
                onChange: { store.updateBody(meeting.id, to: $0) },
                onAddLineToTasks: { store.addTaskFromNote($0, meetingID: meeting.id) },
                onReady: { store.notesTextView = $0 }
            )
            .padding(.horizontal, 16)
            .padding(.top, 4)

            Text(footerText)
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
        }
        .onAppear {
            if store.wantsTitleFocus {
                store.wantsTitleFocus = false
                DispatchQueue.main.async {
                    titleFocused = true
                }
            }
        }
    }
}

// MARK: - Empty state

@MainActor
struct NotesEmptyState: View {
    @EnvironmentObject var store: TedeStore

    private var isCalendar: Bool { store.notesLayout == .calendar }

    private var headline: String {
        if isCalendar {
            return "No notes on \(store.selectedDay.formatted(.dateTime.day().month(.wide)))"
        }
        return store.meetings.isEmpty ? "No meetings yet" : "Pick a meeting"
    }

    private var message: String {
        if isCalendar { return "Start a meeting for this day, or pick a day with a dot." }
        if store.meetings.isEmpty { return "Write your first meeting notes — title, date and a list of points." }
        return "Choose a meeting on the left, or start a new one."
    }

    private var buttonTitle: String { isCalendar ? "New Meeting on This Day" : "New Meeting" }

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "note.text")
                .font(.system(size: 30))
                .foregroundStyle(.tertiary)
            Text(headline)
                .font(.system(size: 14, weight: .semibold))
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
            Button(buttonTitle) {
                store.newMeeting(on: isCalendar ? store.selectedDay : nil)
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
