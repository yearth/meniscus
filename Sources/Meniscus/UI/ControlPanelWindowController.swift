import AppKit
import SwiftUI

/// Hosts the native macOS Meniscus Control Panel window with full-size dark chrome,
/// clean close-without-quit semantics, and automatic status refresh on focus.
@MainActor
final class ControlPanelWindowController: NSObject, NSWindowDelegate {
    private let store: ControlPanelStore
    private var window: NSWindow?
    private var hasPositioned = false

    init(store: ControlPanelStore) {
        self.store = store
        super.init()
    }

    func show(tab: ControlPanelTab? = nil) {
        if let tab {
            store.selectedTab = tab
        }
        store.refresh()

        let win = ensureWindow()
        if !hasPositioned {
            win.center()
            hasPositioned = true
        }
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        window?.orderOut(nil)
    }

    func tearDown() {
        window?.delegate = nil
        window?.close()
        window = nil
    }

    private func ensureWindow() -> NSWindow {
        if let existing = window {
            return existing
        }

        let contentRect = NSRect(x: 0, y: 0, width: 740, height: 540)
        let win = NSWindow(
            contentRect: contentRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = "Meniscus 控制面板"
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isMovableByWindowBackground = true
        win.isReleasedWhenClosed = false
        win.minSize = NSSize(width: 660, height: 460)
        win.appearance = NSAppearance(named: .darkAqua)
        win.backgroundColor = NSColor(red: 0.055, green: 0.055, blue: 0.065, alpha: 1.0)
        win.delegate = self

        let hosting = NSHostingController(rootView: ControlPanelView(store: store))
        win.contentViewController = hosting
        self.window = win
        return win
    }

    func windowDidBecomeKey(_ notification: Notification) {
        store.refresh()
    }
}
