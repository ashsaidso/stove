import AppKit

/// `--shots <folder>` opens the panel once, saves screenshots of it and of the menu bar item, then quits.
/// Handy for checking the design. Clicking a chat does nothing in this mode.
@MainActor
enum Shots {
    static let running = CommandLine.arguments.contains("--shots")

    static func start(_ app: StoveApp) {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--shots") else { return }
        let folder = arguments.indices.contains(index + 1) ? arguments[index + 1] : "."

        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            if let itemWindow = app.status.button?.window {
                let frame = itemWindow.frame
                let screenTop = NSScreen.screens[0].frame.maxY
                capture(["-R\(Int(frame.minX) - 8),\(Int(screenTop - frame.maxY)),\(Int(frame.width) + 16),\(Int(frame.height))",
                         "\(folder)/icon.png"])
            }
            app.togglePanel()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                if let panelWindow = panelWindowNumber() {
                    capture(["-o", "-l\(panelWindow)", "\(folder)/panel.png"])
                }
                exit(0)
            }
        }
    }

    /// The panel is this app's only window taller than the menu bar.
    private static func panelWindowNumber() -> Int? {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let pid = getpid()
        return windows.first { window in
            guard (window[kCGWindowOwnerPID as String] as? Int32) == pid,
                  let bounds = window[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
            return (bounds["Height"] ?? 0) > 60
        }?[kCGWindowNumber as String] as? Int
    }

    private static func capture(_ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-x"] + arguments
        try? process.run()
        process.waitUntilExit()
    }
}
