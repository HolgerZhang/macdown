import AppKit
import SwiftUI
import WebKit

func localized(_ en: String, _ zh: String) -> String {
    Bundle.main.preferredLocalizations.first?.hasPrefix("zh") == true ? zh : en
}

@objc(MPThemes)
public final class MPThemes: NSObject {
    static let defaults = UserDefaults.standard
    static let keys = ["editorStyleName", "htmlStyleName", "htmlHighlightingThemeName"]
    static let light = ["Mou Paper+", "GitHub2", "One-Light"]
    static let dark = ["Tomorrow+", "Clearness Dark", "One-Dark"]

    // Existing custom combinations remain intact until the user chooses an appearance.
    static var mode: String { defaults.string(forKey: "appearanceMode") ?? "custom" }
    @objc public static var followsPalette: Bool { mode != "custom" }
    @objc public static var isDark: Bool {
        if mode == "dark" || mode == "light" { return mode == "dark" }
        return NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    static func key(_ index: Int, _ variant: String) -> String {
        variant == "custom" ? keys[index] : variant + "." + keys[index]
    }

    static func name(_ index: Int, _ variant: String) -> String {
        let fallback = variant == "custom" ? "" : (variant == "dark" ? dark : light)[index]
        let value = defaults.string(forKey: key(index, variant)) ?? fallback
        if index != 2 { return value }
        if value.lowercased() == "min" { return "" }
        return value.lowercased().hasSuffix(".min") ? String(value.dropLast(4)) : value
    }

    @objc public static func current(_ index: Int) -> String {
        name(index, followsPalette ? (isDark ? "dark" : "light") : "custom")
    }

    @objc public static func applyAppearance() {
        let look: NSAppearance? =
            mode == "light" ? NSAppearance(named: .aqua) : mode == "dark" ? NSAppearance(named: .darkAqua) : nil
        if NSApp.appearance?.name != look?.name { NSApp.appearance = look }
    }

    @objc public static func highlightingNames() -> [String] {
        let urls = Bundle.main.urls(forResourcesWithExtension: "css", subdirectory: "Prism/themes") ?? []
        return urls.compactMap { url -> String? in
            let file = url.deletingPathExtension().lastPathComponent
            guard file.hasPrefix("prism-"), !file.hasSuffix(".min") else { return nil }
            return String(file.dropFirst(6)).capitalized
        }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

// Render the selected palette independently, even when the other palette is active.
private struct EditorSample: NSViewRepresentable {
    let theme: String

    func makeNSView(context: Context) -> NSTextView {
        let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 220, height: 130))
        text.textContainerInset = NSSize(width: 8, height: 10)
        text.isVerticallyResizable = false
        text.isEditable = false
        text.isSelectable = false
        text.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        text.string = "# MacDown+\n\n**Markdown**\n\n    let n = 42"
        let highlighter = HGMarkdownHighlighter(textView: text)
        highlighter?.readClearTextStylesFromTextView()
        if !theme.isEmpty {
            highlighter?.applyStyles(
                fromStylesheet: MPReadFileOfPath(MPThemePathForName(theme)),
                withErrorHandler: { _ in })
        }
        highlighter?.activate()
        context.coordinator.highlighter = highlighter
        return text
    }

    class Coordinator { var highlighter: HGMarkdownHighlighter? }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func updateNSView(_ view: NSTextView, context: Context) {}
    static func dismantleNSView(_ view: NSTextView, coordinator: Coordinator) {
        coordinator.highlighter?.deactivate()
    }
}

private struct PreviewSample: NSViewRepresentable {
    let css: String
    let code: String
    class Coordinator { var loaded: [String] = [] }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.websiteDataStore = .nonPersistent()
        return WKWebView(frame: .zero, configuration: config)
    }

    func updateNSView(_ web: WKWebView, context: Context) {
        guard context.coordinator.loaded != [css, code] else { return }
        context.coordinator.loaded = [css, code]
        // Keep user CSS in a stylesheet and disable external subresources.
        var urls: [URL] = []
        if !css.isEmpty { urls.append(URL(fileURLWithPath: MPStylePathForName(css))) }
        urls.append(MPHighlightingThemeURLForName(code))
        let sheets = urls.compactMap { try? Data(contentsOf: $0).base64EncodedString() }
            .map { "<link rel='stylesheet' href='data:text/css;base64," + $0 + "'>" }.joined()
        let sample = """
            <!doctype html><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src data: 'unsafe-inline'">
            \(sheets)
            <style>body{padding:10px 14px;margin:0;font-size:13px} h1{margin:0 0 6px;font-size:18px}
            pre[class*="language-"]{margin:8px 0;padding:6px;font-size:12px}</style>
            <h1>MacDown+</h1><strong>Markdown</strong>
            <pre class="language-swift"><code class="language-swift"><span class="token keyword">let</span> n = <span class="token number">42</span></code></pre>
            """
        web.loadHTMLString(sample, baseURL: nil)
    }
}

struct ThemeSample: View {
    let editor: String
    let css: String
    let code: String
    var body: some View {
        HStack(spacing: 0) {
            EditorSample(theme: editor).id(editor).frame(maxWidth: .infinity)
            Divider()
            PreviewSample(css: css, code: code).frame(
                maxWidth: .infinity)
        }.frame(height: 130).allowsHitTesting(false)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.secondary.opacity(0.2)))
    }
}
