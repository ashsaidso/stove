import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = StoveApp()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)   // menu bar only: no Dock icon, no window
    app.run()
}
