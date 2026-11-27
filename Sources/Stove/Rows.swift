import AppKit

/// What a row needs to offer the favorite button and context menu.
struct FavoriteState {
    let isFavorite: Bool
    let toggle: () -> Void
}

/// A clickable row or card. It highlights under the pointer and calls `onOpen` when clicked.
///
/// Rows that can be favorited show a heart in place of their time label while hovered. Clicking the heart
/// toggles the favorite without opening the chat; on an existing favorite, hovering the heart shows it broken.
class RowView: FlippedView {
    var onOpen: (() -> Void)?
    var favorite: FavoriteState?
    /// Identifies the row across rebuilds, so the panel can animate it to its new position.
    var rowID: String?
    /// The label the heart replaces while hovered.
    var timeLabel: NSView?

    var restColor: NSColor = .clear
    var hoverColor: NSColor = NSColor.white.withAlphaComponent(0.06)

    private var heartButton: NSImageView?
    private var pointerOnHeart = false

    var heartFrame: NSRect? { heartButton?.frame }

    // MARK: Hover

    func setHovered(_ hovered: Bool) {
        layer?.backgroundColor = (hovered ? hoverColor : restColor).cgColor
        if !hovered, pointerOnHeart {
            pointerOnHeart = false
            paintHeart()
            scaleHeart(to: 1)
        }
        if let heart = heartButtonIfNeeded(), let time = timeLabel {
            crossfade(show: hovered ? heart : time, hide: hovered ? time : heart)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) {
        setHovered(true)
        Sounds.pointerEnteredRow()
    }

    override func mouseExited(with event: NSEvent) {
        setHovered(false)
    }

    override func mouseMoved(with event: NSEvent) {
        let onHeart = isOnHeart(convert(event.locationInWindow, from: nil))
        guard onHeart != pointerOnHeart else { return }
        pointerOnHeart = onHeart
        paintHeart()
        scaleHeart(to: onHeart ? 1.18 : 1)
    }

    // MARK: Clicks

    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }

    /// The panel opens in front of other apps; the first click should act, not just focus the panel.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Labels inside the row never take clicks.
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }

    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if isOnHeart(point) {
            toggleFavorite()
        } else if bounds.contains(point) {
            onOpen?()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let favorite else { return nil }
        let menu = NSMenu()
        let item = menu.addItem(withTitle: favorite.isFavorite ? "Remove from Favorites" : "Add to Favorites",
                                action: #selector(menuToggleFavorite), keyEquivalent: "")
        item.target = self
        item.image = NSImage(systemSymbolName: favorite.isFavorite ? "heart.slash" : "heart", accessibilityDescription: nil)
        return menu
    }

    @objc private func menuToggleFavorite() { favorite?.toggle() }

    // MARK: Favorite button

    func toggleFavorite() {
        guard let favorite else { return }
        let adding = !favorite.isFavorite
        heartButton?.image = Self.heartSymbol(filled: adding)
        heartButton?.contentTintColor = adding ? Style.heart : Style.secondary
        bounceHeart()
        Sounds.playFavorite(added: adding)
        favorite.toggle()
    }

    private func heartButtonIfNeeded() -> NSImageView? {
        guard favorite != nil, let time = timeLabel else { return nil }
        if heartButton == nil {
            let button = NSImageView(frame: NSRect(x: time.frame.maxX - 16, y: time.frame.midY - 8, width: 16, height: 16))
            button.isHidden = true
            addSubview(button)
            heartButton = button
            paintHeart()
        }
        return heartButton
    }

    private func isOnHeart(_ point: NSPoint) -> Bool {
        guard let heart = heartButton, !heart.isHidden else { return false }
        return heart.frame.insetBy(dx: -8, dy: -8).contains(point)
    }

    /// Outlined when not a favorite, filled red when it is or when pointed at, broken when pointing at an
    /// existing favorite (the click will remove it).
    private func paintHeart() {
        guard let heart = heartButton, let favorite else { return }
        if favorite.isFavorite && pointerOnHeart {
            heart.image = Self.brokenHeart
            heart.contentTintColor = nil
            return
        }
        let red = favorite.isFavorite || pointerOnHeart
        heart.image = Self.heartSymbol(filled: red)
        heart.contentTintColor = red ? Style.heart : Style.secondary
        heart.setAccessibilityLabel(favorite.isFavorite ? "Remove from Favorites" : "Add to Favorites")
    }

    private static func heartSymbol(filled: Bool) -> NSImage? {
        NSImage(systemSymbolName: filled ? "heart.fill" : "heart", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 12.5, weight: .semibold))
    }

    /// There is no broken-heart SF Symbol, so one is drawn: the filled heart split along a zigzag,
    /// each half tilted slightly away from the crack.
    private static let brokenHeart: NSImage = {
        let heart = NSImage(systemSymbolName: "heart.fill", accessibilityDescription: nil)!
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 12.5, weight: .semibold)
                .applying(.init(paletteColors: [Style.heart])))!
        return NSImage(size: NSSize(width: 18, height: 16), flipped: false) { rect in
            let origin = NSPoint(x: (rect.width - heart.size.width) / 2, y: (rect.height - heart.size.height) / 2)
            let midX = rect.midX
            let crack = [NSPoint(x: midX, y: rect.maxY), NSPoint(x: midX - 1.6, y: rect.maxY - 4),
                         NSPoint(x: midX + 1.6, y: rect.midY + 0.5), NSPoint(x: midX - 1.2, y: rect.midY - 3),
                         NSPoint(x: midX + 0.5, y: rect.minY)]
            for (side, tilt) in [(CGFloat(-1), CGFloat(0.09)), (CGFloat(1), CGFloat(-0.09))] {
                NSGraphicsContext.saveGraphicsState()
                let edgeX = side < 0 ? rect.minX : rect.maxX
                let half = NSBezierPath()
                half.move(to: NSPoint(x: edgeX, y: rect.maxY))
                crack.forEach { half.line(to: $0) }
                half.line(to: NSPoint(x: edgeX, y: rect.minY))
                half.close()

                let pivot = NSPoint(x: midX, y: rect.minY + 2)
                let transform = NSAffineTransform()
                transform.translateX(by: pivot.x + side * 0.9, yBy: pivot.y)
                transform.rotate(byRadians: tilt)
                transform.translateX(by: -pivot.x, yBy: -pivot.y)
                transform.concat()

                half.addClip()
                heart.draw(in: NSRect(origin: origin, size: heart.size))
                NSGraphicsContext.restoreGraphicsState()
            }
            return true
        }
    }()

    // MARK: Heart animations

    private func scaleHeart(to scale: CGFloat) {
        guard let heart = heartButton else { return }
        heart.wantsLayer = true
        Motion.centerAnchor(of: heart)
        guard let layer = heart.layer else { return }
        let animation = CABasicAnimation(keyPath: "transform.scale")
        animation.fromValue = layer.presentation()?.value(forKeyPath: "transform.scale") ?? 1
        animation.toValue = scale
        animation.duration = 0.14
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.transform = CATransform3DMakeScale(scale, scale, 1)
        layer.add(animation, forKey: "scale")
    }

    private func bounceHeart() {
        guard let heart = heartButton else { return }
        heart.wantsLayer = true
        Motion.centerAnchor(of: heart)
        guard let layer = heart.layer else { return }
        let animation = CAKeyframeAnimation(keyPath: "transform.scale")
        animation.values = [layer.presentation()?.value(forKeyPath: "transform.scale") ?? 1, 1.55, 0.85, 1.12, 1]
        animation.keyTimes = [0, 0.3, 0.55, 0.8, 1]
        animation.duration = 0.42
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.transform = CATransform3DIdentity
        layer.add(animation, forKey: "bounce")
    }

    /// Swaps the time label and the heart: the outgoing view fades out, the incoming one fades in and
    /// settles from slightly small with a little overshoot.
    private func crossfade(show incoming: NSView, hide outgoing: NSView) {
        guard incoming.isHidden || incoming.alphaValue < 1 else { return }
        for view in [incoming, outgoing] {
            view.wantsLayer = true
            view.isHidden = false
        }
        incoming.alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            incoming.animator().alphaValue = 1
            outgoing.animator().alphaValue = 0
        } completionHandler: {
            if outgoing.alphaValue == 0 { outgoing.isHidden = true }
        }

        guard let layer = incoming.layer else { return }
        Motion.centerAnchor(of: incoming)
        let settle = CABasicAnimation(keyPath: "transform")
        let drift: CGFloat = incoming === heartButton ? -4 : 4
        settle.fromValue = CATransform3DConcat(CATransform3DMakeScale(0.6, 0.6, 1), CATransform3DMakeTranslation(0, drift, 0))
        settle.toValue = CATransform3DIdentity
        settle.duration = 0.22
        settle.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 1.5, 0.5, 1)
        layer.add(settle, forKey: "settle")
    }
}

// MARK: - Rows

