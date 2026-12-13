import CoreGraphics
import Foundation
import StreamProtocol

/// The Mac's own screen while a device streams (this fork; docs/steps/2026-12-13-desktop-only.md, "Blank Mac screen").
/// Yoonseok, 2026-12-13: "I would like the mac screen go blank, and the resolution change & match to what iphone has or
/// the external display has if attached". No new switch: it is the Virtual Desktop (HostConfig.virtualDesktop) and Darken
/// this Mac's screen (HostConfig.darkenScreen) together, both on by default in this fork's Sill.app (HostConfig.app).
///
/// - **On** (`on`): the Virtual Desktop's switch and darkening both on. Either off, Sill behaves as upstream's did.
/// - **The Desktop's first stop** (`firstStop`): a device's pick of the Desktop with no stop chosen (a session's start, or
///   a choice older than DesktopDisplays.choiceGrace) starts on the Virtual Desktop's stop while it is listed, so its
///   display is made at the device's size (VirtualDesktopSize.device: the phone's screen, or the attached display's
///   room that ExternalPicture sends as the viewport) before the capture is built. A stop a device stepped to is kept.
/// - **The main display** (`step`, `origins`): once the Virtual Desktop is made (its role, VirtualDesktopLife's
///   `.virtualDesktop`) and the Mac unlocked on the console, the windows on the real screens move onto it
///   (VirtualDesktopApps.bring, which keeps each one's frame in `Homes`; `brings` says which), then every display is
///   shifted by the same amount so the Virtual Desktop sits at 0,0 (`origins`): the arrangement kept, the menu bar and
///   new windows on it. Moved before the shift, so the homes are in the coordinates the arrangement goes back to.
///   CGCompleteDisplayConfiguration's `.forSession` (macOS refused `.forAppOnly` with 1006): a Sill that ends takes its virtual display with it, and macOS makes a real screen main again.
/// - **The end** (`step`'s `.end`, and every removal of the Virtual Desktop, Quit included): the main display back first
///   (`mainBack`: the one that was main if it is still a screen, else the first screen; `origins` again), so the
///   coordinates are the homes' again, then the windows out (VirtualDesktopApps.moveAllOut: each brought one to its home,
///   any other to the main display's share), then the display removed. Also when darkening or the Virtual Desktop is
///   turned off while a device streams (`!on`): the main display back at once, the windows at its removal.
/// - **Blank**: the darkening's black windows (DarkenPolicy rule 13: every real screen, never Sill's own displays), up
///   while a device's session counts (`.any`: every session) and its wait after; the pointer not hidden by default here
///   (HostConfig.app's darkenHidesPointer off: macOS hides it on every display at once, the Virtual Desktop's too, so
///   the pointer drawn into the picture, `cursorInPicture`, would vanish). The windows are on the Virtual Desktop, which
///   no black window covers, so they keep repainting (ScreenCaptureKit sends a frame only when a window repaints).
///
/// Pure (CoreGraphics, Foundation, StreamProtocol's DesktopDisplays, DesktopWindowLedger.isOn); checked by
/// Tests/checks/blank-screen. The coordinator carries it out (StreamCoordinator, "Blank Mac screen").
enum BlankMacScreen {
    /// Whether the session blanks this Mac's screens and makes the Virtual Desktop its main display: the Virtual Desktop's
    /// switch and Darken this Mac's screen both on.
    static func on(virtualDesktop: Bool, darkenOn: Bool) -> Bool { virtualDesktop && darkenOn }

    /// The stop a device's pick of the Desktop starts on: the Virtual Desktop's (DesktopDisplays.virtualDesktopChoice)
    /// when on, its stop listed (`virtualDesktopStop`: its switch on and this Mac able to make it) and no stop chosen;
    /// nil, the choice left as it is, otherwise.
    static func firstStop(on: Bool, chosen: String?, virtualDesktopStop: Bool) -> String? {
        guard on, chosen == nil, virtualDesktopStop else { return nil }
        return DesktopDisplays.virtualDesktopChoice
    }

    /// What a look does.
    enum Step: Equatable {
        /// Nothing.
        case none
        /// The windows onto the Virtual Desktop, then the Virtual Desktop the main display.
        case begin
        /// The main display back (the windows come back as the Virtual Desktop goes).
        case end
    }

