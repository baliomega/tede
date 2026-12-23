import SwiftUI
import AppKit

/// The notes editor: a plain-text Mac text view (like TextEdit) with
/// clickable links, "- " bullets that continue on Return, search highlighting
/// and an "Add Line to Tasks" item in its right-click menu.
struct NotesTextView: NSViewRepresentable {
    let meetingID: UUID
    let text: String
    let highlight: String
    let onChange: @MainActor (String) -> Void
    let onAddLineToTasks: @MainActor (String) -> Void
    let onReady: @MainActor (NSTextView) -> Void

    func makeCoordinator() -> NotesTextCoordinator {
        NotesTextCoordinator()
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        guard let textView = scrollView.documentView as? NSTextView else { return scrollView }

        let coordinator = context.coordinator
        coordinator.parent = self
        coordinator.textView = textView

        textView.delegate = coordinator
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 2, height: 8)
        textView.font = NotesTextCoordinator.bodyFont
        textView.textColor = NSColor.labelColor
        textView.defaultParagraphStyle = NotesTextCoordinator.paragraphStyle
        textView.typingAttributes = NotesTextCoordinator.baseAttributes

        coordinator.load(text: text, meetingID: meetingID)
        coordinator.applyHighlight(highlight)
        onReady(textView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        if let textView = coordinator.textView {
            let isEditing = textView.window?.firstResponder === textView
            if coordinator.meetingID != meetingID || (!isEditing && textView.string != text) {
                coordinator.load(text: text, meetingID: meetingID)
            }
        }
        coordinator.applyHighlight(highlight)
    }
}

@MainActor
final class NotesTextCoordinator: NSObject, NSTextViewDelegate {
    var parent: NotesTextView?
    weak var textView: NSTextView?
    var meetingID: UUID?

    private var lastHighlight: String? = nil
    private var isLoading = false
    /// Typing undo stays with the notes and never mixes with task undo.
    private let textUndoManager = UndoManager()

    static let bodyFont = NSFont.systemFont(ofSize: 14)

    static let paragraphStyle: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        style.paragraphSpacing = 5
        return style
    }()

    static var baseAttributes: [NSAttributedString.Key: Any] {
        [
            .font: bodyFont,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraphStyle,
        ]
    }

    private static let linkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    func load(text: String, meetingID: UUID) {
        guard let textView = textView else { return }
        isLoading = true
        self.meetingID = meetingID
        textView.string = text
        if let storage = textView.textStorage {
            storage.setAttributes(NotesTextCoordinator.baseAttributes, range: NSRange(location: 0, length: storage.length))
        }
        detectLinks()
        textUndoManager.removeAllActions()
        textView.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
        lastHighlight = nil
        isLoading = false
    }

    // MARK: NSTextViewDelegate

    func undoManager(for view: NSTextView) -> UndoManager? {
        textUndoManager
    }

    func textDidChange(_ notification: Notification) {
        guard !isLoading, let textView = textView else { return }
        detectLinks()
        parent?.onChange(textView.string)
    }

    /// Return on a "- " line starts the next bullet; Return on an empty bullet ends the list.
    func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard commandSelector == #selector(NSResponder.insertNewline(_:)) else { return false }
        let ns = textView.string as NSString
        let selection = textView.selectedRange()
        let lineRange = ns.lineRange(for: NSRange(location: selection.location, length: 0))
        var line = ns.substring(with: lineRange)
        if line.hasSuffix("\n") { line.removeLast() }
        guard let prefix = NotesTextCoordinator.bulletPrefix(of: line) else { return false }

        let content = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        if content.isEmpty && selection.length == 0 {
            let prefixRange = NSRange(location: lineRange.location, length: (prefix as NSString).length)
            textView.insertText("", replacementRange: prefixRange)
            return true
        }
        textView.insertText("\n" + prefix, replacementRange: selection)
        return true
    }

    func textView(_ view: NSTextView, menu: NSMenu, for event: NSEvent, at charIndex: Int) -> NSMenu? {
        let line = noteLine(in: view.string, at: charIndex)
        let item = NSMenuItem(title: "Add Line to Tasks", action: #selector(addLineFromMenu(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = line
        menu.insertItem(item, at: 0)
        menu.insertItem(NSMenuItem.separator(), at: 1)
        return menu
    }

    @objc func addLineFromMenu(_ sender: NSMenuItem) {
        guard let line = sender.representedObject as? String else { return }
        parent?.onAddLineToTasks(line)
    }

    // MARK: Links + search highlight

    private func detectLinks() {
        guard let textView = textView, let storage = textView.textStorage, !textView.hasMarkedText() else { return }
        let full = NSRange(location: 0, length: storage.length)
        storage.beginEditing()
        storage.removeAttribute(.link, range: full)
        if let detector = NotesTextCoordinator.linkDetector {
            for match in detector.matches(in: storage.string, options: [], range: full) {
                if let url = match.url {
                    storage.addAttribute(.link, value: url, range: match.range)
                }
            }
        }
        storage.endEditing()
        textView.typingAttributes = NotesTextCoordinator.baseAttributes
    }

    func applyHighlight(_ term: String) {
        guard term != lastHighlight, let textView = textView, let layoutManager = textView.layoutManager else { return }
        lastHighlight = term
        let ns = textView.string as NSString
        let full = NSRange(location: 0, length: ns.length)
        layoutManager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: full)
        let trimmed = term.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }

        var searchRange = full
        var firstMatch: NSRange? = nil
        while searchRange.length > 0 {
            let found = ns.range(of: trimmed, options: [.caseInsensitive, .diacriticInsensitive], range: searchRange)
            if found.location == NSNotFound { break }
            layoutManager.addTemporaryAttribute(
                .backgroundColor,
                value: NSColor.findHighlightColor.withAlphaComponent(0.5),
                forCharacterRange: found
            )
            if firstMatch == nil { firstMatch = found }
            let next = found.location + found.length
            searchRange = NSRange(location: next, length: ns.length - next)
        }
        if let firstMatch = firstMatch {
            textView.scrollRangeToVisible(firstMatch)
            textView.showFindIndicator(for: firstMatch)
        }
    }

    static func bulletPrefix(of line: String) -> String? {
        let leading = String(line.prefix { $0 == " " || $0 == "\t" })
        let rest = line.dropFirst(leading.count)
        for marker in ["- ", "• ", "* "] where rest.hasPrefix(marker) {
            return leading + marker
        }
        return nil
    }
}
