import SwiftUI
import Sparkle
import UniformTypeIdentifiers

private enum Page: Int, CaseIterable, Identifiable {
    case general, appearance, editor, markdown, preview, terminal, updates, about
    var id: Int { rawValue }
    var title: String {
        [
            localized("General", "常规"), localized("Appearance", "外观"), localized("Editor", "编辑器"),
            "Markdown", localized("Preview & Export", "预览与导出"), localized("Terminal", "终端"),
            localized("Updates", "更新"), localized("About", "关于"),
        ][rawValue]
    }
    var icon: String {
        ["gearshape", "circle.lefthalf.filled", "pencil", "number", "doc.richtext", "terminal",
         "arrow.triangle.2.circlepath", "info.circle"][rawValue]
    }
}

private enum Control {
    case toggle
    case choice([String])
    case number(ClosedRange<Int>)
    case themes, font, folder, transfer, terminal, updates, automaticUpdates, about
}

private struct Setting: Identifiable {
    let page: Page
    let id: String
    let label: String
    let control: Control
    let terms: String
    init(
        _ page: Page, _ key: String, _ en: String, _ zh: String,
        _ control: Control = .toggle, _ extra: String = ""
    ) {
        self.page = page
        id = key
        label = localized(en, zh)
        self.control = control
        terms = [en, zh, extra, page.title].joined(separator: " ")
    }
}

