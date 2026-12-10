import Foundation
import MeniscusCore

/// Dual-engine synced LRC lyrics fetcher with in-memory track caching (zero login, zero cookies):
/// 1) Primary: NetEase Cloud Music public search + lyric endpoints (strongest for Chinese & NetEase catalog).
/// 2) Fallback: Open-source `lrclib.net` synced lyrics API (great for international tracks).
actor LyricsService {
    private var cache: [String: [LyricLine]] = [:]
    private let session: URLSession

    init() {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 6.0
        cfg.timeoutIntervalForResource = 8.0
        self.session = URLSession(configuration: cfg)
    }

    func fetchLyrics(for track: MediaPlaybackState) async -> [LyricLine] {
        let key = track.trackKey
        if let hit = cache[key] {
            return hit
        }

        let primaryArtist = Self.primaryArtistName(track.artist)
        var lines = await fetchFromNetEase(title: track.title, artist: primaryArtist, duration: track.duration)
        if lines.isEmpty {
            lines = await fetchFromLRCLIB(title: track.title, artist: primaryArtist, duration: track.duration)
        }

        if cache.count > 64 {
            cache.removeAll(keepingCapacity: true)
        }
        cache[key] = lines
        return lines
    }

    // MARK: - Engine 1: NetEase Cloud Music Public API

    private func fetchFromNetEase(title: String, artist: String, duration: Double) async -> [LyricLine] {
        let query = artist.isEmpty ? title : "\(title) \(artist)"
        guard let searchURL = URL(string: "https://music.163.com/api/search/get/web") else { return [] }

        var components = URLComponents()
        components.queryItems = [
            URLQueryItem(name: "s", value: query),
            URLQueryItem(name: "type", value: "1"),
            URLQueryItem(name: "limit", value: "6")
        ]
        guard let bodyData = components.percentEncodedQuery?.data(using: .utf8) else { return [] }

        var req = URLRequest(url: searchURL)
        req.httpMethod = "POST"
        req.httpBody = bodyData
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", forHTTPHeaderField: "User-Agent")
        req.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")

        guard let (data, _) = try? await session.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = json["result"] as? [String: Any],
              let songs = result["songs"] as? [[String: Any]], !songs.isEmpty else {
            return []
        }

        // Rank candidates by title/artist similarity and duration proximity so we avoid covers/remixes
        let ranked = songs.sorted { a, b in
            scoreNetEaseSong(a, title: title, artist: artist, duration: duration)
                > scoreNetEaseSong(b, title: title, artist: artist, duration: duration)
        }

        for song in ranked.prefix(2) {
            guard let songId = song["id"] as? Int else { continue }
            let fetched = await fetchNetEaseLyricById(songId)
            if !fetched.isEmpty {
                return fetched
            }
        }
        return []
    }

    private func scoreNetEaseSong(_ song: [String: Any], title: String, artist: String, duration: Double) -> Double {
        var score = 0.0
        let name = ((song["name"] as? String) ?? "").lowercased()
        let targetTitle = title.lowercased()
        if name == targetTitle {
            score += 50
        } else if name.contains(targetTitle) || targetTitle.contains(name) {
            score += 20
        }

        let targetArtist = artist.lowercased()
        if !targetArtist.isEmpty, let artists = song["artists"] as? [[String: Any]] {
            let names = artists.compactMap { ($0["name"] as? String)?.lowercased() }
            if names.contains(where: { $0 == targetArtist }) {
                score += 40
            } else if names.contains(where: { $0.contains(targetArtist) || targetArtist.contains($0) }) {
                score += 20
            }
        }

        if duration > 0, let durMs = song["duration"] as? Double {
            let diff = abs(durMs / 1000.0 - duration)
            if diff <= 2.5 { score += 35 }
            else if diff <= 6.0 { score += 15 }
            else { score -= min(diff * 0.5, 25) }
        }
        return score
    }

    private func fetchNetEaseLyricById(_ id: Int) async -> [LyricLine] {
        guard let url = URL(string: "https://music.163.com/api/song/lyric?id=\(id)&lv=1&tv=1") else { return [] }
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", forHTTPHeaderField: "User-Agent")
        req.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")

        guard let (data, _) = try? await session.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let lrc = json["lrc"] as? [String: Any],
              let raw = lrc["lyric"] as? String, !raw.isEmpty else {
            return []
        }
        return LRCParser.parse(raw)
    }

    // MARK: - Engine 2: LRCLIB Public Fallback

    private func fetchFromLRCLIB(title: String, artist: String, duration: Double) async -> [LyricLine] {
        var components = URLComponents(string: "https://lrclib.net/api/search")
        var items = [URLQueryItem(name: "track_name", value: title)]
        if !artist.isEmpty {
            items.append(URLQueryItem(name: "artist_name", value: artist))
        }
        components?.queryItems = items
        guard let url = components?.url else { return [] }

        var req = URLRequest(url: url)
        req.setValue("Meniscus/0.1 (macOS Dynamic Island)", forHTTPHeaderField: "User-Agent")

        guard let (data, _) = try? await session.data(for: req),
              let results = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              !results.isEmpty else {
            return []
        }

        let withSynced = results.filter {
            guard let s = $0["syncedLyrics"] as? String else { return false }
            return !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard !withSynced.isEmpty else { return [] }

        let best = withSynced.min { a, b in
            let da = abs(((a["duration"] as? Double) ?? 0) - duration)
            let db = abs(((b["duration"] as? Double) ?? 0) - duration)
            return da < db
        } ?? withSynced[0]

        guard let raw = best["syncedLyrics"] as? String else { return [] }
        return LRCParser.parse(raw)
    }

    private static func primaryArtistName(_ raw: String) -> String {
        let separators = CharacterSet(charactersIn: "/,;&、")
        let first = raw.components(separatedBy: separators).first ?? raw
        return first.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
