import AppKit
import Foundation
import MeniscusCore
import SwiftUI

public enum IslandDisplayMode: Equatable {
    case idle
    case banner(NoticeEvent)
    case expanded
}

public enum ExpandedFocusMode: Equatable {
    case notices
    case music
}

@MainActor
@Observable
public final class IslandController {
    public let engine = NoticeEngine()

    public var mode: IslandDisplayMode = .idle
    public var themeId: IslandThemeID = IslandThemeCatalog.defaultID {
        didSet {
            UserDefaults.standard.set(themeId.rawValue, forKey: "meniscus.themeId")
        }
    }
    public var theme: IslandTheme {
        ThemeRegistry.resolve(themeId)
    }
    public var idleAppearance: IdleAppearance = .notch {
        didSet {
            UserDefaults.standard.set(idleAppearance.rawValue, forKey: "meniscus.idleAppearance")
            scheduleIdleCollapseIfNeeded()
            if idleAppearance == .notch {
                isIdleCollapsed = false
            }
            triggerSurfaceTransition(to: targetSurfaceSize, opening: false)
        }
    }
    public var animationsEnabled: Bool = true {
        didSet { UserDefaults.standard.set(animationsEnabled, forKey: "meniscus.animationsEnabled") }
    }
    public var pixelMascot: PixelMascotStyle = .ripple {
        didSet { UserDefaults.standard.set(pixelMascot.rawValue, forKey: "meniscus.pixelMascot") }
    }
    public var hideInFullScreen: Bool = true {
        didSet {
            UserDefaults.standard.set(hideInFullScreen, forKey: "meniscus.hideInFullScreen")
            if case .idle = mode {
                triggerSurfaceTransition(to: targetSurfaceSize, opening: !isHiddenIdle)
            }
        }
    }
    public private(set) var isFullScreenActive: Bool = false
    public var isIdleCollapsed: Bool = false

    // Filter & focus selection state inside expanded stage
    public var selectedSourceFilter: String? = nil {
        didSet { ensureValidSelection() }
    }
    public var unreadOnly: Bool = false {
        didSet { ensureValidSelection() }
    }
    public var selectedNoticeId: UUID? = nil

    // Snapshot for SwiftUI reactivity
    public var notices: [NoticeEvent] = []
    public var unreadCount: Int = 0
    public var latestUnreadNotice: NoticeEvent? = nil
    public var unreadBadgeSources: [NoticeEvent] = []

    // Active Now Playing & synced lyrics state
    public var mediaState: MediaPlaybackState? = nil
    public var mediaArtwork: NSImage? = nil
    public var lyricLines: [LyricLine] = []
    public var isLoadingLyrics: Bool = false
    public var mediaElapsed: Double = 0
    public var activeLyricIndex: Int? = nil
    public var expandedFocus: ExpandedFocusMode = .notices

    public var onTogglePlayPause: (() -> Void)?
    public var onNextTrack: (() -> Void)?
    public var onPreviousTrack: (() -> Void)?
    public var onSeekMedia: ((Double) -> Void)?
    public var onOpenSettings: (() -> Void)?

    private let lyricsService = LyricsService()
    private var lyricsFetchTask: Task<Void, Never>?
    private var mediaTickerTask: Task<Void, Never>?
    private var lastMediaTrackKey: String = ""

    // Base screen notch geometry
    public var baseNotchSize: CGSize = CGSize(width: 204, height: 24)
    public var hasPhysicalNotch: Bool = false

    // Animated surface geometry driven by BrimDeck Bounce / Drawer / MoveTurn
    public private(set) var fromSize: CGSize = CGSize(width: 204, height: 24)
    public private(set) var toSize: CGSize = CGSize(width: 204, height: 24)
    public private(set) var transitionStart: Double = 0
    public private(set) var transitionDuration: Double = 0
    public private(set) var transitionClosing: Bool = false
    public private(set) var transitionDelayFraction: Double = 0
    private var moveTurn = MoveTurn()