    /// A look: `on`, the Virtual Desktop made and in its role (`virtualDesktop`: not the headless display of a Mac with
    /// no screen, which is main by itself), whether Sill made it main this session (`arranged`), the lock and the console.
    /// Begun only unlocked on the console; ended when turned off, or off console (the displays are the other user's then;
    /// macOS keeps them per session, and Sill's display goes at once there). Locked, an arrangement stays (the lock
    /// screen shows on every display) and none begins.
    static func step(on: Bool, virtualDesktop: Bool, arranged: Bool, locked: Bool, offConsole: Bool) -> Step {
        if arranged { return !on || offConsole ? .end : .none }
        return on && virtualDesktop && !locked && !offConsole ? .begin : .none
    }

    /// A display as `origins` moves it: its ID, its origin in global points (CGDisplayBounds), and whether it mirrors
    /// another (a mirror moves with the display it mirrors: never moved by itself).
    struct Display: Equatable {
        var id: UInt32
        var origin: CGPoint
        var mirrors: Bool = false
    }

    /// The origins that put display `main` at 0,0 with the arrangement kept: every display that mirrors none shifted by
    /// minus `main`'s origin. Empty when it is there already (nothing to configure); nil when `main` is not among them, or
    /// mirrors another.
    static func origins(_ displays: [Display], mainAt main: UInt32) -> [UInt32: CGPoint]? {
        guard let m = displays.first(where: { $0.id == main }), !m.mirrors else { return nil }
        if m.origin == .zero { return [:] }
        var out: [UInt32: CGPoint] = [:]
        for d in displays where !d.mirrors {
            out[d.id] = CGPoint(x: d.origin.x - m.origin.x, y: d.origin.y - m.origin.y)
        }
        return out
    }

    /// The display that is main again at the end: the one that was (`was`) while it is still one of `screens` (the real
    /// screens on now, in DesktopDisplays' order), else the first of them; nil with none (a Mac whose lid closed meanwhile:
    /// macOS picks one as Sill's display goes).
    static func mainBack(was: UInt32?, screens: [UInt32]) -> UInt32? {
        if let was, screens.contains(was) { return was }
        return screens.first
    }

    /// Whether a window the window server lists goes onto the Virtual Desktop at the beginning: an app's window of layer 0,
    /// not transparent, not Sill's own, of some size, on a real screen now (more of it on one of `screens`, each display's
    /// bounds, than on the Virtual Desktop, `virtualDesktop`'s bounds: DesktopWindowLedger.isOn), and touching one.
    static func brings(layer: Int, alpha: Double, pid: Int32, ownPID: Int32, frame: CGRect,
                       virtualDesktop: CGRect, screens: [CGRect]) -> Bool {
        guard layer == 0, alpha > 0, pid != ownPID, frame.width > 0, frame.height > 0 else { return false }
        let others = screens.filter { $0 != virtualDesktop }
        guard others.contains(where: { $0.intersects(frame) }) else { return false }
        return !DesktopWindowLedger.isOn(frame, virtualDesktop, among: screens)
    }

    // MARK: The lines

    /// "Blank Mac screen: the Virtual Desktop is the main display now (was Built-in Retina Display); 4 of 5 windows moved
    /// onto it." `moved` of `of`; without Accessibility none moves, and it says so.
    static func beganLine(was: String, moved: Int, of: Int, accessibility: Bool) -> String {
        let head = "Blank Mac screen: the \(DesktopDisplays.virtualDesktopName) is the main display now (was \(was))"
        guard accessibility else { return head + "; no window moved onto it (Sill has no Accessibility)." }
        if of == 0 { return head + "; no window to move onto it." }
        return head + "; \(moved) of \(of) window\(of == 1 ? "" : "s") moved onto it."
    }

    /// "Blank Mac screen: Built-in Retina Display is the main display again." `why`: what ended it.
    static func endedLine(main: String, why: String) -> String {
        "Blank Mac screen: \(main) is the main display again (\(why))."
    }

    /// "Blank Mac screen: macOS did not make the Virtual Desktop the main display (error 1001); it stays beside the screens."
    static func refusedLine(error: Int32, back: Bool) -> String {
        back ? "Blank Mac screen: macOS did not put the main display back (error \(error)); it goes back when Sill quits."
             : "Blank Mac screen: macOS did not make the \(DesktopDisplays.virtualDesktopName) the main display (error \(error)); it stays beside the screens."
    }

    /// A test host's: says what it would do and does nothing (no display is real there).
    static let dryLine = "Blank Mac screen (dry run): the Virtual Desktop would be the main display, with the windows moved onto it."
}
