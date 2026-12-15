**Desktop-only for the iPhone: the iPad's own work split off, and an icon of an iPhone and a desktop (2026-12-15, branch `desktop-iphone` from `desktop-only` at d037d831).**

Yoonseok, 2026-12-15: "let's split the ipad functionality and focus on the iphone for now. create a branch for the
iphone and clean up all ipad sepcific things first", then "create an icon with an iphone and a desktop as the iphone
app icon". The work before it: docs/steps/2026-12-13-desktop-only.md.

**The split.** Everything of 2026-12-14 was committed on `desktop-only` (d037d831). `desktop-ipad` is a branch at that
commit and keeps the iPad's work as it was: the thumb keyboard, the iPad's raw mouse with its pointer lock, and the
open fault there (the iPad's mouse wheel stopped reaching the Mac on 2026-12-14, cause not found; the iPad's pointer was
jumpy with Direct Wireless Connection on). `desktop-iphone` goes on from the same commit.

**Taken out here (this fork's iPad-only things, read as "ipad specific"; Sill's own iPad support from upstream is left).**
- The thumb keyboard: iOSClient/ThumbKeyboard.swift and its four pbxproj entries, InputOverlayProxy's `toggleKeyboard`
  hook, StreamClient's two `update` calls, the Settings row, LAYOUT.md's entry.
- The iPad's mouse as it is: `RawMouse` is on for an iPhone alone (`refresh`), sends the mouse's travel only, and
  `PointerLock` is gone, with the GCMouse button and wheel handlers and the three "active and not movesOnly" branches
  in TrackpadView and InputOverlay. An iPad's mouse is iPadOS's pointer again, as upstream. `movesOnly` is `active`.
