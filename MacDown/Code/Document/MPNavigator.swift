import SwiftUI
import WebKit

private struct FileNode: Identifiable {
    let id: URL
    let directory: Bool
    var children: [FileNode]? { directory ? Self.scan(id) : nil }

    static func scan(_ folder: URL) -> [FileNode] {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .isPackageKey]
        let files =
            (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: Array(keys),
                options: .skipsHiddenFiles)) ?? []
        let types = Bundle.main.infoDictionary?["CFBundleDocumentTypes"] as? [[String: Any]] ?? []
        let extensions = Set(
            types.flatMap { $0["CFBundleTypeExtensions"] as? [String] ?? [] }.map { $0.lowercased() })
        return files.compactMap { url -> FileNode? in
            guard let values = try? url.resourceValues(forKeys: keys),
                values.isSymbolicLink != true, values.isPackage != true
            else { return nil }
            let folder = values.isDirectory == true
            guard folder || (values.isRegularFile == true && extensions.contains(url.pathExtension.lowercased()))
            else { return nil }
            return FileNode(id: url, directory: folder)
        }.sorted {
            if $0.directory != $1.directory { return $0.directory }
            return $0.id.lastPathComponent.localizedStandardCompare($1.id.lastPathComponent) == .orderedAscending
        }
    }
}

@objc(MPNavigator)
public final class MPNavigator: NSObject, ObservableObject {
    @Published fileprivate var headings = [[String: Any]]()
    @Published fileprivate var files = [FileNode]()
    @Published fileprivate var folder: URL?
    @Published fileprivate var showFiles = false
    fileprivate let jump: (Int) -> Void
    fileprivate let open: (URL, URL) -> Void

    @objc public init(jump: @escaping (Int) -> Void, open: @escaping (URL, URL) -> Void) {
        self.jump = jump
        self.open = open
    }
    @objc public func makeViewController() -> NSViewController {
        NSHostingController(rootView: NavigationPane(model: self))
    }
    @objc public func update(_ rows: [[String: Any]]) { headings = rows }
    @objc public func setRoot(_ url: URL) {
        folder = url
        files = FileNode.scan(url)
        showFiles = true
    }
    @objc public func outline() { showFiles = false }
    @objc public var visibleFolder: URL? { showFiles ? folder : nil }
    @objc public static func documents(_ url: URL) -> [URL] { FileNode.scan(url).map(\.id) }
    fileprivate func choose() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        if panel.runModal() == .OK, let url = panel.url { setRoot(url) }
    }
}