    // Active liquid ripple & glow playback
    public private(set) var activeLiquid: IslandLiquid?
    public private(set) var liquidStartTime: Double = 0
    public private(set) var activeGlowHex: String = "#F0F3F8"
    public private(set) var activeEffectLevel: NoticeLevel = .flash

    // Callback to sync NSPanel hit-testing & screen frame
    public var onModeChanged: ((IslandDisplayMode) -> Void)?

    private var bannerDismissTask: Task<Void, Never>?
    private var persistentReplayTask: Task<Void, Never>?
    private var idleCollapseTask: Task<Void, Never>?
    private var animationStopTask: Task<Void, Never>?

    public var isAnimating: Bool = false

    public init() {
        self.themeId = IslandThemeCatalog.resolveID(
            UserDefaults.standard.string(forKey: "meniscus.themeId"),
            available: ThemeRegistry.all.map(\.id)
        )
        if let raw = UserDefaults.standard.string(forKey: "meniscus.idleAppearance"),
           let saved = IdleAppearance(rawValue: raw) {
            self.idleAppearance = saved
        }
        if UserDefaults.standard.object(forKey: "meniscus.animationsEnabled") != nil {
            self.animationsEnabled = UserDefaults.standard.bool(forKey: "meniscus.animationsEnabled")
        }
        if let raw = UserDefaults.standard.string(forKey: "meniscus.pixelMascot"),
           let savedMascot = PixelMascotStyle(rawValue: raw) {
            self.pixelMascot = savedMascot
        }
        if UserDefaults.standard.object(forKey: "meniscus.hideInFullScreen") != nil {
            self.hideInFullScreen = UserDefaults.standard.bool(forKey: "meniscus.hideInFullScreen")
        }
    }

    public func setFullScreenActive(_ active: Bool) {
        guard active != isFullScreenActive else { return }
        isFullScreenActive = active
        if active {
            if case .expanded = mode {
                collapseToIdle()
            } else if case .idle = mode {
                triggerSurfaceTransition(to: targetSurfaceSize, opening: false)
            }
        } else {
            if case .idle = mode {
                triggerSurfaceTransition(to: targetSurfaceSize, opening: true)
            }
        }
    }

    public func configureScreen(notchSize: CGSize, hasPhysicalNotch: Bool) {
        self.baseNotchSize = notchSize
        self.hasPhysicalNotch = hasPhysicalNotch
        let target = targetSurfaceSize
        self.fromSize = target
        self.toSize = target
        self.transitionDuration = 0
        scheduleIdleCollapseIfNeeded()
    }

    public var targetSurfaceSize: CGSize {
        switch mode {
        case .idle:
            if hideInFullScreen && isFullScreenActive {
                return CGSize(width: 96, height: 2)
            }
            let unreadWidth = max(baseNotchSize.width + 116, 320)
            let musicWidth = max(baseNotchSize.width + 130, 334)
            if hasPhysicalNotch {
                if unreadCount > 0 {
                    return CGSize(width: max(baseNotchSize.width + 136, 336), height: baseNotchSize.height)
                }
                return hasActiveMedia
                    ? CGSize(width: max(baseNotchSize.width + 144, 344), height: baseNotchSize.height)
                    : baseNotchSize
            }
            if isIdleCollapsed && !hasActiveMedia {
                switch idleAppearance {
                case .notch:
                    return unreadCount > 0
                        ? CGSize(width: unreadWidth, height: baseNotchSize.height)
                        : baseNotchSize
                case .indicator:
                    return CGSize(width: 112, height: 6)
                case .hidden:
                    return CGSize(width: 96, height: 2)
                }
            }
            if unreadCount > 0 {
                return CGSize(width: unreadWidth, height: baseNotchSize.height)
            }
            return hasActiveMedia
                ? CGSize(width: musicWidth, height: baseNotchSize.height)
                : baseNotchSize
        case .banner:
            let w = max(baseNotchSize.width + 176, 384)
            return CGSize(width: w, height: max(baseNotchSize.height + 22, 46))
        case .expanded:
            return CGSize(width: 584, height: 264)
        }
    }

