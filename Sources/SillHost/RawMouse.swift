import CoreGraphics
import Foundation

/// The mouse as it is (this fork, docs/steps/2026-12-13-desktop-only.md, "The mouse as it is"): what a device's
/// GameController reports of a mouse (`InputEvent.mouseMove`, `.mouseButton`, `.mouseWheel`), which the device sends on
/// untouched and the Mac turns into its own pointer's travel, presses and scrolls, as for a mouse of its own. Pure: the
/// injector (InputInjector's `rawMove`, `rawButton`, `rawWheel`) posts what this works out.
package enum RawMouse {
    /// Mac points for each unit of travel GCMouse reports, before the speed-up: `rawMouseGain` in Sill's defaults, else
    /// this (a first guess, to be tuned against the mouse on this Mac).
    package static let defaultGain = 1.0
    /// A quick travel goes further than a slow one, as macOS accelerates a mouse of its own: up to `boost` times at `fast`
    /// units or more in one report, in proportion below.
    package static let boost = 3.0
    package static let fast = 24.0

    /// Where a travel of (dx, dy) as GCMouse reports it (x right, y up) moves the Mac's pointer, in top-left points (y
    /// down): `gain` times it, sped up for a quick one. Not finite: none.
    package static func travel(dx: Double, dy: Double, gain: Double) -> CGVector {
        guard dx.isFinite, dy.isFinite, gain.isFinite, gain > 0 else { return .zero }
        let speed = hypot(dx, dy)
        let factor = gain * (1 + (boost - 1) * min(speed / fast, 1))
        return CGVector(dx: dx * factor, dy: -dy * factor)
    }

    /// `p` held inside `rect` (to its last point row and column); `rect` null or empty: `p` as it is.
    package static func held(_ p: CGPoint, to rect: CGRect) -> CGPoint {
        guard !rect.isNull, rect.width > 0, rect.height > 0 else { return p }
        return CGPoint(x: min(max(p.x, rect.minX), rect.maxX - 1), y: min(max(p.y, rect.minY), rect.maxY - 1))
    }

    /// A wheel's turn as GCMouse reports it (x right, y up) in whole lines for the Mac's wheel event, the rest carried in
    /// `remainder` for the next: a turn up scrolls up (wheel 1 positive), and turned around while this Mac's own
    /// scrolling is natural (`natural`), as macOS turns a mouse of its own. Not finite: none, the remainder kept.
    package static func lines(dx: Double, dy: Double, natural: Bool, remainder: inout CGVector) -> (wheel1: Int32, wheel2: Int32) {
        guard dx.isFinite, dy.isFinite else { return (0, 0) }
        let sign: Double = natural ? -1 : 1
        let x = remainder.dx + sign * dx, y = remainder.dy + sign * dy
        let limit = Double(Int32.max)
        let w1 = min(max(y.rounded(.towardZero), -limit), limit)
        let w2 = min(max(x.rounded(.towardZero), -limit), limit)
        remainder = CGVector(dx: x - w2, dy: y - w1)
        if abs(remainder.dx) >= 1 || abs(remainder.dy) >= 1 { remainder = .zero }
        return (Int32(w1), Int32(w2))
    }
}
