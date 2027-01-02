import SwiftUI

// Keep the cell contents as Markdown. Escaped pipes and code spans must survive
// a round trip even when the user edits a different column.
private struct MarkdownTable {
    var rows: [[String]]
    var alignments: [String]

    init() {
        rows = [(1...3).map { localized("Column ", "列 ") + String($0) },
                ["", "", ""], ["", "", ""]]
        alignments = ["---", "---", "---"]
    }

    static func cells(_ line: String) -> [String] {
        let text = line.trimmingCharacters(in: .whitespaces)
        var cells = [""]
        var i = text.startIndex
        while i < text.endIndex {
            let ch = text[i]
            let next = text.index(after: i)
            if ch == "\\", next < text.endIndex {
                cells[cells.count - 1] += text[i...next]
                i = text.index(after: next)
                continue
            }
            if ch == "`" {
                let ticks = text[i...].prefix(while: { $0 == "`" })
                if let end = text[ticks.endIndex...].range(of: ticks)?.upperBound {
                    cells[cells.count - 1] += text[i..<end]
                    i = end
                    continue
                }
            }
            if ch == "|" {
                cells.append("")
            } else {
                cells[cells.count - 1].append(ch)
            }
            i = next
        }
        if cells.count > 1, cells.last == "" { cells.removeLast() }
        if cells.first == "", text.first == "|" { cells.removeFirst() }
        return cells
    }

    static func row(_ line: String) -> [String] {
        cells(line).map { $0.trimmingCharacters(in: .whitespaces) }
    }

    static func isSeparator(_ cells: [String]) -> Bool {
        !cells.isEmpty && cells.allSatisfy { $0.range(of: "^:?-+:?$", options: .regularExpression) != nil }
    }

    init?(source: NSString, cursor: Int, range: inout NSRange) {
        var first = source.lineRange(for: NSRange(location: cursor, length: 0))
        guard source.substring(with: first).contains("|") else { return nil }
        while first.location > 0 {
            let prior = source.lineRange(for: NSRange(location: first.location - 1, length: 1))
            if !source.substring(with: prior).contains("|") { break }
            first = prior
        }
        var lines: [[String]] = []
        var position = first.location
        var end = position
        while position < source.length {
            var next = 0, contentsEnd = 0
            source.getLineStart(nil, end: &next, contentsEnd: &contentsEnd,
                                for: NSRange(location: position, length: 0))
            let line = source.substring(with: NSRange(location: position, length: contentsEnd - position))
            guard line.contains("|") else { break }
            lines.append(Self.row(line))
            end = contentsEnd
            position = next
        }
        guard lines.count >= 2, let header = lines.first, !header.isEmpty,
              lines.allSatisfy({ $0.count == header.count }),
              Self.isSeparator(lines[1])
        else { return nil }
        alignments = lines.remove(at: 1).map {
            ($0.hasPrefix(":") ? ":" : "") + "---" + ($0.hasSuffix(":") ? ":" : "")
        }
        rows = lines
        range = NSRange(location: first.location, length: end - first.location)
    }

    var markdown: String {
        var lines = rows
        lines.insert(alignments, at: 1)
        return lines.map { row in
            let values = row.map { cell in
                let single = cell.components(separatedBy: .newlines).joined(separator: " ")
                // Extra characters keep leading and trailing pipes inside the cell.
                let escaped = Self.cells("x" + single + "x").joined(separator: "\\|")
                return String(escaped.dropFirst().dropLast())
            }
            return "| " + values.joined(separator: " | ") + " |"
        }.joined(separator: "\n")
    }
}

@MainActor
@objc(MPTableEditor)
final class MPTableEditor: NSObject, ObservableObject {
    private weak var editor: NSTextView?
    private let source: String
    private let range: NSRange
    @Published fileprivate var table: MarkdownTable
    @objc let editing: Bool