    public var hasActiveMedia: Bool {
        mediaState != nil
    }

    public var isShowingIdleMusic: Bool {
        guard case .idle = mode else { return false }
        return unreadCount == 0 && hasActiveMedia && !isHiddenIdle && !isIndicatorIdle
    }

    public var currentLyricText: String? {
        guard let idx = activeLyricIndex, idx >= 0, idx < lyricLines.count else { return nil }
        return lyricLines[idx].text
    }

    public var nextLyricText: String? {
        guard let idx = activeLyricIndex, idx + 1 < lyricLines.count else { return nil }
        return lyricLines[idx + 1].text
    }

    public var idleMusicDisplayText: String {
        if let lyric = currentLyricText, !lyric.isEmpty {
            return lyric
        }
        return mediaState?.trackSummary ?? ""
    }

    public var isHiddenIdle: Bool {
        guard case .idle = mode else { return false }
        if hideInFullScreen && isFullScreenActive { return true }
        if !hasPhysicalNotch, !hasActiveMedia, isIdleCollapsed, idleAppearance == .hidden {
            return true
        }
        return false
    }

    public var isIndicatorIdle: Bool {
        if case .idle = mode, !hasPhysicalNotch, !hasActiveMedia, isIdleCollapsed, idleAppearance == .indicator {
            return true
        }
        return false
    }

    /// Evaluates current interpolated surface size at monotonic timestamp `now`.
    public func currentSize(at now: Double) -> CGSize {
        guard transitionDuration > 0, animationsEnabled else { return toSize }
        let elapsed = now - transitionStart
        if elapsed <= 0 { return fromSize }
        let rawProgress = min(max(elapsed / transitionDuration, 0), 1)
        if rawProgress >= 1 { return toSize }

        let surfaceProgress: Double
        if transitionDelayFraction > 0 {
            if rawProgress <= transitionDelayFraction {
                surfaceProgress = 0
            } else {
                surfaceProgress = (rawProgress - transitionDelayFraction) / (1.0 - transitionDelayFraction)
            }
        } else {
            surfaceProgress = rawProgress
        }

        let eased = transitionClosing
            ? MotionCurves.drawer(surfaceProgress)
            : MotionCurves.bounce(surfaceProgress)

        return CGSize(
            width: fromSize.width + (toSize.width - fromSize.width) * eased,
            height: fromSize.height + (toSize.height - fromSize.height) * eased
        )
    }

    public func currentContentOpacity(at now: Double) -> Double {
        guard transitionDuration > 0, animationsEnabled else { return 1 }
        let raw = min(max((now - transitionStart) / transitionDuration, 0), 1)
        if raw >= 1 { return 1 }
        if transitionClosing {
            // Mirror BrimDeck's compact reveal track: let the shell shrink first, then land collapsed content smoothly to 1.0
            if raw < 0.55 { return 0 }
            return MotionCurves.softOut(min((raw - 0.55) / 0.45, 1.0))
        } else {
            if raw < 0.16 { return 0 }
            return MotionCurves.softOut(min((raw - 0.16) / 0.55, 1.0))
        }
    }

    // MARK: - Ingesting notices

    public func receive(_ payload: NoticePayload) {
        let result = engine.ingest(payload)
        syncSnapshot()

        // If user is currently reading the expanded panel, keep it open and only bump list/dot.
        if case .expanded = mode {
            return
        }

        isIdleCollapsed = false
        idleCollapseTask?.cancel()

        mode = .banner(result.event)
        onModeChanged?(mode)
        triggerSurfaceTransition(to: targetSurfaceSize, opening: true)

        if animationsEnabled && result.effectiveLevel != .plain {
            startLiquidBurst(for: result.event, level: result.effectiveLevel)
        } else {
            activeLiquid = nil
            activeEffectLevel = .plain
        }

        scheduleBannerLifecycle(for: result.event)
    }

