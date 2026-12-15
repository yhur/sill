import Foundation

/// This fork (docs/steps/2026-12-13-desktop-only.md, "The Mac's own screen in landscape"; Yoonseok, 2026-12-13: "when no
/// monitor is connected, for the landscape mode, don't use the virtual desktop"): the device's side of the choice between
/// the Virtual Desktop and the Mac's own screen. A device asks for the Mac's own main display, as it is (no Virtual
/// Desktop made, darkened as always, its resolution not changed), while it is an iPhone held sideways with no external display
/// showing its picture; anything else (an iPhone upright, an external display showing the picture, an iPad) asks for the
/// Virtual Desktop as before. It says so in its hello (`Hello.macScreen`, as it connects) and in every viewport
/// (`Viewport.macScreen`), so a turn or an external display coming or going carries it. The Mac's side is MacScreenChoice
/// (Sources/SillHost).
///
/// Since 2026-12-15 (docs/steps/2026-12-15-desktop-iphone.md, "Upright: the Mac's own screen too"; Yoonseok: "you're kina
/// maximizing the one app on it. don't do it, since I have the zoom in/out feature now") an iPhone upright asks for the
/// Mac's own screen as well: the small Virtual Desktop made for its pane (866 × 540 points) held one app's window and
/// little else, and the picture zooms now. So: an iPhone with no external display showing its picture, whichever way it
/// is held, once its picture's space is measured. The lines below still say "held sideways".
///
/// Pure (Foundation); checked by Tests/checks/mac-screen.
public enum MacScreen {
    /// Whether a device asks for the Mac's own screen: an iPhone (`phone`), no external display showing its picture
    /// (`onExternalDisplay`), and its picture's space landscape (`width` wider than `height`: the room Sill's picture has
    /// with its controls hidden, else its panel, in the window's current orientation). A square or unmeasured space is
    /// not landscape.
    public static func asks(phone: Bool, onExternalDisplay: Bool, width: Double, height: Double) -> Bool {
        phone && !onExternalDisplay && width > 0 && height > 0
    }

    /// The device's console line (DEBUG builds): "mac screen: asking for the Mac's own screen (an iPhone held sideways,
    /// no external display)." or "… for the Virtual Desktop (…)."
    public static func line(asks: Bool, onExternalDisplay: Bool) -> String {
        if asks { return "mac screen: asking for the Mac's own screen (an iPhone held sideways, no external display)." }
        return "mac screen: asking for the Virtual Desktop (" + (onExternalDisplay ? "an external display shows the picture" : "upright, or not an iPhone") + ")."
    }
}
