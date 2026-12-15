import AppKit

/// The status item's image: a display's outline with an iPhone at its lower right, where the system's Screen
/// Sharing item has a person (Yoonseok, 2026-12-15: "I like the desktop and a man icon ... replace the human with
/// iphone and use that as the menu bar icon"). The iPhone is an outline, a little past the display's right edge and foot; a
/// device connected shows by the coloured lozenge (`coloured`); a badge at the lower left says Sill needs attention.
///
/// Drawn in code, in points, so there is no asset to keep in sync, and marked as a template so the menu bar tints it
/// for light and dark bars and highlights it when the menu is open. `symbolFallback` is the stand-in if this drawing
/// is ever dropped; the previews render both side by side.
enum StatusGlyph {
    enum State: Equatable, CaseIterable { case idle, connected, streaming, attention }

    /// 18 pt tall: 16 pt of drawing and a point above and below, like the system's own items.
    static let size = NSSize(width: 21, height: 18)

    static let symbolFallback: NSImage? = {
        let image = NSImage(systemSymbolName: "macbook.and.ipad", accessibilityDescription: "Sill")
        image?.isTemplate = true
        return image
    }()

    /// With a device connected the drawing is white on a coloured lozenge, as the system's own Screen Sharing item is
    /// while a screen is shared (Yoonseok, 2026-12-15: "color the background when it is connected"): no template then,
    /// since a template has one colour.
    static let lozenge = NSSize(width: 36, height: 22)   // a capsule, as the system's
    static let lozengeColor = NSColor(srgbRed: 0.43, green: 0.48, blue: 0.96, alpha: 1)
    static func coloured(_ state: State) -> Bool { state == .connected || state == .streaming }

    static func image(_ state: State) -> NSImage {
        let filled = coloured(state)
        let image = NSImage(size: filled ? lozenge : size, flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            guard filled else { draw(state, in: ctx, color: .black); return true }
            ctx.setFillColor(lozengeColor.cgColor)
            ctx.addPath(rounded(CGRect(origin: .zero, size: lozenge), lozenge.height / 2))
            ctx.fillPath()
            ctx.translateBy(x: (lozenge.width - size.width) / 2, y: (lozenge.height - size.height) / 2)
            draw(state, in: ctx, color: .white)
            return true
        }
        image.isTemplate = !filled
        image.accessibilityDescription = "Sill"
        return image
    }

    // MARK: Geometry, in points (the image is flipped: y grows downward)

    /// The display: its outline's outer edge, stroked inside it.
    private static let display = CGRect(x: 0.5, y: 2.5, width: 18, height: 13)
    /// The iPhone, over the display's lower right corner and a little past its right edge and foot, the size of the person in the
    /// system's Screen Sharing item (Yoonseok, 2026-12-15: "the square to cover whole just like the Apple's and the
    /// iphone just size of the human").
    private static let phone = CGRect(x: 14.5, y: 8.5, width: 5.5, height: 8.5)

    private static func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath {
        CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    private static func draw(_ state: State, in ctx: CGContext, color: NSColor) {
        ctx.setFillColor(color.cgColor)
        ctx.setStrokeColor(color.cgColor)

        // The iPhone, and the attention badge, stand clear of the display's outline: the outline is clipped out
        // around them (a clip, not the clear blend mode, which on the coloured lozenge would need a layer of its own).
        let badgeSize = size.height * 0.42
        let badge = CGRect(x: 0, y: size.height - badgeSize, width: badgeSize, height: badgeSize)
        let stroke: CGFloat = 1.5
        ctx.saveGState()
        ctx.addRect(CGRect(origin: .zero, size: size).insetBy(dx: -4, dy: -4))
        ctx.addPath(rounded(phone.insetBy(dx: -1, dy: -1), 2.4))
        if state == .attention { ctx.addEllipse(in: badge.insetBy(dx: -1.8, dy: -1.8)) }
        ctx.clip(using: .evenOdd)
        ctx.setLineWidth(stroke)
        ctx.addPath(rounded(display.insetBy(dx: stroke / 2, dy: stroke / 2), 2.5))
        ctx.strokePath()
        // The screen inside the outline, faint, a gap in from it, as the system's Screen Sharing item has (his
        // enlargement of it, 2026-12-15: "the big white line square, and some different colored box in it").
        ctx.setFillColor(color.withAlphaComponent(0.3).cgColor)
        ctx.addPath(rounded(display.insetBy(dx: stroke + 1, dy: stroke + 1), 1))
        ctx.fillPath()
        ctx.setFillColor(color.cgColor)
        ctx.restoreGState()

        // Always an outline, never filled (Yoonseok, 2026-12-15: "the iphone move to the right, a little protruded.
        // and the unfilled iphone"): connected and streaming look the same, on the lozenge.
        let border: CGFloat = 1.1
        ctx.setLineWidth(border)
        ctx.addPath(rounded(phone.insetBy(dx: border / 2, dy: border / 2), 1.5 - border / 2))
        ctx.strokePath()

        // Attention: a dot at the lower left.
        if state == .attention { ctx.fillEllipse(in: badge) }
    }
}