    // MARK: - Open / Close panel

    public func openExpanded(keyboard: Bool = false) {
        bannerDismissTask?.cancel()
        persistentReplayTask?.cancel()
        idleCollapseTask?.cancel()
        isIdleCollapsed = false

        guard mode != .expanded else { return }
        if case .banner(let active) = mode {
            selectedNoticeId = active.id
            expandedFocus = .notices
        } else if unreadCount == 0 && hasActiveMedia {
            expandedFocus = .music
        } else {
            expandedFocus = .notices
        }
        ensureValidSelection()
        mode = .expanded
        onModeChanged?(mode)
        triggerSurfaceTransition(to: targetSurfaceSize, opening: true, keyboard: keyboard)
    }

    public func selectNotice(_ notice: NoticeEvent) {
        selectedNoticeId = notice.id
        expandedFocus = .notices
        if notice.unread {
            engine.markRead(id: notice.id)
            syncSnapshot()
        }
    }

    public func copyNoticeBody(_ notice: NoticeEvent) {
        AppActivator.copyNoticeBody(notice)
    }

    public func cyclePixelMascot() {
        let styles: [PixelMascotStyle] = [.ripple, .jellyfish, .clawd]
        if let idx = styles.firstIndex(of: pixelMascot) {
            pixelMascot = styles[(idx + 1) % styles.count]
        } else {
            pixelMascot = .ripple
        }
    }

    public func cycleTheme() {
        themeId = ThemeRegistry.next(after: themeId).id
    }

    public func openSettings() {
        collapseToIdle()
        onOpenSettings?()
    }

    // MARK: - Now Playing & Lyrics

    public func updateMedia(state: MediaPlaybackState?, artwork: NSImage?) {
        mediaState = state
        mediaArtwork = artwork

        guard let state else {
            lyricsFetchTask?.cancel()
            mediaTickerTask?.cancel()
            lyricLines = []
            activeLyricIndex = nil
            mediaElapsed = 0
            isLoadingLyrics = false
            lastMediaTrackKey = ""
            if expandedFocus == .music {
                expandedFocus = .notices
            }
            syncIdleSizeIfNeeded()
            return
        }

        let elapsed = state.estimatedElapsed()
        mediaElapsed = elapsed

        if state.trackKey != lastMediaTrackKey {
            lastMediaTrackKey = state.trackKey
            lyricLines = []
            activeLyricIndex = nil
            isLoadingLyrics = true
            lyricsFetchTask?.cancel()
            let key = state.trackKey
            let snapshot = state
            lyricsFetchTask = Task { [weak self] in
                guard let self else { return }
                let fetched = await self.lyricsService.fetchLyrics(for: snapshot)
                guard !Task.isCancelled, self.mediaState?.trackKey == key else { return }
                self.lyricLines = fetched
                self.isLoadingLyrics = false
                self.refreshLyricCursor()
            }
        } else {
            refreshLyricCursor()
        }

        if state.isPlaying {
            startMediaTickerIfNeeded()
        } else {
            mediaTickerTask?.cancel()
            mediaTickerTask = nil
        }

        syncIdleSizeIfNeeded()
    }

    public func toggleExpandedFocus() {
        guard hasActiveMedia else {
            expandedFocus = .notices
            return
        }
        expandedFocus = (expandedFocus == .music) ? .notices : .music
    }

    public func togglePlayPause() {
        onTogglePlayPause?()
    }

    public func nextTrack() {
        onNextTrack?()
    }

    public func previousTrack() {
        onPreviousTrack?()
    }

    public func seekMedia(to seconds: Double) {
        mediaElapsed = max(0, seconds)
        refreshLyricCursor()
        onSeekMedia?(seconds)
    }