private let catalog: [Setting] = [
    Setting(
        .general, "openLayout", "Open documents in", "打开文档时",
        .choice([
            localized("Remember layout", "记住布局"), localized("Split view", "双栏"), localized("Editor only", "仅编辑器"),
            localized("Preview only", "仅预览"),
        ])),
    Setting(.general, "openInTabs", "Prefer tabs when opening documents", "优先使用标签页打开文档"),
    Setting(.general, "supressesUntitledDocumentOnLaunch", "Skip blank document on launch", "启动时不新建空白文档"),
    Setting(.general, "reloadExternal", "Reload unedited files after external changes", "外部修改文件后自动刷新未编辑的文档"),
    Setting(.general, "createFileForLinkTarget", "Create missing files when following links", "打开链接时创建缺失的文件"),
    Setting(.general, "transfer", "Settings file", "设置文件", .transfer, "导入 导出 import export"),
    Setting(
        .appearance, "appearanceMode", "Appearance", "外观", .themes,
        "浅色 深色 跟随系统 配色 主题 高亮 theme CSS Prism dark light system"),
    Setting(.editor, "editorBaseFontInfo", "Font", "字体", .font, "字号 size"),
    Setting(
        .editor, #keyPath(MPPreferences.pastedImageLocation), "Save pasted images in", "粘贴图片保存到",
        .choice([
            localized("Document folder", "当前文档目录"), localized("System cache", "系统缓存目录"),
            localized(".assets in document folder", "文档目录下的 .assets 文件夹"),
        ]), "截图 缓存 文件夹 screenshot cache .assets"),
    Setting(.editor, "editorLineSpacing", "Line spacing", "行距", .number(0...80)),
    Setting(.editor, "editorHorizontalInset", "Horizontal inset", "左右边距", .number(0...300)),
    Setting(.editor, "editorVerticalInset", "Vertical inset", "上下边距", .number(0...300)),
    Setting(.editor, "editorWidthLimited", "Limit text width", "限制正文宽度"),
    Setting(.editor, "editorMaximumWidth", "Maximum width", "最大宽度", .number(120...5000)),
    Setting(.editor, "editorOnRight", "Place editor on the right", "将编辑器放在右侧"),
    Setting(.editor, "editorLineNumbers", "Show line numbers", "显示行号"),
    Setting(
        .editor, "showInvisibles", "Show spaces, tabs and line breaks", "显示不可见字符", .toggle, "空格 制表符 换行 whitespace"),
    Setting(.editor, "editorShowWordCount", "Show word count", "显示字数统计"),
    Setting(.editor, "editorScrollsPastEnd", "Scroll past the end", "允许滚动超过文末"),
    Setting(
        .editor, "editorUnorderedListMarkerType", "Unordered list marker", "无序列表标记", .choice(["*", "+", "-"])),
    Setting(.editor, "editorInsertPrefixInBlock", "Continue lists and quotations", "自动续写列表和引用"),
    Setting(.editor, "editorAutoIncrementNumberedLists", "Increment list numbers", "自动递增有序列表编号"),
    Setting(.editor, "editorConvertTabs", "Convert tabs to spaces", "将制表符转换为空格"),
    Setting(.editor, "editorCompleteMatchingCharacters", "Complete matching characters", "自动补全成对符号"),
    Setting(.editor, "editorSmartHome", "Smart Home key", "智能行首定位"),
    Setting(.editor, "editorEnsuresNewlineAtEndOfFile", "End files with a newline", "保存时补齐末尾换行"),
    Setting(.markdown, "extensionTables", "Tables", "表格"),
    Setting(.markdown, "extensionFencedCode", "Fenced code blocks", "围栏代码块"),
    Setting(.markdown, "extensionFootnotes", "Footnotes", "脚注"),
    Setting(.markdown, "extensionAutolink", "Automatic links", "自动链接"),
    Setting(.markdown, "extensionStrikethough", "Strikethrough", "删除线"),
    Setting(.markdown, "extensionUnderline", "Underline", "下划线"),
    Setting(.markdown, "extensionHighlight", "Highlight", "高亮"),
    Setting(.markdown, "extensionSuperscript", "Superscript", "上标"),
    Setting(.markdown, "extensionIntraEmphasis", "Allow emphasis inside words", "允许单词内强调"),
    Setting(.markdown, "extensionSmartyPants", "Smart punctuation", "智能标点"),
    Setting(.markdown, "extensionQuote", "Quotation marks", "引号标记"),
    Setting(.markdown, "htmlHardWrap", "Hard line breaks", "保留段落内换行"),
    Setting(.markdown, "htmlTaskList", "Task lists", "任务列表"),
    Setting(.markdown, "htmlRendersTOC", "Table of contents", "目录 [TOC]"),
    Setting(.markdown, "htmlDetectFrontMatter", "Recognize YAML front matter", "识别 YAML 页头"),
    Setting(.markdown, "foldFrontMatter", "Collapse YAML front matter", "折叠 YAML 页头"),
    Setting(.preview, "markdownManualRender", "Render manually with ⌘R", "手动渲染预览（⌘R）"),
    Setting(.preview, "editorSyncScrolling", "Synchronize scrolling", "同步滚动"),
    Setting(.preview, "previewZoomRelativeToBaseFontSize", "Scale preview with editor font", "预览随编辑器字号缩放"),
    Setting(.preview, "htmlSyntaxHighlighting", "Highlight code", "代码语法高亮"),
    Setting(.preview, "htmlLineNumbers", "Number code block lines", "代码块行号"),
    Setting(.preview, "wrapCode", "Wrap long lines in code blocks", "代码块自动换行"),
    Setting(
        .preview, "htmlCodeBlockAccessory", "Code block label", "代码块标签",
        .choice([
            localized("None", "无"), localized("Language", "语言"), localized("Custom", "自定义"),
        ])),
    Setting(.preview, "htmlMathJax", "Math formulas", "数学公式", .toggle, "TeX MathJax"),
    Setting(.preview, "htmlMathJaxInlineDollar", "Use $ for inline math", "使用 $ 标记行内公式"),
    Setting(.preview, "htmlMermaid", "Mermaid diagrams", "Mermaid 图表"),
    Setting(.preview, "htmlGraphviz", "Graphviz diagrams", "Graphviz 图表"),
    Setting(.preview, "htmlDefaultDirectoryUrl", "Base folder for untitled files", "未保存文档的图片目录", .folder),
    Setting(.preview, "pdfPageNumbers", "Add page numbers to PDFs", "PDF 页码"),
    Setting(
        .preview, "pdfPageBreaks", "Start each level-one heading on a new PDF page", "PDF 一级标题另起一页", .toggle,
        "分页 page break"),
    Setting(.terminal, "terminal", "Command line", "命令行工具", .terminal, "macdown CLI 终端"),
    Setting(.updates, "checkUpdates", "Check for Updates…", "检查更新…", .updates, "版本 version"),
    Setting(.updates, "automaticUpdates", "Automatically check for updates", "自动检查更新", .automaticUpdates),
    Setting(.updates, "updateIncludesPreReleases", "Include pre-releases in updates", "检查更新时包含测试版"),
    Setting(.about, "about", "About MacDown+", "关于 MacDown+", .about, "版本 贡献者 官网 version contributors GitHub MIT"),
]

