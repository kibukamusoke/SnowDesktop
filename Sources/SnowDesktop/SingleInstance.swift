import AppKit
import Darwin

/// Makes sure only one copy of SnowDesktop runs at a time.
///
/// Two layers:
/// - `LSMultipleInstancesProhibited` in Info.plist stops Finder / `open` / login items
///   from starting a second copy (they just activate the running one).
/// - An exclusive `flock` on a lock file catches everything else (running the binary
///   directly, a copy in another folder, two launches racing). The OS releases the lock
///   automatically when the process exits or crashes, so it can never go stale.
enum SingleInstance {
    /// Passed when the app relaunches itself (e.g. after moving to /Applications):
    /// wait for the old copy to quit instead of treating it as a duplicate.
    static let relaunchFlag = "--relaunched"

    private static var lockFD: Int32 = -1

    /// Returns true if this process is the only instance. Otherwise tells the user and quits.
    @MainActor
    static func ensure() -> Bool {
        let relaunched = CommandLine.arguments.contains(relaunchFlag)
        let deadline = Date().addingTimeInterval(relaunched ? 8 : 0)
        repeat {
            if tryLock() { return true }
            usleep(100_000)
        } while Date() < deadline

        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "SnowDesktop is already running"
        alert.informativeText = "Look for its weather icon in the menu bar."
        alert.addButton(withTitle: "OK")
        alert.runModal()
        NSApp.terminate(nil)
        return false
    }

    private static func tryLock() -> Bool {
        if lockFD == -1 {
            let fm = FileManager.default
            let dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("SnowDesktop", isDirectory: true)
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let path = dir.appendingPathComponent("instance.lock").path
            lockFD = open(path, O_CREAT | O_RDWR, 0o644)
            // If the lock file can't be created at all, don't block the app from running.
            guard lockFD >= 0 else { return true }
        }
        return flock(lockFD, LOCK_EX | LOCK_NB) == 0
    }
}
