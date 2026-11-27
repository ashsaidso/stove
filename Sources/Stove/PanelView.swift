import AppKit

/// The panel under the menu bar item: a search field, then Cooking now, Favorites, Latest and Projects.
///
/// The list is plain views, rebuilt only when the chats, the minute (for relative times), the search or a
/// setting changes. The search field lives outside the list, so typing never rebuilds it.
final class PanelView: NSView, NSTextFieldDelegate {
    static let width: CGFloat = 384

    var onOpen: ((Chat) -> Void)?
    var onToggleLogin: (() -> Void)?
    var onQuit: (() -> Void)?
    /// Called when the content changed size on its own (a project opened, a favorite moved).
    var onRelayout: (() -> Void)?
    var favorites = Favorites(saves: false)

    let search = NSTextField()
    private(set) var query = ""

    private let scrollView = NSScrollView()
    private let list = FlippedView()
    private let searchBox = FlippedView()
    private let footer = FlippedView()
    private let footerLine = NSView()
    private let loginButton = NSButton()
    private let quitButton = NSButton()

    private let padding: CGFloat = 16
    private let searchHeight: CGFloat = 54
    private let footerHeight: CGFloat = 44
    private let maxProjects = 15
    private let maxChatsPerProject = 15
    private let maxSearchResults = 40

    /// What the list was last built from; a rebuild happens only when this changes.
    private var builtFrom: (chats: [Chat]?, minute: Int, opensAtLogin: Bool)?
    /// Open projects. The most recent one starts open.
    private var openProjects: Set<String>?
    private var currentSection = ""
    private weak var rowUnderPointer: RowView?

    private var latestCount: Int {
        get {
            let saved = UserDefaults.standard.integer(forKey: "latestCount")
            return CountPicker.choices.contains(saved) ? saved : 10
        }
        set { UserDefaults.standard.set(newValue, forKey: "latestCount") }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = Style.background.cgColor

        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.documentView = list
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(listDidScroll),
                                               name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
        addSubview(scrollView)

        setUpSearch()
        setUpFooter()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }

    private func setUpSearch() {
        searchBox.wantsLayer = true
        searchBox.layer?.backgroundColor = Style.raised.cgColor
        searchBox.layer?.cornerRadius = 10
        searchBox.layer?.cornerCurve = .continuous
        searchBox.layer?.borderColor = Style.hairline.cgColor
        searchBox.layer?.borderWidth = 1

        let magnifier = NSImageView(image: NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)!
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold))!)
        magnifier.contentTintColor = Style.tertiary
        magnifier.frame = NSRect(x: 11, y: 9, width: 16, height: 16)
        searchBox.addSubview(magnifier)

        search.isBordered = false
        search.drawsBackground = false
        search.focusRingType = .none
        search.font = Style.text(13.5)
        search.textColor = Style.primary
        search.placeholderAttributedString = NSAttributedString(string: "Search chats and projects", attributes: [
            .font: Style.text(13.5), .foregroundColor: Style.tertiary,
        ])
        search.delegate = self
        searchBox.addSubview(search)
        addSubview(searchBox)
    }

    private func setUpFooter() {
        footerLine.wantsLayer = true
        footerLine.layer?.backgroundColor = Style.hairline.cgColor
        footer.addSubview(footerLine)
        for button in [loginButton, quitButton] {
            button.isBordered = false
            button.target = self
            footer.addSubview(button)
        }
        loginButton.action = #selector(toggleLogin)
        quitButton.action = #selector(quit)
        quitButton.attributedTitle = NSAttributedString(string: "quit", attributes: [
            .font: Style.text(12.5, .medium), .foregroundColor: Style.tertiary,
        ])
        addSubview(footer)
    }

    // MARK: - Updating

    /// Rebuilds the list if anything it shows changed, lays out the panel, and returns its size.
    @discardableResult
    func update(_ chats: [Chat]?, now: Date, opensAtLogin: Bool, maxHeight: CGFloat) -> NSSize {
        let minute = Int(now.timeIntervalSince1970 / 60)
        if builtFrom == nil || builtFrom!.chats != chats || builtFrom!.minute != minute || builtFrom!.opensAtLogin != opensAtLogin {
            builtFrom = (chats, minute, opensAtLogin)
            rebuild(chats, now: now, opensAtLogin: opensAtLogin)
        }
        let listHeight = min(list.frame.height, maxHeight - footerHeight - searchHeight)
        let size = NSSize(width: Self.width, height: (listHeight + footerHeight + searchHeight).rounded())
        searchBox.frame = NSRect(x: padding, y: 14, width: size.width - padding * 2, height: 34)
        search.frame = NSRect(x: 33, y: 8, width: searchBox.frame.width - 42, height: 18)
        scrollView.frame = NSRect(x: 0, y: searchHeight, width: size.width, height: size.height - footerHeight - searchHeight)
        footer.frame = NSRect(x: 0, y: size.height - footerHeight, width: size.width, height: footerHeight)
        return size
    }

    func setQuery(_ text: String) {
        query = text
        if search.stringValue != text { search.stringValue = text }
        invalidate()
    }

    func controlTextDidChange(_ notification: Notification) {
        setQuery(search.stringValue)
    }

    private func invalidate() {
        builtFrom = nil
        onRelayout?()
    }

    private func toggleProject(_ key: String) {
        if openProjects!.contains(key) { openProjects!.remove(key) } else { openProjects!.insert(key) }
        invalidate()
    }

    @objc private func toggleLogin() { onToggleLogin?() }
    @objc private func quit() { onQuit?() }

    /// Scrolling moves rows under a still pointer without sending them exit events, so the highlight is
    /// recomputed on every scroll, with a tick each time a new row arrives under the pointer.
    @objc private func listDidScroll() {
        Sounds.lastScroll = Date()
        let pointer = window.map { list.convert($0.mouseLocationOutsideOfEventStream, from: nil) }
        var under: RowView?
        for case let row as RowView in list.subviews {
            let hovered = pointer.map { row.frame.contains($0) } ?? false
            row.setHovered(hovered)
            if hovered { under = row }
        }
        if let under, under !== rowUnderPointer { Sounds.playTick() }
        rowUnderPointer = under
    }

    // MARK: - Building the list

    private func rebuild(_ chats: [Chat]?, now: Date, opensAtLogin: Bool) {
        list.subviews.forEach { $0.removeFromSuperview() }
        var y: CGFloat = 10
        let all = chats ?? []

        let words = query.lowercased().split(separator: " ").map(String.init)
        if !words.isEmpty {
            let matches = all.filter { chat in
                let text = (chat.title + " " + chat.project).lowercased()
                return words.allSatisfy(text.contains)
            }
            y = addSection(matches.isEmpty ? "NO MATCHES" : "\(matches.count) RESULT\(matches.count == 1 ? "" : "S")", at: y)
            for chat in matches.prefix(maxSearchResults) { y = addChatRow(chat, now: now, at: y) }
            finishLayout(height: y, opensAtLogin: opensAtLogin)
            return
        }

        y = addCookingNow(chats, now: now, at: y)

        let favoriteChats = all.filter { favorites.chats.contains($0.id) }
        if !favoriteChats.isEmpty {
            y = addSection("FAVORITES", at: y)
            for chat in favoriteChats { y = addChatRow(chat, now: now, at: y) }
            y += 12
        }

        let idle = all.filter { !$0.working }
        if !idle.isEmpty {
            y = addLatest(Array(idle.prefix(latestCount)), now: now, at: y)
            y = addProjects(idle, now: now, at: y)
        }
        finishLayout(height: y, opensAtLogin: opensAtLogin)
    }

    private func addCookingNow(_ chats: [Chat]?, now: Date, at top: CGFloat) -> CGFloat {
        let working = chats?.filter(\.working) ?? []
        let heading = makeLabel(working.isEmpty ? "Nothing cooking" : "Cooking now", Style.text(15, .semibold), Style.primary)
        heading.frame.origin = NSPoint(x: padding, y: top)
        list.addSubview(heading)
        if !working.isEmpty {
            let count = Badge("\(working.count)", color: Style.background, fill: Style.live)
            count.frame.origin = NSPoint(x: heading.frame.maxX + 8, y: top + (heading.frame.height - count.frame.height) / 2)
            list.addSubview(count)
        }
        var y = heading.frame.maxY + 4

        guard chats != nil, !working.isEmpty else {
            let note = makeLabel(chats == nil ? "Can't find the Claude app's chats on this Mac" : "Your agents are chilling",
                                 Style.text(13), Style.tertiary)
            note.frame.origin = NSPoint(x: padding, y: y)
            list.addSubview(note)
            return note.frame.maxY + 18
        }

        y += 8
        for chat in working {
            let card = CookingCard(chat, now: now, width: Self.width - padding * 2)
            card.frame.origin = NSPoint(x: padding, y: y)
            card.onOpen = { [weak self] in self?.onOpen?(chat) }
            list.addSubview(card)
            y = card.frame.maxY + 10
        }
        return y + 8
    }

    private func addLatest(_ chats: [Chat], now: Date, at top: CGFloat) -> CGFloat {
        var y = addSection("LATEST", at: top)
        let picker = CountPicker(selected: latestCount)
        picker.frame.origin = NSPoint(x: Self.width - padding - picker.frame.width, y: top - 3)
        picker.identifier = NSUserInterfaceItemIdentifier("latest-count")
        picker.onPick = { [weak self] count in
            self?.latestCount = count
            self?.invalidate()
        }
        list.addSubview(picker)
        for chat in chats { y = addChatRow(chat, now: now, at: y) }
        return y + 12
    }

    /// Favorite projects first, then the most recently active ones, up to `maxProjects`.
    private func addProjects(_ chats: [Chat], now: Date, at top: CGFloat) -> CGFloat {
        var order: [String] = []
        var chatsByProject: [String: [Chat]] = [:]
        for chat in chats {
            if chatsByProject[chat.projectKey] == nil { order.append(chat.projectKey) }
            chatsByProject[chat.projectKey, default: []].append(chat)
        }
        let pinned = order.filter(favorites.projects.contains)
        let others = order.filter { !favorites.projects.contains($0) }
        order = pinned + others.prefix(max(0, maxProjects - pinned.count))
        if openProjects == nil { openProjects = Set(order.prefix(1)) }

        var y = addSection("PROJECTS", at: top)
        let rowWidth = Self.width - padding * 2 + 8
        for key in order {
            let projectChats = Array(chatsByProject[key]!.prefix(maxChatsPerProject))
            let isOpen = openProjects!.contains(key)
            let isFavorite = favorites.projects.contains(key)

            let header = ProjectHeader(projectChats[0], count: projectChats.count, isOpen: isOpen, isFavorite: isFavorite,
                                       now: now, width: rowWidth)
            header.frame.origin = NSPoint(x: padding - 4, y: y)
            header.rowID = "project:" + key
            header.onOpen = { [weak self] in self?.toggleProject(key) }
            header.favorite = FavoriteState(isFavorite: isFavorite) { [weak self, weak header] in
                self?.animateFavoriteChange(from: header, adding: !isFavorite) { self?.favorites.toggleProject(key) }
            }
            list.addSubview(header)
            y = header.frame.maxY + 2
            guard isOpen else { continue }

            let groupTop = y
            for chat in projectChats {
                let isFavoriteChat = favorites.chats.contains(chat.id)
                let row = SessionRow(chat, now: now, isFavorite: isFavoriteChat, width: Self.width - padding * 2 - 18)
                row.frame.origin = NSPoint(x: padding + 22, y: y)
                row.rowID = "project-chat:" + chat.id
                row.onOpen = { [weak self] in self?.onOpen?(chat) }
                row.favorite = FavoriteState(isFavorite: isFavoriteChat) { [weak self, weak row] in
                    self?.animateFavoriteChange(from: row, adding: !isFavoriteChat) { self?.favorites.toggleChat(chat.id) }
                }
                list.addSubview(row)
                y = row.frame.maxY + 1
            }
            let guide = NSView(frame: NSRect(x: padding + 12, y: groupTop + 2, width: 1, height: y - groupTop - 4))
            guide.wantsLayer = true
            guide.layer?.backgroundColor = Style.hairline.withAlphaComponent(0.16).cgColor
            list.addSubview(guide)
            y += 6
        }
        return y
    }

    private func addSection(_ title: String, at y: CGFloat) -> CGFloat {
        currentSection = title
        let label = makeLabel(title, Style.text(10.5, .semibold), Style.tertiary)
        label.identifier = NSUserInterfaceItemIdentifier("section:" + title)
        label.frame.origin = NSPoint(x: padding, y: y)
        list.addSubview(label)
        return label.frame.maxY + 6
    }

    private func addChatRow(_ chat: Chat, now: Date, at y: CGFloat) -> CGFloat {
        let isFavorite = favorites.chats.contains(chat.id)
        let row = ChatRow(chat, now: now, isFavorite: isFavorite, width: Self.width - padding * 2 + 8)
        row.frame.origin = NSPoint(x: padding - 4, y: y)
        row.rowID = currentSection + ":" + chat.id
        row.onOpen = { [weak self] in self?.onOpen?(chat) }
        row.favorite = FavoriteState(isFavorite: isFavorite) { [weak self, weak row] in
            self?.animateFavoriteChange(from: row, adding: !isFavorite) { self?.favorites.toggleChat(chat.id) }
        }
        list.addSubview(row)
        return row.frame.maxY + 1
    }

    private func finishLayout(height: CGFloat, opensAtLogin: Bool) {
        let width = Self.width
        list.frame = NSRect(x: 0, y: 0, width: width, height: height + 10)
        loginButton.attributedTitle = NSAttributedString(string: opensAtLogin ? "●  opens at login" : "○  open at login", attributes: [
            .font: Style.text(12.5, .medium), .foregroundColor: opensAtLogin ? Style.live : Style.tertiary,
        ])
        loginButton.sizeToFit()
        quitButton.sizeToFit()
        footerLine.frame = NSRect(x: 0, y: 0, width: width, height: 1)
        loginButton.frame.origin = NSPoint(x: padding - 2, y: (footerHeight - loginButton.frame.height) / 2)
        quitButton.frame.origin = NSPoint(x: width - padding - quitButton.frame.width + 2,
                                          y: (footerHeight - quitButton.frame.height) / 2)
    }

    // MARK: - Favorite animation

    /// Applies a favorite change and animates the list into its new state: views that stayed slide from
    /// their old positions, a newly added favorite arrives from the clicked row, and a heart burst (or break)
    /// plays where the click happened.
    private func animateFavoriteChange(from source: RowView?, adding: Bool, _ change: () -> Void) {
        func key(of view: NSView) -> String? { (view as? RowView)?.rowID ?? view.identifier?.rawValue }

        var oldFrames: [String: NSRect] = [:]
        for view in list.subviews {
            if let key = key(of: view) { oldFrames[key] = view.frame }
        }
        let sourceFrame = source?.frame
        let heartCenter = source.flatMap { row in row.heartFrame.map { convert($0, from: row) } }
            .map { NSPoint(x: $0.midX, y: $0.midY) }

        change()
        invalidate()

        for view in list.subviews {
            guard let key = key(of: view) else { continue }
            if let old = oldFrames[key] {
                if old.minY != view.frame.minY { Motion.slide(view, fromOffset: old.minY - view.frame.minY) }
            } else if adding, let sourceFrame, view is RowView {
                Motion.arrive(view, fromOffset: sourceFrame.minY - view.frame.minY, glow: Style.heart)
            } else {
                Motion.fadeIn(view)
            }
        }
        if let heartCenter {
            if adding { Motion.heartBurst(in: self, at: heartCenter) } else { Motion.heartBreak(in: self, at: heartCenter) }
        }
    }
}
