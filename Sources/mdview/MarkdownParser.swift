import Foundation

/// A block-level Markdown element. Inline formatting (bold, italics, links,
/// inline code) is left in the text and handled by `AttributedString(markdown:)`.
enum Block: Hashable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case codeBlock(language: String?, code: String)
    case quote([Block])
    case list(ordered: Bool, items: [ListItem])
    case table(header: [String], alignments: [ColumnAlignment], rows: [[String]])
    case rule
}

struct ListItem: Hashable {
    var text: String
    var checked: Bool? // nil for a plain item, true/false for "- [x]" / "- [ ]"
    var line = 0 // index of the item's first line in the source, see `MarkdownParser.lines`
}

enum ColumnAlignment: Hashable {
    case leading, center, trailing
}

enum MarkdownParser {
    static func parse(_ source: String) -> [Block] {
        let lines = lines(of: source).map(String.init)
        return parse(lines: lines, numbers: Array(lines.indices))
    }

    /// Splits source into lines. `ListItem.line` indexes into this, so edits that target
    /// a line must split the same way.
    static func lines(of source: String) -> [Substring] {
        source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    }

    /// `numbers[i]` is the source line that `lines[i]` came from; they differ inside blockquotes.
    private static func parse(lines: [String], numbers: [Int]) -> [Block] {
        var blocks: [Block] = []
        var paragraph: [String] = []
        var i = 0

        func flushParagraph() {
            if !paragraph.isEmpty {
                blocks.append(.paragraph(paragraph.joined(separator: " ")))
                paragraph.removeAll()
            }
        }

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // Blank line ends a paragraph
            if trimmed.isEmpty {
                flushParagraph()
                i += 1
                continue
            }

            // Fenced code block
            if trimmed.hasPrefix("```") {
                flushParagraph()
                let language = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var code: [String] = []
                i += 1
                while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    code.append(lines[i])
                    i += 1
                }
                i += 1 // skip closing fence
                blocks.append(.codeBlock(language: language.isEmpty ? nil : language,
                                         code: code.joined(separator: "\n")))
                continue
            }

            // Heading
            if let level = headingLevel(trimmed) {
                flushParagraph()
                let text = trimmed.dropFirst(level).trimmingCharacters(in: .whitespaces)
                blocks.append(.heading(level: level, text: text))
                i += 1
                continue
            }

            // Horizontal rule
            if isRule(trimmed) {
                flushParagraph()
                blocks.append(.rule)
                i += 1
                continue
            }

            // Blockquote: gather consecutive "> " lines and parse them recursively
            if trimmed.hasPrefix(">") {
                flushParagraph()
                var inner: [String] = []
                var innerNumbers: [Int] = []
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    guard t.hasPrefix(">") else { break }
                    inner.append(String(t.dropFirst()).trimmingCharacters(in: .whitespaces))
                    innerNumbers.append(numbers[i])
                    i += 1
                }
                blocks.append(.quote(parse(lines: inner, numbers: innerNumbers)))
                continue
            }

            // Table: a row of cells followed by a "| --- | :-: |" separator line
            if trimmed.contains("|"), i + 1 < lines.count,
               let alignments = tableAlignments(lines[i + 1]) {
                flushParagraph()
                let header = tableCells(trimmed)
                var rows: [[String]] = []
                i += 2
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    guard !t.isEmpty, t.contains("|") else { break }
                    rows.append(tableCells(t))
                    i += 1
                }
                // Pad or trim every row to the header's column count
                let columns = header.count
                rows = rows.map { row in
                    Array((row + Array(repeating: "", count: max(0, columns - row.count))).prefix(columns))
                }
                let paddedAlignments = Array((alignments + Array(repeating: .leading, count: max(0, columns - alignments.count))).prefix(columns))
                blocks.append(.table(header: header, alignments: paddedAlignments, rows: rows))
                continue
            }

            // Lists
            if let (ordered, _) = listItem(trimmed) {
                flushParagraph()
                var items: [ListItem] = []
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    if let (o, text) = listItem(t), o == ordered {
                        var item = taskItem(text)
                        item.line = numbers[i]
                        items.append(item)
                    } else if !t.isEmpty, !items.isEmpty, lines[i].hasPrefix("  ") {
                        items[items.count - 1].text += " " + t // continuation line
                    } else {
                        break
                    }
                    i += 1
                }
                blocks.append(.list(ordered: ordered, items: items))
                continue
            }

            paragraph.append(trimmed)
            i += 1
        }

        flushParagraph()
        return blocks
    }

    private static func headingLevel(_ line: String) -> Int? {
        let hashes = line.prefix { $0 == "#" }.count
        guard (1...6).contains(hashes) else { return nil }
        let rest = line.dropFirst(hashes)
        return rest.isEmpty || rest.first == " " ? hashes : nil
    }

    private static func isRule(_ line: String) -> Bool {
        let chars = line.filter { $0 != " " }
        guard chars.count >= 3, let first = chars.first, "-*_".contains(first) else { return false }
        return chars.allSatisfy { $0 == first }
    }

    /// Splits "[ ] text" / "[x] text" into a task item.
    private static func taskItem(_ text: String) -> ListItem {
        for (marker, checked) in [("[ ] ", false), ("[x] ", true), ("[X] ", true)] where text.hasPrefix(marker) {
            return ListItem(text: String(text.dropFirst(marker.count)), checked: checked)
        }
        return ListItem(text: text, checked: nil)
    }

    /// Parses a separator line like "| :--- | :---: | ---: |", or nil if it isn't one.
    private static func tableAlignments(_ line: String) -> [ColumnAlignment]? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("-") else { return nil }
        var alignments: [ColumnAlignment] = []
        for cell in tableCells(trimmed) {
            let left = cell.hasPrefix(":"), right = cell.hasSuffix(":")
            let dashes = cell.trimmingCharacters(in: CharacterSet(charactersIn: ":"))
            guard !dashes.isEmpty, dashes.allSatisfy({ $0 == "-" }) else { return nil }
            alignments.append(left && right ? .center : right ? .trailing : .leading)
        }
        return alignments.isEmpty ? nil : alignments
    }

    /// Splits "| a | b \| c |" into ["a", "b | c"].
    private static func tableCells(_ line: String) -> [String] {
        var row = Substring(line)
        if row.hasPrefix("|") { row = row.dropFirst() }
        if row.hasSuffix("|"), !row.hasSuffix("\\|") { row = row.dropLast() }

        var cells: [String] = []
        var current = ""
        var escaped = false
        for char in row {
            if escaped {
                current.append(char == "|" ? "|" : "\\\(char)")
                escaped = false
            } else if char == "\\" {
                escaped = true
            } else if char == "|" {
                cells.append(current)
                current = ""
            } else {
                current.append(char)
            }
        }
        cells.append(current)
        return cells.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// Returns (isOrdered, itemText) if the line starts a list item.
    private static func listItem(_ line: String) -> (Bool, String)? {
        for marker in ["- ", "* ", "+ "] where line.hasPrefix(marker) {
            return (false, String(line.dropFirst(2)))
        }
        let digits = line.prefix { $0.isNumber }
        if !digits.isEmpty {
            let rest = line.dropFirst(digits.count)
            if rest.hasPrefix(". ") || rest.hasPrefix(") ") {
                return (true, String(rest.dropFirst(2)))
            }
        }
        return nil
    }
}
