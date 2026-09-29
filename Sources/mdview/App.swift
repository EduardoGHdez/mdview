import SwiftUI

@main
struct MDViewApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    private var workspace: Workspace { delegate.workspace }

    var body: some Scene {
        // Each window is one tab: macOS groups them into a tab bar.
        WindowGroup(id: Workspace.windowID, for: Location.self) { $location in
            ContentView(location: $location, workspace: workspace)
                .frame(minWidth: 500, minHeight: 400)
        }
        .commands {
            DocumentCommands(workspace: workspace)
        }
    }
}

struct DocumentCommands: Commands {
    let workspace: Workspace
    @FocusedValue(\.document) private var document
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Tab") { openWindow(id: Workspace.windowID) }
                .keyboardShortcut("t")
            Button("Open…") { workspace.openPanel() }
                .keyboardShortcut("o")
            Button("Reload") {
                guard let document, document.resolveUnsavedChanges() else { return }
                document.reload()
                document.refreshTree()
            }
            .keyboardShortcut("r")
            .disabled(document == nil)
        }
        CommandGroup(replacing: .saveItem) {
            // Replacing this group drops the standard Close item, so put it back.
            Button("Close") { document?.window?.performClose(nil) }
                .keyboardShortcut("w")
                .disabled(document == nil)
            Button("Save") { document?.save() }
                .keyboardShortcut("s")
                .disabled(document == nil)
        }
        CommandGroup(after: .toolbar) {
            Divider()
            Toggle("Edit Source", isOn: Binding(
                get: { document?.isEditing ?? false },
                set: { document?.isEditing = $0 }))
                .keyboardShortcut("e")
                .disabled(document?.url == nil)
            Divider()
            TypefaceMenu()
            FontSizeButtons(shortcuts: true)
            Divider()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let workspace = Workspace()

    /// Files opened from Finder, the Dock, or `open -a mdview file.md` arrive here, not in argv.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { workspace.open(Location(url: url)) }
    }

    /// Lets the app show a window and take focus when launched from the terminal.
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        // `swift run mdview path/to/file.md`
        if let path = CommandLine.arguments.dropFirst().first {
            workspace.open(Location(url: URL(fileURLWithPath: path)))
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        workspace.resolveUnsavedChanges() ? .terminateNow : .terminateCancel
    }
}

@MainActor
@Observable
final class Document {
    var url: URL?
    var root: URL?
    var tree: [FileNode] = []
    var blocks: [Block] = []
    var error: String?

    /// The file's Markdown, including any unsaved edits.
    var text = "" {
        didSet { if !isEditing, text != oldValue { blocks = MarkdownParser.parse(text) } }
    }
    /// What's on disk, as of the last load or save.
    private var savedText = ""
    var isDirty: Bool { text != savedText }

    /// Shows the source editor instead of the rendered document. The preview is only
    /// re-rendered when editing ends, not on every keystroke.
    var isEditing = false {
        didSet { if !isEditing { blocks = MarkdownParser.parse(text) } }
    }
    private var watcher: DispatchSourceFileSystemObject?
    @ObservationIgnored weak var window: NSWindow?

    /// Nothing opened yet, so opening a file can reuse this tab.
    var isEmpty: Bool { url == nil && root == nil }
    /// Where this tab is, for window restoration.
    var location: Location? { (url ?? root).map { Location(url: $0, root: root) } }

    /// Opens a file (or folder), making `root`, or else its folder, the sidebar root.
    func open(_ url: URL, root: URL? = nil) {
        guard resolveUnsavedChanges() else { return }
        let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
        self.root = root ?? (isDirectory ? url : url.deletingLastPathComponent())
        refreshTree()
        if isDirectory {
            if let first = firstFile(in: tree) { load(first.url) }
        } else {
            load(url)
        }
    }

    func refreshTree() {
        guard let root else { return }
        tree = FileNode.tree(at: root)
    }

    private func firstFile(in nodes: [FileNode]) -> FileNode? {
        let readme = nodes.first { !$0.isFolder && $0.name.lowercased().hasPrefix("readme") }
        return readme ?? nodes.first { !$0.isFolder } ?? nodes.lazy.compactMap { self.firstFile(in: $0.children ?? []) }.first
    }

    /// Shows a file without changing the sidebar root.
    func load(_ url: URL) {
        guard url == self.url || resolveUnsavedChanges() else { return }
        self.url = url
        reload()
        watch(url)
    }

