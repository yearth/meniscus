import Foundation
import MeniscusCore
import SQLite3

/// Read-only observer for T3 Code (`~/.t3/userdata/statev2.sqlite`).
/// Never writes to T3's database or files; monitors WAL updates to surface:
/// - Run completions (with thread title + assistant reply excerpt)
/// - Run failures
/// - Pending approvals (command / file-change / MCP elicitation) & user questions (`user_input`)
@MainActor
final class T3CodeSource: NoticeSource {
    let id = "t3"
    let displayName = "T3 Code"
    let menuTitlePrefix = "T3 Code 监听"
    let bundleId = "com.t3tools.t3code"

    var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: "meniscus.source.t3.enabled")
            if isEnabled {
                if let sink { start(sink: sink) }
            } else {
                stop()
            }
        }
    }

    public private(set) var diagnosticSummary: String = "等待检测"

    private let dbPath: String
    private let walPath: String
    private var sink: (@MainActor (NoticePayload) -> Void)?
    private var pollTask: Task<Void, Never>?

    // Snapshots to detect strictly new transitions after launch
    private var initialized = false
    private var lastWalModDate: Date?
    private var knownRunStatus: [String: String] = [:]
    private var knownPendingRequests: Set<String> = []

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        self.dbPath = "\(home)/.t3/userdata/statev2.sqlite"
        self.walPath = "\(home)/.t3/userdata/statev2.sqlite-wal"

        let key = "meniscus.source.t3.enabled"
        if UserDefaults.standard.object(forKey: key) != nil {
            self.isEnabled = UserDefaults.standard.bool(forKey: key)
        } else {
            self.isEnabled = true
        }
    }

    func start(sink: @escaping @MainActor (NoticePayload) -> Void) {
        self.sink = sink
        guard isEnabled else {
            diagnosticSummary = "已关闭"
            return
        }
        pollTask?.cancel()
        initialized = false
        lastWalModDate = nil
        knownRunStatus.removeAll()
        knownPendingRequests.removeAll()

        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.isEnabled else { return }
                self.pollOnce()
                try? await Task.sleep(for: .milliseconds(1000))
            }
        }
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
        if !isEnabled {
            diagnosticSummary = "已关闭"
        }
    }

    private func pollOnce() {
        guard FileManager.default.fileExists(atPath: dbPath) else {
            diagnosticSummary = "未检测到 ~/.t3"
            return
        }

        // Fast skip if neither WAL nor main DB modified since last scan
        let modDate = currentDBModificationDate()
        if initialized, let modDate, let lastWalModDate, modDate == lastWalModDate {
            return
        }

        guard let snapshot = readSnapshot(dbPath: dbPath) else {
            diagnosticSummary = "数据库繁忙，稍后重试"
            return
        }
        lastWalModDate = modDate

        let runningCount = snapshot.runs.filter { $0.status == "running" }.count
        if !initialized {
            for run in snapshot.runs {
                knownRunStatus[run.runId] = run.status
            }
            for req in snapshot.pendingRequests {
                knownPendingRequests.insert(req.requestId)
            }
            initialized = true
            diagnosticSummary = runningCount > 0 ? "已连接 · \(runningCount) 个运行中" : "已连接 · 空闲"
            return
        }

        // 1. Detect newly opened pending approval / question requests
        var currentPendingIds = Set<String>()
        for req in snapshot.pendingRequests {
            currentPendingIds.insert(req.requestId)
            if !knownPendingRequests.contains(req.requestId) {
                emitRequestNotice(req)
            }
        }
        knownPendingRequests = currentPendingIds

        // 2. Detect run transitions into completed / failed
        for run in snapshot.runs {
            let prev = knownRunStatus[run.runId]
            knownRunStatus[run.runId] = run.status
            guard prev != run.status else { continue }

            // Only notify transitions from a known running state (or brand-new terminal run created during session)
            if run.status == "completed" && (prev == "running" || prev == nil) {
                emitCompletedNotice(run)
            } else if run.status == "failed" && (prev == "running" || prev == nil) {
                emitFailedNotice(run)
            }
        }

        // Trim stale run cache to keep memory tiny
        if knownRunStatus.count > 200 {
            let activeIds = Set(snapshot.runs.map(\.runId))
            knownRunStatus = knownRunStatus.filter { activeIds.contains($0.key) }
        }

        if !currentPendingIds.isEmpty {
            diagnosticSummary = "已连接 · \(currentPendingIds.count) 项待处理"
        } else if runningCount > 0 {
            diagnosticSummary = "已连接 · \(runningCount) 个运行中"
        } else {
            diagnosticSummary = "已连接 · 空闲"
        }
    }

    private func currentDBModificationDate() -> Date? {
        let fm = FileManager.default
        let walDate = (try? fm.attributesOfItem(atPath: walPath)[.modificationDate]) as? Date
        let dbDate = (try? fm.attributesOfItem(atPath: dbPath)[.modificationDate]) as? Date
        switch (walDate, dbDate) {
        case let (w?, d?): return max(w, d)
        case let (w?, nil): return w
        case let (nil, d?): return d
        default: return nil
        }
    }

    // MARK: - Emit Meniscus payloads

    private func emitCompletedNotice(_ run: RunRow) {
        let title = run.threadTitle.isEmpty ? "T3 任务已完成" : run.threadTitle
        let excerpt = cleanExcerpt(run.replyExcerpt)
        let body = excerpt.isEmpty ? "本轮回复已完成，点击切回 T3 Code 查看" : excerpt

        sink?(NoticePayload(
            sourceId: id,
            sourceName: displayName,
            title: title,
            body: body,
            level: .flash,
            category: .success,
            accentHex: "#D4D4D8",
            bundleId: bundleId,
            conversationKey: "t3-\(run.threadId)",
            symbolName: "sparkles"
        ))
    }

    private func emitFailedNotice(_ run: RunRow) {
        let title = run.threadTitle.isEmpty ? "T3 任务执行失败" : "\(run.threadTitle) · 失败"
        sink?(NoticePayload(
            sourceId: id,
            sourceName: displayName,
            title: title,
            body: "本轮任务异常中断，点击切回 T3 Code 排查",
            level: .flash,
            category: .error,
            accentHex: "#F87171",
            bundleId: bundleId,
            conversationKey: "t3-\(run.threadId)",
            symbolName: "exclamationmark.triangle.fill"
        ))
    }

    private func emitRequestNotice(_ req: RequestRow) {
        let isQuestion = req.kind == "user_input"
        let actionLabel: String
        switch req.kind {
        case "command": actionLabel = "等待命令审批"
        case "file-change": actionLabel = "等待文件修改审批"
        case "mcp-elicitation": actionLabel = "等待工具授权"
        case "user_input": actionLabel = "需要你回答问题"
        default: actionLabel = "等待你的确认"
        }

        let threadLabel = req.threadTitle.isEmpty ? "T3 Code" : req.threadTitle
        sink?(NoticePayload(
            sourceId: id,
            sourceName: displayName,
            title: "\(threadLabel) · \(actionLabel)",
            body: isQuestion ? "AI 提出了选择题或追问，点击前往回复" : "有待批准的操作正在等待，点击前往 T3 Code 处理",
            level: .persistent,
            category: isQuestion ? .info : .warning,
            accentHex: isQuestion ? "#60A5FA" : "#F59E0B",
            bundleId: bundleId,
            conversationKey: "t3-req-\(req.threadId)",
            symbolName: isQuestion ? "questionmark.circle.fill" : "hand.raised.fill"
        ))
    }

    private func cleanExcerpt(_ raw: String) -> String {
        let collapsed = raw
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if collapsed.count <= 100 { return collapsed }
        return String(collapsed.prefix(98)) + "…"
    }

    // MARK: - Read-only SQLite queries

    private struct RunRow {
        let runId: String
        let threadId: String
        let threadTitle: String
        let status: String
        let replyExcerpt: String
    }

    private struct RequestRow {
        let requestId: String
        let threadId: String
        let threadTitle: String
        let kind: String
    }

    private struct Snapshot {
        let runs: [RunRow]
        let pendingRequests: [RequestRow]
    }

    private func readSnapshot(dbPath: String) -> Snapshot? {
        var db: OpaquePointer?
        let uri = "file:\(dbPath)?mode=ro"
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_NOMUTEX
        guard sqlite3_open_v2(uri, &db, flags, nil) == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            return nil
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 150)

        var runs: [RunRow] = []
        let runsSQL = """
            SELECT
                r.run_id,
                r.thread_id,
                COALESCE(t.title, ''),
                r.status,
                COALESCE((
                    SELECT m.search_text
                    FROM orchestration_v2_projection_messages m
                    WHERE m.run_id = r.run_id AND m.role = 'assistant'
                    ORDER BY m.updated_at DESC
                    LIMIT 1
                ), '')
            FROM orchestration_v2_projection_runs r
            LEFT JOIN orchestration_v2_projection_threads t ON t.thread_id = r.thread_id
            ORDER BY r.requested_at DESC
            LIMIT 40;
            """
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, runsSQL, -1, &stmt, nil) == SQLITE_OK {
            defer { sqlite3_finalize(stmt) }
            while sqlite3_step(stmt) == SQLITE_ROW {
                runs.append(RunRow(
                    runId: columnString(stmt, 0),
                    threadId: columnString(stmt, 1),
                    threadTitle: columnString(stmt, 2),
                    status: columnString(stmt, 3),
                    replyExcerpt: columnString(stmt, 4)
                ))
            }
        } else {
            return nil
        }

        var requests: [RequestRow] = []
        let reqSQL = """
            SELECT
                q.runtime_request_id,
                q.thread_id,
                COALESCE(t.title, ''),
                q.kind
            FROM orchestration_v2_projection_runtime_requests q
            LEFT JOIN orchestration_v2_projection_threads t ON t.thread_id = q.thread_id
            WHERE q.resolved_at IS NULL AND q.status != 'resolved'
            ORDER BY q.created_at DESC
            LIMIT 20;
            """
        var reqStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, reqSQL, -1, &reqStmt, nil) == SQLITE_OK {
            defer { sqlite3_finalize(reqStmt) }
            while sqlite3_step(reqStmt) == SQLITE_ROW {
                requests.append(RequestRow(
                    requestId: columnString(reqStmt, 0),
                    threadId: columnString(reqStmt, 1),
                    threadTitle: columnString(reqStmt, 2),
                    kind: columnString(reqStmt, 3)
                ))
            }
        }

        return Snapshot(runs: runs, pendingRequests: requests)
    }

    private func columnString(_ stmt: OpaquePointer?, _ index: Int32) -> String {
        guard let cStr = sqlite3_column_text(stmt, index) else { return "" }
        return String(cString: cStr)
    }
}
