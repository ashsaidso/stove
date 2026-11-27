import AppKit

/// A view with a top-left origin, so layout code reads top to bottom.
class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// A non-editable text label sized to its content, or to `width` with up to `lines` lines.
func makeLabel(_ text: String, _ font: NSFont, _ color: NSColor, width: CGFloat? = nil, lines: Int = 1) -> NSTextField {
    let label = NSTextField(labelWithString: text)
    label.font = font
    label.textColor = color
    label.lineBreakMode = .byTruncatingTail
    label.maximumNumberOfLines = lines
    label.alignment = .natural   // right-to-left titles align to the right
    if lines > 1 {
        label.cell?.wraps = true
        label.cell?.truncatesLastVisibleLine = true
    }
    if let width {
        label.preferredMaxLayoutWidth = width
        let fitting = label.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: 400)).height ?? 18
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        label.frame.size = NSSize(width: width, height: min(ceil(fitting), lineHeight * CGFloat(lines) + 2))
    } else {
        label.sizeToFit()
    }
    return label
}

/// Prefixes a favorite's title with a small red heart. The leading LRM keeps the heart on the left
/// even when the title is right-to-left.
func markAsFavorite(_ label: NSTextField) {
    guard let font = label.font, let color = label.textColor else { return }
    let text = NSMutableAttributedString(string: "\u{200E}♥  ", attributes: [.font: font, .foregroundColor: Style.heart])
    text.append(NSAttributedString(string: label.stringValue, attributes: [.font: font, .foregroundColor: color]))
    label.attributedStringValue = text
}

/// A rounded tag, optionally with a colored dot: a project name, "needs you".
final class Pill: FlippedView {
    init(_ text: String, color: NSColor, fill: NSColor, dot: NSColor? = nil, maxWidth: CGFloat = 220) {
        super.init(frame: .zero)
        let height: CGFloat = 22
        wantsLayer = true
        layer?.backgroundColor = fill.cgColor
        layer?.cornerRadius = height / 2

        var x: CGFloat = dot == nil ? 9 : 8
        if let dot {
            let circle = NSView(frame: NSRect(x: x, y: (height - 7) / 2, width: 7, height: 7))
            circle.wantsLayer = true
            circle.layer?.backgroundColor = dot.cgColor
            circle.layer?.cornerRadius = 3.5
            addSubview(circle)
            x += 13
        }
        let label = makeLabel(text, Style.text(12, .semibold), color)
        label.frame = NSRect(x: x, y: (height - label.frame.height) / 2,
                             width: min(label.frame.width, maxWidth - x - 9), height: label.frame.height)
        addSubview(label)
        frame.size = NSSize(width: max(height, label.frame.maxX + 9), height: height)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

/// A small rounded-square count.
final class Badge: FlippedView {
    init(_ text: String, color: NSColor, fill: NSColor) {
        super.init(frame: .zero)
        let height: CGFloat = 18
        wantsLayer = true
        layer?.backgroundColor = fill.cgColor
        layer?.cornerRadius = 5
        layer?.cornerCurve = .continuous

        let label = makeLabel(text, Style.text(10.5, .bold), color)
        frame.size = NSSize(width: max(height, label.frame.width + 10), height: height)
        label.frame.origin = NSPoint(x: (frame.width - label.frame.width) / 2, y: (height - label.frame.height) / 2)
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
