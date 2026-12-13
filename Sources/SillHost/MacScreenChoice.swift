import Foundation
import StreamProtocol

/// The Mac's side of the choice between the Virtual Desktop and the Mac's own screen (this fork;
/// docs/steps/2026-12-13-desktop-only.md, "The Mac's own screen in landscape"). Yoonseok, 2026-12-13: "when no monitor is
/// connected, for the landscape mode, don't use the virtual desktop". A device asks for the Mac's own screen in its hello
/// and every viewport (`Hello.macScreen`, `Viewport.macScreen`; MacScreen.asks: an iPhone held sideways with no external
/// display showing its picture). While Blank Mac screen is on (BlankMacScreen.on) and every connected device asks for it,
/// the Desktop streams the Mac's own main display as it is: no Virtual Desktop made (one made already goes now, spaced,
/// not after its grace: VirtualDesktopLife's `wanted`), the screen darkened as always, its resolution and arrangement untouched.
/// One device that does not ask (upright, an external display attached, an iPad, a device from before) brings the
/// Virtual Desktop and the darkening back, as BlankMacScreen has them. Blank Mac screen off: nothing here changes anything.
///
/// - **Asked** (`asks`): the device's word, `true` only; nil (a device from before, a viewport without it) is not asked.
/// - **The Virtual Desktop wanted** (`virtualDesktopWanted`): Blank Mac screen off, no device connected (as before: the
///   grace counts as it always did), or a device that does not ask.
/// - **The stop** (`stop`): wanted, the Virtual Desktop's stop as BlankMacScreen.firstStop has it (no stop chosen, its stop
///   listed); not wanted, the main display (the choice cleared: DesktopDisplays.resolve's first stop) while the Virtual
///   Desktop's is chosen; otherwise the choice as it is. Asked at a device's pick of the Desktop (kind 1) and at every
///   change of a device's word (a viewport, a device gone).
/// - **The darkening** (`darkens`, `counts`): every session darkens, the Mac's own screen's too (Yoonseok, 2026-12-13: "the
///   mac should not show the desktop due to the security since I'm not at the mac"). The capture leaves Sill's own windows
///   out, the black among them, so the device still sees the desktop. DarkenPolicy's `plain` sessions (counted, never
///   darkening) stay for a later choice, and none is counted now.
///
/// Pure (Foundation, StreamProtocol's DesktopDisplays, BlankMacScreen.firstStop); checked by Tests/checks/mac-screen. The
/// coordinator carries it out (StreamCoordinator, "The Mac's own screen").
enum MacScreenChoice {
    /// A device's word as the Mac takes it: true only when it said true.
    static func asks(_ said: Bool?) -> Bool { said == true }

    /// Whether the session wants the Virtual Desktop: Blank Mac screen off (`on` false: upstream's rules alone), no device
    /// connected, or one connected device that does not ask for the Mac's own screen (`asks`: each connected device's word).
    static func virtualDesktopWanted(on: Bool, asks: [Bool]) -> Bool {
        !on || asks.isEmpty || asks.contains(false)
    }

    /// What the Desktop's stop becomes.
    enum Stop: Equatable {
        /// The choice as it is.
        case keep
        /// The Virtual Desktop's stop (DesktopDisplays.virtualDesktopChoice), made at the asking device's size.
        case virtualDesktop
        /// The main display (no stop chosen).
        case mainDisplay
    }

    /// The stop for `chosen` (the catalog's choice, nil: none, the main display), with Blank Mac screen `on`, the Virtual
    /// Desktop `wanted` (`virtualDesktopWanted`) and its stop listed (`virtualDesktopStop`).
    static func stop(on: Bool, wanted: Bool, chosen: String?, virtualDesktopStop: Bool) -> Stop {
        guard on else { return .keep }
        if wanted {
            return BlankMacScreen.firstStop(on: true, chosen: chosen, virtualDesktopStop: virtualDesktopStop) != nil ? .virtualDesktop : .keep
        }
        return chosen == DesktopDisplays.virtualDesktopChoice ? .mainDisplay : .keep
    }

    /// Whether a session darkens: always, the Mac's own screen's too (see the type's notes).
    static func darkens(on: Bool, asks: Bool) -> Bool { true }

    /// The darkening's counts (DarkenPolicy's `sessions`): each live session's route (`away`) and its device's word
    /// (`asks`); a session that does not darken is `plain`, whatever its route.
    static func counts(on: Bool, sessions: [(away: Bool, asks: Bool)]) -> (away: Int, home: Int, plain: Int) {
        var out = (away: 0, home: 0, plain: 0)
        for s in sessions {
            if !darkens(on: on, asks: s.asks) { out.plain += 1 } else if s.away { out.away += 1 } else { out.home += 1 }
        }
        return out
    }

    // MARK: The lines (Sill.log)

    /// A device's word changed (or came first): "Mac screen: iPhone (iPhone16,1) asks for this Mac's own screen (held
    /// sideways, no external display)." / "… asks for the Virtual Desktop."
    static func askedLine(device: String, asks: Bool) -> String {
        asks ? "Mac screen: \(device) asks for this Mac's own screen (held sideways, no external display)."
             : "Mac screen: \(device) asks for the \(DesktopDisplays.virtualDesktopName)."
    }

    /// The Desktop's stop changed for a device's word (`stop` not `.keep`): "Desktop: this Mac's own screen as it is (no
    /// Virtual Desktop, darkened), asked by iPhone." / "Desktop: Virtual Desktop (Blank Mac screen), asked by iPhone."
    /// `first`: at the device's pick of the Desktop.
    static func stopLine(_ stop: Stop, device: String, first: Bool) -> String? {
        switch stop {
        case .keep: return nil
        case .virtualDesktop:
            return "Desktop: \(DesktopDisplays.virtualDesktopName)\(first ? " first" : "") (Blank Mac screen), asked by \(device)."
        case .mainDisplay:
            return "Desktop: this Mac's own screen\(first ? " first" : "") as it is (no \(DesktopDisplays.virtualDesktopName), darkened), asked by \(device)."
        }
    }
}
