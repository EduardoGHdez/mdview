import SwiftUI

extension EnvironmentValues {
    /// Flips the task item at a source line. Unset, checkboxes are read-only.
    @Entry var toggleTask: ((Int) -> Void)?
}

struct MarkdownView: View {
    let blocks: [Block]
    @Environment(\.typography) private var typography

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                BlockView(block: block)
            }
        }
        .font(typography.font())
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct BlockView: View {
    let block: Block
    @Environment(\.typography) private var typography
    @Environment(\.toggleTask) private var toggleTask

    var body: some View {
        switch block {
        case let .heading(level, text):
            VStack(alignment: .leading, spacing: 4) {
                inline(text).font(typography.font(headingScale(level))).fontWeight(.bold)
                if level <= 2 { Divider() }
            }
            .padding(.top, level <= 2 ? 8 : 4)

        case let .paragraph(text):
            inline(text)

        case let .codeBlock(language, code):
            VStack(alignment: .leading, spacing: 6) {
                if let language {
                    Text(language).font(typography.font(0.8)).foregroundStyle(.secondary)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(code).font(typography.code)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))

        case let .quote(inner):
            HStack(alignment: .top, spacing: 12) {
                RoundedRectangle(cornerRadius: 2).fill(.tertiary).frame(width: 4)
                MarkdownView(blocks: inner).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)

        case let .list(ordered, items):
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if let checked = item.checked {
                            Button {
                                toggleTask?(item.line)
                            } label: {
                                Image(systemName: checked ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(checked ? Color.accentColor : .secondary)
                            }
                            .buttonStyle(.plain)
                            .disabled(toggleTask == nil)
                        } else {
                            Text(ordered ? "\(index + 1)." : "•")
                                .monospacedDigit()
                                .frame(minWidth: 16, alignment: .trailing)
                        }
                        inline(item.text)
                            .foregroundStyle(item.checked == true ? .secondary : .primary)
                    }
                }
            }
            .padding(.leading, 8)

        case let .table(header, alignments, rows):
            ScrollView(.horizontal, showsIndicators: false) {
                Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                    GridRow {
                        ForEach(Array(header.enumerated()), id: \.offset) { column, cell in
                            tableCell(cell, alignments[column]).fontWeight(.semibold)
                        }
                    }
                    .background(.quaternary.opacity(0.6))
                    ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                        Divider()
                        GridRow {
                            ForEach(Array(row.enumerated()), id: \.offset) { column, cell in
                                tableCell(cell, alignments[column])
                            }
                        }
                        .background(index.isMultiple(of: 2) ? Color.clear : Color.secondary.opacity(0.06))
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }

        case .rule:
            Divider().padding(.vertical, 4)
        }
    }

    private func tableCell(_ text: String, _ alignment: ColumnAlignment) -> some View {
        inline(text)
            .multilineTextAlignment(alignment.textAlignment)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: alignment.frameAlignment)
            .gridColumnAlignment(alignment.horizontalAlignment)
    }

    private func inline(_ text: String) -> Text {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let attributed = (try? AttributedString(markdown: text, options: options))
            ?? AttributedString(text)
        return Text(attributed)
    }

    /// Relative to the body size; matches the proportions of the macOS text styles.
    private func headingScale(_ level: Int) -> Double {
        switch level {
        case 1: 2
        case 2: 1.7
        case 3: 1.3
        case 4: 1.15
        default: 1
        }
    }
}

private extension ColumnAlignment {
    var horizontalAlignment: HorizontalAlignment {
        switch self { case .leading: .leading; case .center: .center; case .trailing: .trailing }
    }
    var frameAlignment: Alignment {
        switch self { case .leading: .leading; case .center: .center; case .trailing: .trailing }
    }
    var textAlignment: TextAlignment {
        switch self { case .leading: .leading; case .center: .center; case .trailing: .trailing }
    }
}
