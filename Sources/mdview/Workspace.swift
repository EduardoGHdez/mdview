import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// What a tab shows: a file or folder, and the folder to keep in the sidebar.
struct Location: Codable, Hashable {
    var url: URL
    var root: URL?
}

/// Keeps track of the open tabs, so files opened from outside the app land in the right one.
@MainActor
final class Workspace {
    static let windowID = "document"

    private let documents = NSHashTable<Document>.weakObjects()
    /// Files opened before any window was ready, e.g. from Finder at launch.
    private var pending: [Location] = []
    private var openWindow: OpenWindowAction?

    /// Called by each tab as it appears. The first one also lets the workspace open new tabs.
    func register(_ document: Document, openWindow: OpenWindowAction) {
        documents.add(document)
        guard self.openWindow == nil else { return }
        self.openWindow = openWindow
        let queued = pending
        pending = []
        queued.forEach(open)
    }

    /// Shows a file in the tab that already has it, in an empty tab, or in a new tab.
    func open(_ location: Location) {
        let open = documents.allObjects
        if let document = open.first(where: { $0.url == location.url }) ?? open.first(where: \.isEmpty) {
            if document.url != location.url { document.open(location.url, root: location.root) }
            document.window?.makeKeyAndOrderFront(nil)
        } else if let openWindow {
            openWindow(value: location)
        } else {
            pending.append(location)
        }
    }

    func openPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText, .plainText]
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        for url in panel.urls { open(Location(url: url)) }
    }

    /// Asks about unsaved edits in every tab. Returns false if the user cancels.
    func resolveUnsavedChanges() -> Bool {
        documents.allObjects.allSatisfy { document in
            if document.isDirty { document.window?.makeKeyAndOrderFront(nil) }
            return document.resolveUnsavedChanges()
        }
    }
}

/// Hooks up the tab's NSWindow: new windows join the current window as tabs, the close
/// button shows unsaved edits, and closing a tab asks before discarding them.
struct WindowHook: NSViewRepresentable {
    let document: Document

    func makeNSView(context: Context) -> NSView { HookView(document: document) }
    func updateNSView(_ view: NSView, context: Context) {
        view.window?.isDocumentEdited = document.isDirty
    }

    private final class HookView: NSView {
        let document: Document
        private var closeGuard: CloseGuard?

        init(document: Document) {
            self.document = document
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { fatalError() }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, closeGuard == nil else { return }
            // Set before the window is shown, so it opens as a tab regardless of the
            // "Prefer tabs" system setting.
            window.tabbingMode = .preferred
            document.window = window
            let closeGuard = CloseGuard(document: document, original: window.delegate)
            window.delegate = closeGuard
            self.closeGuard = closeGuard
        }
    }
}

/// Sits in front of SwiftUI's window delegate to confirm closing a tab with unsaved edits,
/// passing every other delegate call through.
private final class CloseGuard: NSObject, NSWindowDelegate {
    private weak var document: Document?
    nonisolated(unsafe) private weak var original: NSWindowDelegate?

    init(document: Document, original: NSWindowDelegate?) {
        self.document = document
        self.original = original
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard document?.resolveUnsavedChanges() ?? true else { return false }
        return original?.windowShouldClose?(sender) ?? true
    }

    nonisolated override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || original?.responds(to: selector) == true
    }

    nonisolated override func forwardingTarget(for selector: Selector!) -> Any? {
        original
    }
}

extension FocusedValues {
    /// The document in the key window, for menu commands.
    @Entry var document: Document?
}
