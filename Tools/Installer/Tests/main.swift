import Foundation

private let files = FileManager.default

private func check(_ condition: Bool, _ name: String) throws {
    guard condition else { throw InstallError("FAIL " + name) }
    print("PASS", name)
}

private func expectRejection(_ name: String, _ run: () throws -> Void) throws {
    do { try run() }
    catch is InstallError { print("PASS", name); return }
    throw InstallError("FAIL " + name)
}

private func exercise(_ source: URL) throws {
    let team = try signingTeam(source)
    let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try files.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: root) }
    let folder = root.appendingPathComponent("Applications", isDirectory: true)
    let old = folder.appendingPathComponent("MacDown.app", isDirectory: true)
    let new = folder.appendingPathComponent("MacDown+.app", isDirectory: true)
    let link = root.appendingPathComponent("macdown")
    let unrelated = root.appendingPathComponent("unrelated")
    let other = root.appendingPathComponent("other")
    let cli = old.appendingPathComponent(Installation.command)
    func plan(_ commands: [URL] = []) throws -> Installation {
        try Installation(source: source, team: team, folder: folder, commands: commands)
    }
    func target(_ url: URL) throws -> String {
        try files.destinationOfSymbolicLink(atPath: url.path)
    }
    // 旧应用只需可识别的包信息。新应用使用真实的发行签名和嵌套组件。
    func legacy(_ identifier: String = Installation.identifier, build: String = "1111.9") throws {
        let binary = old.appendingPathComponent("Contents/MacOS/MacDown")
        try files.createDirectory(at: binary.deletingLastPathComponent(), withIntermediateDirectories: true)
        try files.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: binary)
        let info = ["CFBundleIdentifier": identifier, "CFBundlePackageType": "APPL",
                    "CFBundleExecutable": "MacDown", "CFBundleVersion": build]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: old.appendingPathComponent("Contents/Info.plist"))
    }

    try expectRejection("wrong signing team") {
        _ = try Installation(source: source, team: "other", folder: folder, commands: [])
    }
    let fresh = try plan()
    try check(!files.fileExists(atPath: folder.path), "no writes before approval")
    try check(try fresh.install(keepBoth: false) == new, "fresh install")
    try check(try signingTeam(new) == team, "installed signature")
    let existing = try plan()
    try check(existing.previous == new, "existing MacDown+")
    let duplicate = try existing.install(keepBoth: true)
    try check(duplicate.lastPathComponent == "MacDown+ 2.app", "keep same-name app")
    try check(try signingTeam(new) == team && signingTeam(duplicate) == team, "both copies signed")
    let third = try existing.install(keepBoth: true)
    try check(third.lastPathComponent == "MacDown+ 3.app", "avoid occupied name")
    try files.removeItem(at: duplicate)
    try files.removeItem(at: third)
    try check(try existing.install(keepBoth: false) == new, "replace MacDown+ in place")
    try files.removeItem(at: new)

    try "keep".write(toFile: old.path, atomically: true, encoding: .utf8)
    try expectRejection("unrelated file") { _ = try plan() }
    try check(try String(contentsOfFile: old.path, encoding: .utf8) == "keep", "file preserved")
    try files.removeItem(at: old)
    try files.createSymbolicLink(at: old, withDestinationURL: other)
    try expectRejection("dangling symlink") { _ = try plan() }
    try files.removeItem(at: old)
    try legacy("example.other")
    try expectRejection("different bundle identifier") { _ = try plan() }
    try files.removeItem(at: old)
    try legacy(build: "99999999")
    try expectRejection("newer installed build") { _ = try plan() }
    try files.removeItem(at: old)

    try legacy()
    try check(try Installation.folder(in: [root, folder]) == folder, "prefer existing app")
    try files.createSymbolicLink(at: link, withDestinationURL: cli)
    try files.createSymbolicLink(at: unrelated, withDestinationURL: other)
    let changed = try plan([link])
    try files.removeItem(at: link)
    try files.createSymbolicLink(at: link, withDestinationURL: other)
    try expectRejection("link changed after confirmation") { _ = try changed.install(keepBoth: false) }
    try check(try target(link) == other.path, "changed link preserved")
    try files.removeItem(at: link)
    try files.createSymbolicLink(atPath: link.path, withDestinationPath: "Applications/MacDown.app/" + Installation.command)

    // 重复传入同一链接。第一次改完后，第二次检查会发现目标已变，触发真实回滚。
    let rollback = try plan([link, link])
    try check(rollback.links.count == 2, "relative link detected")
    try expectRejection("failure during link migration") { _ = try rollback.install(keepBoth: false) }
    try check(files.fileExists(atPath: old.path) && !files.fileExists(atPath: new.path), "original restored")
    try check(try target(link) == "Applications/MacDown.app/" + Installation.command, "relative link restored")

    let upgrade = try plan([link, unrelated])
    try check(upgrade.links == [link], "only owned link selected")
    let kept = try upgrade.install(keepBoth: true)
    try check(kept == new && files.fileExists(atPath: old.path), "keep legacy and install MacDown+")
    try check(try target(link) == "Applications/MacDown.app/" + Installation.command, "keep legacy link")
    let both = try plan([link])
    try check(both.previous == new && both.links.isEmpty, "target only MacDown+ on next upgrade")
    _ = try both.install(keepBoth: false)
    try check(files.fileExists(atPath: old.path), "legacy app retained on next upgrade")
    try files.removeItem(at: new)
    let installed = try upgrade.install(keepBoth: false)
    try check(installed == new && !files.fileExists(atPath: old.path), "replace legacy app")
    try check(try files.contentsOfDirectory(atPath: folder.path) == ["MacDown+.app"], "staging removed")
    try check(try target(link) == new.appendingPathComponent(Installation.command).path, "link migrated")
    try check(try target(unrelated) == other.path, "unrelated link preserved")
    try check(try signingTeam(new) == team, "migrated signature")
    try Data("changed".utf8).write(to: new.appendingPathComponent("Contents/Resources/AppIcon.icns"))
    try expectRejection("altered signed resource") { _ = try signingTeam(new) }
}

do {
    guard CommandLine.arguments.count == 2 else { throw InstallError("Usage: installer-test MacDown+.app") }
    try exercise(URL(fileURLWithPath: CommandLine.arguments[1]))
} catch {
    print(error.localizedDescription)
    exit(1)
}
