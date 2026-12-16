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

## An app on the iPhone beside the monitor

Yoonseok, 2026-12-15: with the desktop on an external display, "show the app list on top as original, and clicked app
appears on the trackpad area of the iphone"; an app shown both on the monitor and the phone has no value, so: "create
another virtual display of the size of the trackpad, and move the app to this display in full and show this display on
the trackpad area". Input the low-overhead way (the mouse); an app that will not shrink is scaled to fit. Then: the app
takes the whole iPhone, the top bar hidden, and a swipe from left to right along the top brings the list and Settings in.

How it is made:
- The wire (`Sources/StreamProtocol/SideApp.swift`): kinds 200–204 (the list, the pick, the picture's parameter sets
  and frames, its keyframe request), only between a host whose list says `side` 1 and a device whose hello says so;
  `Hello.side`, `WindowList.side`. 200–204, not 51–59, to stay clear of upstream's next numbers.
- The Mac (the extension at the end of `StreamCoordinator.swift`): the picked app's largest window goes onto the stage's
  display (`VirtualStage.prepare`, as before this fork streamed the Desktop alone), sized to the device's room; a second
  `WindowCapture` and `HEVCEncoder` (60 fps, 6 Mbps, the pointer drawn in) send it through `StreamServer.sendSide`,
  which drops frames for a device six behind and asks for a keyframe. It goes home when the device picks none, leaves,
  the window closes, the display is lost or anything but the Desktop streams.
- The pointer (`InputInjector.sideWindow`, `SideApp.through`): a mouse's travel off the middle of the desktop's bottom
  edge, as wide as the window, lands at the window's top; up off the window's top comes back. No display is arranged:
  the way through is by rule, wherever macOS put Sill's display.
- The iPhone (`iOSClient/SideApps.swift`, `StreamScreen.landscape`, StreamClient's `sideView`): the top bar's old Apps
  slot lists the Mac's running apps while the picture is on an external display; a tap shows one, a tap on the shown
  one sends it home. Shown, the app's picture takes the screen and the bar is away; the desktop's input view stays
  under it, unseen, for the hardware keyboard.

Not done: touch on the app's picture (the mouse only); the app's menu bar (on Sill's display above the window, outside
the picture); a locked Mac while an app is shown (its frames are withheld, the window stays). Compiled on both sides;
not yet tried on the devices, and the encoder's load next to a 4K desktop is not measured.

First try on the phone (Yoonseok, 2026-12-15): the app shows; the swipe along the top did not bring the bar in, so the
swipe is taken anywhere on the app's picture now (why the 64 pt strip took none is not found). And the bar's touch-mode
button, while an app is shown, sends it home and the trackpad is back ("let's use the trackpad control").

Second try (Yoonseok, 2026-12-15): the swipe works by UIKit's recognizers (`SideSwipeCatcher`), but not from the very
left, so the catcher runs to the screen's edges now. And no key reached the Mac while an app was shown (the Mac's log:
0 `in.key` in each minute one was shown, hundreds once it went home): the desktop's layout under the app was closed to
touches with `allowsHitTesting(false)`, and its input view gave the hardware keyboard up. It is left as it is now,
covered by the app's picture and the catcher.

