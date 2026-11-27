import AppKit
import ServiceManagement

/// The app: a menu bar item and the panel it opens. There is no window and no Dock icon.
/// While the panel is closed, only the item's "cooking" count is kept up to date.
@MainActor
final class StoveApp: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let popover = NSPopover()
    let panel = PanelView()
    private let reader = ChatReader()
    private var chats: [Chat]? = []
    private var timer: Timer?
    private let demo = ProcessInfo.processInfo.environment["STOVE_DEMO"] == "1"

    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--list") {
            ChatReader().explain().forEach { print($0) }
            exit(0)
        }
        if CommandLine.arguments.contains("--measure") {
            measure()
            exit(0)
        }

        setUpStatusItem()
        setUpEditMenu()

        let host = NSViewController()
        host.view = panel
        popover.contentViewController = host
        popover.behavior = .transient
        popover.appearance = NSAppearance(named: .darkAqua)
        popover.delegate = self

        panel.onOpen = { [weak self] chat in
            guard !Shots.running else { return }
            self?.popover.performClose(nil)
            NSWorkspace.shared.open(chat.link)
        }
        panel.onToggleLogin = { [weak self] in self?.toggleLogin() }
        panel.onQuit = { NSApp.terminate(nil) }
        panel.onRelayout = { [weak self] in self?.layoutPanel() }
        panel.favorites = Favorites(saves: !demo)

        refresh()
        schedule(every: 10)
        Shots.start(self)
    }

    private func setUpStatusItem() {
        guard let button = status.button else { return }
        button.image = Self.burstIcon()
        button.imagePosition = .imageLeading
        button.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        button.target = self
        button.action = #selector(togglePanel)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    /// A small 12-ray burst, drawn as a template image so it follows the menu bar's appearance.
    private static func burstIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            NSColor.black.setStroke()
            for i in 0..<12 {
                let angle = Double(i) / 12 * 2 * .pi + 0.13
                let length: CGFloat = i % 2 == 0 ? 7.2 : 6.0
                let ray = NSBezierPath()
                ray.lineWidth = 1.9
                ray.lineCapStyle = .round
                ray.move(to: NSPoint(x: center.x + cos(angle) * 1.6, y: center.y + sin(angle) * 1.6))
                ray.line(to: NSPoint(x: center.x + cos(angle) * length, y: center.y + sin(angle) * length))
                ray.stroke()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Menu bar apps have no Edit menu, so text fields don't get ⌘A, ⌘C, ⌘V, ⌘X or ⌘Z on their own.
    /// An invisible main menu with the standard Edit items provides them.
    private func setUpEditMenu() {
        let edit = NSMenu(title: "Edit")
        let items: [(String, Selector, String)] = [
            ("Undo", Selector(("undo:")), "z"), ("Redo", Selector(("redo:")), "Z"),
            ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
            ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a"),
        ]
        for (title, action, key) in items {
            edit.addItem(withTitle: title, action: action, keyEquivalent: key)
        }
        let main = NSMenu()
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = NSMenu()
        main.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        NSApp.mainMenu = main
    }

    /// Refreshes every 10 s for the count, every 5 s while the panel is open. The tolerance lets macOS
    /// batch the wake-ups.
    private func schedule(every seconds: TimeInterval) {
        timer?.invalidate()
        let t = Timer(timeInterval: seconds, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        t.tolerance = seconds * 0.3
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func refresh() {
        chats = demo ? Demo.chats() : reader.chats()
        let working = chats?.filter(\.working).count ?? 0
        let title = working > 0 ? "\(working)" : ""
        if status.button?.title != title { status.button?.title = title }
        if popover.isShown { layoutPanel() }
    }

    private func layoutPanel() {
        let screen = status.button?.window?.screen ?? NSScreen.main
        let room = (screen?.visibleFrame.height ?? 800) - 40
        let size = panel.update(chats, now: Date(), opensAtLogin: SMAppService.mainApp.status == .enabled,
                                maxHeight: min(680, room))
        if popover.contentSize != size { popover.contentSize = size }
    }

    @objc func togglePanel() {
        if popover.isShown { return popover.performClose(nil) }
        guard let button = status.button else { return }
        refresh()
        layoutPanel()
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        popover.contentViewController?.view.window?.makeFirstResponder(panel.search)
        schedule(every: 5)
    }

    func popoverDidClose(_ notification: Notification) {
        schedule(every: 10)
        if !panel.query.isEmpty { panel.setQuery("") }
    }

    private func toggleLogin() {
        let service = SMAppService.mainApp
        if service.status == .enabled { try? service.unregister() } else { try? service.register() }
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        layoutPanel()
    }

    /// `--measure`: how long a refresh takes, the first one (everything parsed) and later ones (only changes).
    private func measure() {
        let reader = ChatReader()
        var start = Date()
        _ = reader.chats()
        print("first refresh \(Int(Date().timeIntervalSince(start) * 1000)) ms")
        let runs = Int(ProcessInfo.processInfo.environment["MEASURE_N"] ?? "") ?? 30
        start = Date()
        for _ in 0..<runs { _ = reader.chats() }
        print("later refreshes \(String(format: "%.1f", Date().timeIntervalSince(start) * 1000 / Double(runs))) ms each")
    }
}
