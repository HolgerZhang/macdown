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
    let backups: URL
    let previous: [URL]
    let links: [URL]
    let version: String
    private let team: String

    var isRunning: Bool {
        let paths = Set(previous.map { $0.resolvingSymlinksInPath().path })
        return NSRunningApplication.runningApplications(withBundleIdentifier: Self.identifier)
            .contains { app in
                guard let url = app.bundleURL else { return false }
                return paths.contains(url.resolvingSymlinksInPath().path)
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

    init(source: URL, team: String, folder: URL, backups: URL, commands: [URL]) throws {
        self.source = source
        self.team = team
        self.backups = backups
        destination = folder.appendingPathComponent(Self.names[0], isDirectory: true)
        let info = try Self.info(source)
        guard try signingTeam(source) == team, let build = info["CFBundleVersion"] as? String,
              let display = info["MPDisplayVersion"] as? String else {
            throw InstallError("signature", source.path)
        }
        version = "\(display) (\(build))"
        previous = Self.names.map { folder.appendingPathComponent($0, isDirectory: true) }
            .filter(Self.exists)
        for old in previous {
            let oldInfo = try Self.info(old)
            if let number = oldInfo["CFBundleVersion"] as? String,
               number.compare(build, options: .numeric) == .orderedDescending {
                throw InstallError("newer", old.path)
            }
        }
        let legacy = folder.appendingPathComponent(Self.names[1], isDirectory: true)
        links = previous.contains(legacy)
            ? commands.filter { Self.points($0, to: legacy.appendingPathComponent(Self.command)) }
            : []
    }

    // 同一卷内先复制并核验，随后才移动旧包。保留原包，回退时不覆盖新出现的文件。
    func install() throws -> URL? {
        let folder = destination.deletingLastPathComponent()
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let staging = folder.appendingPathComponent(".MacDown-" + UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: staging) }
        let staged = staging.appendingPathComponent(destination.lastPathComponent, isDirectory: true)
        try files.copyItem(at: source, to: staged)
        let current = try Installation(source: staged, team: team, folder: folder,
                                       backups: backups, commands: links)
        guard current.previous == previous, current.links == links, current.version == version else {
            throw InstallError("changed", folder.path)
        }
        if isRunning { throw InstallError("running") }

        let timestamp = DateFormatter()
        timestamp.locale = Locale(identifier: "en_US_POSIX")
        timestamp.dateFormat = "yyyy-MM-dd HH.mm.ss.SSS"
        let backup = backups.appendingPathComponent(timestamp.string(from: Date()), isDirectory: true)
        if !previous.isEmpty {
            try files.createDirectory(at: backups, withIntermediateDirectories: true)
            try files.createDirectory(at: backup, withIntermediateDirectories: false)
        }
        var moves: [(URL, URL)] = []
        func move(_ from: URL, _ to: URL) throws {
            try files.moveItem(at: from, to: to)
            moves.append((from, to))
        }
        do {
            for old in previous {
                try move(old, backup.appendingPathComponent(old.lastPathComponent, isDirectory: true))
            }
            try move(staged, destination)
            let command = destination.appendingPathComponent(Self.command)
            for (i, link) in links.enumerated() {
                let original = folder.appendingPathComponent(Self.names[1])
                    .appendingPathComponent(Self.command)
                guard Self.points(link, to: original) else { throw InstallError("changed", link.path) }
                let replacement = staging.appendingPathComponent("command-\(i)")
                try files.createSymbolicLink(at: replacement, withDestinationURL: command)
                try move(link, backup.appendingPathComponent("command-\(i)"))
                try move(replacement, link)
            }
        } catch {
            var restored = true
            for (from, to) in moves.reversed() {
                do { try files.moveItem(at: to, to: from) }
                catch { restored = false }
            }
            if !restored { throw InstallError("restore", backup.path) }
            throw error
        }
        return previous.isEmpty ? nil : backup
    }
}
