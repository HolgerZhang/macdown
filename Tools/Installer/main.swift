import AppKit

private func message(_ key: String, _ value: String = "") -> String {
    String(format: NSLocalizedString(key, comment: ""), value)
}

@discardableResult
private func ask(_ title: String, _ text: String, _ buttons: [String]) -> NSApplication.ModalResponse {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = text
    for key in buttons {
        let button = alert.addButton(withTitle: message(key))
        if key == "Cancel" { button.keyEquivalent = "\u{1b}" }
    }
    return alert.runModal()
}

private final class InstallPanel: NSPanel {
    init(plan: Installation) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 480, height: 260),
                   styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        title = message("Install MacDown+")
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        let content = contentView!
        let width: CGFloat = 432

        func label(_ text: String, size: CGFloat, weight: NSFont.Weight = .regular) -> NSTextField {
            let field = NSTextField(wrappingLabelWithString: text)
            field.font = .systemFont(ofSize: size, weight: weight)
            field.preferredMaxLayoutWidth = width
            return field
        }
        func column(_ items: [NSView], spacing: CGFloat) -> NSStackView {
            let stack = NSStackView(views: items)
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = spacing
            return stack
        }

        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.widthAnchor.constraint(equalToConstant: 64).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 64).isActive = true
        #if arch(arm64)
        let edition = message("Apple silicon")
        #else
        let edition = message("Intel")
        #endif
        let version = label(plan.version + "  ·  " + edition, size: 13)
        version.textColor = .secondaryLabelColor
        let header = NSStackView(views: [icon, column([label(title, size: 21, weight: .bold), version], spacing: 4)])
        header.spacing = 12
        let line = NSBox()
        line.boxType = .separator
        line.widthAnchor.constraint(equalToConstant: width).isActive = true

        let actions = NSStackView()
        actions.orientation = .horizontal
        actions.widthAnchor.constraint(equalToConstant: width).isActive = true
        actions.spacing = 10
        func add(_ key: String, _ response: NSApplication.ModalResponse, shortcut: String = "") {
            let button = NSButton(title: message(key), target: self, action: #selector(choose(_:)))
            button.tag = response.rawValue
            button.keyEquivalent = shortcut
            button.bezelStyle = .rounded
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 82).isActive = true
            actions.addArrangedSubview(button)
        }
        add("Cancel", .cancel, shortcut: "\u{1b}")
        actions.addArrangedSubview(NSView())
        let details: NSView
        if let installed = plan.installedName {
            let current = label(message("%@ is already installed.", installed), size: 14, weight: .semibold)
            let body = label(message("Choose Replace to upgrade and keep your settings and themes.\nChoose Keep Both to use either version with the same settings."), size: 13)
            details = column([current, body], spacing: 7)
            add("Keep Both", .alertSecondButtonReturn)
            add("Replace", .alertFirstButtonReturn, shortcut: "\r")
        } else {
            details = label(message("MacDown+ will be installed in your Applications folder."), size: 14)
            add("Install", .alertFirstButtonReturn, shortcut: "\r")
        }
        let stack = column([header, line, details, actions], spacing: 18)
        stack.setCustomSpacing(24, after: details)
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        setContentSize(NSSize(width: width + 48, height: stack.fittingSize.height + 48))
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 24),
            stack.widthAnchor.constraint(equalToConstant: width)
        ])
        center()
    }

    @objc private func choose(_ sender: NSButton) {
        NSApp.stopModal(withCode: .init(rawValue: sender.tag))
    }
}

private func runInstaller() throws {
    let files = FileManager.default
    let home = files.homeDirectoryForCurrentUser
    let folder = try Installation.folder(in: [URL(fileURLWithPath: "/Applications"),
                                               home.appendingPathComponent("Applications")])
    let bundle = Bundle.main.bundleURL
    let plan = try Installation(
        source: bundle.appendingPathComponent("Contents/Helpers/MacDown+.app"),
        team: signingTeam(bundle), folder: folder,
        commands: ["/opt/homebrew/bin/macdown", "/usr/local/bin/macdown"].map { URL(fileURLWithPath: $0) })
    let panel = InstallPanel(plan: plan)
    let choice = NSApp.runModal(for: panel)
    panel.orderOut(nil)
    guard choice == .alertFirstButtonReturn || choice == .alertSecondButtonReturn else { return }
    let keepBoth = choice == .alertSecondButtonReturn
    while !keepBoth && plan.isRunning {
        guard ask(message("quit"), message("running"), ["retry", "Cancel"]) == .alertFirstButtonReturn
        else { return }
    }
    let installed = try plan.install(keepBoth: keepBoth)
    if plan.isRunning || !NSWorkspace.shared.open(installed) {
        NSWorkspace.shared.activateFileViewerSelecting([installed])
    }
}

let application = NSApplication.shared
application.setActivationPolicy(.regular)
DispatchQueue.main.async {
    if #available(macOS 14, *) { application.activate() }
    else { application.activate(ignoringOtherApps: true) }
    do { try runInstaller() }
    catch { ask(message("failed"), error.localizedDescription, ["done"]) }
    application.terminate(nil)
}
application.run()