**Sideways without a monitor: the bar hidden by default** (Yoonseok, 2026-12-15: "the default is the title bar is hidden
when it shows the desktop when no monitor is connected"). An iPhone on its side with the picture on its own screen goes
into full screen by itself (`AutoHide`, `StreamScreen.body`'s task): a second after the controls show, five after the
person's swipe in from the left edge brought them back (full screen's own reveal, docs/full-screen-plan.md). Never with
the keyboard up, Settings open, or anything `FullScreenPolicy.mustShow` names. Compiled; not yet tried on the phone.

**Sideways without a monitor, redone** (Yoonseok, 2026-12-15: "the original code has left-right gesture as well for no
monitor mode. remove that. and for no monitor mode, it doesn't have to resize the window. just keep it as the monitored
case. and I want the active app list as well shown, selecting one shows that app only. I guess we need the desktop icon
only for this situation since trackpad/touch may need to work"). On an iPhone on its side with the picture on its own
screen (`soloLandscape`):
- The controls stay hidden (the hide comes at once). Full screen's own reveal (the preview that follows the finger, the
  controls back and the picture resized) is out here: the swipe in from the left edge, a shake or the pointer at the
  edge brings the bar in over the picture (`showChrome`, `sideBarIn`), which stays as it is; the bar goes after five
  seconds, at a swipe back along it or at a pick.
- The bar lists the Mac's running apps with a Desktop item first. A pick shows that app alone in the desktop's place
  (`SideApp.Pick.only`): the Mac lands the device's touches, trackpad and mouse on the app's window
  (`currentSourceRect`, `pointerGeometry`) and brings the app forward for the keyboard; Desktop sends it home. The
  touch-mode button keeps its own work here.
Not done: the desktop's stream keeps running unseen under the app (its encoder and bandwidth are still spent); the
picture's zoom is reset at a pick and a pinch on the app's picture zooms nothing. Compiled; not yet tried on the phone.

**Buttons in the side margins** (Yoonseok, 2026-12-15: "some area not used around the curved edges on both side. I would
like to have the keyboard icon and the trackpad/touch icon statically appear here on landscape mode"). `MarginButtons`
(StreamScreen.swift): on an iPhone on its side, the touch mode in the left safe-area margin and Keyboard in the right, at
four fifths of the height (below the sensor housing's middle), always there, with or without a monitor and whatever the
bar does. Compiled; not yet tried on the phone.

Then (Yoonseok, 2026-12-15: "remove both from the top bar, and place the touch/trackpad and the keyboard on the right
strip from the top"): both in the right margin, at 50 and 100 pt from the top; the top bar leaves its own two out while
the margin has them (`MarginButtons.shown`).

**The zoom stays through a touch-mode change** (Yoonseok, 2026-12-15). Upstream reset the picture's zoom whenever the
touch mode changed (#178: no pinch in Trackpad mode could undo it); that reset is out. In Trackpad mode the picture
stays zoomed; Touch mode's pinch zooms it out.

**The zoomed picture follows the pointer** (Yoonseok, 2026-12-15: "while zoomed, move the screen if the mouse/pointer
move out"). On an iPhone on its side with the picture on its own screen, zoomed: the picture moves to keep the Mac's
pointer 44 pt inside the pane (`followTrackpadPointer`), read from the pointer feed thirty times a second
(`landscape`'s task), in Trackpad mode or with a mouse. Compiled; not yet tried on the phone.

Turned upright from this mode the controls stayed hidden (Yoonseok, 2026-12-15: "switching from landscape to portrait
doesn't set things up, showing only the desktop view"): the hide the mode made by itself (`autoHidden`) is undone when
the mode ends.

**The Desktop item with a monitor too** (Yoonseok, 2026-12-15: "to make it consistent, let's put the desktop icon on the
top bar for both with/without monitor attached, freeing the trackpad/touch"). The list's Desktop item is there in both
modes and sends a shown app home; the touch-mode button only changes the mode (`sendHome` nil, `sideDesktop` true).
With a monitor the first item is an empty dashed square, "None" (Yoonseok: "just blank dotted square icon seems better
for the monitored case"): the desktop is on the monitor, and this screen goes back to being its trackpad. The first item
switches the app off either way.

## Sill's own menu in the picture

Yoonseok, 2026-12-15: clicking Sill's menu bar icon on the Virtual Desktop showed nothing. The menu did open there; the
Desktop's capture left out the whole Sill app (upstream's rule, so the pairing code never streams), and a status item's
menu is one of Sill's windows. Now only the pairing windows stay out, by title (`WindowCatalog.ownPrivateWindows`), and
one that opens or closes mid-stream restarts the Desktop's capture (`onOwnPrivateWindowsChanged`), so its code can show
for up to the catalog's two seconds before the restart. Yoonseok agreed to the looser safeguard. Not the cause of other
apps' windows opening on another display, which is macOS's placement.

The first build of it streamed a black picture (Yoonseok, 2026-12-15): Sill's own black curtain over a screen
(PrivacyCurtain) is one of Sill's windows too, and was in the picture. The curtain (any window of Sill's at
DarkenPolicy.windowLevel or above) stays out with the pairing windows, and a change of them updates the running
capture's filter (`WindowCapture.update`) instead of restarting it; until the catalog's next look (two seconds at most)
a curtain or a pairing window that has just opened is in the picture.

Then (Yoonseok, 2026-12-15: "instead of hiding the QR, can you grey out the paring menu if the connection is remote?"):
the pairing windows are in the picture like Sill's others; only the black curtain stays out. Pair iPhone or iPad… is
greyed in the menu, and does nothing from Settings, while the connected device is away from home
(`HostStatusSnapshot.away`). A pairing window already open when a device connects from away is not closed, and a
device at home sees the code.

Corrected the same day: away alone was not what he meant (the phone was on the home Wi-Fi, so nothing greyed). "I want
it to be enabled only when the user is using the actual machine not remote even on the home LAN": pairing is greyed,
and does nothing from Settings, while any device is connected (`snapshot.devices`), whatever its route.

## No monitor: the Virtual Desktop too

Yoonseok, 2026-12-15: without a monitor the dark MacBook showed the pointer moving; with one it did not. Without one the
iPhone asked for the Mac's own screen (MacScreen.asks, sideways since 2026-12-13 and upright since this morning), so the
pointer was on that screen, over the black. "let's use the same for the no monitor case": the iPhone never asks for the
Mac's own screen now (`macScreenNow` false, `Viewport.macScreen` false) and sends one viewport whichever way it is held
(`SoloDesktop`, StreamClient+Viewport.swift: 1512 × 982 points at 2×, not an iPhone's screen), so the Mac makes its
Virtual Desktop at that size, mirrored and blank as with a monitor, and a turn resizes nothing. MacScreen.asks and the
Mac's MacScreenChoice are as they were, unused by this device. Compiled; not yet tried on the phone.

## The Mac's own keyboard and trackpad masked

Yoonseok, 2026-12-15: "1. the local keyboar/trackpad should be masked so not entered to the mac while some remote
connection is on. 2. only ctrl-cmd-q or whatever, it allows the user to loggin. if successful, the remote session drops.
if not successful, no change". Upstream's own answer (A key or click on this Mac locks it) was described to him and is
not what he wants: a lock locks the one session, the device's too.
- `LocalInputMask` (new): while a device is connected and the Mac reads unlocked, an active event tap keeps every event
  Sill did not post from the Mac; ⌃⌘Q, a change of ⌃ and ⌘ alone and the system's keys pass. Off at the lock screen.
  Upstream's notes warn against an active tap (Accessibility revoked while it is active freezes the Mac's input); taken
  on his word. `defaults write com.tosshub.sill.mac maskLocalInput -bool false` turns it and the drop off.
- An unlock at the Mac itself (PrivacyScreen's `unlockedHere(true)`, DarkenPolicy rule 8's own unlock) lets every device
  go (`StreamServer.dropAll`, `Goodbye.takenBackAtMac`, no reconnect). A device's own unlock changes nothing.
Compiled; nothing of it tried at the Mac. Another app's synthetic input (Mousesmith's included) is kept out too while a
device is connected, as it is not Sill's.

Later the same day: "on portrait no monitor mode, keep the 16:9 ratio". `SoloDesktop` is 1600 × 900 points at 2× now, both
ways held (one size, so a turn still resizes nothing).

## The pointer drawn from the Mac's own position

Yoonseok, 2026-12-15: the mouse "jumps a lot", on the home Wi-Fi too (round trip about 5 ms), less with the iPhone's
trackpad or a Logitech Bolt mouse than with a Bluetooth one. Found: this Mac draws its pointer into the picture
(`cursorInPicture`), so the pointer moved only when a frame came (9 to 44 a second in the log, uneven). He ruled out a
pointer the device guesses ("이중화하면 서로 안 맞는 경우가 많이"); the Mac's position stays the only one.
- `PointerEcho` (Pointer.swift): a device says `Hello.pointerEcho`; the Mac then sends it kind 26 while it moves the
  pointer itself too, marked `MacPointer.echo`, sampled at 120 Hz while it moves (PointerWatch's `report` and
  `samplerInterval`, StreamServer's `takesEcho`), and starts the picture without its pointer (`echoTakers`,
  `pipelineCursorIn`: a running picture with it is started again). `defaults write com.tosshub.sill.mac pointerEcho -bool
  false` serves every device as before. `ptr.echo` counts them in the status line.
- The iPhone (StreamClient): every kind 26 gives `macTruth`, for drawing alone, never the feed's (the pad's cursor was
  once re-seeded from reports on an external display and clicked beside itself). `renderPointer`: on an external display
  the sprite is the Mac's position; on the phone its own sprite's rules first, and the Mac's position where those show
  nothing while a mouse or the trackpad moved it last. The zoomed picture follows it.
- Not done: the mouse's handlers off the main thread; the app shown beside the monitor keeps its pointer in its picture.
On his iPhone and monitor, home Wi-Fi: the picture started "cursor out", `ptr.echo` up to 83 a second (median 28), and
Yoonseok: "마우스는 빨라졌어". pointer-control's list of known kinds now has 200 to 204 (it failed on them since the app
beside the monitor).

Later the same day (Yoonseok: "ok. go. and make the mouse pointer arrow bigger"):
- The mouse's handlers on a queue of their own (RawMouse's `queue`, GCMouse's `handlerQueue`); its travel goes to the
  network queue from there (`StreamClient.sendMouseTravel`), the main thread's bookkeeping after it, one at a time.
- The app beside the monitor: `MacPointer.sx`/`sy`, the pointer's fraction of the app's picture while it is over it
  (PointerWatch's `setSide`), drawn on the app's picture; its capture leaves the Mac's pointer out for a device that
  takes the echo. Shown alone, the Mac's fractions are the app's picture's and the sprite is drawn there.
- The sprite is drawn 1.6 times the Mac's size (HEVCDisplayView's `pointerScale`).
On his iPhone, Yoonseok: "good. commit".

The mouse's back and forward did nothing since the mask (Yoonseok, 2026-12-15): the Mac got them (`in.button`) and his
remapper answered each (its log: "forward → back"), but the mask kept the remapper's own events out as not Sill's.
LocalInputMask now lets through every event with a source process; only the keyboard's and trackpad's own have none.
On his Mac afterwards, Yoonseok: "good. commit".

Claude's window did not move by its title bar from the phone while every other app's did (Yoonseok, 2026-12-15; at the
Mac itself it moved). Not the mask (off, "no change"). InputInjector posted every pointer event with event number 0;
now each button down takes a new number that its drags and its up carry, and a move to a place carries its travel as
a raw mouse's does. Others report the same of macOS 27: a window the app asks the window server to drag moves only when
the drags' number is the down's (Apple's forums, thread 834488; a remapper's fix on Codeberg). On his Mac: with the fix Claude's window moves; back on
the build before it Claude's did not and VS Code's did, so VS Code was never affected (a custom title bar alone is not
the cause). The two changes (the number, the travel) were not tried apart.

Settings in the margin (Yoonseok, 2026-12-15: "let's move the Settings icon on the bottom of the right strip"): an iPhone
on its side has the gear at the bottom of the right margin (MarginButtons), 32 pt from the edge as Trackpad/Touch is
from the top, and the top bar leaves its own out. Upright, and on an iPad, the bar keeps it.

The app list on an iPad (Yoonseok, 2026-12-15, this build on yPad: "it doesn't show the app list"): an iPad says
`Hello.side` too and its bar lists the Mac's apps: with a display as an iPhone, without one a picked app shows alone
(`alone` in StreamScreen's `landscape`), the bar staying where it is. The pointer's echo, the margin buttons and the
no-monitor Virtual Desktop size stay an iPhone's. Compiled; not yet tried on the iPad.

One code for both (Yoonseok, 2026-12-15, the same hour: "We decided we remove the ipad specific things away and develop
just iphone only code, so this installation is supposed to have iphone code, but I think the ipad code is still there";
upright the iPad showed no map on the trackpad, which is the iPhone's upright screen's). `DuoLayout.phoneArrangement` is
true on every device and `drawsPhone` any upright window, so an iPad draws the iPhone's upright screen and its
on-its-side one; the mouse as it is (RawMouse), the pointer's echo and the no-monitor Virtual Desktop size are no longer
asked of the device's kind. The margin buttons still need a right margin, which an iPad has none of, so its bar keeps
them. Left: a haptic, a keyboard type and the word "iPad". The inner layouts' code is unused now, not removed. Compiled;
not yet tried on the iPad.

An iPad on its side keeps its bar (Yoonseok, 2026-12-15: "for ipad landscape, let's remove left-right swipe in and keep
the top bar permenent"): `DuoLayout.barStays`, the one place the device's kind is asked; the bar neither goes by itself
nor comes in at a swipe there, and a picked app still shows alone without a display. Compiled; not yet tried.

One device at a time did not hold on the home network (Yoonseok, 2026-12-15; the Mac's log: "Streaming to 2 Devices", the
iPad and the iPhone): a hello that came as a message was marked seen before `took` ran, so `took` never counted it as the
first and let nobody go. `took` marks it now. The Mac's log after it: the iPhone connected at 17:29:59, the iPad at
17:30:03, "One device at a time: iPad (iPad8,7) connected, so iPhone (iPhone16,1) ... is disconnected", 1 client since.

At the Mac after ⌃⌘Q (Yoonseok, 2026-12-15; the Mac's log 17:32:38 to 17:32:57): the login screen was black, and after
his login the desktop came 5.5 s later (the mirror ended with the Virtual Desktop's wait). Now the mirrored screens show
the lock screen while the Mac is locked (`blackMirrors`: black again when a device types there and for 15 s, and at the
unlock), and a login at the Mac ends the mirror at once (`endBlank` in `onUnlockedHere`). Still open, his to decide:
⌃⌘Q locks the one session, the device's too, so anyone at the Mac can interrupt it. Compiled; not yet tried.

## Taking the Mac back without locking it

Yoonseok, 2026-12-15: ⌃⌘Q at the Mac "turned into login screen (which is wrong because some other not authorized user
could bother my remote work anyway even though he/she can't login)"; asked whether to block it and ask for Touch ID or
the password instead: "yes, go ahead". LocalInputMask keeps ⌃⌘Q out as every key (only the system's keys pass now; the
modifiers' changes too are kept out) and asks the coordinator (`onTakeBack`); `TakeBack` has macOS ask: Touch ID where
there is one, so the keyboard stays masked, else the password with the mask lifted while the prompt is up; one prompt at
a time, one per 20 s, gone after 30 s. Given: the device is let go, the Mac is not locked for its leaving, the mirror
ends at once. Not given: nothing changes. Known: the prompt is on the one desktop, so the device sees it and can cancel
it; the lid, the power button and a short press of Touch ID's button are macOS's and not kept out; the black windows of
the darkening lift at its own wait (5 s) after the device leaves. Compiled; not yet tried.

The same evening: the Touch ID prompt showed in the device's picture, and Touch ID failed at it ("Authentication failure"
three times, then a cancel, in the Mac's log); Yoonseok: "when I need to take the control away from my remote session is
I'm at the macbook while my phone is somewhere else so I can't press ok there. even doing so doesn't work". Replaced:
no prompt at all. After ⌃⌘Q the mask collects the keys typed at the Mac up to Return (Delete and Escape as they are; 30 s
without a key forgets them) and `TakeBack` turns them into text on the ASCII layout and has OpenDirectory check them
against this account: right, the device goes as before; wrong, nothing. One check per 3 s, five wrong in a row rest five
minutes. The password is held for the check alone and never logged. No Touch ID. Compiled; not yet tried.

The take-back worked for him ("good. it works. but it takes some time"): the log had the device gone and the mirror
undone in 0.5 s, then the darkening's 5 s wait for the device to come back and the Virtual Desktop's 5 s grace, lit
6.7 s after Return. Now the take-back is the darkening's own unlock (`tookBackHere`: lit at once, no wait) and the
Virtual Desktop is released (`VirtualDesktopLife.release`: it goes as soon as no device shows it), the same after a
login at the Mac.

Yoonseok, 2026-12-15: "when the remote disconnects, let the local show the login panel". The lock after the last device
leaves existed with a 30 s wait (black meanwhile); the coordinator now gives PrivacyLock a wait of 0 (`lockWaitNow`), so
a device that left is followed by the lock at once. A dropped connection the same (his clarification: no black, no hint, "show the login panel right away"), so a device whose connection broke types the password when it is back.

After the lock at once, his fingerprint at the Mac: "it unlocks and it goes black for a while then come back". The log:
the mirror was kept through the lock, and at the settled unlock `blackMirrors` made it black again until the Virtual
Desktop's 5 s after the unlock. Now an unlock with no device connected ends the mirror and releases the Virtual Desktop.

## Upright: pad, keyboard, buttons

Yoonseok's drawing, 2026-12-15 ("modify the portrait like this"), and his answers: the trackpad right under the picture,
the keyboard's place under it ("Stays empty" while hidden), the buttons at the foot (Touch mode and Keyboard at the
start, Settings at the end; "Ride above keyboard" while it shows), the key row gone ("remove"), the touch mode "Same as
landscape". `phoneStack` places these itself (PhonePortraitLayout and PhoneKeyboardLift are as they were, their checks
too; their row and key rects are unused upright): the pad ends above where the buttons sit on this phone's measured
keyboard, so only the buttons move. Touch mode upright: Touch lets the picture take the finger (`viewOnly` off),
Trackpad keeps it for looking. No esc, tab or modifiers upright now. Built; not yet seen on a device.

The same evening, after seeing it: "when the keyboard is hidden on the portrait, make the trackpad bigger to take that
space". The pad now reaches down to the buttons wherever they are, so it grows when the keyboard hides and shrinks
when it shows (his first answer, "Stays empty", is replaced).

Touch mode's button, the same evening (Yoonseok: "on landscape with monitor, make it trackpad only with grayed out ...
and for the portrait mode, just trackpad only with grayed out for both with/without monitor"): with a monitor the bar's
and the margin's button shows Trackpad, greyed, no tap; upright it is always that, and the picture is for looking again
(the Touch choice upright, made hours before, is undone). Greyed buttons are at 0.55 now, not 0.35 (`Palette.greyedOut`:
"the keyboard is too dim").

Upright, Settings' button is 50 pt wide at most, its icon as before (Yoonseok: "keep the settings button icon size but
make the touchable area smaller").

Greyed buttons at 0.75 (Yoonseok, after 0.55: "the grayed out icons, make them more visible").

Upright, the bar buttons have no names (Yoonseok: "remove the names of all icons"), and the iPhone's orientations gained
UIInterfaceOrientationPortraitUpsideDown in both configurations (his "USB port is the head"). Whether an iPhone with
Face ID turns to it is iOS's: older iOS never did. Built; to be tried on his iPhone 15 Pro.

Upright, the bar buttons lost their plates too (Yoonseok: "why do the icons have the halo ... I want the toucheable area
the graphics only"): the icon alone, a 36 pt touch.

Upside down, second try: the Info.plist key did nothing on his iPhone 15 Pro ("it doesn't turn upside down") and is taken
out again. `UpsideDown` (SillAppDelegate.swift) reads the device's orientation; with the port up it holds the window
upright (the delegate's `supportedInterfaceOrientationsFor`) and SillApp turns ContentView half way round. iOS's own
status bar and software keyboard stay at the wrong end. Built; to be tried.

The upside-down turn is taken out again whole (Yoonseok, after trying it: "remove the up side down fall back"):
SillAppDelegate.swift and SillApp.swift are as committed. Upright, Settings sits 28 pt in from the row's end ("so the
palm doesn't touch it").

Settings upright: 10 pt in from the row's end, not 28 ("too left"), its touch ending 14 pt from it.

Then 6 pt in, its touch ending 10 pt from the row's end.

Settings upright: its touch ends 12 pt from the row's end. And "on portrait mode, make the screen 4:3 ratio": with no
monitor an upright device asks for 1200 x 900 pt at 2x (`SoloDesktop.uprightWidth`; on its side 1600 x 900 as before, so
a turn makes the Virtual Desktop anew), and `phoneStack` gives the picture a 4:3 place. Built; to be tried.

Upright, from his screenshot with the keyboard up ("move the trackpad, keyboard, settings icon closer to the keyboard
area and make the trackpad larger"): the button row is 36 pt tall, 4 pt above the keyboard and 4 pt under the pad (it
was 50, 10 and 10), which gives the pad 26 pt more.

Upright, a Tab button after Keyboard (Yoonseok: "add TAB button next the keyboard icon"): a tap sends Tab down and up.

The iPad upright was not the iPhone's after all (Yoonseok: "the ipad portrait screen area is toucheable while iphone
allows only zoom in/out"): `layouts` gave `.innerPortrait`, an iPad's whole screen, the halves at `.regular`; only the
narrow `.outerPortrait` read `phoneArrangement`. Both draw `.phone` now.

An iPad upright keeps 16:9 (Yoonseok: "the screen size can be 16:9 for ipad portrait area. that is better since the
portrait is shorter"): `SoloDesktop.uprightShape` is 4:3 on an iPhone and 16:9 on an iPad, for the desktop asked for and
for the picture's place.

An iPad on its side, no monitor, the software keyboard up (Yoonseok: "move the desktop area up above and hiding top
area"): `keyboardLift` is how far a docked keyboard covers the screen, and `landscape` moves the picture's area up by
it, under the bar, which stays. Built; to be tried on yPad.

Then "cover the top bar and place the bottom of screen on the edge of keyboard": the lift is from the fitted picture's
bottom edge (the panel as it lies unlifted, `restPanel`) to the keyboard's top, and the lifted area is drawn over the bar.

Then "make the screen smaller to fit in the height": `keyboardFit` also scales the picture's area down until the whole
picture fits between the status bar and the keyboard, its bottom on the keyboard's edge.

And his last word on the iPad's keyboard on its side: the bar goes up away, the picture is the screen's width less a 56 pt
bar each side with its foot on the keyboard, a scroll bar at the left brings its top down (`keyboardScroll`), and the
touch mode's button is at the right (`keyboardBars`). The fit to the height is gone again. Built; to be tried on yPad.

His screenshots of it, zoomed in: the picture's foot was under the keyboard. Zoomed, the picture fills its panel, taller
than the fitted picture whose foot `keyboardFit` put on the keyboard; it takes the panel's foot while zoomed
(`zoomedNow`, from the zoom's model). Built; to be tried.

Two findings of his with the fits: (1) "on the external monitor the dock is present, but on the iphone/ipad screen
without the monitor, the screen is just above the dock and dock is missing". Measured on the Mac then (the Virtual
Desktop followed in place from 1920×1080 to 1200×900): the built-in screen's bounds still 1920×1080 and
CGDisplayMirrorsDisplay 0, the Dock's window 1920×1080. `refreshMirror` after an in-place follow makes the mirror
again (undone first if needed) and says what it found. Not yet seen to bring the Dock back. (2) An app shown alone was
under the keyboard: `keyboardFit` took the desktop's picture size; it takes the app's (`sideVideoSize`) now.

`refreshMirror` brought the Dock back (the log 21:00:17 and 21:00:30: "the mirrors are at its size"; the Dock's window
1600×900 on screen), and broke the capture: started right after it, it took the old size (filter 1200×900 on a
1600×900 display), the picture in a 4:3 frame with bands (his "why does it have the envelop?"). Now 400 ms after the
mirror, the restart, and a second look a second later. Built; to be seen in the next follow's lines.

Two-finger swipe back from the upright pad: "it sometimes work ... I see some pulling starts and give up", the iPad
"far worse". A line a gesture and a coast in the Mac's log for it (`Scroll trace:`, InputInjector, amounts only; to be
taken out once settled). Twelve of his swipes, 21:22 to 21:23: fingers down 268–876 pt across in 6–18 events, each
followed by a coast of 1214–3225 pt over 0.8–3.1 s. So not too small on the iPad, which was the guess. Which of them
went back is not known yet; nothing in how the swipe is sent has changed.

**The Mac's icons.** "I want the mac use the same icon as the iphone/ipad's": make-app.sh compiles
Packaging/iPhone/AppIcon.icon for Sill.app (the app-icon check and its mutant M2 follow). The menu bar's item
(`StatusGlyph`): a display's outline with an iPhone at its lower right, after the system's Screen Sharing item with the
person replaced ("replace the human with iphone"), the display the whole item and the iPhone the person's size ("the
square to cover whole just like the Apple's and the iphone just size of the human"); the iPhone always an outline, a little past
the display's right edge ("move to the right, a little protruded. and the unfilled iphone"), attention a badge at the
lower left. Connected or streaming it is white on a coloured lozenge, not a template
("color the background when it is connected"), a capsule, and the item's length is variable for it. Inside the
display's outline a faint screen, a gap in from it, as the system's has ("the big white line square, and some different
colored box in it"; I first read that as a fault in ours and changed the gap round the iPhone from the clear blend mode
to a clip, which is kept).

**The whole suite, 2026-12-15** (`Tests/checks/run-all.sh`, 89 checks): 86 passed, three failed, each a check this fork's
work had left behind, none a fault in the code. display-wake counted 38 kinds (43 with 200–204; the rule decides none of
them a person at the device). mac-screen looked for the viewport's and the hello's old text (SoloDesktop's line sits
between now; the hello has more fields after `macScreen`). message-reader sent 200 as its unknown kind, which is the
apps' list now (250). The three and app-icon pass after; the suite was not run whole again.

**Performance review, 2026-12-15.** Measured first. The Mac's log, 400 one-second samples: frame age 2.2 ms mean, round
trip 9.5 ms mean; 20 samples with a worst frame over 100 ms (worst 790 ms), not traced. Sill.app sampled for 6 s while
streaming to the iPhone: 8.8 % of a core, 12 threads, all but a few samples waiting; no hot spot. Read for cost: the
input mask, the mouse's path on both sides, the mirror's once-a-second black, the pointer's echo, the device's observed
properties (none written per frame or per move; link statistics once a second). One change: the input mask's event tap
is enabled only while it masks (it stayed in the path of every event of the Mac's own keyboard and trackpad once made).
Nothing on the device changed; it was not profiled there.
Seen in the log with that build, 2026-12-16 07:48: the iPhone connected, left 8 s later, and "This Mac's own keyboard
and trackpad work again (77 of their events were kept from it)": the tap masks while a device is connected and stops
at its leaving.

"since some change the phone startred to get warm" (2026-12-16): nothing changed for it. The Mac's log: the frames sent
to the iPhone no more than on the 13th and 14th (seldom over 60 a second), the sound sent since the 13th. macOS and iOS
were both updated on the 15th (27.3), which he named as a factor; the phone was not measured (xctrace: "Timed out
waiting for device to boot"). If it stays warm: the zoom map on the pad redraws 30 times a second while it shows.

**The phone profiled, and a silent Mac sends no sound (2026-12-16).** yPhone with its monitor, Instruments' Activity
Monitor over the network, two 15 s recordings, as shares of one core: backboardd 28 and 32 %, Sill 18 and 23 %, audiomxd
with mediaplaybackd 30 and 12 %, the kernel 20 and 13 %, videocodecd 3 and 5 %, the profiler's own 17 %; every process
142 and 151 %. A Time Profiler of Sill (14 %): its main thread 2.9 %, its queues 10.7 %, over half of that threads
starting, waiting and the network's calls; no function of Sill's over 0.6 %. So nothing of this fork's is spinning; the
steady cost that could be dropped was the sound, a hundred packets a second of silence.
"ok don't send audio if no audio": `SilenceGate` (AudioSourceRule.swift) in AudioCapture: after 0.5 s of samples all
under −80 dB no chunk goes to the encoder; the first with sound passes behind the silent one before it. The packetizer
sees a gap and starts a new segment; a device's engine stops by itself after 10 s without a packet. `sendSilence` 1 in
the defaults sends silence as before. Its cases are in the audio-packetizer check (112 checks). In the log with a
device, 08:27: of 60 s, 51 with `aud.quiet` and no `aud.sent`, 8 with sound (he played some). Not measured: the phone
after it (the recording was stopped), and whether a sound's start is whole to the ear.

Upright's icon row: Escape after Tab ("add Esc key besides the TAB on the portrait mode", 2026-12-16), a tap its down
and up as Tab's.

"the mouse clicks are not working when the phone is in portrait position", with or without a monitor (2026-12-16). In
the code: a mouse's press was the Mac's anywhere in the window only with the pad over the picture on an external display
(`mouseOwnsWindow`); upright the pad is the window's lower part, so a press with iOS's pointer anywhere else went to the
picture (which leaves the mouse alone) or a button. Now the window is the mouse's wherever its travel goes to the Mac as
it is (RawMouse). Read from the code, not seen on the device before the change. He tried it and Escape: "good".

docs/SETUP.md (2026-12-16, "let's document the setup procedures such as this and the assisitivetouch on, show keyboard,
default write and so on"): the Mac's permissions and switches, the iPhone's AssistiveTouch, Show Onscreen Keyboard and
Pointer Control. An iPhone app cannot hide AssistiveTouch's pointer; Pointer Control's size and colour made it "a
little bit better".

## The Mac waits for a device in the background (2026-12-16)

Yoonseok: "while working remote, the user need to put this app to background so he/she can check with other iphone/ipad
apps. currently, I need to relogin every time. can we make it stay connected until the user explicitly kill the app? or we
introduce a way to disconnect". Why he typed the password each time: iOS stops a background app's network, the Mac saw
its last device leave, and this fork locks at once then (`lockWaitNow`, 2026-12-15). A session cannot stay open from an
iOS app in the background, so the Mac waits instead:
- The device says kind 205 (`leaving`, empty) ahead of the close when its person chose Disconnect. Another Mac skips it.
- The Mac locks at once after a 205 or its own user's cut; after any other end it waits `awayHold` seconds (the
  defaults; 1800 unset, 0 the lock at once as before), unlocked. It is upstream's wait for a dropped connection with a
  longer number: `Departure.held` decides `DarkenPolicy.dropped`, PrivacyLock's `dropWait` and PrivacyScreen's
  `lockGrace` are the hold, and the Virtual Desktop's grace is at least as long, so the mirror stays and the device is
  back in the same desktop without a password. This fork's keys do not lock under the dark (the start line:
  "keys and clicks on this Mac reach its apps"), so the input mask stays on through the wait (`lookAtInputMask`) and
  ⌃⌘Q with the password takes the Mac back in it too (`askTakeBack`, `tookBackHere` with no session).
- Not known to the Mac: Sill ended by a swipe in the app switcher. A suspended app is told nothing, so that end waits
  the hold too.
"if I stop the iphone app while youtube is playing, then the macbook resume streaming audio": the log had the Mac's
speakers back 0.5 s before the lock (no listener, not locked yet). `SoundOnlyOnDevice.wanted` takes `lockComing`: a
device Sill muted stays muted while a device is connected, in the gap between the two callbacks (`lastJustLeft`) and
while the lock's wait runs; it plays again at an unlock or a take-back at the Mac.
Built; not tried: the wait, the return without a password, the key at the Mac in the wait, the speakers.

## Backlog

- **Two fingers back and forward only sometimes work** (2026-12-15; iPhone 1 in 2, iPad worse; "I see some pulling
  starts and give up"). The Mac's `Scroll trace:` lines show gestures of 268 to 876 pt and coasts of 1,214 to 3,225 pt
  over 0.8 to 3.1 s, so the swipes are not too small; the cause is not found. Left for now (Yoonseok, 2026-12-16: "put
  it on the backlog and let's forget it for now"). The trace line in InputInjector stays until it is taken up.

"30 min is good. can this be configurable?", "can it be configured via the mac SILL app settings?": Settings › Devices,
Wait for a device in the background (AwayHold.swift: at once, 5, 15, 30 minutes, 1, 2 hours), in the place of Wait before
locking, which this fork does not use. The picker writes `awayHold`; the coordinator applies a change of the defaults to
the next departure (`awayHoldChanged`). display-wake counts 44 kinds with 205.

"if this option can be included in the settings, what about other 'default write' things?": Settings › Devices, Remote
use: the five switches (`ForkSwitch`: blankByMirror, maskLocalInput, cursorInPicture, pointerEcho, sendSilence), each a
toggle on the key its reader already reads; `pointerEchoOn` is read at each hello now, not once at launch.
Then four rows: `cursorInPicture` lost its row and is on unless the key says no ("these two are for one feature, right?
can this be just one config button"), Smooth pointer is `pointerEcho`; and blankByMirror's row is Hide this Mac's
screens by mirroring, since the screens show nothing with it off too (the black).

Tried on 2026-12-16 (yPhone, yPad), and three faults found by the Mac's log:
- Disconnect never reached the Mac ("the mac should change to login screen. currently it is black and needs
  ctrl-cmd-Q"): `finishDisconnect` cancelled the connection right behind the send, which dropped kind 205. The close now
  waits for the connection to take it, or 500 ms. After it: "disconnected by choice; this Mac locks now", locked 0.7 s on.
- "if I swipe the app away in the task list, it should disconnect": kind 205 at willTerminate and when the app's last
  window disconnects (willTerminate alone came about every other time), 300 ms on the main thread for the send. A
  suspended app is ended unasked, so one swiped away after a while behind still waits `awayHold`; told to Yoonseok.
- Locked, and the screen black at a key ("pressing space on the black screen ... stays black"): a device that typed the
  password and left within `blankLitHold` (15 s) left the mirrored screen's colour table black until the hold ran out.
  `blackMirrors` drops the hold while no device is connected. Yoonseok: "it works well now".
Not run again in full: Tests/checks/run-all.sh (88 of 89 before these, display-wake's count fixed after).