    /// Re-reads the file. Unsaved edits are kept rather than overwritten.
    func reload() {
        guard let url, !isDirty else { return }
        do {
            text = try String(contentsOf: url, encoding: .utf8)
            savedText = text
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    func save() {
        guard let url, isDirty else { return }
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            savedText = text
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    /// Checks or unchecks the task item on a source line. Saves right away unless there are
    /// other unsaved edits, so ticking off a to-do doesn't need a trip to the editor.
    func toggleTask(atLine line: Int) {
        let lines = MarkdownParser.lines(of: text)
        guard lines.indices.contains(line),
              let open = lines[line].firstIndex(of: "["),
              let box = text.index(open, offsetBy: 1, limitedBy: lines[line].endIndex),
              box < lines[line].endIndex
        else { return }
        let replacement: String
        switch text[box] {
        case " ": replacement = "x"
        case "x", "X": replacement = " "
        default: return
        }
        let hadEdits = isDirty
        text.replaceSubrange(box...box, with: replacement)
        if !hadEdits { save() }
    }

    /// Before leaving a file with unsaved edits, asks whether to save them.
    /// Returns false if the user cancels.
    func resolveUnsavedChanges() -> Bool {
        guard isDirty, let url else { return true }
        let alert = NSAlert()
        alert.messageText = "Do you want to save the changes you made to \(url.lastPathComponent)?"
        alert.informativeText = "Your changes will be lost if you don't save them."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Don't Save")
        alert.addButton(withTitle: "Cancel")
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            save()
            return !isDirty
        case .alertSecondButtonReturn:
            text = savedText
            return true
        default:
            return false
        }
    }

    /// Re-render whenever the file is saved by an editor.
    private func watch(_ url: URL) {
        watcher?.cancel()
        let fd = Darwin.open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                // Many editors save by replacing the file, so re-attach the watcher.
                if source.data.contains(.delete) || source.data.contains(.rename) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.load(url) }
                } else {
                    self.reload()
                }
            }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        watcher = source
    }
}

struct ContentView: View {
    @Binding var location: Location?
    let workspace: Workspace
    @State private var document = Document()
    @Environment(\.openWindow) private var openWindow
    @AppStorage(TypographyKey.family) private var fontFamily = Typography.system
    @AppStorage(TypographyKey.size) private var fontSize = Typography.defaultSize
    private var typography: Typography { Typography(family: fontFamily, size: fontSize) }

    var body: some View {
        NavigationSplitView {
            Sidebar(document: document, workspace: workspace)
                .navigationSplitViewColumnWidth(min: 180, ideal: 240)
        } detail: {
            detail
        }
        .navigationTitle(document.url?.lastPathComponent ?? "mdview")
        .navigationSubtitle(subtitle)
        .dropDestination(for: URL.self) { urls, _ in
            for url in urls { workspace.open(Location(url: url)) }
            return !urls.isEmpty
        }
        .background(WindowHook(document: document))
        .focusedSceneValue(\.document, document)
        .onAppear {
            if let location, document.isEmpty { document.open(location.url, root: location.root) }
            workspace.register(document, openWindow: openWindow)
        }
        .onChange(of: document.location) { location = document.location }
    }

    private var subtitle: String {
        let folder = document.root?.lastPathComponent ?? ""
        guard document.isDirty else { return folder }
        return folder.isEmpty ? "Edited" : "\(folder) — Edited"
    }

    @ViewBuilder private var detail: some View {
        Group {
            if let error = document.error {
                ContentUnavailableView("Couldn't open file", systemImage: "exclamationmark.triangle",
                                       description: Text(error))
            } else if document.url == nil {
                ContentUnavailableView {
                    Label("No document", systemImage: "doc.text")
                } description: {
                    Text("Open a Markdown file or drop one here.")
                } actions: {
                    Button("Open…") { workspace.openPanel() }
                }
            } else {
                Group {
                    if document.isEditing {
                        SourceEditor(text: Bindable(document).text, font: typography.codeNSFont)
                    } else {
                        ScrollView {
                            MarkdownView(blocks: document.blocks)
                                .environment(\.typography, typography)
                                .environment(\.toggleTask, document.toggleTask(atLine:))
                                .padding(32)
                                .frame(maxWidth: 800)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
                .toolbar {
                    Button(document.isEditing ? "Preview" : "Edit",
                           systemImage: document.isEditing ? "doc.richtext" : "square.and.pencil") {
                        document.isEditing.toggle()
                    }
                    .help(document.isEditing ? "Show the rendered document (⌘E)" : "Edit the Markdown source (⌘E)")
                    Menu("Text", systemImage: "textformat.size") {
                        TypefaceMenu()
                        Divider()
                        FontSizeButtons()
                    }
                }
            }
        }
    }
}

struct Sidebar: View {
    let document: Document
    let workspace: Workspace

    var body: some View {
        let selection = Binding<URL?>(
            get: { document.url },
            set: { url in
                if let url, !url.hasDirectoryPath { document.load(url) }
            })

        List(document.tree, children: \.children, selection: selection) { node in
            Label(node.name, systemImage: node.isFolder ? "folder" : "doc.text")
                .lineLimit(1)
                .truncationMode(.middle)
                .tag(node.url)
                .contextMenu {
                    if !node.isFolder {
                        Button("Open in New Tab") {
                            workspace.open(Location(url: node.url, root: document.root))
                        }
                    }
                }
        }
        .overlay {
            if document.root != nil, document.tree.isEmpty {
                Text("No Markdown files").foregroundStyle(.secondary)
            }
        }
        .toolbar {
            Button("Refresh", systemImage: "arrow.clockwise") { document.refreshTree() }
        }
    }
}
