import Darwin
import Foundation
import MeniscusCore

// Lightweight CLI client for Meniscus:
// 1. `meniscus-notify send --source ... --title ... [--body ...] [--level plain|flash|persistent] [--color #RRGGBB] [--bundle ...]`
// 2. `meniscus-notify hook codex` (reads Codex hook JSON from stdin and forwards to Meniscus without blocking Codex)

func sendPayload(_ payload: NoticePayload) -> Bool {
    guard let json = try? JSONEncoder().encode(payload) else { return false }
    var wire = json
    wire.append(UInt8(ascii: "\n"))

    let socketPath = MeniscusPaths.socketPath
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { return false }
    defer { close(fd) }

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = socketPath.utf8CString
    let maxLen = MemoryLayout.size(ofValue: addr.sun_path)
    guard pathBytes.count <= maxLen else { return false }

    withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
        ptr.withMemoryRebound(to: CChar.self, capacity: maxLen) { dest in
            for i in 0..<pathBytes.count { dest[i] = pathBytes[i] }
        }
    }

    let connected = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
            connect(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    guard connected == 0 else { return false }

    let written = wire.withUnsafeBytes { rawBuf -> Int in
        guard let base = rawBuf.baseAddress else { return -1 }
        return write(fd, base, rawBuf.count)
    }
    return written == wire.count
}

func runSend(args: [String]) -> Int32 {
    var sourceName = "CLI"
    var sourceId: String?
    var title = ""
    var body = ""
    var level: NoticeLevel = .flash
    var category: NoticeCategory = .info
    var color: String?
    var bundleId: String?
    var conversationKey: String?

    var i = 0
    while i < args.count {
        let arg = args[i]
        func nextVal() -> String {
            i += 1
            return i < args.count ? args[i] : ""
        }
        switch arg {
        case "-s", "--source": sourceName = nextVal()
        case "--source-id": sourceId = nextVal()
        case "-t", "--title": title = nextVal()
        case "-b", "--body": body = nextVal()
        case "-l", "--level": level = NoticeLevel(rawValue: nextVal()) ?? .flash
        case "-c", "--category": category = NoticeCategory(rawValue: nextVal()) ?? .info
        case "--color", "--glow": color = nextVal()
        case "--bundle": bundleId = nextVal()
        case "-k", "--key": conversationKey = nextVal()
        default:
            if title.isEmpty { title = arg }
            else if body.isEmpty { body = arg }
        }
        i += 1
    }

    guard !title.isEmpty else {
        fputs("Usage: meniscus-notify send --title <title> [--body <body>] [--source <name>] [--level plain|flash|persistent]\n", stderr)
        return 1
    }

    let sid = (sourceId ?? sourceName).lowercased().replacingOccurrences(of: " ", with: "-")
    let payload = NoticePayload(
        sourceId: sid,
        sourceName: sourceName,
        title: title,
        body: body,
        level: level,
        category: category,
        accentHex: color,
        bundleId: bundleId,
        conversationKey: conversationKey
    )
    if sendPayload(payload) {
        return 0
    } else {
        fputs("meniscus-notify: Meniscus is not running at \(MeniscusPaths.socketPath)\n", stderr)
        return 3
    }
}

func runCodexHook() -> Int32 {
    let inputData = FileHandle.standardInput.readDataToEndOfFile()
    guard !inputData.isEmpty,
          let obj = try? JSONSerialization.jsonObject(with: inputData) as? [String: Any] else {
        return 0
    }

    let eventName = (obj["hook_event_name"] as? String)
        ?? (obj["event"] as? String)
        ?? ""
    let sessionId = (obj["session_id"] as? String) ?? "codex-default"
    let cwd = (obj["cwd"] as? String).map { URL(fileURLWithPath: $0).lastPathComponent } ?? ""
    let projectTag = cwd.isEmpty ? "" : " · \(cwd)"

    switch eventName {
    case "Stop":
        let lastMsg = (obj["last_assistant_message"] as? String)
            ?? (obj["message"] as? String)
            ?? "本轮处理已结束，点击查看结果"
        let trimmed = lastMsg.replacingOccurrences(of: "\n", with: " ").prefix(120)
        _ = sendPayload(NoticePayload(
            sourceId: "codex",
            sourceName: "Codex",
            title: "Codex 本轮完成\(projectTag)",
            body: String(trimmed),
            level: .flash,
            category: .success,
            accentHex: "#34D399",
            conversationKey: "codex-\(sessionId)"
        ))

    case "PermissionRequest":
        let tool = (obj["tool_name"] as? String) ?? "操作"
        var detail = ""
        if let input = obj["tool_input"] as? [String: Any] {
            detail = (input["command"] as? String)
                ?? (input["cmd"] as? String)
                ?? (input["path"] as? String)
                ?? (input["description"] as? String)
                ?? ""
        }
        _ = sendPayload(NoticePayload(
            sourceId: "codex",
            sourceName: "Codex",
            title: "Codex 等待审批\(projectTag)",
            body: detail.isEmpty ? "请求批准：\(tool)" : "\(tool): \(detail)",
            level: .persistent,
            category: .warning,
            accentHex: "#F59E0B",
            conversationKey: "codex-\(sessionId)"
        ))

    case "PreToolUse":
        let tool = (obj["tool_name"] as? String) ?? ""
        if tool == "request_user_input" || tool == "AskUserQuestion" {
            _ = sendPayload(NoticePayload(
                sourceId: "codex",
                sourceName: "Codex",
                title: "Codex 需要你的回答\(projectTag)",
                body: "有待确认的问题，点击返回 Codex 查看",
                level: .persistent,
                category: .info,
                accentHex: "#60A5FA",
                conversationKey: "codex-\(sessionId)"
            ))
        }

    default:
        break
    }

    // Always exit 0 with empty stdout so Codex never stalls or rejects an action
    return 0
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard let subcommand = arguments.first else {
    fputs("Usage:\n  meniscus-notify send --title <text> [--body <text>] [--source <name>]\n  meniscus-notify hook codex\n", stderr)
    exit(1)
}

switch subcommand {
case "send":
    exit(runSend(args: Array(arguments.dropFirst())))
case "hook":
    if arguments.dropFirst().first?.lowercased() == "codex" {
        exit(runCodexHook())
    }
    exit(0)
default:
    exit(runSend(args: arguments))
}
