import Foundation
import MeniscusCore

/// Manages safe installation / removal of Meniscus entries inside `~/.gemini/config/hooks.json`
/// following the official Antigravity Customization System (`hooks.json`) schema.
/// Never overwrites unrelated named hooks; creates `hooks.json.meniscus-backup` before first edit.
@MainActor
final class AntigravityHookManager {
    enum Status: Equatable {
        case notDetected
        case notInstalled
        case installed
        case invalidJSON
    }

    static let hookName = "meniscus-notify"
    private let configDir: URL

    init() {
        if let env = ProcessInfo.processInfo.environment["GEMINI_CONFIG_DIR"], !env.isEmpty {
            self.configDir = URL(fileURLWithPath: env, isDirectory: true)
        } else {
            self.configDir = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".gemini", isDirectory: true)
                .appendingPathComponent("config", isDirectory: true)
        }
    }

    var hooksFileURL: URL {
        configDir.appendingPathComponent("hooks.json")
    }

    var cliBinaryPath: String {
        let bundleDir = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/meniscus-notify")
        if FileManager.default.isExecutableFile(atPath: bundleDir.path) {
            return bundleDir.path
        }
        let sibling = URL(fileURLWithPath: CommandLine.arguments[0])
            .deletingLastPathComponent()
            .appendingPathComponent("meniscus-notify")
        if FileManager.default.isExecutableFile(atPath: sibling.path) {
            return sibling.path
        }
        return "meniscus-notify"
    }

    func checkStatus() -> Status {
        let fm = FileManager.default
        let geminiRoot = configDir.deletingLastPathComponent()
        guard fm.fileExists(atPath: configDir.path) || fm.fileExists(atPath: geminiRoot.path) else {
            return .notDetected
        }
        guard fm.fileExists(atPath: hooksFileURL.path) else {
            return .notInstalled
        }

        guard let data = try? Data(contentsOf: hooksFileURL),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return .invalidJSON
        }

        if let entry = raw[Self.hookName] as? [String: Any] {
            let enabled = (entry["enabled"] as? Bool) ?? true
            return enabled ? .installed : .notInstalled
        }
        return .notInstalled
    }

    func install() throws {
        let fm = FileManager.default
        try fm.createDirectory(at: configDir, withIntermediateDirectories: true)

        var root: [String: Any] = [:]
        if fm.fileExists(atPath: hooksFileURL.path) {
            let data = try Data(contentsOf: hooksFileURL)
            if !data.isEmpty {
                guard let parsed = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    throw NSError(
                        domain: "Meniscus.Antigravity",
                        code: 1,
                        userInfo: [NSLocalizedDescriptionKey: "hooks.json 不是合法的 JSON 对象，已放弃修改。"]
                    )
                }
                root = parsed

                let backup = configDir.appendingPathComponent("hooks.json.meniscus-backup")
                if !fm.fileExists(atPath: backup.path) {
                    try? data.write(to: backup, options: .atomic)
                }
            }
        }

        let command = "\"\(cliBinaryPath)\" hook agy"
        let handler: [String: Any] = [
            "type": "command",
            "command": command,
            "timeout": 5
        ]

        // Antigravity hooks.json format:
        // - Top-level keys are named hooks.
        // - `Stop` is a flat list of handler objects.
        // - `PreToolUse` is grouped by `matcher` + `hooks`.
        root[Self.hookName] = [
            "enabled": true,
            "Stop": [handler],
            "PreToolUse": [
                [
                    "matcher": "ask_question",
                    "hooks": [handler]
                ]
            ]
        ]

        let encoded = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        try encoded.write(to: hooksFileURL, options: .atomic)
    }

    func uninstall() throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: hooksFileURL.path) else { return }
        let data = try Data(contentsOf: hooksFileURL)
        guard var parsed = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        parsed.removeValue(forKey: Self.hookName)
        let encoded = try JSONSerialization.data(withJSONObject: parsed, options: [.prettyPrinted, .sortedKeys])
        try encoded.write(to: hooksFileURL, options: .atomic)
    }
}
