import AppKit

/// Quiet interface sounds: a soft tick when the pointer moves onto a row, and a short cue when a favorite
/// is added or removed.
@MainActor
enum Sounds {
    private static let tick = load("tick", volume: 0.03)
    private static let favorite = load("heart", volume: 0.12)
    private static let unfavorite = load("unheart", volume: 0.12)

    private static var lastTick = Date.distantPast
    private static var lastPointer = NSPoint(x: -1, y: -1)
    /// Set by the panel whenever its list scrolls.
    static var lastScroll = Date.distantPast

    private static func load(_ name: String, volume: Float) -> NSSound? {
        let sound = Bundle.main.url(forResource: name, withExtension: "wav")
            .flatMap { NSSound(contentsOf: $0, byReference: true) }
        sound?.volume = volume
        return sound
    }

    /// The pointer entered a row. Only ticks if the pointer itself moved: scrolling, or rows rebuilt under a
    /// still pointer, also produce enter events, and the panel ticks for scrolling on its own.
    static func pointerEnteredRow() {
        let location = NSEvent.mouseLocation
        defer { lastPointer = location }
        guard hypot(location.x - lastPointer.x, location.y - lastPointer.y) > 2,
              Date().timeIntervalSince(lastScroll) > 0.25 else { return }
        playTick()
    }

    /// Ticks at most every 50 ms, so a fast sweep across many rows stays a soft patter.
    static func playTick() {
        guard Date().timeIntervalSince(lastTick) > 0.05 else { return }
        lastTick = Date()
        tick?.stop()
        tick?.play()
    }

    static func playFavorite(added: Bool) {
        let sound = added ? favorite : unfavorite
        sound?.stop()
        sound?.play()
    }
}