/// A chat Claude is working in right now: project chip and status on top, title below.
final class CookingCard: RowView {
    private let accent: NSColor

    init(_ chat: Chat, now: Date, width: CGFloat) {
        accent = chat.background ? Style.backgroundWork : Style.live
        super.init(frame: .zero)
        restColor = Style.raised
        hoverColor = Style.raised
        wantsLayer = true
        layer?.backgroundColor = restColor.cgColor
        layer?.borderColor = Style.hairline.cgColor
        layer?.borderWidth = 1
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous

        let inset: CGFloat = 14
        let color = Style.color(forProject: chat.projectKey)
        let chip = Pill(chat.project, color: color, fill: color.withAlphaComponent(0.16), dot: color, maxWidth: width * 0.62)
        chip.frame.origin = NSPoint(x: inset, y: 13)
        addSubview(chip)

        let status = makeLabel("\(chat.background ? "background" : "live") · \(Style.ago(chat.lastActive, now: now))",
                               Style.mono(10.5), accent)
        status.frame.origin = NSPoint(x: width - inset - status.frame.width, y: chip.frame.midY - status.frame.height / 2)
        addSubview(status)
        addSubview(Self.pulsingDot(color: accent, at: NSPoint(x: status.frame.minX - 13, y: chip.frame.midY - 3.5)))

        let title = makeLabel(chat.title, Style.text(13.5, .medium), Style.primary, width: width - inset * 2, lines: 2)
        title.frame.origin = NSPoint(x: inset, y: chip.frame.maxY + 9)
        addSubview(title)
        frame.size = NSSize(width: width, height: title.frame.maxY + 14)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Cards don't change fill on hover; the border takes the accent color instead.
    override func setHovered(_ hovered: Bool) {
        super.setHovered(hovered)
        layer?.borderColor = (hovered ? accent.withAlphaComponent(0.5) : Style.hairline).cgColor
    }

    private static func pulsingDot(color: NSColor, at origin: NSPoint) -> NSView {
        let dot = NSView(frame: NSRect(origin: origin, size: NSSize(width: 7, height: 7)))
        dot.wantsLayer = true
        dot.layer?.backgroundColor = color.cgColor
        dot.layer?.cornerRadius = 3.5
        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 1
        pulse.toValue = 0.25
        pulse.duration = 0.9
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        pulse.preferredFrameRateRange = CAFrameRateRange(minimum: 10, maximum: 30, preferred: 30)
        dot.layer?.add(pulse, forKey: "pulse")
        return dot
    }
}

/// A chat in Favorites, Latest or search results: project chip and time on top, title below.
final class ChatRow: RowView {
    init(_ chat: Chat, now: Date, isFavorite: Bool, width: CGFloat) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.cornerCurve = .continuous

        let inset: CGFloat = 10
        let color = Style.color(forProject: chat.projectKey)
        let chip = Pill(chat.project, color: color, fill: color.withAlphaComponent(0.14), dot: color, maxWidth: width * 0.6)
        chip.frame.origin = NSPoint(x: inset, y: 10)
        addSubview(chip)
        if chat.waiting {
            let needsYou = Pill("needs you", color: Style.needsYou, fill: Style.needsYou.withAlphaComponent(0.15))
            needsYou.frame.origin = NSPoint(x: chip.frame.maxX + 6, y: chip.frame.minY)
            addSubview(needsYou)
        }

        let time = makeLabel(Style.ago(chat.lastActive, now: now), Style.text(12.5), Style.tertiary)
        time.frame.origin = NSPoint(x: width - inset - time.frame.width, y: chip.frame.midY - time.frame.height / 2)
        addSubview(time)
        timeLabel = time

        let title = makeLabel(chat.title, Style.text(13.5, .medium), Style.primary, width: width - inset * 2)
        if isFavorite { markAsFavorite(title) }
        title.frame.origin = NSPoint(x: inset, y: chip.frame.maxY + 7)
        addSubview(title)
        frame.size = NSSize(width: width, height: title.frame.maxY + 10)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

/// A chat inside an open project: title, time, and a dot when Claude is waiting on you.
final class SessionRow: RowView {
    private static let height: CGFloat = 28

    init(_ chat: Chat, now: Date, isFavorite: Bool, width: CGFloat) {
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: Self.height))
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.cornerCurve = .continuous
        hoverColor = Style.raised

        let time = makeLabel(Style.ago(chat.lastActive, now: now), Style.text(11.5), Style.tertiary)
        time.frame.origin = NSPoint(x: width - 8 - time.frame.width, y: (Self.height - time.frame.height) / 2)
        addSubview(time)
        timeLabel = time

