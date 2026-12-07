import AppKit
import ServiceManagement

/// First-run install behaviour:
/// 1. If launched straight from the mounted DMG (or Downloads etc.), offer to move itself
///    into /Applications and relaunch from there.
/// 2. The first time it runs from /Applications, turn on Launch at Login automatically.
///    (The user can switch it off in the menu; we never re-enable it after that.)
enum Installer {
    private static let didAutoEnableLoginKey = "didAutoEnableLaunchAtLogin"

    static var isInApplications: Bool {
        let path = Bundle.main.bundleURL.resolvingSymlinksInPath().path
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return path.hasPrefix("/Applications/") || path.hasPrefix(home + "/Applications/")
    }

    /// Returns true if the app is relaunching from /Applications (caller should stop setup).
    @MainActor
    static func runFirstLaunchChecks() -> Bool {
        let bundleURL = Bundle.main.bundleURL
        // Only offer to move a real .app bundle, not a bare binary run from Xcode / swift run.
        guard bundleURL.pathExtension == "app" else { return false }

        if !isInApplications {
            return offerMoveToApplications(from: bundleURL)
        }

        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: didAutoEnableLoginKey) {
            defaults.set(true, forKey: didAutoEnableLoginKey)
            if SMAppService.mainApp.status != .enabled {
                try? SMAppService.mainApp.register()
            }
        }
        return false
    }

    @MainActor
    private static func offerMoveToApplications(from source: URL) -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Move SnowDesktop to Applications?"
        alert.informativeText = "SnowDesktop works best from your Applications folder, which also lets it start automatically when you log in."
        alert.addButton(withTitle: "Move to Applications")
        alert.addButton(withTitle: "Not Now")
        guard alert.runModal() == .alertFirstButtonReturn else { return false }

        let fm = FileManager.default
        let destination = URL(fileURLWithPath: "/Applications").appendingPathComponent(source.lastPathComponent)
        do {
            if fm.fileExists(atPath: destination.path) {
                // Quit any running copy at the destination, then replace it.
                for app in NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
                    where app.bundleURL?.resolvingSymlinksInPath() == destination.resolvingSymlinksInPath() {
                    app.terminate()
                }
                try fm.trashItem(at: destination, resultingItemURL: nil)
            }
            try fm.copyItem(at: source, to: destination)
        } catch {
            let fail = NSAlert()
            fail.messageText = "Couldn't move SnowDesktop"
            fail.informativeText = "\(error.localizedDescription)\n\nDrag SnowDesktop into your Applications folder in Finder instead."
            fail.runModal()
            return false
        }

        // Only one instance may run, so relaunch from a tiny helper shell that waits
        // a moment for this copy to quit, then opens the one in /Applications.
        let relauncher = Process()
        relauncher.executableURL = URL(fileURLWithPath: "/bin/sh")
        relauncher.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\" --args \(SingleInstance.relaunchFlag)",
                                destination.path]
        try? relauncher.run()
        NSApp.terminate(nil)
        return true
    }
}
