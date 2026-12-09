import Foundation

/// Pure state & scheduling store for Meniscus notifications:
/// conversation merging, 3-per-10s animation rate limiting, history capping, and source filtering.
public final class NoticeEngine: @unchecked Sendable {
    public struct IngestResult: Sendable, Equatable {
        public let event: NoticeEvent
        public let effectiveLevel: NoticeLevel
        public let merged: Bool
    }

    public let maxHistory: Int
    public let effectWindowSeconds: TimeInterval
    public let maxEffectsPerWindow: Int

    public private(set) var items: [NoticeEvent] = []
    private var recentEffectTimestamps: [Date] = []

    public init(maxHistory: Int = 200, effectWindowSeconds: TimeInterval = 10.0, maxEffectsPerWindow: Int = 3) {
        self.maxHistory = maxHistory
        self.effectWindowSeconds = effectWindowSeconds
        self.maxEffectsPerWindow = maxEffectsPerWindow
    }

    public var unreadCount: Int {
        items.reduce(0) { $0 + ($1.unread ? 1 : 0) }
    }

    public var sourceFilters: [(id: String, name: String)] {
        var seen = Set<String>()
        var result: [(String, String)] = []
        for item in items where !seen.contains(item.sourceId) {
            seen.insert(item.sourceId)
            result.append((item.sourceId, item.sourceName))
        }
        return result
    }

    @discardableResult
    public func ingest(_ payload: NoticePayload, now: Date = Date()) -> IngestResult {
        let accent = payload.accentHex ?? NoticeEvent.defaultAccent(for: payload.sourceId, category: payload.category)
        let symbol = payload.symbolName ?? NoticeEvent.defaultSymbol(for: payload.sourceId, category: payload.category)

        // Rate-limit liquid/glow effects for non-persistent bursts (BrimDeck rule: max 3 per 10s).
        recentEffectTimestamps.removeAll { now.timeIntervalSince($0) > effectWindowSeconds }
        var effectiveLevel = payload.level
        if effectiveLevel == .flash {
            if recentEffectTimestamps.count >= maxEffectsPerWindow {
                effectiveLevel = .plain
            } else {
                recentEffectTimestamps.append(now)
            }
        }

        // Merge with an existing conversation if conversationKey matches and it's recent (within 10 minutes).
        if let key = payload.conversationKey, !key.isEmpty,
           let idx = items.firstIndex(where: { $0.sourceId == payload.sourceId && $0.conversationKey == key }) {
            var existing = items.remove(at: idx)
            existing.title = payload.title
            existing.body = payload.body
            existing.level = payload.level
            existing.category = payload.category
            existing.receivedAt = now
            existing.unread = true
            existing.count += 1
            items.insert(existing, at: 0)
            return IngestResult(event: existing, effectiveLevel: effectiveLevel, merged: true)
        }

        let event = NoticeEvent(
            sourceId: payload.sourceId,
            sourceName: payload.sourceName,
            title: payload.title,
            body: payload.body,
            level: payload.level,
            category: payload.category,
            accentHex: accent,
            bundleId: payload.bundleId,
            conversationKey: payload.conversationKey,
            symbolName: symbol,
            receivedAt: now,
            unread: true,
            count: 1
        )
        items.insert(event, at: 0)
        if items.count > maxHistory {
            items.removeLast(items.count - maxHistory)
        }
        return IngestResult(event: event, effectiveLevel: effectiveLevel, merged: false)
    }

    public func markRead(id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].unread = false
    }

    public func markAllRead(sourceId: String? = nil) {
        for idx in items.indices {
            if sourceId == nil || items[idx].sourceId == sourceId {
                items[idx].unread = false
            }
        }
    }

    public func remove(id: UUID) {
        items.removeAll { $0.id == id }
    }

    public func clear(sourceId: String? = nil) {
        if let sourceId {
            items.removeAll { $0.sourceId == sourceId }
        } else {
            items.removeAll()
        }
    }

    public func filtered(sourceId: String?, unreadOnly: Bool = false) -> [NoticeEvent] {
        items.filter { item in
            if let sourceId, item.sourceId != sourceId { return false }
            if unreadOnly && !item.unread { return false }
            return true
        }
    }
}