        var titleEnd = time.frame.minX - 10
        if chat.waiting {
            let dot = NSView(frame: NSRect(x: titleEnd - 7, y: (Self.height - 7) / 2, width: 7, height: 7))
            dot.wantsLayer = true
            dot.layer?.backgroundColor = Style.needsYou.cgColor
            dot.layer?.cornerRadius = 3.5
            addSubview(dot)
            titleEnd -= 15
        }

        let emphasized = chat.waiting || isFavorite
        let title = makeLabel(chat.title, Style.text(13), emphasized ? Style.primary : Style.secondary, width: titleEnd - 8)
        if isFavorite { markAsFavorite(title) }
        title.frame.origin = NSPoint(x: 8, y: (Self.height - title.frame.height) / 2)
        addSubview(title)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

/// A project's header: color square, name, chat count, last activity and a chevron. Clicking opens or
/// closes the project.
final class ProjectHeader: RowView {
    private static let height: CGFloat = 34

    init(_ latest: Chat, count: Int, isOpen: Bool, isFavorite: Bool, now: Date, width: CGFloat) {
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: Self.height))
        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.cornerCurve = .continuous
        restColor = isOpen ? Style.raised : .clear
        hoverColor = Style.raised.blended(withFraction: 0.05, of: .white) ?? Style.raised
        layer?.backgroundColor = restColor.cgColor

        let color = Style.color(forProject: latest.projectKey)
        let swatch = NSView(frame: NSRect(x: 10, y: 10, width: 14, height: 14))
        swatch.wantsLayer = true
        swatch.layer?.backgroundColor = color.withAlphaComponent(0.22).cgColor
        swatch.layer?.borderColor = color.withAlphaComponent(0.7).cgColor
        swatch.layer?.borderWidth = 1.2
        swatch.layer?.cornerRadius = 4
        addSubview(swatch)

        let chevron = makeLabel(isOpen ? "⌃" : "⌄", Style.text(12, .semibold), Style.tertiary)
        chevron.frame.origin = NSPoint(x: width - 12 - chevron.frame.width,
                                       y: (Self.height - chevron.frame.height) / 2 + (isOpen ? 3 : -2))
        addSubview(chevron)

        let time = makeLabel(Style.ago(latest.lastActive, now: now), Style.text(11.5), Style.tertiary)
        time.frame.origin = NSPoint(x: chevron.frame.minX - 10 - time.frame.width, y: (Self.height - time.frame.height) / 2)
        addSubview(time)
        timeLabel = time

        let badge = Badge("\(count)", color: color, fill: color.withAlphaComponent(0.16))
        let name = makeLabel(latest.project, Style.text(13.5, .medium), Style.primary,
                             width: time.frame.minX - 34 - badge.frame.width - 16)
        if isFavorite { markAsFavorite(name) }
        name.frame.origin = NSPoint(x: 34, y: (Self.height - name.frame.height) / 2)
        addSubview(name)
        badge.frame.origin = NSPoint(x: name.frame.minX + min(name.intrinsicContentSize.width, name.frame.width) + 8, y: 8)
        addSubview(badge)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

/// A row of small buttons for how many latest chats to show; the selected one is filled.
final class CountPicker: FlippedView {
    static let choices = [5, 10, 15, 20, 30]
    var onPick: ((Int) -> Void)?

    init(selected: Int) {
        super.init(frame: .zero)
        let height: CGFloat = 20
        var x: CGFloat = 0
        for value in Self.choices {
            let isSelected = value == selected
            let button = RowView()
            button.wantsLayer = true
            button.restColor = isSelected ? Style.primary.withAlphaComponent(0.92) : Style.raised
            button.hoverColor = isSelected ? button.restColor : (Style.raised.blended(withFraction: 0.1, of: .white) ?? Style.raised)
            button.layer?.backgroundColor = button.restColor.cgColor
            button.layer?.cornerRadius = height / 2

            let label = makeLabel("\(value)", Style.text(11, .semibold), isSelected ? Style.background : Style.secondary)
            let width = max(26, label.frame.width + 14)
            button.frame = NSRect(x: x, y: 0, width: width, height: height)
            label.frame.origin = NSPoint(x: (width - label.frame.width) / 2, y: (height - label.frame.height) / 2)
            button.addSubview(label)
            button.onOpen = { [weak self] in self?.onPick?(value) }
            addSubview(button)
            x += width + 4
        }
        frame.size = NSSize(width: x - 4, height: height)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