// Only portable display and editing options belong in a settings file.
@objc(MPSettings)
public final class MPSettings: NSObject {
    private static var themeKeys: [String] {
        ["light", "dark", "custom"].flatMap { v in (0...2).map { MPThemes.key($0, v) } }
    }
    static func portable(_ input: [String: Any]) throws -> [String: Any] {
        var result: [String: Any] = [:]
        let invalid = CocoaError(.fileReadCorruptFile)
        for (key, value) in input {
            if themeKeys.contains(key) {
                guard let name = value as? String, !name.contains("/"), !name.contains("\0") else { throw invalid }
            } else if let setting = catalog.first(where: { $0.id == key }) {
                switch setting.control {
                case .toggle:
                    guard let n = value as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else { throw invalid }
                case .choice(let options):
                    guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
                        let n = value as? Int, options.indices.contains(n)
                    else { throw invalid }
                case .number(let bounds):
                    guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
                        let n = value as? Double, Double(bounds.lowerBound)...Double(bounds.upperBound) ~= n
                    else { throw invalid }
                case .themes:
                    guard let mode = value as? String, ["light", "dark", "system", "custom"].contains(mode) else {
                        throw invalid
                    }
                case .font:
                    guard let dict = value as? [String: Any], let name = dict["name"] as? String,
                        let size = dict["size"] as? Double, (6...100).contains(size),
                        NSFont(name: name, size: size) != nil
                    else { throw invalid }
                case .folder, .terminal, .transfer, .updates, .automaticUpdates, .about: continue
                }
            } else {
                continue
            }
            result[key] = value
        }
        guard !result.isEmpty else { throw invalid }
        return result
    }

    @objc public static func exportData() throws -> Data {
        let defaults = UserDefaults.standard
        var values = defaults.dictionaryRepresentation()
        for setting in catalog {
            switch setting.control {
            case .toggle: values[setting.id] = defaults.bool(forKey: setting.id)
            case .choice: values[setting.id] = defaults.integer(forKey: setting.id)
            case .number: values[setting.id] = defaults.double(forKey: setting.id)
            default: break
            }
        }
        for variant in ["light", "dark", "custom"] {
            for i in 0...2 { values[MPThemes.key(i, variant)] = MPThemes.name(i, variant) }
        }
        let options = try portable(values)
        return try PropertyListSerialization.data(
            fromPropertyList: ["MacDown+": 1, "settings": options], format: .xml, options: 0)
    }

    @objc public static func importData(_ data: Data) throws {
        let root = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        guard root?["MacDown+"] as? Int == 1, let dictionary = root?["settings"] as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let checked = try portable(dictionary)
        for (key, value) in checked {
            if let previous = UserDefaults.standard.object(forKey: key) as? NSObject,
                previous.isEqual(value)
            {
                continue
            }
            UserDefaults.standard.set(value, forKey: key)
        }
        MPThemes.applyAppearance()
    }

    @objc public static func window(_ preferences: MPPreferences, terminal: NSViewController, directory: URL,
                                    updater: SPUStandardUpdaterController)
        -> NSWindowController
    {
        let root = SettingsView(preferences: preferences, terminal: terminal, directory: directory, updater: updater)
        let window = NSWindow(contentViewController: NSHostingController(rootView: root))
        window.title = localized("Settings", "设置")
        window.styleMask = [.titled, .closable, .resizable]
        window.collectionBehavior = [.fullScreenNone]
        window.tabbingMode = .disallowed
        window.setContentSize(NSSize(width: 830, height: 575))
        window.isReleasedWhenClosed = false
        window.center()
        return NSWindowController(window: window)
    }
}

private struct TerminalPane: NSViewControllerRepresentable {
    let controller: NSViewController
    func makeNSViewController(context: Context) -> NSViewController { controller }
    func updateNSViewController(_ controller: NSViewController, context: Context) {}
}

private struct SettingsView: View {
    let preferences: MPPreferences
    let terminal: NSViewController
    let directory: URL
    let updater: SPUStandardUpdaterController
    @State private var canCheck = false
    @State private var automaticChecks = false
    @State private var lastCheck: Date?
    @State private var page: Page = .general
    @State private var search = ""
    @State private var generation = 0
    @State private var variant = MPThemes.isDark ? "dark" : "light"
    private let defaults = UserDefaults.standard
    private var visible: [Setting] {
        catalog.filter { search.isEmpty ? $0.page == page : $0.terms.localizedCaseInsensitiveContains(search) }
    }
    private func binding<T>(_ key: String, _ fallback: T) -> Binding<T> {
        Binding(
            get: { defaults.object(forKey: key) as? T ?? fallback },
            set: { value in
                defaults.set(value, forKey: key)
                if key == "appearanceMode" { MPThemes.applyAppearance() }
                if key == "markdownManualRender", defaults.bool(forKey: key) {
                    defaults.set(false, forKey: "editorShowWordCount")
                }
            })
    }

