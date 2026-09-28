import SwiftUI
import UniformTypeIdentifiers

@main
struct MDViewApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    private var document: Document { delegate.document }

    var body: some Scene {
        WindowGroup {
            ContentView(document: document)
                .frame(minWidth: 500, minHeight: 400)
                .onAppear {
                    // `swift run mdview path/to/file.md`
                    if let path = CommandLine.arguments.dropFirst().first {
                        document.open(URL(fileURLWithPath: path))
                    }
                }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open…") { document.openPanel() }
                    .keyboardShortcut("o")
                Button("Reload") {
                    document.reload()
                    document.refreshTree()
                }
                .keyboardShortcut("r")
            }
            CommandGroup(after: .toolbar) {
                Divider()
                TypefaceMenu()
                FontSizeButtons(shortcuts: true)
                Divider()
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let document = Document()

    /// Files opened from Finder, the Dock, or `open -a mdview file.md` arrive here, not in argv.
    func application(_ application: NSApplication, open urls: [URL]) {
        if let url = urls.first { document.open(url) }
    }

    /// Lets the app show a window and take focus when launched from the terminal.
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@MainActor
@Observable
final class Document {
    var url: URL?
    var root: URL?
    var tree: [FileNode] = []
    var blocks: [Block] = []
    var error: String?
    private var watcher: DispatchSourceFileSystemObject?

    func openPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText, .plainText]
        panel.canChooseDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            open(url)
        }
    }

    /// Opens a file (or folder) from outside the app, making its folder the sidebar root.
    func open(_ url: URL) {
        let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
        root = isDirectory ? url : url.deletingLastPathComponent()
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
        self.url = url
        reload()
        watch(url)
    }

    func reload() {
        guard let url else { return }
        do {
            blocks = MarkdownParser.parse(try String(contentsOf: url, encoding: .utf8))
            error = nil
        } catch {
            self.error = error.localizedDescription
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
    let document: Document
    @AppStorage(TypographyKey.family) private var fontFamily = Typography.system
    @AppStorage(TypographyKey.size) private var fontSize = Typography.defaultSize

    var body: some View {
        NavigationSplitView {
            Sidebar(document: document)
                .navigationSplitViewColumnWidth(min: 180, ideal: 240)
        } detail: {
            detail
        }
        .navigationTitle(document.url?.lastPathComponent ?? "mdview")
        .navigationSubtitle(document.root?.lastPathComponent ?? "")
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            document.open(url)
            return true
        }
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
                    Button("Open…") { document.openPanel() }
                }
            } else {
                ScrollView {
                    MarkdownView(blocks: document.blocks)
                        .environment(\.typography, Typography(family: fontFamily, size: fontSize))
                        .padding(32)
                        .frame(maxWidth: 800)
                        .frame(maxWidth: .infinity)
                }
                .toolbar {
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