- Kept for both devices: the touch-mode button in the bar, no Aa there, and everything on the Mac (the Mac still
  takes `.mouseButton` and `.mouseWheel`, which an iPhone sends from AssistiveTouch's taps).

**The icon.** Packaging/iPhone/AppIcon.icon, an Icon Composer document: a desktop monitor behind, an iPhone in front,
each showing the same wallpaper and Dock, the phone with a window. The iOS project's primary icon reference (F1C0)
points at it; its name is still `AppIcon`, so nothing else changes. Sill for Mac keeps Packaging/AppIcon.icon.
Settings' picture of the original (AppIconPreview.png) was rendered from it by hand with ictool, as
Scripts/app-icon-previews.sh does (that script reads Packaging/*.icon alone and would put the Mac's back).
Tests/checks/app-icon looks for the original's document at the new path.

**Verified.** The iOS Release build; app-icon and repo-rules checks. Not tried: anything on a device.

**Direct Wireless removed** (Yoonseok, 2026-12-15: "I doubt I would use this app beside my mac", then "remove it").
It was on on uMax and took the Mac's Wi-Fi off its channel twice a second (20 of 200 pings to the gateway over 40 ms,
worst 94 ms, 2026-12-14). Taken out of what a person can reach, and never on; the wire's fields and the code under
them stay (additive only, and upstream devices still send the field):
- Sill.app: no row in Settings › General, no menu item; `HostSettings` reads `directWireless` as false whatever is
  saved; `DeviceSettings.accepted` refuses "on" from any device ("not in this build").
- The device: no row in Settings, no Search Nearby and no word of it in the hint; `updateDiscovery` never starts the
  nearby browser, so the phone turns no peer-to-peer Wi-Fi on either.
- uMax's saved `directWireless` set to false by hand as well.

**Settings trimmed** (Yoonseok chose "Trim the Settings screens" of trim / tune the values / both).
- The device: no Virtual Display row (it staged a picked window), no Touch Mode row (the bar's button), no App Icon
  group (the icon is this fork's own). Kept: Quality, Resolution, Frame Rate, Prioritize Encoding Speed, the Virtual
  Desktop and its apps row, Send Audio, Play Sound on This iPhone, Away from home, the clipboard, Hold Then Drag,
  Reverse Scrolling, Follow the Pointer, Three-Finger Gestures, Pinch, Arrow Keys, Hold to Lock Modifiers, Full
  Screen and Shake to Show Controls.
- Sill.app: no Updates section, and `updateCheck` reads false whatever is saved: a release it would find is upstream
  Sill's, and installing it would replace this fork.

**Checks.** The whole of `Tests/checks/run-all.sh` ran: all passed but away-quality and update-install, both for what this
branch changed on purpose (Direct Wireless "on" refused from every device; no Settings row turns automatic update or
nightly builds on). Their expectations now say the fork's rule, and both pass. No mutants were run.

**The Keyboard button with a keyboard attached** (Yoonseok, 2026-12-15: "the keyboard control doesn't open the keyboard";
"with the external keyboard attached, no keyboard popping up is ok, I even want the control disabled. but when I detach
the keyboard, the control still doesn't show the keyboard"). yPhone's console (a Debug build): each tap did ask for the
person's keyboard ("the Keyboard button: automatic → own"), and iOS answered with a keyboard at the screen's bottom edge
("keyboard frame: top 393, 177 pt tall" sideways, "top 852, 243 pt tall" upright), which is hidden. GameController said a
keyboard was attached from launch and never said one went, after the hub and its display were unplugged too: the mice
left (an MX Anywhere 2S, a "USB Receiver") report themselves as keyboards. So iOS hides its keyboard for a mouse alone;
iOS's own answer is Settings › Accessibility › Touch › AssistiveTouch › Show Onscreen Keyboard (not yet tried on yPhone).
- Done: the Keyboard button (both bars' and the key row's cap) is dimmed and disabled while a hardware keyboard types
  (`HardwareKeyboardMonitor.inUse`: from its first key to the Mac until a keyboard or a mouse goes;
  `KeyboardButtonGate`), since `attached` cannot tell a keyboard from a mouse. Not tried on a device yet.
- Not done: Sill's own keys for when iOS refuses its keyboard.
- Then (Yoonseok: "actually we can disable the Keyboard icon when the external keyboard is detected"): the button goes
  by `attached` itself, so it is disabled whenever iOS reports a keyboard, a mouse that says it is one included; iOS
  shows no keyboard then anyway. `inUse` is still kept but decides nothing.
- Then back (Yoonseok: "the control is disabled even when the external keyboard is not connected"): by `attached` the
  mouse alone disabled it, as feared. The button goes by `inUse` again: a keyboard is one that has typed a key.

**Upright: the picture is for looking** (Yoonseok, 2026-12-15: "Portrait mode: disable the on screen touch and enable two
finger zoom and move the screen around. And then the Trackpad/Touch control is only relevant to the landscpe only").
On an iPhone upright (`metrics.phone`) the picture's input view is `viewOnly`: its tap, hold and scroll recognizers are
off, three fingers make no gesture for the Mac, and two fingers always zoom and move the picture (never the Mac's pinch,
whatever Pinch says). The pad under the picture is the pointer. Trackpad mode's pad over the picture is not put there,
and the first row has no touch-mode button (its place is empty again). A mouse and the keyboard are as before. Sideways,
and on an iPad, nothing changes. Compiled; not yet tried on the phone.

One finger moves the zoomed picture too (Yoonseok: "for the portrait upper part, enable on finger moving as well"): the
view-only picture keeps its pan for one finger (`viewPan`), which sends nothing to the Mac.

**Upright: the Mac's own screen too** (Yoonseok, 2026-12-15: "I notice you're kina maximizing the one app on it. don't do
it, since I have the zoom in/out feature now"). Upright the phone asked for the Virtual Desktop, made at 866 × 540 points
for its pane, which held one app's window and little else. `MacScreen.asks` no longer needs the space to be landscape: an
iPhone with no external display asks for the Mac's own screen whichever way it is held (the Mac's side is unchanged:
no Virtual Desktop, the screen as it is, darkened). With an external display it is the Virtual Desktop as before. The
mac-screen check and its mutants say the new rule. My reading of "maximizing the one app"; not confirmed by Yoonseok yet.

**The pointer out of the zoomed picture's sight** (Yoonseok, 2026-12-15: "if I zoom in and the pointer is out of sight,
then I can't have the pointer to the visible area"). Tried and taken out the same hour: a pad move that started an
out-of-sight pointer from the middle of what shows. Yoonseok: "I don't like this fix. it's adding some sort of mapping
... I just want the pointer native, but can be pulled in if I touch drag enough naturally". Why a drag did not bring it
in is not found yet (asked what he saw).

**The pad's map** (Yoonseok's own answer to the pointer out of sight, 2026-12-15: "when zoomed in, show the zoomed area
as square on the trackpad. just square. and show a dot for the pointer position", "the trackpad itself is the whole
desktop dimension"). `PadMap`, over the upright pad on an iPhone while the picture is zoomed: the pad's edges are the
whole desktop, a rectangle is the part the zoomed picture shows, a dot is the pointer (the feed's anchor, read 30 times
a second). It takes no touch and the pad moves the pointer as ever. Compiled; not yet tried on the phone.
