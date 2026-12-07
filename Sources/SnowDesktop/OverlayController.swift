import AppKit
import SpriteKit

/// A borderless, transparent, click-through window covering one display.
final class OverlayWindow: NSWindow {
    private(set) var skView: SKView!
    private(set) var scene: WeatherScene!

    static func make(for screen: NSScreen) -> OverlayWindow {
        let w = OverlayWindow(contentRect: screen.frame, styleMask: .borderless,
                              backing: .buffered, defer: false)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.ignoresMouseEvents = true
        w.isReleasedWhenClosed = false
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]

        let size = screen.frame.size
        let view = SKView(frame: NSRect(origin: .zero, size: size))
        view.allowsTransparency = true
        view.preferredFramesPerSecond = 30
        view.ignoresSiblingOrder = true
        view.autoresizingMask = [.width, .height]

        let scene = WeatherScene(size: size)
        w.contentView = view
        view.presentScene(scene)
        w.skView = view
        w.scene = scene
        w.setFrame(screen.frame, display: false)
        return w
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Owns one overlay window per display, and pauses rendering whenever nobody can see it.
@MainActor
final class OverlayController {
    private var windows: [OverlayWindow] = []
    private var params: SceneParams?
    private var aboveWindows = false
    private var screensAsleep = false
    private var locked = false
    private var tokens: [NSObjectProtocol] = []

    var pauseOnLowPower = true { didSet { updatePause() } }
    /// Called after the Mac wakes, so the app can refresh the weather.
    var onWake: (() -> Void)?

    func start(aboveWindows: Bool) {
        self.aboveWindows = aboveWindows
        rebuildWindows()

        let app = NotificationCenter.default
        let ws = NSWorkspace.shared.notificationCenter
        let dist = DistributedNotificationCenter.default()

        observe(app, NSApplication.didChangeScreenParametersNotification) { $0.rebuildWindows() }
        observe(app, NSWindow.didChangeOcclusionStateNotification) { $0.updatePause() }
        observe(app, Notification.Name.NSProcessInfoPowerStateDidChange) { $0.updatePause() }
        observe(ws, NSWorkspace.screensDidSleepNotification) { $0.screensAsleep = true; $0.updatePause() }
        observe(ws, NSWorkspace.screensDidWakeNotification) { $0.screensAsleep = false; $0.updatePause() }
        observe(ws, NSWorkspace.didWakeNotification) { $0.onWake?() }
        observe(dist, Notification.Name("com.apple.screenIsLocked")) { $0.locked = true; $0.updatePause() }
        observe(dist, Notification.Name("com.apple.screenIsUnlocked")) { $0.locked = false; $0.updatePause() }
    }

    func apply(_ p: SceneParams) {
        params = p
        windows.forEach { $0.scene.apply(p) }
        updatePause()
    }

    private var pileEnabled = true

    func setPileEnabled(_ on: Bool) {
        pileEnabled = on
        windows.forEach { $0.scene.pileEnabled = on }
        updatePause()
    }

    func clearPile() {
        windows.forEach { $0.scene.clearPile() }
    }

    func setAboveWindows(_ above: Bool) {
        aboveWindows = above
        windows.forEach { $0.level = level }
    }

    private var level: NSWindow.Level {
        if aboveWindows {
            return .statusBar   // over app windows, below menus
        }
        // On the wallpaper: above desktop icons, below every app window.
        return NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    }

    private func rebuildWindows() {
        windows.forEach { $0.orderOut(nil); $0.close() }
        windows = NSScreen.screens.map { OverlayWindow.make(for: $0) }
        for w in windows {
            w.level = level
            w.scene.pileEnabled = pileEnabled
            // Once the last flake has fallen and the pile has melted, stop rendering entirely.
            w.scene.onIdleChange = { [weak self] in
                Task { @MainActor in self?.updatePause() }
            }
            if let p = params { w.scene.apply(p) }
            w.orderFrontRegardless()
        }
        updatePause()
    }

    private func updatePause() {
        let lowPower = pauseOnLowPower && ProcessInfo.processInfo.isLowPowerModeEnabled
        let globallyPaused = screensAsleep || locked || lowPower
        for w in windows {
            if w.scene.isIdle {
                // Nothing to draw: take the window off screen entirely rather than just
                // pausing it. A paused SKView that hasn't rendered yet shows an opaque
                // white surface instead of being transparent.
                w.skView.isPaused = true
                if w.isVisible { w.orderOut(nil) }
                continue
            }
            if !w.isVisible { w.orderFrontRegardless() }
            w.alphaValue = lowPower ? 0 : 1    // don't leave frozen snow on screen
            // Only pause for occlusion once the scene has drawn at least once, for the same reason.
            let occluded = w.scene.hasRendered && !w.occlusionState.contains(.visible)
            w.skView.isPaused = globallyPaused || occluded
        }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         _ handler: @escaping @MainActor (OverlayController) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                handler(self)
            }
        }
        tokens.append(token)
    }
}