private struct NavigationPane: View {
    @ObservedObject var model: MPNavigator
    @State private var selection: Int?
    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $model.showFiles) {
                Text(localized("Outline", "大纲")).tag(false)
                Text(localized("Files", "文件")).tag(true)
            }.pickerStyle(.segmented).labelsHidden().padding(10)
            if model.showFiles {
                HStack {
                    Button(action: model.choose) {
                        Label(
                            model.folder?.lastPathComponent ?? localized("Open Folder…", "打开文件夹…"),
                            systemImage: "folder"
                        )
                        .lineLimit(1).truncationMode(.middle)
                    }.buttonStyle(.plain)
                    Spacer()
                    if let folder = model.folder {
                        Button {
                            model.setRoot(folder)
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .help(localized("Refresh", "刷新")).buttonStyle(.plain)
                    }
                }.padding(.horizontal, 14).padding(.vertical, 5)
                if model.files.isEmpty && model.folder != nil {
                    Text(localized("No Markdown documents", "没有 Markdown 文档")).foregroundColor(.secondary)
                        .padding()
                }
                List(model.files, children: \.children) { file in
                    if file.directory {
                        Label(file.id.lastPathComponent, systemImage: "folder")
                    } else {
                        Button {
                            if let folder = model.folder { model.open(file.id, folder) }
                        } label: {
                            Label(file.id.lastPathComponent, systemImage: "doc.text")
                                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }.listStyle(.sidebar).id(model.folder)
            } else if model.headings.isEmpty {
                Text(localized("No headings", "暂无标题")).foregroundStyle(.secondary).padding()
                Spacer()
            } else {
                List(model.headings.indices, id: \.self, selection: $selection) { index in
                    let row = model.headings[index]
                    let level = row["level"] as? Int ?? 1
                    Button {
                        selection = index
                        model.jump(index)
                    } label: {
                        Text(row["title"] as? String ?? "").fontWeight(level < 3 ? .medium : .regular)
                            .lineLimit(2).padding(.leading, CGFloat(max(level - 1, 0)) * 10)
                            .padding(.vertical, 4).frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }.listStyle(.sidebar)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

@objc(MPPreviewSearch)
public final class MPPreviewSearch: NSTitlebarAccessoryViewController, NSSearchFieldDelegate {
    private weak var web: WKWebView?
    private let field = NSSearchField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
    private let result = NSTextField(labelWithString: "")
    private var revision = 0

    public override func loadView() {
        field.placeholderString = localized("Find in preview", "在预览中查找")
        field.delegate = self
        field.sendsSearchStringImmediately = true
        let prior = NSButton(title: "‹", target: self, action: #selector(backward))
        let next = NSButton(title: "›", target: self, action: #selector(forward))
        prior.setAccessibilityLabel(localized("Previous", "上一个"))
        next.setAccessibilityLabel(localized("Next", "下一个"))
        let done = NSButton(title: localized("Done", "完成"), target: self, action: #selector(hide))
        let stack = NSStackView(views: [result, field, prior, next, done])
        stack.edgeInsets = NSEdgeInsets(top: 5, left: 12, bottom: 5, right: 12)
        stack.frame = NSRect(x: 0, y: 0, width: 520, height: 38)
        stack.distribution = .gravityAreas
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view = stack
    }

    @objc public var isSearching: Bool { view.window != nil && !field.stringValue.isEmpty }

    @objc public func show(_ preview: WKWebView) {
        web = preview
        if view.window == nil { preview.window?.addTitlebarAccessoryViewController(self) }
        preview.window?.makeFirstResponder(field)
        field.selectText(nil)
    }
    @objc public func hide() {
        clearMatch()
        web?.window?.makeFirstResponder(web)
        removeFromParent()
    }
    private func clearMatch() {
        revision += 1
        result.stringValue = ""
        web?.evaluateJavaScript("""
            {
                const style = document.head.querySelector('style[data-macdown-find]');
                if (style) {
                    window.getSelection().removeAllRanges();
                    style.remove();
                }
            }
            """, in: nil, in: .defaultClient, completionHandler: nil)
    }
    @objc private func backward() { find(true) }
    @objc private func forward() { find(false) }
    @objc public func find(_ backwards: Bool) {
        guard !field.stringValue.isEmpty else { return clearMatch() }
        revision += 1
        let id = revision
        // WKWebView.find can leave its yellow overlay after the search bar closes.
        // Use the page selection instead. Pass the query as data in an isolated world.
        web?.callAsyncJavaScript("""
            let style = document.head.querySelector('style[data-macdown-find]');
            const selection = window.getSelection();
            if (style && !selection.isCollapsed && selection.toString().toLowerCase() !== query.toLowerCase()) {
                if (backwards) selection.collapseToEnd();
                else selection.collapseToStart();
            }
            if (!window.find(query, false, backwards, true)) {
                selection.removeAllRanges();
                style?.remove();
                return false;
            }
            if (!style) {
                style = document.createElement('style');
                style.dataset.macdownFind = '';
                style.textContent = '::selection { background: #ffdf52 !important; color: black !important; }';
                document.head.appendChild(style);
            }
            return true;
            """, arguments: ["query": field.stringValue, "backwards": backwards], in: nil, in: .defaultClient
        ) { [weak self] match in
            guard let self = self, self.revision == id else { return }
            self.result.stringValue = (try? match.get() as? Bool) == true ? "" : localized("Not found", "未找到")
        }
    }
    public func controlTextDidChange(_ obj: Notification) { find(false) }
    public func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        if command == #selector(NSResponder.cancelOperation(_:)) {
            hide()
            return true
        }
        if command == #selector(NSResponder.insertNewline(_:)) {
            find(NSEvent.modifierFlags.contains(.shift))
            return true
        }
        return false
    }
}
