import Foundation

/// A single timestamped lyric line parsed from standard LRC format.
public struct LyricLine: Equatable, Sendable, Identifiable {
    public let time: Double
    public let text: String
    public var id: Double { time }

    public init(time: Double, text: String) {
        self.time = time
        self.text = text
    }
}

/// Snapshot of the currently active macOS Now Playing session.
public struct MediaPlaybackState: Equatable, Sendable {
    public let title: String
    public let artist: String
    public let album: String
    public let duration: Double
    public let elapsedTime: Double
    public let timestamp: Date
    public let playbackRate: Double
    public let isPlaying: Bool
    public let bundleIdentifier: String?

    public init(
        title: String,
        artist: String = "",
        album: String = "",
        duration: Double = 0,
        elapsedTime: Double = 0,
        timestamp: Date = Date(),
        playbackRate: Double = 1.0,
        isPlaying: Bool = false,
        bundleIdentifier: String? = nil
    ) {
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.elapsedTime = elapsedTime
        self.timestamp = timestamp
        self.playbackRate = playbackRate
        self.isPlaying = isPlaying
        self.bundleIdentifier = bundleIdentifier
    }

    /// Stable key identifying a distinct song for lyric and artwork caching.
    public var trackKey: String {
        "\(title.lowercased())|\(artist.lowercased())|\(Int(duration.rounded()))"
    }

    /// Estimates real-time playback position at `now` without polling the media daemon.
    public func estimatedElapsed(at now: Date = Date()) -> Double {
        let base = max(0, elapsedTime)
        let current: Double
        if isPlaying {
            let delta = max(0, now.timeIntervalSince(timestamp))
            let rate = playbackRate > 0 ? playbackRate : 1.0
            current = base + delta * rate
        } else {
            current = base
        }
        if duration > 0 {
            return min(max(current, 0), duration)
        }
        return max(current, 0)
    }

    /// Concise display fallback when synced lyrics are unavailable.
    public var trackSummary: String {
        if artist.isEmpty { return title }
        return "\(title) · \(artist)"
    }
}

/// Pure-Foundation parser and binary-search timeline matcher for LRC synced lyrics.
public enum LRCParser {
    private static let tagRegex = try! NSRegularExpression(pattern: #"\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]"#)
    private static let offsetRegex = try! NSRegularExpression(pattern: #"\[offset:\s*([+-]?\d+)\s*\]"#, options: [.caseInsensitive])

    public static func parse(_ raw: String) -> [LyricLine] {
        guard !raw.isEmpty else { return [] }

        var offsetSeconds: Double = 0
        let fullNS = raw as NSString
        if let m = offsetRegex.firstMatch(in: raw, range: NSRange(location: 0, length: fullNS.length)),
           m.numberOfRanges > 1,
           let ms = Double(fullNS.substring(with: m.range(at: 1))) {
            offsetSeconds = ms / 1000.0
        }

        var lines: [LyricLine] = []
        for rawLine in raw.components(separatedBy: .newlines) {
            let nsLine = rawLine as NSString
            let matches = tagRegex.matches(in: rawLine, range: NSRange(location: 0, length: nsLine.length))
            guard !matches.isEmpty else { continue }

            // Strip all timestamp tags to get the lyric text
            let text = tagRegex.stringByReplacingMatches(
                in: rawLine,
                range: NSRange(location: 0, length: nsLine.length),
                withTemplate: ""
            ).trimmingCharacters(in: .whitespacesAndNewlines)

            guard !text.isEmpty else { continue }
            // Skip common non-singing metadata credit lines if desired? Keep them only if meaningful; skip empty brackets.
            for match in matches {
                guard match.numberOfRanges >= 3 else { continue }
                let minStr = nsLine.substring(with: match.range(at: 1))
                let secStr = nsLine.substring(with: match.range(at: 2))
                guard let minutes = Double(minStr), let seconds = Double(secStr) else { continue }

                var frac: Double = 0
                if match.numberOfRanges >= 4, match.range(at: 3).location != NSNotFound {
                    let fracStr = nsLine.substring(with: match.range(at: 3))
                    if let val = Double(fracStr) {
                        switch fracStr.count {
                        case 1: frac = val / 10.0
                        case 2: frac = val / 100.0
                        default: frac = val / 1000.0
                        }
                    }
                }

                let t = max(0, minutes * 60.0 + seconds + frac - offsetSeconds)
                lines.append(LyricLine(time: t, text: text))
            }
        }

        lines.sort { $0.time < $1.time }
        return lines
    }

    /// Returns the index of the currently active lyric line at `elapsed` seconds (with small visual lookahead).
    public static func activeLineIndex(in lines: [LyricLine], at elapsed: Double, lookahead: Double = 0.15) -> Int? {
        guard !lines.isEmpty else { return nil }
        let target = elapsed + lookahead
        if target < lines[0].time { return nil }

        var low = 0
        var high = lines.count - 1
        var best = 0
        while low <= high {
            let mid = (low + high) / 2
            if lines[mid].time <= target {
                best = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return best
    }
}
