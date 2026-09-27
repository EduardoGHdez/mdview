import Foundation

/// A folder or Markdown file shown in the sidebar.
struct FileNode: Identifiable, Hashable {
    let url: URL
    let children: [FileNode]? // nil for files

    var id: URL { url }
    var name: String { url.lastPathComponent }
    var isFolder: Bool { children != nil }

    private static let extensions: Set<String> = ["md", "markdown", "mdown", "mkd"]
    private static let skipped: Set<String> = ["node_modules", "vendor", "tmp", "log", "build", "Pods"]

    /// Markdown files under `root`, keeping only folders that contain some.
    static func tree(at root: URL, depth: Int = 6) -> [FileNode] {
        guard depth > 0, let entries = try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])
        else { return [] }

        var folders: [FileNode] = []
        var files: [FileNode] = []
        for url in entries {
            let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
            if isDirectory {
                guard !skipped.contains(url.lastPathComponent) else { continue }
                let children = tree(at: url, depth: depth - 1)
                if !children.isEmpty { folders.append(FileNode(url: url, children: children)) }
            } else if extensions.contains(url.pathExtension.lowercased()) {
                files.append(FileNode(url: url, children: nil))
            }
        }
        let byName = { (a: FileNode, b: FileNode) in
            a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        return folders.sorted(by: byName) + files.sorted(by: byName)
    }
}
