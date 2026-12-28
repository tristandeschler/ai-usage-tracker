import AppKit

/// Opened from Downloads (or anywhere but Applications), the app offers once to move itself into
/// /Applications and reopens from there. Updates and launching at login both need it to stay put.
@MainActor
enum MoveToApplications {
    private static let declinedKey = "moveToApplicationsDeclined"
    private static let destination = URL(fileURLWithPath: "/Applications/Token Tracker.app")

    static func offerIfNeeded() {
        // Debug builds run from the build folder on purpose.
        #if !DEBUG
        let bundle = Bundle.main.bundleURL
        guard !UserDefaults.standard.bool(forKey: declinedKey), !isInApplications(bundle) else { return }

        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Move Token Tracker to Applications?"
        alert.informativeText = "From there it can update itself and open when you log in. This copy goes to the Trash."
        // No default button: a Return meant for another app mustn't move anything.
        alert.addButton(withTitle: "Move to Applications").keyEquivalent = ""
        alert.addButton(withTitle: "Not Now").keyEquivalent = "\u{1b}"
        guard alert.runModal() == .alertFirstButtonReturn else {
            UserDefaults.standard.set(true, forKey: declinedKey)
            return
        }
        move(from: originalURL(of: bundle))
        #endif
    }

    private static func isInApplications(_ bundle: URL) -> Bool {
        bundle.path.hasPrefix("/Applications/") || bundle.path.hasPrefix(NSHomeDirectory() + "/Applications/")
    }

    private static func move(from source: URL) {
        let files = FileManager.default
        // An older copy may be running from Applications.
        for other in NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            where other != .current {
            other.terminate()
        }
        do {
            // Copy next to the destination first, so a failed copy leaves the installed app alone.
            let incoming = destination.deletingLastPathComponent().appendingPathComponent(".Token Tracker-\(UUID().uuidString).app")
            defer { try? files.removeItem(at: incoming) }
            try files.copyItem(at: source, to: incoming)
            if files.fileExists(atPath: destination.path) { try files.trashItem(at: destination, resultingItemURL: nil) }
            try files.moveItem(at: incoming, to: destination)
        } catch {
            let failed = NSAlert()
            failed.messageText = "Token Tracker couldn't be moved"
            failed.informativeText = "Drag it into your Applications folder in Finder, then open it from there."
            failed.runModal()
            return
        }
        try? files.trashItem(at: source, resultingItemURL: nil)
        relaunch()
    }

    /// macOS runs a freshly downloaded app from a random read-only path (App Translocation).
    /// This finds the copy the person actually downloaded.
    private static func originalURL(of bundle: URL) -> URL {
        guard bundle.path.contains("/AppTranslocation/"),
              let handle = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_LAZY),
              let symbol = dlsym(handle, "SecTranslocateCreateOriginalPathForURL") else { return bundle }
        typealias Original = @convention(c) (CFURL, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Unmanaged<CFURL>?
        let original = unsafeBitCast(symbol, to: Original.self)
        return original(bundle as CFURL, nil)?.takeRetainedValue() as URL? ?? bundle
    }

    /// Opens the moved copy once this process has quit, so the two never run side by side.
    private static func relaunch() {
        let pid = ProcessInfo.processInfo.processIdentifier
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$0\"", destination.path]
        try? task.run()
        NSApp.terminate(nil)
    }
}
