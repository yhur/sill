import Foundation

/// Client → host input. Positions are fractions of the streamed video frame (0…1 across its width
/// and height), whatever size the client draws it at; the host maps them onto the source's screen
/// rectangle. That keeps the client ignorant of Mac geometry and survives window moves.
public enum PointerAction: String, Codable {
    case move       // cursor only (Pencil hover, finger position)
    case leftDown
    case leftUp
    case rightDown
    case rightUp
}

public enum MouseButtons {
    /// `WindowList.buttons` from a host that takes `InputEvent.button`: a mouse's buttons beyond left and right, by number.
    public static let generation = 1
    /// `WindowList.buttons` from a host that also takes the mouse as it is (`InputEvent.mouseMove`, `.mouseButton`,
    /// `.mouseWheel`): this fork, 2026-12-14.
    public static let rawGeneration = 2
    /// Whether a host whose window list says `buttons` takes them.
    public static func hostTakes(_ buttons: Int?) -> Bool { (buttons ?? 0) >= generation }
    /// Whether a host whose window list says `buttons` takes the mouse as it is.
    public static func hostTakesRaw(_ buttons: Int?) -> Bool { (buttons ?? 0) >= rawGeneration }
    /// The numbers `InputEvent.mouseButton` carries: 1 (left) to 32.
    public static let rawNumbers = 1...32
    /// The numbers `InputEvent.button` carries: 3 (the wheel's click) to 32, the most macOS numbers (CGMouseButton 2…31).
    public static let numbers = 3...32
}

public enum InputEvent: Codable, Hashable {
    case pointer(PointerAction, x: Double, y: Double)

    /// Scroll with the cursor at (x, y). dx/dy are fractions of the frame the content should move,
    /// natural-scrolling sign: positive dy means the content moves down (finger dragged down, or up
    /// while the device's Reverse Scrolling turns its fingers' scrolls around: `ScrollDirection`).
    case scroll(x: Double, y: Double, dx: Double, dy: Double)

    /// Text from the software keyboard. "\n", "\r", "\r\n", "\t" and "\u{8}" (backspace) are
    /// delivered as the matching keys; everything else is typed as Unicode.
    case text(String)

    /// Scroll gesture boundaries, so the Mac sees a trackpad-like gesture (rubber-banding, and
    /// momentum after the fingers lift) rather than a bare wheel. Sent around `.scroll` deltas:
    /// began → deltas… → ended, then optionally momentumBegan → deltas… → momentumEnded, with the
    /// client generating the decaying momentum deltas itself.
    case scrollGesture(ScrollPhase, x: Double, y: Double)

    /// A key by USB HID usage (UIKeyboardHIDUsage.rawValue on iOS) with UIKeyModifierFlags bits,
    /// which are the same bit positions as CGEventFlags for shift/control/option/command.
    case key(hidUsage: UInt16, down: Bool, modifiers: UInt64)

    /// A two-finger pinch, as the Mac's trackpad makes one (the magnify gesture that zooms Maps,
    /// Preview, Safari, Photos): `began` → `changed`… → `ended`, every event of one pinch at one place,
    /// where it began (the point between the fingers on the picture, or the pointer for a trackpad's).
    /// `amount` is the change since the last event as a fraction of the size (+0.05 spreads the content
    /// 5 % larger, -0.05 pinches it 5 % smaller), the unit of `NSEvent.magnification`. A device sends it
    /// only to a host whose window list says `pinch` 1 or more (`Pinch.generation`), and only while its
    /// own Pinch is Zoom on ‹Mac›: an older host cannot decode the case and would drop the message.
    /// Issue #260, PR #261 (mrandika).
    case magnify(PinchPhase, x: Double, y: Double, amount: Double)

    /// Two fingers turning, as the Mac's trackpad makes the rotate gesture (Preview, Photos, Maps):
    /// `began` → `changed`… → `ended`, at one place as a pinch is, and open beside it when one hand
    /// pinches and turns at once. `degrees` is the turn since the last event, counterclockwise positive
    /// as the Mac shows it (`NSEvent.rotation`'s unit and sign; a device's y runs down, so its own angle
    /// turns the other way). Under the same `pinch` as `magnify`, and only while the device's Rotate on
    /// ‹Mac› is on as well. The review of #261, 2026-11-18.
    case rotate(PinchPhase, x: Double, y: Double, degrees: Double)

    /// A mouse's button beyond left and right, by number, at (x, y), as the device reads it (iOS's `UIEvent.buttonMask`):
    /// 3 the wheel's click, 4 back, 5 forward, 6 and up whatever the mouse reports (an MX Master's thumb button is 6 paired
    /// with an iPhone). The host posts it as the Mac's own (otherMouseDown/Up with that number, a move while it is held as
    /// otherMouseDragged), whatever the number means, so a remapper on the Mac gives it its meaning. `number` within
    /// `MouseButtons.numbers`; a host drops any other. Only to a host whose window list says `buttons` 1 or more
    /// (`MouseButtons.generation`): an older host cannot decode the case and would drop the message. This fork
    /// (docs/steps/2026-12-13-desktop-only.md, "Every mouse button to the Mac").
    case button(Int, down: Bool, x: Double, y: Double)

    /// The mouse as it is (Yoonseok, 2026-12-14: "don't ever capture, interpret and act on it, rather just send them all
    /// to mac"): what the device's GameController reports of a mouse (GCMouse), sent on untouched, the device acting on
    /// none of it; the host moves its pointer, presses and scrolls as a mouse of the Mac's own would. Only to a host whose
    /// window list says `buttons` 2 or more (`MouseButtons.rawGeneration`): an older host cannot decode them.
    /// - `mouseMove`: the mouse's travel since the last, as GCMouse reports it (its `mouseMovedHandler`, summed over at
    ///   most a few milliseconds): x to the right, y up.
    case mouseMove(dx: Double, dy: Double)
    /// - `mouseButton`: a button down or up, by number: 1 left, 2 right, 3 the wheel's click, 4 and up the rest in
    ///   GCMouse's order (`MouseButtons.rawNumbers`; a host drops any other). Pressed where the host's pointer is.
    case mouseButton(Int, down: Bool)
    /// - `mouseWheel`: the wheel's turn as GCMouse reports it (its `scroll`): x to the right, y up.
    case mouseWheel(dx: Double, dy: Double)
}

/// Where a two-finger pinch or turn is (`InputEvent.magnify`, `.rotate`): NSEvent's phases of a gesture.
public enum PinchPhase: String, Codable, Sendable {
    case began, changed, ended
}

public enum Pinch {
    /// `WindowList.pinch` from a host that takes `InputEvent.magnify` and `InputEvent.rotate`.
    public static let generation = 1
}

public enum ScrollPhase: String, Codable {
    case began, ended, momentumBegan, momentumEnded
}
