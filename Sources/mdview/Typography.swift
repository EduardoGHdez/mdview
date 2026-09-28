import AppKit
import SwiftUI

/// The reader's chosen typeface and base size. Every font in a document is derived from these.
struct Typography: Equatable {
    static let system = "System"
    static let serif = "Serif"
    static let rounded = "Rounded"
    static let monospaced = "Monospaced"
    static let designs = [system, serif, rounded, monospaced]

    static let defaultSize = 16.0
    static let sizes = 9.0...36.0

    /// One of `designs`, or the name of an installed font family.
    var family = system
    var size = defaultSize

    /// The body font scaled by `scale`, e.g. 2 for a top-level heading.
    func font(_ scale: Double = 1) -> Font {
        let size = size * scale
        switch family {
        case Self.system: return .system(size: size)
        case Self.serif: return .system(size: size, design: .serif)
        case Self.rounded: return .system(size: size, design: .rounded)
        case Self.monospaced: return .system(size: size, design: .monospaced)
        default: return .custom(family, fixedSize: size)
        }
    }

    /// Code always uses a monospaced face, slightly smaller so it matches the body's visual size.
    var code: Font { .system(size: size * 0.93, design: .monospaced) }

    /// `code` as an AppKit font, for the source editor.
    var codeNSFont: NSFont { .monospacedSystemFont(ofSize: size * 0.93, weight: .regular) }

    static var installedFamilies: [String] {
        NSFontManager.shared.availableFontFamilies
            .filter { !$0.hasPrefix(".") }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

extension EnvironmentValues {
    @Entry var typography = Typography()
}

/// User-defaults keys shared by the menus and the document view.
enum TypographyKey {
    static let family = "fontFamily"
    static let size = "fontSize"
}

/// Checkable list of typefaces: the built-in system designs, then every installed family.
struct TypefaceMenu: View {
    @AppStorage(TypographyKey.family) private var family = Typography.system

    var body: some View {
        Menu("Font") {
            ForEach(Typography.designs, id: \.self) { item($0) }
            Divider()
            Menu("Other Fonts") {
                ForEach(Typography.installedFamilies, id: \.self) { item($0) }
            }
        }
    }

    private func item(_ name: String) -> some View {
        Toggle(name, isOn: Binding(get: { family == name }, set: { if $0 { family = name } }))
    }
}

/// Bigger / Smaller / Actual Size buttons. Shortcuts are optional so they're only registered once.
struct FontSizeButtons: View {
    var shortcuts = false
    @AppStorage(TypographyKey.size) private var size = Typography.defaultSize

    var body: some View {
        Button("Bigger", systemImage: "textformat.size.larger") { resize(by: 1) }
            .keyboardShortcut(shortcuts ? KeyboardShortcut("+") : nil)
            .disabled(size >= Typography.sizes.upperBound)
        Button("Smaller", systemImage: "textformat.size.smaller") { resize(by: -1) }
            .keyboardShortcut(shortcuts ? KeyboardShortcut("-") : nil)
            .disabled(size <= Typography.sizes.lowerBound)
        Button("Actual Size", systemImage: "textformat.size") { size = Typography.defaultSize }
            .keyboardShortcut(shortcuts ? KeyboardShortcut("0") : nil)
            .disabled(size == Typography.defaultSize)
    }

    private func resize(by step: Double) {
        size = min(max(size + step, Typography.sizes.lowerBound), Typography.sizes.upperBound)
    }
}