    @objc init(editor: NSTextView) {
        self.editor = editor
        source = editor.string
        let text = source as NSString
        var target = editor.selectedRange()
        let existing = MarkdownTable(source: text, cursor: target.location, range: &target)
        editing = existing != nil
        table = existing ?? MarkdownTable()
        range = target
    }

    @objc func addRow(after index: Int) {
        guard table.rows.indices.contains(index) else { return }
        table.rows.insert(Array(repeating: "", count: table.alignments.count), at: index + 1)
    }

    @objc func removeRow(_ index: Int) {
        guard index > 0, table.rows.indices.contains(index) else { return }
        table.rows.remove(at: index)
    }

    @objc func addColumn(after index: Int) {
        guard table.alignments.indices.contains(index) else { return }
        table.alignments.insert("---", at: index + 1)
        for row in table.rows.indices { table.rows[row].insert("", at: index + 1) }
    }

    @objc func removeColumn(_ index: Int) {
        guard table.alignments.count > 1, table.alignments.indices.contains(index) else { return }
        for row in table.rows.indices { table.rows[row].remove(at: index) }
        table.alignments.remove(at: index)
    }

    @objc func setCell(_ value: String, row: Int, column: Int) {
        guard table.rows.indices.contains(row), table.alignments.indices.contains(column) else { return }
        table.rows[row][column] = value
    }

    @objc func align(_ column: Int, marker: String) {
        guard table.alignments.indices.contains(column) else { return }
        table.alignments[column] = marker
    }

    // AppKit can run smart substitutions asynchronously, even after the sheet closes.
    @objc(filterSubstitutions:inText:)
    static func filterSubstitutions(_ results: [NSTextCheckingResult], in text: NSString) -> [NSTextCheckingResult] {
        var lastLine = NSRange(location: NSNotFound, length: 0)
        var separator = false
        return results.filter { result in
            let range = result.range
            guard result.resultType == .dash, range.location < text.length else { return true }
            if !NSLocationInRange(range.location, lastLine) {
                lastLine = text.lineRange(for: NSRange(location: range.location, length: 0))
                let line = text.substring(with: lastLine).trimmingCharacters(in: .newlines)
                // Protect the second hyphen before the user can type the third.
                separator = line.allSatisfy { $0 == "-" || $0 == " " || $0 == "\t" }
                    || (line.contains("|") && MarkdownTable.isSeparator(MarkdownTable.row(line)))
            }
            return !separator
        }
    }

    @objc func apply() -> Bool {
        guard let editor, editor.isEditable, editor.string.utf16.elementsEqual(source.utf16) else { return false }
        var value = table.markdown
        if !editing {
            let text = source as NSString
            let before = text.substring(to: range.location)
            let after = text.substring(from: NSMaxRange(range))
            if !before.isEmpty && !before.hasSuffix("\n\n") {
                value = (before.hasSuffix("\n") ? "\n" : "\n\n") + value
            }
            if !after.isEmpty && !after.hasPrefix("\n\n") {
                value += after.hasPrefix("\n") ? "\n" : "\n\n"
            }
        }
        editor.breakUndoCoalescing()
        guard editor.performValidatedReplacement(in: range, with: NSAttributedString(string: value)) else {
            return false
        }
        let caret = NSRange(location: range.location + value.utf16.count, length: 0)
        editor.setSelectedRange(caret)
        editor.scrollRangeToVisible(caret)
        editor.breakUndoCoalescing()
        return true
    }

    @objc func present() {
        guard let window = editor?.window, window.attachedSheet == nil else { return }
        let pane = TablePane(model: self) { [weak window] in
            if let sheet = window?.attachedSheet { window?.endSheet(sheet) }
        }
        let sheet = NSWindow(contentViewController: NSHostingController(rootView: pane))
        sheet.styleMask = [.titled, .resizable]
        sheet.title = editing ? localized("Edit Table", "编辑表格") : localized("Insert Table", "插入表格")
        sheet.setContentSize(NSSize(width: 584, height: 276))
        window.beginSheet(sheet)
    }
}

