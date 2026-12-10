import Foundation
import MeniscusCore

@main
struct MeniscusSelfTest {
    static func main() {
        var failures: [String] = []

        func check(_ condition: @autoclosure () -> Bool, _ message: String) {
            if !condition() {
                failures.append(message)
                fputs("FAIL: \(message)\n", stderr)
            }
        }

        // 1. Bounce curve properties
        check(MotionCurves.bounce(0) == 0, "bounce(0) == 0")
        check(MotionCurves.bounce(1) == 1, "bounce(1) == 1")
        let overshoot = MotionCurves.bounceOvershoot
        check(overshoot > 0.002 && overshoot < 0.005, "bounceOvershoot ~0.32% (got \(overshoot))")
        check(MotionCurves.bounce(0.11) > 0.5, "bounce fast attack past 50% at 11%")

        // 2. Drawer & MoveTurn
        check(MotionCurves.drawer(0) == 0, "drawer(0) == 0")
        check(MotionCurves.drawer(1) == 1, "drawer(1) == 1")
        check(MotionCurves.drawer(0.5) <= 1.0, "drawer never overshoots")

        var turn = MoveTurn()
        turn.started(now: 10.0, duration: 0.36, opening: true, width: 452, height: 336)
        check(turn.turns(now: 10.1, opening: false), "MoveTurn detects opposite direction")
        check(!turn.turns(now: 10.1, opening: true), "MoveTurn ignores same direction")
        let share = turn.share(now: 10.1, opening: false, width: 250, height: 60, toWidth: 224, toHeight: 38)
        check(share >= PanelMotion.redirectMin && share <= 1.0, "MoveTurn share clamped to [0.4, 1.0]")

        // 3. IslandLiquid bounds, screen-edge pinning & two-flash glow
        let liquid = IslandLiquid(form: .notch, width: 396, height: 54)
        check(!liquid.outline.isEmpty, "liquid outline populated")
        check(liquid.settled > 0.5, "liquid settles after 0.5s")
        let outs = liquid.edgeOuts(at: 0.25)
        check(outs.count == liquid.outline.count, "edgeOuts matches outline point count")
        let maxOut = outs.max() ?? 0
        check(maxOut > 0.2 && maxOut <= IslandLiquid.band + 1e-6, "edgeOuts capped at 5pt (got \(maxOut))")
        check(abs(outs.first ?? 1) < 1e-6 && abs(outs.last ?? 1) < 1e-6, "top-docked endpoints pinned at 0")
        check(IslandLiquid.glowAt(0.12) > 0.99, "glowAt first peak at 0.12s")
        check(IslandLiquid.glowAt(0.30) < 0.15, "glowAt dip at 0.30s")
        check(IslandLiquid.glowAt(0.42) > 0.99, "glowAt second peak at 0.42s")
        check(IslandLiquid.glowAt(0.75) == 0, "glowAt ends at 0.75s")

        // 4. Analytic metaball join
        check(IslandLiquid.join(x1: 0, y1: 0, r1: 4, x2: 7, y2: 0, r2: 3, snap: 4, soft: 0.65) != nil, "metaball connects close circles")
        check(IslandLiquid.join(x1: 0, y1: 0, r1: 4, x2: 20, y2: 0, r2: 3, snap: 4, soft: 0.65) == nil, "metaball snaps when separated")

        // 5. NoticeEngine merging & 3-per-10s rate limit
        let engine = NoticeEngine()
        let t0 = Date(timeIntervalSince1970: 1_000)
        let r1 = engine.ingest(NoticePayload(sourceId: "wechat", sourceName: "微信", title: "张三", body: "你好", conversationKey: "wc-1"), now: t0)
        let r2 = engine.ingest(NoticePayload(sourceId: "wechat", sourceName: "微信", title: "张三", body: "在吗", conversationKey: "wc-1"), now: t0.addingTimeInterval(1))
        check(!r1.merged && r2.merged, "conversation merges on matching key")
        check(engine.items.count == 1 && engine.items.first?.count == 2, "merged count incremented")

        let r3 = engine.ingest(NoticePayload(sourceId: "codex", sourceName: "Codex", title: "Task 3"), now: t0.addingTimeInterval(2))
        let r4 = engine.ingest(NoticePayload(sourceId: "codex", sourceName: "Codex", title: "Task 4"), now: t0.addingTimeInterval(3))
        check(r3.effectiveLevel == .flash && r4.effectiveLevel == .plain, "4th flash within 10s downgrades to plain")

        let r5 = engine.ingest(NoticePayload(sourceId: "codex", sourceName: "Codex", title: "审批", level: .persistent), now: t0.addingTimeInterval(4))
        check(r5.effectiveLevel == .persistent, "persistent notice bypasses burst downgrade")

        // 6. Default source accents & symbols (T3 obsidian & Antigravity indigo)
        check(NoticeEvent.defaultAccent(for: "t3", category: .info) == "#D4D4D8", "t3 default accent is obsidian silver")
        check(NoticeEvent.defaultAccent(for: "agy", category: .info) == "#818CF8", "agy default accent is nebula indigo")
        check(NoticeEvent.defaultSymbol(for: "agy", category: .info) == "arrow.up.circle.fill", "agy default symbol")

        // 7. Extensible theme catalog resolution & cycling
        check(IslandThemeCatalog.resolveID(nil) == .obsidianLiquid, "nil theme resolves to default obsidianLiquid")
        check(IslandThemeCatalog.resolveID("swiss-flat") == .swissFlat, "known theme id resolves accurately")
        check(IslandThemeCatalog.resolveID("paper-minimal") == .paperMinimal, "paperMinimal theme id resolves accurately")
        check(IslandThemeCatalog.resolveID("unknown-future-theme") == .obsidianLiquid, "unknown theme falls back safely")
        check(IslandThemeCatalog.nextID(after: .obsidianLiquid) == .swissFlat, "cycle advances from obsidian to flat")
        check(IslandThemeCatalog.nextID(after: .swissFlat) == .paperMinimal, "cycle advances from flat to paper")
        check(IslandThemeCatalog.nextID(after: .paperMinimal) == .obsidianLiquid, "cycle wraps back to obsidian")

        // 8. LRC parser & timeline active line lookup
        let sampleLRC = """
        [ti:晴天]
        [offset:0]
        [00:05.00] 故事的小黄花
        [00:10.50][00:25.00] 从出生那年就飘着
        [00:15.250] 童年的荡秋千
        """
        let parsed = LRCParser.parse(sampleLRC)
        check(parsed.count == 4, "LRC parser expands multi-timestamp lines (got \(parsed.count))")
        check(parsed.first?.text == "故事的小黄花", "LRC parser sorts by time")
        check(LRCParser.activeLineIndex(in: parsed, at: 1.0) == nil, "before first lyric returns nil")
        check(LRCParser.activeLineIndex(in: parsed, at: 11.0) == 1, "active lyric index matches elapsed time")
        check(LRCParser.activeLineIndex(in: parsed, at: 26.0) == 3, "repeated chorus timestamp resolves at end")

        let track = MediaPlaybackState(
            title: "回答",
            artist: "建坤YOUNG",
            duration: 150,
            elapsedTime: 20,
            timestamp: Date(timeIntervalSince1970: 2_000),
            playbackRate: 1.0,
            isPlaying: true
        )
        check(abs(track.estimatedElapsed(at: Date(timeIntervalSince1970: 2_012)) - 32.0) < 0.01, "media elapsed advances while playing")

        if failures.isEmpty {
            print("ALL 36 MeniscusCore checks PASSED.")
        } else {
            fputs("\(failures.count) checks FAILED.\n", stderr)
            exit(1)
        }
    }
}
