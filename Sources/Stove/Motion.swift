import AppKit

/// Animations used when a favorite is added or removed. The list is a flipped view, so a positive y offset
/// moves a layer down.
@MainActor
enum Motion {
    /// A row that stayed in the list but moved: it glides from its old position.
    static func slide(_ view: NSView, fromOffset dy: CGFloat) {
        view.wantsLayer = true
        guard let layer = view.layer else { return }
        let animation = CASpringAnimation(keyPath: "transform.translation.y")
        animation.fromValue = dy
        animation.toValue = 0
        animation.stiffness = 220
        animation.damping = 18
        animation.duration = animation.settlingDuration
        layer.add(animation, forKey: "slide")
    }

    /// A row that just appeared because of the click: it springs in from the clicked row and briefly glows.
    static func arrive(_ view: NSView, fromOffset dy: CGFloat, glow color: NSColor) {
        view.wantsLayer = true
        guard let layer = view.layer else { return }
        centerAnchor(of: view)

        let move = CASpringAnimation(keyPath: "transform")
        move.fromValue = CATransform3DConcat(CATransform3DMakeScale(0.92, 0.92, 1), CATransform3DMakeTranslation(0, dy, 0))
        move.toValue = CATransform3DIdentity
        move.stiffness = 170
        move.damping = 13
        move.duration = move.settlingDuration
        layer.add(move, forKey: "arrive")

        let glow = CABasicAnimation(keyPath: "backgroundColor")
        glow.fromValue = color.withAlphaComponent(0.28).cgColor
        glow.toValue = layer.backgroundColor ?? NSColor.clear.cgColor
        glow.duration = 0.9
        glow.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(glow, forKey: "glow")
    }

    static func fadeIn(_ view: NSView) {
        view.wantsLayer = true
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = 0
        animation.toValue = 1
        animation.duration = 0.25
        view.layer?.add(animation, forKey: "fadeIn")
    }

    /// Small hearts burst outward from `point` and fade.
    static func heartBurst(in host: NSView, at point: NSPoint) {
        host.wantsLayer = true
        guard let root = host.layer else { return }
        for i in 0..<9 {
            let angle = Double(i) / 9 * 2 * .pi + Double.random(in: -0.2...0.2)
            let distance = CGFloat.random(in: 26...46)
            let heart = heartLayer(size: .random(in: 7...12), color: i % 3 == 0 ? Style.live : Style.heart)
            heart.position = point
            root.addSublayer(heart)

            let move = CABasicAnimation(keyPath: "position")
            move.fromValue = point
            move.toValue = CGPoint(x: point.x + cos(angle) * distance, y: point.y + sin(angle) * distance - 10)
            let scale = CAKeyframeAnimation(keyPath: "transform.scale")
            scale.values = [0.2, 1.2, 0.6]
            scale.keyTimes = [0, 0.35, 1]
            let opacity = CAKeyframeAnimation(keyPath: "opacity")
            opacity.values = [0, 1, 0]
            opacity.keyTimes = [0, 0.2, 1]

            play([move, scale, opacity], on: heart, duration: .random(in: 0.55...0.75),
                 timing: CAMediaTimingFunction(name: .easeOut))
        }
    }

    /// A heart splits in two at `point`; the halves tip apart and fall.
    static func heartBreak(in host: NSView, at point: NSPoint) {
        host.wantsLayer = true
        guard let root = host.layer else { return }
        for side: CGFloat in [-1, 1] {
            let heart = heartLayer(size: 14, color: Style.heart)
            let half = CALayer()
            let width = heart.bounds.width / 2
            half.frame = CGRect(x: side < 0 ? 0 : width, y: 0, width: width, height: heart.bounds.height)
            heart.mask = half
            heart.position = point
            root.addSublayer(heart)

            let fall = CABasicAnimation(keyPath: "position")
            fall.fromValue = point
            fall.toValue = CGPoint(x: point.x + side * 14, y: point.y + 30)
            fall.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 1, 1)
            let tip = CABasicAnimation(keyPath: "transform.rotation.z")
            tip.fromValue = 0
            tip.toValue = side * 0.9
            let opacity = CAKeyframeAnimation(keyPath: "opacity")
            opacity.values = [1, 1, 0]
            opacity.keyTimes = [0, 0.5, 1]

            play([fall, tip, opacity], on: heart, duration: 0.6)
        }
    }

    // MARK: - Helpers

    /// Moves a layer's anchor to its center without moving it, so scale and rotation pivot around the middle.
    static func centerAnchor(of view: NSView) {
        guard let layer = view.layer else { return }
        layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        layer.position = CGPoint(x: view.frame.midX, y: view.frame.midY)
    }

    private static func heartLayer(size: CGFloat, color: NSColor) -> CATextLayer {
        let layer = CATextLayer()
        layer.string = NSAttributedString(string: "♥", attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: .bold),
            .foregroundColor: color,
        ])
        layer.alignmentMode = .center
        layer.contentsScale = 2
        layer.bounds = CGRect(x: 0, y: 0, width: size * 1.3, height: size * 1.3)
        return layer
    }

    /// Runs a one-shot group on a temporary layer and removes the layer when it finishes.
    private static func play(_ animations: [CAAnimation], on layer: CALayer, duration: CFTimeInterval,
                             timing: CAMediaTimingFunction? = nil) {
        CATransaction.begin()
        CATransaction.setCompletionBlock { layer.removeFromSuperlayer() }
        let group = CAAnimationGroup()
        group.animations = animations
        group.duration = duration
        group.timingFunction = timing
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false
        layer.add(group, forKey: nil)
        CATransaction.commit()
    }
}
