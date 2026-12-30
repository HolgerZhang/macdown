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
        if key == "cancel" { button.keyEquivalent = "\u{1b}" }
    }
    return alert.runModal()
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
        backups: home.appendingPathComponent("Library/Application Support/MacDown/Backups"),
        commands: ["/opt/homebrew/bin/macdown", "/usr/local/bin/macdown"].map { URL(fileURLWithPath: $0) })
    while plan.isRunning {
        guard ask(message("quit"), message("running"), ["retry", "cancel"]) == .alertFirstButtonReturn
        else { return }
    }
    var text = message("location", plan.destination.path)
    if !plan.previous.isEmpty {
        text += "\n\n" + message("migrate", plan.previous.map(\.lastPathComponent).joined(separator: ", "))
    }
    if !plan.links.isEmpty {
        text += "\n\n" + message("links", plan.links.map(\.path).joined(separator: "\n"))
    }
    guard ask(message("installTitle", plan.version), text, ["install", "cancel"]) == .alertFirstButtonReturn
    else { return }
    let backup = try plan.install()
    let result = ask(message("complete"), backup.map { message("backup", $0.path) }
        ?? plan.destination.path, backup == nil ? ["open", "done"] : ["open", "show", "done"])
    if result == .alertFirstButtonReturn {
        NSWorkspace.shared.open(plan.destination)
    } else if result == .alertSecondButtonReturn, let backup = backup {
        NSWorkspace.shared.open(backup)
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
