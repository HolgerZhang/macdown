import SwiftUI

// All offsets are UTF-16 positions in NSTextView, including the empty line at EOF.
@objc(MPLineIndex)
final class MPLineIndex: NSObject {
    private let starts: [Int]
    @objc var count: Int { starts.count }

    @objc(initWithText:)
    init(text: NSString) {
        var lines = [0]
        #if MP_RUST_INDEX
        // Limit temporary storage independently of the size of the document.
        let capacity = min(8192, text.length)
        var units = [UInt16](repeating: 0, count: capacity)
        var offsets = [Int](repeating: 0, count: capacity)
        var base = 0
        while base < text.length {
            var size = min(capacity, text.length - base)
            text.getCharacters(&units, range: NSRange(location: base, length: size))
            // Carry a possible CRLF pair into the next block.
            if base + size < text.length && units[size - 1] == 13 { size -= 1 }
            let n = mp_line_breaks(units, size, base, &offsets)
            lines.append(contentsOf: offsets.prefix(n))
            base += size
        }
        #else
        var start = 0
        var end = 0
        while start < text.length {
            let range = NSRange(location: start, length: 0)
            text.getLineStart(nil, end: &start, contentsEnd: &end, for: range)
            if start > end { lines.append(start) }
        }
        #endif
        starts = lines
    }

    @objc(offsetAt:)
    func offset(at line: Int) -> Int {
        starts.indices.contains(line) ? starts[line] : NSNotFound
    }

    @objc(lineContaining:)
    func lineContaining(_ position: Int) -> Int {
        var low = 0
        var high = count
        while low + 1 < high {
            let mid = low + (high - low) / 2
            if starts[mid] <= position { low = mid } else { high = mid }
        }
        return low
    }

    @MainActor @objc(presentInWindow:position:jump:)
    func present(in window: NSWindow, position: Int, jump: @escaping (Int) -> Void) {
        guard window.attachedSheet == nil else { return }
        let pane = GoToLinePane(current: lineContaining(position) + 1, total: count) { [weak window] line in
            guard let window, let sheet = window.attachedSheet else { return }
            window.endSheet(sheet)
            if let line { jump(line) }
        }
        let sheet = NSWindow(contentViewController: NSHostingController(rootView: pane))
        sheet.styleMask = [.titled]
        sheet.title = NSLocalizedString("Go to Line", comment: "")
        window.beginSheet(sheet)
    }
}

private struct GoToLinePane: View {
    let current: Int
    let total: Int
    let finish: (Int?) -> Void
    @State private var input = ""
    @FocusState private var focused: Bool

    private var destination: Int? {
        guard let number = Int(input.trimmingCharacters(in: .whitespaces)),
              (1...total).contains(number) else { return nil }
        return number
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localized("Go to Line", "跳转到行")).font(.headline)
            TextField("1 – \(String(total))", text: $input)
                .accessibilityLabel(localized("Line number", "行号"))
                .focused($focused)
            HStack {
                Text(localized("Line \(current) of \(total)", "当前第 \(current) 行，共 \(total) 行"))
                    .font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button(localized("Cancel", "取消")) { finish(nil) }.keyboardShortcut(.cancelAction)
                Button(localized("Go", "跳转")) {
                    if let destination { finish(destination) }
                }.keyboardShortcut(.defaultAction).disabled(destination == nil)
            }
        }
        .frame(minWidth: 310).padding(20)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { focused = true }
    }
}
