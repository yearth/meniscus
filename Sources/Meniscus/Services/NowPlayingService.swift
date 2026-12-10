import AppKit
import Foundation
import MeniscusCore

/// Streams system-wide macOS Now Playing state (NetEase web/desktop, Bilibili, Apple Music, Spotify, etc.)
/// via the lightweight Homebrew `media-control` CLI (`mediaremote-adapter`), working on macOS 15.4+ and macOS 26.
@MainActor
final class NowPlayingService {
    var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: "meniscus.media.enabled")
            if isEnabled {
                if let onUpdate { start(onUpdate: onUpdate) }
            } else {
                stop()
                onUpdate?(nil, nil)
            }
        }
    }

    public private(set) var diagnosticSummary: String = "未启动"
    public private(set) var currentState: MediaPlaybackState?
    public private(set) var currentArtwork: NSImage?

    private var onUpdate: (@MainActor (MediaPlaybackState?, NSImage?) -> Void)?
    private var streamProcess: Process?
    private var readTask: Task<Void, Never>?
    private var lastArtworkHash: Int = 0
    private var lastTrackKey: String = ""

    init() {
        if UserDefaults.standard.object(forKey: "meniscus.media.enabled") != nil {
            self.isEnabled = UserDefaults.standard.bool(forKey: "meniscus.media.enabled")
        } else {
            self.isEnabled = true
        }
    }

    static func resolveBinaryPath() -> String? {
        let candidates = [
            "/opt/homebrew/bin/media-control",
            "/usr/local/bin/media-control"
        ]
        for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }

    func start(onUpdate: @escaping @MainActor (MediaPlaybackState?, NSImage?) -> Void) {
        self.onUpdate = onUpdate
        guard isEnabled else {
            diagnosticSummary = "已关闭"
            return
        }
        guard let binary = Self.resolveBinaryPath() else {
            diagnosticSummary = "未安装 media-control"
            return
        }

        stop()
        diagnosticSummary = "待机中"

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: binary)
        proc.arguments = ["stream", "--no-diff", "--debounce=120"]

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        proc.standardOutput = stdoutPipe
        proc.standardError = stderrPipe

        do {
            try proc.run()
        } catch {
            diagnosticSummary = "启动失败"
            return
        }

        self.streamProcess = proc
        let handle = stdoutPipe.fileHandleForReading

        readTask = Task.detached(priority: .utility) { [weak self] in
            var buffer = Data()
            while !Task.isCancelled {
                let chunk = handle.availableData
                if chunk.isEmpty { break }
                buffer.append(chunk)

                while let nl = buffer.firstIndex(of: UInt8(ascii: "\n")) {
                    let lineData = buffer.prefix(upTo: nl)
                    buffer.removeSubrange(...nl)
                    guard !lineData.isEmpty else { continue }
                    let parsed = Self.parseStreamLine(Data(lineData))
                    await MainActor.run { [weak self] in
                        self?.applyParsedUpdate(parsed)
                    }
                }
            }

            await MainActor.run { [weak self] in
                guard let self, self.isEnabled else { return }
                if self.streamProcess === proc {
                    self.streamProcess = nil
                    self.diagnosticSummary = "已断开"
                }
            }
        }
    }

    func stop() {
        readTask?.cancel()
        readTask = nil
        if let proc = streamProcess {
            if proc.isRunning {
                proc.terminate()
            }
            streamProcess = nil
        }
        currentState = nil
        currentArtwork = nil
        lastArtworkHash = 0
        lastTrackKey = ""
        if !isEnabled {
            diagnosticSummary = "已关闭"
        }
    }

    // MARK: - Playback Controls

    func togglePlayPause() {
        runCommand(["toggle-play-pause"])
    }

    func nextTrack() {
        runCommand(["next-track"])
    }

    func previousTrack() {
        runCommand(["previous-track"])
    }

    func seek(to seconds: Double) {
        let clamped = max(0, seconds)
        runCommand(["seek", String(format: "%.2f", clamped)])
    }

    private func runCommand(_ args: [String]) {
        guard let binary = Self.resolveBinaryPath() else { return }
        Task.detached(priority: .userInitiated) {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: binary)
            proc.arguments = args
            proc.standardOutput = Pipe()
            proc.standardError = Pipe()
            try? proc.run()
            proc.waitUntilExit()
        }
    }

    // MARK: - Stream Parsing

    private struct ParsedEmission: Sendable {
        let state: MediaPlaybackState?
        let artworkBase64: String?
    }

    private nonisolated static func parseStreamLine(_ data: Data) -> ParsedEmission {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = root["payload"] as? [String: Any],
              let rawTitle = payload["title"] as? String else {
            return ParsedEmission(state: nil, artworkBase64: nil)
        }

        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            return ParsedEmission(state: nil, artworkBase64: nil)
        }

        let artist = ((payload["artist"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let album = ((payload["album"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let duration = doubleValue(payload["duration"]) ?? 0
        let elapsed = doubleValue(payload["elapsedTime"]) ?? 0
        let playbackRate = doubleValue(payload["playbackRate"]) ?? 1.0
        let isPlaying = (payload["playing"] as? Bool) ?? (playbackRate > 0)
        let bundleId = payload["bundleIdentifier"] as? String
        let ts = parseISO8601(payload["timestamp"] as? String) ?? Date()
        let artwork = payload["artworkData"] as? String

        let state = MediaPlaybackState(
            title: title,
            artist: artist,
            album: album,
            duration: duration,
            elapsedTime: elapsed,
            timestamp: ts,
            playbackRate: playbackRate,
            isPlaying: isPlaying,
            bundleIdentifier: bundleId
        )
        return ParsedEmission(state: state, artworkBase64: artwork)
    }

    private nonisolated static func doubleValue(_ any: Any?) -> Double? {
        if let d = any as? Double { return d }
        if let i = any as? Int { return Double(i) }
        if let n = any as? NSNumber { return n.doubleValue }
        return nil
    }

    private nonisolated static func parseISO8601(_ string: String?) -> Date? {
        guard let string, !string.isEmpty else { return nil }
        let frac = ISO8601DateFormatter()
        frac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = frac.date(from: string) { return d }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: string)
    }

    private func applyParsedUpdate(_ emission: ParsedEmission) {
        guard let state = emission.state else {
            currentState = nil
            currentArtwork = nil
            lastArtworkHash = 0
            lastTrackKey = ""
            diagnosticSummary = "待机中"
            onUpdate?(nil, nil)
            return
        }

        currentState = state
        let stateLabel = state.isPlaying ? "播放中" : "已暂停"
        let shortTitle = state.title.count > 14 ? String(state.title.prefix(13)) + "…" : state.title
        diagnosticSummary = "\(stateLabel) · \(shortTitle)"

        if let b64 = emission.artworkBase64, !b64.isEmpty {
            let h = b64.hashValue
            if h != lastArtworkHash || state.trackKey != lastTrackKey {
                if let imgData = Data(base64Encoded: b64), let img = NSImage(data: imgData) {
                    currentArtwork = img
                    lastArtworkHash = h
                }
            }
        } else if state.trackKey != lastTrackKey {
            currentArtwork = nil
            lastArtworkHash = 0
        }

        lastTrackKey = state.trackKey
        onUpdate?(state, currentArtwork)
    }

    static func friendlySourceName(for bundleId: String?) -> String {
        guard let bid = bundleId?.lowercased(), !bid.isEmpty else { return "正在播放" }
        if bid.contains("netease") || bid.contains("163music") { return "网易云音乐" }
        if bid.contains("apple.music") { return "Apple Music" }
        if bid.contains("spotify") { return "Spotify" }
        if bid.contains("qqmusic") { return "QQ 音乐" }
        if bid.contains("ego") { return "Ego 浏览器" }
        if bid.contains("chrome") { return "Chrome" }
        if bid.contains("safari") { return "Safari" }
        if bid.contains("arc") { return "Arc" }
        return "正在播放"
    }
}
