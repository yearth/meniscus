import Foundation
import MeniscusCore

/// Manages safe installation / removal of Meniscus entries inside `~/.codex/hooks.json`.
/// Never overwrites unrelated hooks; creates `hooks.json.meniscus-backup` before first edit.
@MainActor
final class CodexHookManager {
    enum Status: Equatable {
        case notDetected
        case notInstalled
        case installed
        case invalidJSON
    }

    private static let marker = "meniscus-notify"
    private let codexDir: URL

    init() {
        if let env = ProcessInfo.processInfo.environment["CODEX_HOME"], !env.isEmpty {
            self.codexDir = URL(fileURLWithPath: env, isDirectory: true)
        } else {
            self.codexDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex", isDirectory: true)
        }
    }

    var hooksFileURL: URL {
        codexDir.appendingPathComponent("hooks.json")
    }

    var cliBinaryPath: String {
        let bundleDir = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/meniscus-notify")
        if FileManager.default.isExecutableFile(atPath: bundleDir.path) {
            return bundleDir.path
        }
        let sibling = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().appendingPathComponent("meniscus-notify")
        if FileManager.default.isExecutableFile(atPath: sibling.path) {
            return sibling.path
        }
        return "meniscus-notify"
    }

    func checkStatus() -> Status {
        let fm = FileManager.default
        guard fm.fileExists(atPath: codexDir.path) else { return .notDetected }
        guard fm.fileExists(atPath: hooksFileURL.path) else { return .notInstalled }

        guard let data = try? Data(contentsOf: hooksFileURL),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return .invalidJSON
        }

        if containsMeniscusHook(in: raw) {
            return .installed
        }
        return .notInstalled
    }

    func install() throws {
        let fm = FileManager.default
        try fm.createDirectory(at: codexDir, withIntermediateDirectories: true)

        var root: [String: Any] = [:]
        if fm.fileExists(atPath: hooksFileURL.path) {
            let data = try Data(contentsOf: hooksFileURL)
            guard let parsed = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw NSError(domain: "Meniscus.Codex", code: 1, userInfo: [NSLocalizedDescriptionKey: "hooks.json 不是合法的 JSON 对象，已放弃修改。"])
            }
            root = parsed

            let backup = codexDir.appendingPathComponent("hooks.json.meniscus-backup")
            if !fm.fileExists(atPath: backup.path) {
                try? data.write(to: backup, options: .atomic)
            }
        }

        // Remove stale Meniscus entries first so re-installing updates paths cleanly
        root = removingMeniscusHooks(from: root)

        var hooks = root["hooks"] as? [String: Any] ?? [:]
        let command = "\"\(cliBinaryPath)\" hook codex"

        let registrations: [(event: String, matcher: String?)] = [
            ("Stop", nil),
            ("PermissionRequest", nil),
            ("PreToolUse", "request_user_input")
        ]

        for reg in registrations {
            var groups = hooks[reg.event] as? [[String: Any]] ?? []
            var group: [String: Any] = [
                "hooks": [
                    [
                        "type": "command",
                        "command": command,
                        "timeout": 5
                    ]
                ]
            ]
            if let matcher = reg.matcher {
                group["matcher"] = matcher
            }
            groups.append(group)
            hooks[reg.event] = groups
        }

        root["hooks"] = hooks
        let encoded = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        try encoded.write(to: hooksFileURL, options: .atomic)
    }

    func uninstall() throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: hooksFileURL.path) else { return }
        let data = try Data(contentsOf: hooksFileURL)
        guard let parsed = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        let cleaned = removingMeniscusHooks(from: parsed)
        let encoded = try JSONSerialization.data(withJSONObject: cleaned, options: [.prettyPrinted, .sortedKeys])
        try encoded.write(to: hooksFileURL, options: .atomic)
    }

    private func containsMeniscusHook(in root: [String: Any]) -> Bool {
        guard let hooks = root["hooks"] as? [String: Any] else { return false }
        for value in hooks.values {
            guard let groups = value as? [[String: Any]] else { continue }
            for group in groups {
                guard let entries = group["hooks"] as? [[String: Any]] else { continue }
                for entry in entries {
                    if let cmd = entry["command"] as? String, cmd.contains(Self.marker) {
                        return true
                    }
                }
            }
        }
        return false
    }

    private func removingMeniscusHooks(from root: [String: Any]) -> [String: Any] {
        var copy = root
        guard var hooks = copy["hooks"] as? [String: Any] else { return copy }
        for (event, value) in hooks {
            guard let groups = value as? [[String: Any]] else { continue }
            var keptGroups: [[String: Any]] = []
            for var group in groups {
                guard let entries = group["hooks"] as? [[String: Any]] else {
                    keptGroups.append(group)
                    continue
                }
                let keptEntries = entries.filter { entry in
                    guard let cmd = entry["command"] as? String else { return true }
                    return !cmd.contains(Self.marker)
                }
                if !keptEntries.isEmpty {
                    group["hooks"] = keptEntries
                    keptGroups.append(group)
                }
            }
            if keptGroups.isEmpty {
                hooks.removeValue(forKey: event)
            } else {
                hooks[event] = keptGroups
            }
        }
        copy["hooks"] = hooks
        return copy
    }
}