    public func openMediaPlayerApp() {
        guard let bid = mediaState?.bundleIdentifier, !bid.isEmpty else { return }
        collapseToIdle()
        _ = AppActivator.raiseOrReopenApp(bundleIdentifier: bid)
    }

    private func startMediaTickerIfNeeded() {
        guard mediaTickerTask == nil else { return }
        mediaTickerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled, let self else { return }
                guard let state = self.mediaState, state.isPlaying else {
                    self.mediaTickerTask = nil
                    return
                }
                self.mediaElapsed = state.estimatedElapsed()
                self.refreshLyricCursor()
            }
        }
    }

    private func refreshLyricCursor() {
        activeLyricIndex = LRCParser.activeLineIndex(in: lyricLines, at: mediaElapsed)
    }

    private func syncIdleSizeIfNeeded() {
        if case .idle = mode {
            let desired = targetSurfaceSize
            if abs(desired.width - toSize.width) > 0.5 || abs(desired.height - toSize.height) > 0.5 {
                triggerSurfaceTransition(to: desired, opening: desired.width > toSize.width)
            }
        }
    }

    public var selectedNotice: NoticeEvent? {
        let list = filteredNotices
        if let id = selectedNoticeId, let match = list.first(where: { $0.id == id }) {
            return match
        }
        return list.first
    }

    private func ensureValidSelection() {
        let list = filteredNotices
        if let id = selectedNoticeId, list.contains(where: { $0.id == id }) {
            return
        }
        selectedNoticeId = list.first?.id
    }

    public func collapseToIdle(keyboard: Bool = false) {
        bannerDismissTask?.cancel()
        persistentReplayTask?.cancel()

        guard mode != .idle else { return }
        mode = .idle
        onModeChanged?(mode)
        triggerSurfaceTransition(to: targetSurfaceSize, opening: false, keyboard: keyboard)
        scheduleIdleCollapseIfNeeded()
    }

    public func toggleExpanded(keyboard: Bool = false) {
        if case .expanded = mode {
            collapseToIdle(keyboard: keyboard)
        } else {
            openExpanded(keyboard: keyboard)
        }
    }

    public func activateNotice(_ notice: NoticeEvent) {
        engine.markRead(id: notice.id)
        syncSnapshot()
        collapseToIdle()
        AppActivator.openTargetApp(for: notice)
    }

    public func markRead(id: UUID) {
        engine.markRead(id: id)
        syncSnapshot()
    }

    public func markAllRead() {
        engine.markAllRead(sourceId: selectedSourceFilter)
        syncSnapshot()
    }

    public func removeNotice(_ notice: NoticeEvent) {
        engine.remove(id: notice.id)
        syncSnapshot()
    }

    public func clearNotices() {
        engine.clear(sourceId: selectedSourceFilter)
        syncSnapshot()
    }

    public var filteredNotices: [NoticeEvent] {
        engine.filtered(sourceId: selectedSourceFilter, unreadOnly: unreadOnly)
    }

    public var sourceFilters: [(id: String, name: String)] {
        engine.sourceFilters
    }

    // MARK: - Demo notifications

    public func sendDemoNotice(kind: String) {
        receive(DemoNoticeFactory.payload(for: kind))
    }

    // MARK: - Private helpers

    private func syncSnapshot() {
        notices = engine.items
        unreadCount = engine.unreadCount
        latestUnreadNotice = notices.first(where: \.unread)

        var seenSources = Set<String>()
        var badges: [NoticeEvent] = []
        for item in notices where item.unread {
            if seenSources.insert(item.sourceId).inserted {
                badges.append(item)
                if badges.count >= 3 { break }
            }
        }
        // Newest on the right (BrimDeck convention)
        unreadBadgeSources = badges.reversed()

        if case .idle = mode {
            let desired = targetSurfaceSize
            if abs(desired.width - toSize.width) > 0.5 || abs(desired.height - toSize.height) > 0.5 {
                triggerSurfaceTransition(to: desired, opening: desired.width > toSize.width)
            }
        }
    }

    private func triggerSurfaceTransition(to target: CGSize, opening: Bool, keyboard: Bool = false) {
        let now = CACurrentMediaTime()
        let current = currentSize(at: now)
        let turned = moveTurn.turns(now: now, opening: opening)
        let share = moveTurn.share(
            now: now, opening: opening,
            width: current.width, height: current.height,
            toWidth: target.width, toHeight: target.height
        )
        let baseDur = PanelMotion.duration(closing: !opening, keyboard: keyboard)
        let dur = animationsEnabled ? baseDur * share : 0

        fromSize = current
        toSize = target
        transitionStart = now
        transitionDuration = dur
        transitionClosing = !opening
        transitionDelayFraction = (!opening && !keyboard) ? PanelMotion.closeSurfaceStart(turned: turned) : 0
        moveTurn.started(now: now, duration: dur, opening: opening, width: target.width, height: target.height)
        bumpAnimationWindow(for: dur + 0.1)
    }

    private func startLiquidBurst(for event: NoticeEvent, level: NoticeLevel) {
        let size = targetSurfaceSize
        let form: IslandForm = isIndicatorIdle ? .line : .notch
        let shoulder: Double = size.height <= 32 ? min(11.0, size.height * 0.44) : 15.0
        let corner: Double = size.height <= 32 ? min(9.5, size.height * 0.40) : 13.5
        let liquid = IslandLiquid(
            form: form,
            width: size.width,
            height: size.height,
            seed: IslandLiquid.designSeed,
            liquid: true,
            corner: corner,
            shoulder: shoulder
        )
        activeLiquid = liquid
        liquidStartTime = CACurrentMediaTime()
        activeGlowHex = event.accentHex
        activeEffectLevel = level
        bumpAnimationWindow(for: liquid.total + 0.15)
    }

    private func scheduleBannerLifecycle(for event: NoticeEvent) {
        bannerDismissTask?.cancel()
        persistentReplayTask?.cancel()

        let staySeconds: Double
        if hideInFullScreen && isFullScreenActive {
            // Brief non-persistent peek in full screen, then hide completely
            staySeconds = event.level == .persistent ? 6.0 : 3.8
        } else {
            staySeconds = event.level == .persistent ? 60.0 : 3.8
        }
        bannerDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(staySeconds))
            guard !Task.isCancelled, let self else { return }
            if case .banner(let active) = self.mode, active.id == event.id {
                self.collapseToIdle()
            }
        }

        if event.level == .persistent && animationsEnabled {
            persistentReplayTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(3.2))
                    guard !Task.isCancelled, let self else { return }
                    if case .banner(let active) = self.mode, active.id == event.id {
                        self.startLiquidBurst(for: event, level: .persistent)
                    } else {
                        return
                    }
                }
            }
        }
    }

    private func scheduleIdleCollapseIfNeeded() {
        idleCollapseTask?.cancel()
        guard !hasPhysicalNotch, idleAppearance != .notch else {
            isIdleCollapsed = false
            return
        }
        idleCollapseTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5.0))
            guard !Task.isCancelled, let self else { return }
            if case .idle = self.mode {
                self.isIdleCollapsed = true
                self.triggerSurfaceTransition(to: self.targetSurfaceSize, opening: false)
            }
        }
    }

    private func bumpAnimationWindow(for seconds: Double) {
        isAnimating = true
        animationStopTask?.cancel()
        let wait = max(seconds, 0.2)
        animationStopTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, let self else { return }
            let now = CACurrentMediaTime()
            let transDone = self.transitionDuration <= 0 || (now - self.transitionStart) >= self.transitionDuration
            let liquidDone = self.activeLiquid.map { $0.isFinished(at: now - self.liquidStartTime) } ?? true
            if transDone && liquidDone {
                self.isAnimating = false
            }
        }
    }
}
