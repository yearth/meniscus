import AppKit
import MeniscusCore
import SwiftUI

extension NSScreen {
    var hasPhysicalNotch: Bool {
        safeAreaInsets.top > 0
    }

    /// Pixel-aligned physical notch size on MacBook displays, or menu-bar-fitted virtual notch on external monitors.
    var meniscusNotchSize: CGSize {
        guard safeAreaInsets.top > 0 else {
            let detectedMenuBar = frame.maxY - visibleFrame.maxY
            let fittedHeight: CGFloat
            if detectedMenuBar >= 18 && detectedMenuBar <= 40 {
                // Sit 1pt inside the menu bar hairline so the virtual notch never protrudes into windows below
                fittedHeight = max(22, floor(detectedMenuBar) - 1)
            } else {
                fittedHeight = 24
            }
            return CGSize(width: 204, height: fittedHeight)
        }
        let h = safeAreaInsets.top
        let left = auxiliaryTopLeftArea?.width ?? 0
        let right = auxiliaryTopRightArea?.width ?? 0
        guard left > 0, right > 0 else {
            return CGSize(width: 196, height: h)
        }
        return CGSize(width: frame.width - left - right + 4, height: h)
    }
}

/// Transparent, non-activating floating panel sitting above the macOS menu bar.
/// Inspired by vibe-notch's NotchPanel so collapsed states never steal focus or block menu bar clicks.
final class NotchPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        isOpaque = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        collectionBehavior = [
            .fullScreenAuxiliary,
            .stationary,
            .canJoinAllSpaces,
            .ignoresCycle
        ]
        level = .mainMenu + 3
        allowsToolTipsWhenApplicationIsInactive = true
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class NotchWindowController {
    let controller: IslandController
    private var panel: NotchPanel?
    private var currentScreen: NSScreen?

    private let stageWidth: CGFloat = 672
    private let stageHeight: CGFloat = 340

    private var globalMouseMoveMonitor: Any?
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?
    private var hoverOpenTask: Task<Void, Never>?
    private var hoverCloseTask: Task<Void, Never>?
    private var fullScreenMonitor: FullScreenMonitor?

    init(controller: IslandController) {
        self.controller = controller
        self.controller.onModeChanged = { [weak self] mode in
            self?.syncMouseInteractivity(for: mode)
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    func tearDown() {
        fullScreenMonitor?.stop()
        fullScreenMonitor = nil
        hoverOpenTask?.cancel()
        hoverCloseTask?.cancel()
        if let m = globalMouseMoveMonitor { NSEvent.removeMonitor(m); globalMouseMoveMonitor = nil }
        if let m = globalClickMonitor { NSEvent.removeMonitor(m); globalClickMonitor = nil }
        if let m = localClickMonitor { NSEvent.removeMonitor(m); localClickMonitor = nil }
        panel?.close()
        panel = nil
    }

    func show() {
        guard let screen = preferredScreen() else { return }
        attach(to: screen)
        installMonitors()

        let monitor = FullScreenMonitor { [weak self] isFull in
            self?.controller.setFullScreenActive(isFull)
        }
        monitor.start(screen: screen)
        self.fullScreenMonitor = monitor
    }

    @objc private func handleScreenChange() {
        guard let screen = preferredScreen() else { return }
        attach(to: screen)
        fullScreenMonitor?.updateScreen(screen)
    }

    private func preferredScreen() -> NSScreen? {
        NSScreen.main ?? NSScreen.screens.first
    }

    private func attach(to screen: NSScreen) {
        currentScreen = screen
        controller.configureScreen(notchSize: screen.meniscusNotchSize, hasPhysicalNotch: screen.hasPhysicalNotch)

        let screenFrame = screen.frame
        let panelFrame = NSRect(
            x: screenFrame.midX - stageWidth * 0.5,
            y: screenFrame.maxY - stageHeight,
            width: stageWidth,
            height: stageHeight
        )

        if let panel {
            panel.setFrame(panelFrame, display: true)
            panel.orderFrontRegardless()
            return
        }

        let panel = NotchPanel(contentRect: panelFrame)
        let rootView = IslandRootView(controller: controller, stageSize: CGSize(width: stageWidth, height: stageHeight))
        let hosting = NSHostingController(rootView: rootView)
        hosting.view.wantsLayer = true
        hosting.view.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentViewController = hosting
        panel.setFrame(panelFrame, display: true)
        panel.orderFrontRegardless()
        self.panel = panel
        syncMouseInteractivity(for: controller.mode)
    }

    private func syncMouseInteractivity(for mode: IslandDisplayMode) {
        switch mode {
        case .idle:
            panel?.ignoresMouseEvents = true
            if panel?.isKeyWindow == true {
                panel?.resignKey()
            }
        case .banner, .expanded:
            panel?.ignoresMouseEvents = false
        }
    }

    private func installMonitors() {
        guard globalMouseMoveMonitor == nil else { return }

        globalMouseMoveMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            Task { @MainActor in
                self?.handlePointerMove(NSEvent.mouseLocation)
            }
        }

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] _ in
            Task { @MainActor in
                self?.handleGlobalClick(NSEvent.mouseLocation)
            }
        }

        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .keyDown]) { [weak self] event in
            if event.type == .keyDown {
                let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                if flags == .command && event.charactersIgnoringModifiers == "," {
                    Task { @MainActor in
                        self?.controller.openSettings()
                    }
                    return nil
                }
                if event.keyCode == 53, event.window === self?.panel { // Escape inside notch panel
                    Task { @MainActor in
                        self?.controller.collapseToIdle(keyboard: true)
                    }
                    return nil
                }
            }
            if event.type == .leftMouseDown {
                let loc = NSEvent.mouseLocation
                let isNotchEvent = (event.window === self?.panel)
                Task { @MainActor in
                    self?.handleLocalClick(loc, insideNotchWindow: isNotchEvent)
                }
            }
            return event
        }
    }

    private func activeSurfaceScreenRect() -> CGRect {
        guard let screen = currentScreen ?? preferredScreen() else { return .zero }
        let size = controller.toSize
        let width = max(size.width, 130)
        let height = max(size.height, 26)
        return CGRect(
            x: screen.frame.midX - width * 0.5,
            y: screen.frame.maxY - height,
            width: width,
            height: height
        )
    }

    /// Right-hand mini transport control zone inside the collapsed idle music bar.
    /// Pointer clicks here trigger prev/play-pause/next directly without expanding the drawer.
    private func idleMusicControlsScreenRect() -> CGRect {
        let surface = activeSurfaceScreenRect()
        guard surface.width > 120 else { return .zero }
        let controlsWidth: CGFloat = 66
        return CGRect(
            x: surface.maxX - controlsWidth - 12,
            y: surface.minY,
            width: controlsWidth,
            height: surface.height
        )
    }

    private func handlePointerMove(_ point: NSPoint) {
        if controller.isHiddenIdle {
            hoverOpenTask?.cancel()
            hoverOpenTask = nil
            panel?.ignoresMouseEvents = true
            return
        }

        let hitRect = activeSurfaceScreenRect().insetBy(dx: -10, dy: -8)
        let inside = hitRect.contains(point)

        switch controller.mode {
        case .idle:
            hoverCloseTask?.cancel()
            if controller.isShowingIdleMusic && idleMusicControlsScreenRect().insetBy(dx: -2, dy: -2).contains(point) {
                // Keep collapsed bar interactive ONLY over the mini transport buttons; cancel hover-open
                hoverOpenTask?.cancel()
                hoverOpenTask = nil
                panel?.ignoresMouseEvents = false
                return
            }
            panel?.ignoresMouseEvents = true
            if inside {
                if hoverOpenTask == nil {
                    hoverOpenTask = Task { [weak self] in
                        try? await Task.sleep(for: .milliseconds(260))
                        guard !Task.isCancelled, let self else { return }
                        let loc = NSEvent.mouseLocation
                        let stillInside = self.activeSurfaceScreenRect().insetBy(dx: -12, dy: -10).contains(loc)
                        let overControls = self.controller.isShowingIdleMusic
                            && self.idleMusicControlsScreenRect().insetBy(dx: -2, dy: -2).contains(loc)
                        self.hoverOpenTask = nil
                        if stillInside && !overControls {
                            self.controller.openExpanded()
                        }
                    }
                }
            } else {
                hoverOpenTask?.cancel()
                hoverOpenTask = nil
            }

        case .banner:
            hoverOpenTask?.cancel()
            hoverOpenTask = nil
            hoverCloseTask?.cancel()
            hoverCloseTask = nil

        case .expanded:
            hoverOpenTask?.cancel()
            hoverOpenTask = nil
            if !inside {
                if hoverCloseTask == nil {
                    hoverCloseTask = Task { [weak self] in
                        try? await Task.sleep(for: .milliseconds(280))
                        guard !Task.isCancelled, let self else { return }
                        let stillOutside = !self.activeSurfaceScreenRect().insetBy(dx: -16, dy: -14).contains(NSEvent.mouseLocation)
                        self.hoverCloseTask = nil
                        if stillOutside {
                            self.controller.collapseToIdle()
                        }
                    }
                }
            } else {
                hoverCloseTask?.cancel()
                hoverCloseTask = nil
            }
        }
    }

    private func handleGlobalClick(_ point: NSPoint) {
        if controller.isHiddenIdle { return }
        let hitRect = activeSurfaceScreenRect().insetBy(dx: -6, dy: -6)
        switch controller.mode {
        case .idle:
            if controller.isShowingIdleMusic {
                let controlsRect = idleMusicControlsScreenRect()
                if controlsRect.contains(point) {
                    // Fallback dispatch if click arrived before mouseMoved toggled ignoresMouseEvents
                    if panel?.ignoresMouseEvents == true {
                        let rel = (point.x - controlsRect.minX) / max(controlsRect.width, 1)
                        if rel < 0.33 {
                            controller.previousTrack()
                        } else if rel < 0.67 {
                            controller.togglePlayPause()
                        } else {
                            controller.nextTrack()
                        }
                    }
                    return
                }
            }
            if hitRect.contains(point) {
                controller.openExpanded()
            }
        case .expanded:
            if !hitRect.contains(point) {
                controller.collapseToIdle()
            }
        case .banner:
            break
        }
    }

    private func handleLocalClick(_ point: NSPoint, insideNotchWindow: Bool) {
        guard case .expanded = controller.mode else { return }
        let hitRect = activeSurfaceScreenRect().insetBy(dx: -6, dy: -6)
        if !hitRect.contains(point) {
            controller.collapseToIdle()
        } else if insideNotchWindow {
            panel?.makeKey()
        }
    }
}
