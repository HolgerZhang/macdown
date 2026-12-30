import AppKit
import Security

struct InstallError: LocalizedError {
    let errorDescription: String?

    init(_ key: String, _ path: String = "") {
        errorDescription = String(format: NSLocalizedString(key, comment: ""), path)
    }
}

private let files = FileManager.default

// 验证嵌入的副本和实际写入的副本，签名团队必须与安装程序相同。
func signingTeam(_ url: URL) throws -> String {
    var code: SecStaticCode?
    var info: CFDictionary?
    let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures |
        kSecCSCheckNestedCode | kSecCSStrictValidate)
    guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess,
          let code = code,
          SecStaticCodeCheckValidity(code, flags, nil) == errSecSuccess,
          SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation),
                                        &info) == errSecSuccess,
          let team = (info as NSDictionary?)?[kSecCodeInfoTeamIdentifier] as? String else {
        throw InstallError("signature", url.path)
    }
    return team
}

struct Installation {
    static let identifier = "com.uranusjr.macdown"
    static let names = ["MacDown+.app", "MacDown.app"]
    static let command = "Contents/SharedSupport/bin/macdown"

    let source: URL
    let destination: URL
    let previous: URL?
    let installedName: String?
    let links: [URL]
    let version: String
    private let team: String

    var isRunning: Bool {
        guard let path = previous?.resolvingSymlinksInPath().path else { return false }
        return NSRunningApplication.runningApplications(withBundleIdentifier: Self.identifier)
            .contains { app in
                guard let url = app.bundleURL else { return false }
                return path == url.resolvingSymlinksInPath().path
            }
    }

    static func folder(in candidates: [URL]) throws -> URL {
        for folder in candidates {
            if names.contains(where: { exists(folder.appendingPathComponent($0)) }) {
                return folder
            }
        }
        guard let folder = candidates.first(where: { files.isWritableFile(atPath: $0.path) })
                ?? candidates.last else { throw InstallError("folder") }
        return folder
    }

    private static func exists(_ url: URL) -> Bool {
        // 同时识别悬空符号链接，避免把它当成空位置。
        (try? files.attributesOfItem(atPath: url.path)) != nil
    }

    private static func info(_ url: URL) throws -> [String: Any] {
        let plist = url.appendingPathComponent("Contents/Info.plist")
        guard (try files.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType)
                == .typeDirectory,
              let data = try? Data(contentsOf: plist),
              let dict = try? PropertyListSerialization.propertyList(from: data,
                options: [], format: nil) as? [String: Any],
              dict["CFBundleIdentifier"] as? String == identifier,
              dict["CFBundlePackageType"] as? String == "APPL",
              let executable = dict["CFBundleExecutable"] as? String,
              ["MacDown", "MacDown+"].contains(executable),
              files.isExecutableFile(atPath: url.appendingPathComponent("Contents/MacOS/" + executable).path)
        else { throw InstallError("conflict", url.path) }
        return dict
    }

    private static func points(_ link: URL, to command: URL) -> Bool {
        guard let target = try? files.destinationOfSymbolicLink(atPath: link.path) else { return false }
        let url = URL(fileURLWithPath: target, relativeTo: link.deletingLastPathComponent())
        return url.standardizedFileURL.path == command.standardizedFileURL.path
    }

    init(source: URL, team: String, folder: URL, commands: [URL]) throws {
        self.source = source
        self.team = team
        destination = folder.appendingPathComponent(Self.names[0], isDirectory: true)
        let info = try Self.info(source)
        guard try signingTeam(source) == team, let build = info["CFBundleVersion"] as? String,
              let display = info["MPDisplayVersion"] as? String else {
            throw InstallError("signature", source.path)
        }
        version = "\(display) (\(build))"
        // 两版并存时，升级 MacDown+ 不动用户选择保留的 MacDown。
        previous = Self.names.map { folder.appendingPathComponent($0, isDirectory: true) }
            .first(where: Self.exists)
        if let old = previous {
            let oldInfo = try Self.info(old)
            let name = old.deletingPathExtension().lastPathComponent
            let oldVersion = oldInfo["MPDisplayVersion"] ?? oldInfo["CFBundleShortVersionString"]
            installedName = [name, oldVersion as? String].compactMap { $0 }.joined(separator: " ")
            if let number = oldInfo["CFBundleVersion"] as? String,
               number.compare(build, options: .numeric) == .orderedDescending {
                throw InstallError("newer", old.path)
            }
        } else { installedName = nil }
        let legacy = folder.appendingPathComponent(Self.names[1], isDirectory: true)
        links = previous == legacy
            ? commands.filter { Self.points($0, to: legacy.appendingPathComponent(Self.command)) }
            : []
    }

    // 保留两者时优先使用新名称。遇到同名应用，沿用访达的编号方式。
    private func availableDestination() -> URL {
        var candidate = destination
        var number = 2
        while Self.exists(candidate) {
            candidate = destination.deletingLastPathComponent()
                .appendingPathComponent("MacDown+ \(number).app", isDirectory: true)
            number += 1
        }
        return candidate
    }

    // 在同一卷暂存并验证新应用。替换失败时逆序还原已完成的移动。
    func install(keepBoth: Bool) throws -> URL {
        let folder = destination.deletingLastPathComponent()
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let staging = folder.appendingPathComponent(".MacDown-" + UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: staging, withIntermediateDirectories: false,
                                  attributes: [.posixPermissions: 0o700])
        var removeStaging = true
        defer { if removeStaging { try? files.removeItem(at: staging) } }
        let staged = staging.appendingPathComponent(destination.lastPathComponent, isDirectory: true)
        try files.copyItem(at: source, to: staged)
        let current = try Installation(source: staged, team: team, folder: folder, commands: links)
        guard current.previous == previous, current.installedName == installedName,
              current.version == version else {
            throw InstallError("changed", folder.path)
        }
        if keepBoth || previous == nil {
            let url = keepBoth ? availableDestination() : destination
            try files.moveItem(at: staged, to: url)
            return url
        }
        guard current.links == links, let old = previous else { throw InstallError("changed", folder.path) }
        if isRunning { throw InstallError("running") }

        var moves: [(URL, URL)] = []
        func move(_ from: URL, _ to: URL) throws {
            try files.moveItem(at: from, to: to)
            moves.append((from, to))
        }
        do {
            try move(old, staging.appendingPathComponent("Previous.app", isDirectory: true))
            try move(staged, destination)
            let command = destination.appendingPathComponent(Self.command)
            for (i, link) in links.enumerated() {
                guard Self.points(link, to: old.appendingPathComponent(Self.command)) else {
                    throw InstallError("changed", link.path)
                }
                let replacement = staging.appendingPathComponent("command-\(i)")
                try files.createSymbolicLink(at: replacement, withDestinationURL: command)
                try move(link, staging.appendingPathComponent("original-\(i)"))
                try move(replacement, link)
            }
        } catch {
            for (from, to) in moves.reversed() {
                do { try files.moveItem(at: to, to: from) }
                catch { removeStaging = false }
            }
            if !removeStaging { throw InstallError("restore", staging.path) }
            throw error
        }
        return destination
    }
}