    var body: some View {
        let _ = generation
        HStack(spacing: 0) {
            VStack(spacing: 8) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(localized("Search", "搜索设置"), text: $search).textFieldStyle(.plain)
                    if !search.isEmpty {
                        Button {
                            search = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }.buttonStyle(.plain)
                    }
                }.padding(7).background(.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 8)).padding(
                    .horizontal, 12)
                ScrollView {
                    VStack(spacing: 3) {
                        ForEach(Page.allCases) { item in
                            let selected = page == item && search.isEmpty
                            Button {
                                page = item
                                search = ""
                            } label: {
                                HStack(spacing: 9) {
                                    Image(systemName: item.icon).frame(width: 23, height: 23).foregroundStyle(
                                        .white
                                    )
                                    .background(
                                        [Color.gray, .blue, .orange, .indigo, .teal, .black, .green, .blue][item.rawValue],
                                        in: RoundedRectangle(cornerRadius: 6))
                                    Text(item.title).fontWeight(selected ? .medium : .regular).lineLimit(1)
                                    Spacer(minLength: 0)
                                }.padding(8).contentShape(Rectangle())
                                    .background(
                                        selected ? Color.accentColor.opacity(0.18) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 8))
                            }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }.padding(.horizontal, 10).padding(.vertical, 5)
                }
            }.padding(.top, 16).frame(width: 193).background(.regularMaterial)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(search.isEmpty ? page.title : localized("Search results", "搜索结果"))
                        .font(.title2.bold())
                    if visible.isEmpty {
                        Text(localized("No matching settings", "没有匹配的设置")).foregroundStyle(.secondary)
                    }
                    ForEach(Page.allCases) { section in
                        let rows = visible.filter { $0.page == section }
                        if !rows.isEmpty {
                            if !search.isEmpty { Text(section.title).font(.headline) }
                            VStack(spacing: 0) {
                                ForEach(rows) { setting in
                                    if setting.id != rows.first?.id { Divider() }
                                    row(setting).padding(.vertical, 11)
                                }
                            }.padding(.horizontal, 16)
                                .background(
                                    Color(nsColor: .controlBackgroundColor).opacity(0.68),
                                    in: RoundedRectangle(cornerRadius: 12)
                                )
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(.secondary.opacity(0.16)))
                        }
                    }
                }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
            }.id(search.isEmpty ? page.rawValue : -1)
        }.frame(minWidth: 750, minHeight: 495)
            .background(Color(nsColor: .windowBackgroundColor))
            .onReceive(
                NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification, object: defaults)
                    .receive(on: RunLoop.main)
            ) { _ in generation += 1 }
    }

    @ViewBuilder func row(_ s: Setting) -> some View {
        switch s.control {
        case .toggle:
            Toggle(isOn: binding(s.id, false)) {
                Text(s.label).frame(maxWidth: .infinity, alignment: .leading)
            }.toggleStyle(.switch).controlSize(.small)
                .disabled(
                    (s.id == "editorShowWordCount" && defaults.bool(forKey: "markdownManualRender"))
                        || (s.id == "foldFrontMatter" && !defaults.bool(forKey: "htmlDetectFrontMatter")))
        case .choice(let options):
            HStack {
                Text(s.label)
                Spacer()
                Picker(s.label, selection: binding(s.id, 0)) {
                    ForEach(options.indices, id: \.self) { i in Text(options[i]).tag(i) }
                }.labelsHidden().fixedSize()
            }
            if s.id == #keyPath(MPPreferences.pastedImageLocation) && preferences.pastedImageLocation == .cache {
                Text(localized("macOS may delete cached images. Use the document folder for files you want to keep.",
                               "系统可能清理缓存。需要长期保留的图片，请保存到文档目录。"))
                    .font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 6)
            }
        case .number(let range):
            let bounds = Double(range.lowerBound)...Double(range.upperBound)
            let number = Binding<Double>(
                get: { defaults.double(forKey: s.id) },
                set: { defaults.set(min(bounds.upperBound, max(bounds.lowerBound, $0)), forKey: s.id) }
            )
            HStack {
                Text(s.label)
                Spacer()
                TextField(s.label, value: number, format: .number).frame(width: 70).multilineTextAlignment(
                    .trailing
                )
                Stepper(s.label, value: number, in: bounds).labelsHidden()
            }
        case .font: fontPicker
        case .themes: themes
        case .updates:
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 4) {
                    Text("MacDown+ \(version)").fontWeight(.medium)
                    if let date = lastCheck {
                        Text(localized("Last checked ", "上次检查 ") + date.formatted(date: .abbreviated, time: .shortened))
                            .foregroundStyle(.secondary).font(.callout)
                    }
                }
                Spacer()
                Button(s.label) { updater.checkForUpdates(nil) }.disabled(!canCheck)
            }
            .onReceive(updater.updater.publisher(for: \.canCheckForUpdates)) { canCheck = $0 }
            .onReceive(updater.updater.publisher(for: \.lastUpdateCheckDate)) { lastCheck = $0 }
        case .automaticUpdates:
            Toggle(isOn: Binding(get: { automaticChecks }, set: { updater.updater.automaticallyChecksForUpdates = $0 })) {
                Text(s.label).frame(maxWidth: .infinity, alignment: .leading)
            }.toggleStyle(.switch).controlSize(.small)
                .onReceive(updater.updater.publisher(for: \.automaticallyChecksForUpdates)) { automaticChecks = $0 }
        case .about:
            VStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 104, height: 104)
                Text("MacDown+").font(.title.bold())
                Text(localized("Version ", "版本 ") + version).foregroundStyle(.secondary).textSelection(.enabled)
                Text(Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String ?? "")
                    .foregroundStyle(.secondary)
                HStack(spacing: 20) {
                    Link(localized("Website", "官网"), destination: URL(string: "https://macdown.holger.host/")!)
                    Link("GitHub", destination: URL(string: "https://github.com/HolgerZhang/macdown")!)
                    Link(localized("MIT License", "MIT 许可证"),
                         destination: URL(string: "https://github.com/HolgerZhang/macdown/blob/master/LICENSE/macdown.txt")!)
                }.padding(.vertical, 8)
                Button(localized("Contributors…", "贡献者…")) {
                    NSApp.sendAction(NSSelectorFromString("showAboutPanel:"), to: NSApp.delegate, from: nil)
                }
            }.frame(maxWidth: .infinity).padding(.vertical, 16)
        case .folder:
            HStack {
                Text(s.label)
                Spacer()
                Button(preferences.htmlDefaultDirectoryUrl?.lastPathComponent ?? localized("Choose…", "选择…")) {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    if panel.runModal() == .OK, let url = panel.url {
                        preferences.htmlDefaultDirectoryUrl = url as NSURL
                        generation += 1
                    }
                }
            }
        case .terminal:
            TerminalPane(controller: terminal).frame(height: 245)
            Text("macdown --export report.pdf report.md").font(.system(.body, design: .monospaced)).textSelection(
                .enabled)
        case .transfer:
            HStack {
                Text(s.label)
                Spacer()
                Button(localized("Import…", "导入…")) { transfer(false) }
                Button(localized("Export…", "导出…")) { transfer(true) }
            }
        }
    }

    private var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let name = info["MPDisplayVersion"] as? String ?? info["CFBundleShortVersionString"] as? String ?? ""
        return "\(name) (\(info["CFBundleVersion"] as? String ?? ""))"
    }

    func transfer(_ saving: Bool) {
        let panel: NSSavePanel = saving ? NSSavePanel() : NSOpenPanel()
        panel.allowedContentTypes = [.propertyList]
        if saving { panel.nameFieldStringValue = "MacDown+.plist" }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            if saving {
                try MPSettings.exportData().write(to: url, options: .atomic)
            } else {
                try MPSettings.importData(Data(contentsOf: url))
            }
        } catch { NSAlert(error: error).runModal() }
    }

    var fontPicker: some View {
        let font = preferences.editorBaseFont ?? .monospacedSystemFont(ofSize: 14, weight: .regular)
        let family = font.familyName ?? font.fontName
        func update(_ name: String, _ size: CGFloat) {
            if let value = NSFont(name: name, size: size)
                ?? NSFontManager.shared.font(withFamily: name, traits: [], weight: 5, size: size)
            {
                preferences.editorBaseFont = value
                generation += 1
            }
        }
        return HStack {
            Text("Aa 字").font(Font(font)).lineLimit(1).frame(maxWidth: 95, maxHeight: 34)
            Spacer()
            Picker(
                localized("Font", "字体"), selection: Binding(get: { family }, set: { update($0, font.pointSize) })
            ) {
                ForEach(NSFontManager.shared.availableFontFamilies, id: \.self) { Text($0).tag($0) }
            }.labelsHidden().frame(width: 210)
            Stepper(
                "\(Int(font.pointSize)) pt",
                value: Binding(get: { Int(font.pointSize) }, set: { update(font.fontName, CGFloat($0)) }),
                in: 6...100)
        }
    }

    func names(_ index: Int) -> [String] {
        if index == 2 { return MPThemes.highlightingNames() }
        let url = directory.appendingPathComponent(index == 0 ? "Themes" : "Styles")
        let items =
            (try? FileManager.default.contentsOfDirectory(
                at: url, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        return items.filter { $0.pathExtension == (index == 0 ? "style" : "css") }
            .map { $0.deletingPathExtension().lastPathComponent }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    var themes: some View {
        let current = MPThemes.mode
        let active = current == "custom" ? "custom" : variant
        let scheme = binding("appearanceMode", "custom")
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                ForEach(["system", "light", "dark", "custom"], id: \.self) { mode in
                    Button {
                        scheme.wrappedValue = mode
                        variant = MPThemes.isDark ? "dark" : "light"
                    } label: {
                        VStack(spacing: 7) {
                            HStack(spacing: 0) {
                                if mode == "custom" {
                                    Image(systemName: "slider.horizontal.3").font(.title2)
                                        .frame(maxWidth: .infinity).frame(height: 63).background(
                                            .secondary.opacity(0.1))
                                } else {
                                    ForEach(0..<2, id: \.self) { i in
                                        windowSample(
                                            dark: mode == "dark" || (mode == "system" && i == 1), editor: i == 0)
                                    }
                                }
                            }.clipShape(RoundedRectangle(cornerRadius: 7))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7).stroke(
                                        current == mode ? Color.accentColor : Color.secondary.opacity(0.3),
                                        lineWidth: current == mode ? 3 : 1))
                            Text(
                                mode == "system"
                                    ? localized("System", "跟随系统")
                                    : mode == "light"
                                        ? localized("Light", "浅色")
                                        : mode == "dark" ? localized("Dark", "深色") : localized("Custom", "自定义"))
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }.padding(.top, 6)
            Divider()
            if current != "custom" {
                HStack {
                    Text(localized("Theme set", "配色方案"))
                    Spacer()
                    Picker(localized("Theme set", "配色方案"), selection: $variant) {
                        Text(localized("Light", "浅色")).tag("light")
                        Text(localized("Dark", "深色")).tag("dark")
                    }.labelsHidden().pickerStyle(.segmented).frame(width: 215)
                }
            }
            ForEach(0..<3, id: \.self) { i in
                let title = [
                    localized("Editor theme", "编辑器主题"), localized("Preview CSS", "预览样式"),
                    localized("Code highlighting", "代码高亮"),
                ][i]
                let name = MPThemes.name(i, active)
                HStack {
                    Text(title)
                    Spacer()
                    Picker(title, selection: binding(MPThemes.key(i, active), name)) {
                        Text(i == 2 ? localized("Default", "默认") : localized("None", "无")).tag("")
                        ForEach(names(i), id: \.self) { Text($0).tag($0) }
                    }.labelsHidden().frame(width: 215, alignment: .trailing)
                }
            }
            HStack {
                Button(localized("Theme files", "主题文件")) {
                    NSWorkspace.shared.open(directory.appendingPathComponent("Themes"))
                }
                Button(localized("Style files", "样式文件")) {
                    NSWorkspace.shared.open(directory.appendingPathComponent("Styles"))
                }
            }
            ThemeSample(
                editor: MPThemes.name(0, active), css: MPThemes.name(1, active), code: MPThemes.name(2, active))
        }
    }
    func windowSample(dark: Bool, editor: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 3) {
                if editor {
                    ForEach([Color.red, .orange, .green], id: \.self) {
                        Circle().fill($0).frame(width: 5, height: 5)
                    }
                }
                Spacer()
            }.frame(height: 10)
            ForEach(0..<4, id: \.self) { line in
                Capsule().fill(line == 0 || line == 2 && editor ? Color.accentColor : Color.gray.opacity(0.65))
                    .frame(width: [34, 47, 38, 25][line], height: line == 0 ? 6 : 3)
            }
        }.padding(9).frame(maxWidth: .infinity)
            .background(dark ? Color(white: editor ? 0.13 : 0.19) : Color(white: editor ? 0.94 : 1))
    }
}
