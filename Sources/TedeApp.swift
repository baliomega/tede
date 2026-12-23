import SwiftUI
import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    // Closing the window quits the app — everything is already saved.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
@MainActor
struct TedeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = TedeStore(folder: TedeStore.defaultFolder())

    var body: some Scene {
        Window("Tede", id: "main") {
            ContentView()
                .environmentObject(store)
        }
        .defaultSize(width: 860, height: 660)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Task") {
                    store.startNewTask()
                }
                .keyboardShortcut("n", modifiers: .command)
                Button("New Meeting") {
                    store.newMeeting()
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }
            CommandGroup(before: .toolbar) {
                Button("Tasks") {
                    store.mode = .tasks
                }
                .keyboardShortcut("1", modifiers: .command)
                Button("Notes") {
                    store.notesLayout = .list
                    store.mode = .notes
                }
                .keyboardShortcut("2", modifiers: .command)
                Button("Notes Calendar") {
                    store.notesLayout = .calendar
                    store.mode = .notes
                }
                .keyboardShortcut("3", modifiers: .command)
                Divider()
            }
            CommandMenu("Tasks") {
                Button("Archive Done Tasks") {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        store.archiveDone()
                    }
                }
                .keyboardShortcut("a", modifiers: [.command, .shift])
                Button("Show Archive") {
                    store.isArchiveShown = true
                }
                .keyboardShortcut("a", modifiers: [.command, .option])
                Divider()
                Button("Copy List as Text") {
                    store.copyToPasteboard()
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
            }
            CommandMenu("Notes") {
                Button("Add Line to Tasks") {
                    store.addCurrentNoteLineToTasks()
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])
                Button("Copy Meeting as Text") {
                    store.copyCurrentMeeting()
                }
                .keyboardShortcut("c", modifiers: [.command, .option])
                Divider()
                Button("Delete Meeting") {
                    store.removeCurrentMeeting()
                }
            }
            CommandGroup(replacing: .help) {
                TipsMenuButton()
            }
        }

        Window("Tede Tips", id: "tips") {
            TipsView()
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)
    }
}
