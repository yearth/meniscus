import AppKit
import CoreGraphics
import Foundation

/// Detects whether a full-screen app (macOS native full-screen space, browser full-screen video,
/// or borderless full-screen game) currently covers the target screen.
@MainActor
final class FullScreenMonitor {
    private let onChange: (Bool) -> Void
    private var pollTask: Task<Void, Never>?
    private var lastState: Bool = false
    private weak var targetScreen: NSScreen?

    private static let ignoredOwners: Set<String> = [
        "Meniscus",
        "Window Server",
        "Dock",
        "程序坞",
        "Control Center",
        "控制中心",
        "Notification Center",
        "通知中心",
        "SystemUIServer",
        "Wallpaper",
        "墙纸"
    ]

    init(onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
    }

    func start(screen: NSScreen?) {
        self.targetScreen = screen
        stop()

        let wsCenter = NSWorkspace.shared.notificationCenter
        wsCenter.addObserver(self, selector: #selector(handleWorkspaceEvent), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        wsCenter.addObserver(self, selector: #selector(handleWorkspaceEvent), name: NSWorkspace.didActivateApplicationNotification, object: nil)

        evaluateNow()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(700))
                guard !Task.isCancelled, let self else { continue }
                self.evaluateNow()
            }
        }
    }

    func updateScreen(_ screen: NSScreen?) {
        self.targetScreen = screen
        evaluateNow()
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    @objc private func handleWorkspaceEvent() {
        evaluateNow()
    }

    private func evaluateNow() {
        let isFull = detectFullScreen()
        if isFull != lastState {
            lastState = isFull
            onChange(isFull)
        }
    }

    private func detectFullScreen() -> Bool {
        guard let screen = targetScreen ?? NSScreen.main ?? NSScreen.screens.first else { return false }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        let screenCGLeft = screen.frame.minX
        let screenCGTop = primaryHeight - screen.frame.maxY
        let screenW = screen.frame.width
        let screenH = screen.frame.height

        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return false
        }

        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier

        for entry in list {
            let owner = (entry[kCGWindowOwnerName as String] as? String) ?? ""
            if Self.ignoredOwners.contains(owner) { continue }

            // Skip Finder desktop wallpaper window (name empty on layer <= 0 unless it's frontmost full-screen)
            let ownerPID = (entry[kCGWindowOwnerPID as String] as? Int32) ?? 0
            if owner == "Finder" || owner == "访达" {
                if ownerPID != frontPID { continue }
            }

            let layer = (entry[kCGWindowLayer as String] as? Int) ?? 0
            // Standard windows and full-screen video overlays live in layer 0..24 (below menu bar / Meniscus at layer 27)
            guard layer >= 0 && layer < 25 else { continue }

            let alpha = (entry[kCGWindowAlpha as String] as? Double) ?? 1.0
            if alpha <= 0.05 { continue }

            guard let boundsDict = entry[kCGWindowBounds as String] as? [String: Any],
                  let bx = boundsDict["X"] as? Double,
                  let by = boundsDict["Y"] as? Double,
                  let bw = boundsDict["Width"] as? Double,
                  let bh = boundsDict["Height"] as? Double else {
                continue
            }

            // A normal maximized window stops below the menu bar (height <= screenH - 22).
            // True full-screen (native Space or browser/video full-screen) covers the full screen height & top edge.
            let coversWidth = bw >= screenW - 2.0
            let coversHeight = bh >= screenH - 2.0
            let alignedOrigin = abs(bx - screenCGLeft) <= 3.0 && abs(by - screenCGTop) <= 3.0
            if coversWidth && coversHeight && alignedOrigin {
                return true
            }
        }
        return false
    }
}