private struct TablePane: View {
    @ObservedObject var model: MPTableEditor
    let close: () -> Void
    @State private var changed = false

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text(localized("Rows", "数据行"))
                Text("\(model.table.rows.count - 1)").monospacedDigit()
                Stepper("") {
                    model.addRow(after: model.table.rows.count - 1)
                } onDecrement: {
                    model.removeRow(model.table.rows.count - 1)
                }.labelsHidden().accessibilityLabel(localized("Rows", "数据行"))
                Divider().frame(height: 16)
                Text(localized("Columns", "列"))
                Text("\(model.table.alignments.count)").monospacedDigit()
                Stepper("") {
                    model.addColumn(after: model.table.alignments.count - 1)
                } onDecrement: {
                    model.removeColumn(model.table.alignments.count - 1)
                }.labelsHidden().accessibilityLabel(localized("Columns", "列"))
                Spacer()
            }
            ScrollView([.horizontal, .vertical]) {
                LazyVStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Color.clear.frame(width: 54, height: 1)
                        ForEach(model.table.alignments.indices, id: \.self) { column in
                            columnMenu(column)
                        }
                    }
                    ForEach(model.table.rows.indices, id: \.self) { row in
                        HStack(spacing: 6) {
                            Menu(row == 0 ? localized("Header", "表头") : String(row)) {
                                Button(localized("Insert Row Below", "在下方插入行")) { model.addRow(after: row) }
                                Button(localized("Delete Row", "删除行")) { model.removeRow(row) }.disabled(row == 0)
                            }.menuStyle(.borderlessButton).frame(width: 54)
                            ForEach(model.table.alignments.indices, id: \.self) { column in
                                cell(row, column)
                            }
                        }
                    }
                }.padding(5)
            }.background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
            HStack {
                if changed { Text(localized("Document changed. Reopen the table.", "文档内容已变动，请重新打开表格。")) }
                Spacer()
                Button(localized("Cancel", "取消"), action: close).keyboardShortcut(.cancelAction)
                Button(model.editing ? localized("Apply", "应用") : localized("Insert", "插入")) {
                    if model.apply() { close() } else { changed = true }
                }.keyboardShortcut(.defaultAction)
            }
        }.padding(20).frame(minWidth: 470, minHeight: 260)
            .background(Color(nsColor: .windowBackgroundColor))
    }

    private func columnMenu(_ column: Int) -> some View {
        HStack {
            Picker(localized("Alignment", "对齐方式"), selection: Binding(
                get: { model.table.alignments.indices.contains(column) ? model.table.alignments[column] : "---" },
                set: { model.align(column, marker: $0) }
            )) {
                Text(localized("Default", "默认")).tag("---")
                Text(localized("Left", "左对齐")).tag(":---")
                Text(localized("Center", "居中")).tag(":---:")
                Text(localized("Right", "右对齐")).tag("---:")
            }.labelsHidden()
            Menu {
                Button(localized("Insert Column After", "在右侧插入列")) { model.addColumn(after: column) }
                Button(localized("Delete Column", "删除列")) { model.removeColumn(column) }
                    .disabled(model.table.alignments.count == 1)
            } label: {
                Image(systemName: "ellipsis.circle")
            }.menuStyle(.borderlessButton).fixedSize().accessibilityLabel(localized("Column", "列") + " \(column+1)")
        }.frame(width: 148)
    }

    private func cell(_ row: Int, _ column: Int) -> some View {
        TextField("", text: Binding(
            get: {
                guard model.table.rows.indices.contains(row), model.table.alignments.indices.contains(column)
                else { return "" }
                return model.table.rows[row][column]
            },
            set: { model.setCell($0, row: row, column: column) }
        ))
        .font(row == 0 ? .body.bold() : .body)
        .accessibilityLabel(localized("Row", "行") + " \(row), " + localized("Column", "列") + " \(column+1)")
        .textFieldStyle(.roundedBorder)
        .frame(width: 148)
    }
}
