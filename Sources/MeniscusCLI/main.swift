import Darwin
import Foundation
import MeniscusCore

// Lightweight CLI client for Meniscus:
// 1. `meniscus-notify send --source ... --title ... [--body ...] [--level plain|flash|persistent] [--color #RRGGBB] [--bundle ...]`
// 2. `meniscus-notify hook codex` (reads Codex hook JSON from stdin and forwards to Meniscus without blocking Codex)
// 3. `meniscus-notify hook agy` (reads Antigravity hook camelCase JSON from stdin, forwards to Meniscus, and writes valid JSON stdout)

func sendRawJSON(_ data: Data) -> Bool {
    var wire = data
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

func sendPayload(_ payload: NoticePayload) -> Bool {
    guard let json = try? JSONEncoder().encode(payload) else { return false }
    return sendRawJSON(json)
}

func runControl(args: [String]) -> Int32 {
    guard let action = args.first, !action.isEmpty else {
        fputs("Usage: meniscus-notify ctl <expand|collapse|toggle|settings|close-settings|theme|focus|read-all|clear> [value]\n", stderr)
        return 1
    }
    var dict: [String: String] = ["action": action]
    if args.count > 1 {
        dict["value"] = args[1]
    }
    guard let json = try? JSONSerialization.data(withJSONObject: dict) else { return 1 }
    if sendRawJSON(json) {
        return 0
    } else {
        fputs("meniscus-notify: Meniscus is not running at \(MeniscusPaths.socketPath)\n", stderr)
        return 3
    }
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
    var symbolName: String?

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
        case "--bundle", "--bundle-id": bundleId = nextVal()
        case "-k", "--key": conversationKey = nextVal()
        case "--symbol": symbolName = nextVal()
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
        conversationKey: conversationKey,
        symbolName: symbolName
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

func runAntigravityHook() -> Int32 {
    let inputData = FileHandle.standardInput.readDataToEndOfFile()
    guard !inputData.isEmpty,
          let obj = try? JSONSerialization.jsonObject(with: inputData) as? [String: Any] else {
        fputs("{}\n", stdout)
        return 0
    }

    let eventName = (obj["hookEventName"] as? String)
        ?? (obj["hook_event_name"] as? String)
        ?? (obj["event"] as? String)
        ?? ""
    let isPreToolUse = eventName == "PreToolUse"

    func emitSafeResponse() -> Int32 {
        // Antigravity hooks require a valid JSON object on stdout.
        // PreToolUse must return `decision: "allow"` so `ask_question` proceeds without extra blocking.
        if isPreToolUse {
            fputs("{\"decision\":\"allow\"}\n", stdout)
        } else {
            fputs("{}\n", stdout)
        }
        return 0
    }

    // Avoid duplicating notifications when Antigravity runs embedded inside T3 Code,
    // since Meniscus's T3CodeSource already watches T3 Code's statev2.sqlite.
    let includeT3 = ProcessInfo.processInfo.environment["MENISCUS_AGY_INCLUDE_T3"] == "1"
    if !includeT3 {
        let transcriptPath = (obj["transcriptPath"] as? String) ?? ""
        let artifactPath = (obj["artifactDirectoryPath"] as? String) ?? ""
        let runningInT3 = transcriptPath.contains("/.t3/")
            || artifactPath.contains("/.t3/")
            || ProcessInfo.processInfo.environment["T3_ACP_MCP_ENDPOINT"] != nil
        if runningInT3 {
            return emitSafeResponse()
        }
    }

    let conversationId = (obj["conversationId"] as? String) ?? "agy-default"
    let cwdPath = (obj["cwd"] as? String)
        ?? ((obj["workspacePaths"] as? [String])?.first)
        ?? ""
    let projectName = cwdPath.isEmpty ? "" : URL(fileURLWithPath: cwdPath).lastPathComponent
    let projectTag = projectName.isEmpty ? "" : " · \(projectName)"

    switch eventName {
    case "Stop":
        let reason = (obj["terminationReason"] as? String) ?? "NO_TOOL_CALL"
        let continuationActive = (obj["continuationActive"] as? Bool) ?? false
        let fullyIdle = (obj["fullyIdle"] as? Bool) ?? true

        // Skip user-canceled turns and intermediate continuation ticks.
        if reason == "USER_CANCELED" || (continuationActive && !fullyIdle) {
            return emitSafeResponse()
        }

        let lastInput = ((obj["lastUserInput"] as? String) ?? "")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let inputSnippet = lastInput.count > 92 ? String(lastInput.prefix(90)) + "…" : lastInput

        if reason == "ERROR" {
            let errMsg = ((obj["error"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            _ = sendPayload(NoticePayload(
                sourceId: "agy",
                sourceName: "Antigravity",
                title: "Antigravity 执行异常\(projectTag)",
                body: errMsg.isEmpty ? "本轮任务异常终止，点击返回排查" : String(errMsg.prefix(120)),
                level: .flash,
                category: .error,
                accentHex: "#F87171",
                conversationKey: "agy-\(conversationId)",
                symbolName: "exclamationmark.triangle.fill"
            ))
        } else if reason == "MAX_INVOCATIONS" || reason == "MAX_FORCED_INVOCATIONS" || reason == "MAX_TOKEN_BUDGET_EXCEEDED" {
            _ = sendPayload(NoticePayload(
                sourceId: "agy",
                sourceName: "Antigravity",
                title: "Antigravity 达到上限\(projectTag)",
                body: inputSnippet.isEmpty ? "已达到执行步数或上下文上限，点击查看" : "任务暂停：\(inputSnippet)",
                level: .flash,
                category: .warning,
                accentHex: "#F59E0B",
                conversationKey: "agy-\(conversationId)",
                symbolName: "exclamationmark.circle.fill"
            ))
        } else {
            _ = sendPayload(NoticePayload(
                sourceId: "agy",
                sourceName: "Antigravity",
                title: "Antigravity 本轮完成\(projectTag)",
                body: inputSnippet.isEmpty ? "本轮处理已结束，点击查看结果" : "已完成：\(inputSnippet)",
                level: .flash,
                category: .success,
                accentHex: "#818CF8",
                conversationKey: "agy-\(conversationId)",
                symbolName: "arrow.up.circle.fill"
            ))
        }

    case "PreToolUse":
        let toolCall = obj["toolCall"] as? [String: Any]
        let toolName = (toolCall?["name"] as? String) ?? ""
        if toolName == "ask_question" {
            var questionPreview = ""
            if let args = toolCall?["args"] as? [String: Any],
               let questions = args["questions"] as? [[String: Any]],
               let firstQ = questions.first?["question"] as? String {
                questionPreview = firstQ
                    .replacingOccurrences(of: "\n", with: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let bodyText = questionPreview.isEmpty
                ? "有待确认的问题，点击返回 Antigravity 回答"
                : String(questionPreview.prefix(110))
            _ = sendPayload(NoticePayload(
                sourceId: "agy",
                sourceName: "Antigravity",
                title: "Antigravity 需要你的回答\(projectTag)",
                body: bodyText,
                level: .persistent,
                category: .info,
                accentHex: "#818CF8",
                conversationKey: "agy-q-\(conversationId)",
                symbolName: "questionmark.circle.fill"
            ))
        }

    default:
        break
    }

    return emitSafeResponse()
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard let subcommand = arguments.first else {
    fputs("Usage:\n  meniscus-notify send --title <text> [--body <text>] [--source <name>]\n  meniscus-notify hook codex\n  meniscus-notify hook agy\n", stderr)
    exit(1)
}

switch subcommand {
case "send":
    exit(runSend(args: Array(arguments.dropFirst())))
case "ctl", "control":
    exit(runControl(args: Array(arguments.dropFirst())))
case "hook":
    switch arguments.dropFirst().first?.lowercased() {
    case "codex":
        exit(runCodexHook())
    case "agy", "antigravity":
        exit(runAntigravityHook())
    default:
        exit(0)
    }
default:
    exit(runSend(args: arguments))
}
