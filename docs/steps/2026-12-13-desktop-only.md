**Sill cut down to a remote Mac desktop on an attached display (2026-12-13, branch `desktop-only` from `external-display` at d71190a7).**

## What this is

The fork cut down to a remote Mac desktop (Yoonseok, 2026-12-13: "strip down all unrequired except the screen
sharing to external display if attached"). Built on `external-display` (d71190a7).

Kept: connecting and pairing (saved Macs, away dialing and clipboard share that code), the desktop stream, the
picture on an attached display with the phone as trackpad and the thumb drag, the desktop on the phone without
a display, the Mac-drawn pointer, keyboard typing, sound (to be fixed on the phone).

Cut, on both sides: app-window streaming and menus, pen, files, recording, the tour, picture in picture, the mock
catalog, darkening, and what only they used. Choices on 2026-12-13: sound kept, desktop on the phone kept without
a display, both sides stripped.

## The Mac's own screen while streaming

Asked the same day (Yoonseok, 2026-12-13): "I would like the mac screen go blank, and the resolution change &
match to what iphone has or the external display has if attached". The design from 2026-12-12: the desktop is a
virtual display the size of the phone's screen, or of the attached display's mode, made the Mac's main display
for the session, with the windows moved onto it; the built-in screen is blanked (a black window there, or
brightness), not mirrored, since a fully covered window stops repainting and a mirror would freeze the picture.
At the session's end the main display, the windows and the built-in screen go back as they were.

## Stage 1: the tour, the harness, recording and Picture in Picture (iOS only)

Deleted (with their four pbxproj entries each): TourOverlay, TourPolicy, MockCatalog, StreamRecorder,
RecordingPolicy, RecordingClock, RecordedSound, RecordingLight, StreamClient+Recording, PictureInPicture,
PictureInPicturePolicy; the checks `tour`, `recording`, `picture-in-picture`. ContentView lost the DEBUG layout
harness (LayoutHarness, MockHardware); InputScript and SettingsScript stay (they run in the normal app).
StreamClient lost the mock state (settings answers, menus, discovery), the tour's session and input pause,
Picture in Picture's state and hub calls, and the recording's tap and state. Where kept code read a cut feature
it now reads the neutral value: the picture is watched and the sound heard only with the window in front, Sill
runs in the foreground only out of the background, no viewport or clipboard write is held, `tour: false` for
FullScreenPolicy and `tourShows: false` for ClipboardPolicy, no `recording` in ClientStats. The tour's targets
gave way to `StreamPanelKey` (the stream panel's frame, for the chips) in the named space `ScreenSpace`
(`sill.screen`), and `TourLayout` to `ScreenLayout`. The policy files' own tour cases (SettingsPane.Close.tour,
HardwareKeyboardPolicy.Taker.tour, FullScreenPolicy's `tour`, DeviceIdlePolicy's `recording`) stay, unused, as
their checks compile them. Wire types unchanged.

Verified: iOS Debug and Release build for generic iOS (no errors; one warning in StreamClient's kept code,
`ImplicitStrongCapture`, not from this stage); `swift build -c release`; checks device-idle, stream-zoom,
pointer-presence, privacy, full-screen, clipboard, settings-pane, duo, hardware-keyboard, touch-hold pass;
repo-rules passes once the three check folders' deletions are in git's index (it reads `git ls-files`).
Broken, not fixed: `Scripts/harness-photos.sh` (it photographs the cut harness) and `Scripts/recording-check/`.

## Stage 2: files, both sides

Deleted, iOS (with their four pbxproj entries each): DeviceFiles, FileChip, FilesCopy+Device, StreamClient+Files,
FilePickers, SillDocuments, PhotoSaver; both Info.plists lost CFBundleDocumentTypes, LSSupportsOpeningDocumentsInPlace,
UIFileSharingEnabled and NSPhotoLibraryAddUsageDescription. StreamClient lost the transfers' state, the sender, the
moves a transfer held (`filesMovesResume`) and the session end's `filesSessionEnded`; kinds 34 and 49 are received
and ignored. The hello no longer says `files`, so a Mac offers this device none. The Settings panel lost the Files
and receiving rows and the pickers, StreamScreen the file chip (the clipboard chip keeps `StreamPanelKey`), the
connect screen the shared file's line, SillApp the outbox and inbox clean-up, and `handleOpenURL` the file URL.
DeviceIdlePolicy's `transfer` gets nil. SessionLink's file lane (`sendFile`, `onRoom`) stays, without a caller, as
the fence check compiles it.

Deleted, Mac: FileHub, FileStore, and `Scripts/files-check/`. StreamCoordinator lost the hub, its context, the test
hooks (SILL_TEST_FILES_*, also gone from TestHooks' list) and every call; a host with an identity still sends
`files` 0 in its lists (the switch off), so an older device shows nothing of files rather than "update your Mac".
StreamServer lost the per-client file slots, the backlog, `sendFileMessage`, `sendFilePart`, the input clock that
only paced files (`lastInput(from:)`), and ignores incoming kinds 34 and 49. HostStatus lost `fileTransfers`,
AppModel its App Nap hold for files, Sill.app's Settings the Files section (and DebugHooks its photos), the CLI
`--no-files`. Kept, unused: HostConfig's `shareFiles` and `filesFolder` (and their defaults keys, SillSetAfter's
`shareFiles`), DisplayWake's `.files` and LockPolicy's `.files` cases and withholding (their checks pin them),
RemovableVolumesPermission (the Apps list uses it), StreamProtocol's Files.swift and FilePolicy.swift (the wire's
types; kind numbers stay reserved), PrivacyInfo.xcprivacy's disk-space reasons.

Checks deleted: file-hub, file-store, device-files, files.

## Stage 3: the Apple Pencil as a pen, both sides

Deleted, iOS (with its four pbxproj entries, A045/F045): PenStrokes (with Palm, PenSmoothing, PencilSettings).
InputOverlay lost `PenLink`, the pen's stroke, hover, smoothing and leave (`pencilHover`, `pencilDown`, `pencilMoved`,
`pencilUp`, `leaveCheck`, `reading(of:)`), the palm rule on its tap, long press, pan and gestures, and the input
script's `scriptPen`; StreamClient lost `hostPencil`, `pencilSettings`, `pencilAsPen`, `sendPen`, the palm, `penLink`
and `fingersSilent`, the `pen@` pointer seed, and kind 50's reading (a stock Mac's is read and dropped); TrackpadView
lost `fingersSilent` and `palm` (its seven guards); the stream screens no longer pass `pen` or `fingersSilent`;
the Settings panel lost Pencil Pressure and Tilt and the three rows under it (and `-SillSettingsScroll pencil`);
ContentView's input script lost its `pen` step. Scripts/harness-photos/pencil-ipad.cases went too.

Deleted, Mac: PenTablet (with PenPoint and PenClock), PenEvents, PenSelfTest, CursorClass, `Sources/PenProbe/` and
its Package.swift target, the CLI's `--pen-selftest`, the check `pen`. InputInjector lost `pen`, `penStillGoes`, the
pen's button, tablet, clock (`penClockArrival`, SILL_TEST_PEN_CLOCK) and idle leave, the pen's fields on a pointer
event and in the input log. StreamServer ignores kind 45 (as kinds 34 and 49) and counts only kind 8 as input; the
coordinator lost the pen's decode, lock decision, waking, `deliver(pen:)` and `Held.pen`. The window list says
`pencil` 0: a stock device reads it as a Mac that takes no pen, as one from before pens, so its Pencil goes as kind
8, the mouse, and with Pencil Pressure and Tilt off (its default) it says only "works as a mouse"; with that switch
turned on it says "Update Sill on ‹Mac›", which nil says too, so no value avoids it. Kind 50 is no longer sent
(CursorShapeWatcher no longer classifies cursors): a stock device without it takes every cursor as standard,
which only a pen's hover read.

Kept on purpose:
- A Pencil is still the mouse over the picture (InputOverlayView's pointer path, shared with a connected
  trackpad's clicks): with no pen there, dropping it would leave a Pencil doing nothing. The rule that drops a
  hover while the Pencil's tip is down (issue #81, a line drawn back to the stroke's start) applied to the mouse
  too, so it stays, as `pencilTouchDown` in place of PenStrokes' stroke.
- On the trackpad a `.pencil` touch is still a finger (`TrackpadSurface.fingerTouchTypes`, unchanged), and over
  the picture it is still handed on (`pointerTouch`). The palm guards removed from TrackpadView were already
  false whenever the pen switch was off or no Pencil touched: `palm` was `!dragging && fingersSilent(...)`, and
  `fingersSilent` is false without pen mode. The thumb drag (`thumb`, ThumbDrag) is untouched: the diff of
  TrackpadView only drops `!palm` from guards and the `palm`/`fingersSilent` lines.
- PointerPresence's `.pencil` and `.penHover` origins, `pencilShowsPointer` and `cursorIsAppOwn`: the
  pointer-presence check and its mutants pin them; `.penHover` and `cursorIsAppOwn` are now never set.
- DisplayWake's `pass(pen:)` and `Button.pen` (the display-wake check pins them; they use only wire types).
- StreamProtocol's Pen.swift, `WindowList.pencil`, `CursorKind` and kinds 45 and 50 (the wire; numbers stay
  reserved); LockPolicy's `.cursorKind` cases; SessionLink's count of kind 45 (nothing sends one now);
  `Scripts/sillclient.py --pen` (a host now ignores what it sends); FullScreen's EdgeDwell `pencil:` (a hovering
  Pencil never opens the controls).
- docs/pencil-pressure-plan.md and the older step files, as history.

## Stage 4: app windows and the Mac's menus on the iPhone (iOS only)

Deleted (with their four pbxproj entries each, A040–A042/A044 and A113 with their F twins): MacMenuState,
MacMenuElements, MacMenuHub, MacMenuButton, ThumbnailHold; the checks `menu-state` and `thumbnail-hold`.
Each was used only by the Menus button, the iPad's menu bar or the window strip. MacMenuHub's two other
parts: `WindowSessionObserver` (and its view) moved to StreamScreen.swift beside `DeviceIdleTimer`, the one
it still feeds (auto-lock across windows); `SecondWindow` (`-SillSecondWindow`, a harness for the menu bar
with two windows) went. SillAppDelegate lost `buildMenu(with:)` and `MacMenuBar`; it keeps the external
display's scene (ExternalPicture) as it was.

StreamClient lost the menus' state and section (`menus`, the fetches, the press, the subscription at the
first list, `menusMoved` at a move, `resetMenus` at a tear-down, `-SillMenuPress`), the thumbnails, icons and
installed apps (`thumbnails`, `icons`, `apps`), the bar's order (`windowOrder`, `orderedWindows`,
`moveWindow`, `persistWindowOrder`, the `Sill.windowOrder.<Mac>` defaults), `command` (kind 15) and `launch`
(kind 7). Kinds 3 (thumbnail), 4 (app icon), 5 (app list) and 24 (menu) are read and dropped. Kept:
`windows` (to tell a closed window), `active`, `select`, `tapDesktop` with `nextDisplay` (kind 47), and the
automatic Desktop request (`askForDesktopByItself`, `recheckDesktop`, DiscoveryPolicy.autoDesktop) unchanged:
on a connection's first list with nothing streaming the device asks for the Desktop by itself, as before.
The hello is unchanged: it never said anything about menus, thumbnails or windows (a Mac sends a device its
menus only after its kind 27, which this device no longer sends), so a stock Mac serves it as before.

The stream screens: the landscape bar and the halves' window bar lost the Apps button, the strip and the
Menus button (the remaining buttons, Aa, Keyboard, Desktop, Settings, keep to the trailing end, past the book
pose's fold); a phone upright lost row 2's strip and Menus button and Apps in row 1 (its slot stays empty, so
the other four keep their places); the app drawer, its dim, the thumbnails' traffic lights (WindowLightsMenu,
WindowMenuAnchorKey), WindowStrip, WindowThumbnail, HoldDragOverlay, AppIcon and AppDrawer went. `DrawerRow`
stays (the connect screen's rows). StreamScreen lost `drawerOpen`, `windowMenu`, `menusOpen` and
`keyboardAfterMenus` and `-SillDrawer`; HardwareKeyboardPolicy's `.drawer` and `.menus` takers stay, unused,
as its check compiles them. The Settings panel lost Hold to Show Window Controls, Larger Picture and Hide
Thumbnails While Typing (all about the thumbnails' row; Larger Picture acted only while a window streams).
PhonePortraitLayout, PhoneKeyboardLift, BarMetrics and PortraitMetrics are unchanged (their checks pin them):
the strip's and Menus' rects are laid out and left empty, and `largerPictureOffered` still flows, unread.

Untouched: ExternalDisplay.swift, StreamClient+Viewport.swift, TrackpadView, InputOverlay, PointerPresence,
the keyboard, clipboard, sound, remote and away dialing, the Duo layouts and full screen.

Not done here (stage 5, the Mac): a stock Mac still sends thumbnails, icons and the app list (read and
dropped), and the wire's kinds and types stay as they are (Sources/StreamProtocol untouched). The check
`menus` compiles the Mac's MenuFormat and MenuPolicy, so it stays until stage 5. docs/menu-bar-plan.md and
the older step files stay as history.

## Stage 5: the Mac side of app windows, the Mac's menus and recording

Deleted: MenuMirror, MenuReader, MenuPolicy, MenuFormat, MenuSelfTest (and `--menu-selftest` in the CLI and
Sill.app), RecordingNotice, InstalledApps, AppWindows.swift, `Sources/CaptureProbe/` and its Package.swift target
(a milestone 3 probe, never shipped); `Scripts/menu-check/`, `Scripts/menufixture.swift` and
`Scripts/desktop-check/apps.py` (each drove only what went); the checks `menus`, `recording-notice` and
`installed-apps`. CatalogLook stays: the Desktop's start still judges the catalog's look by it.

What the Mac sends now: the window list (kind 2) with `windows: []` always, `active`, the Desktop's stops
(`desktopDisplays`, names, `desktopVirtual`) and every other field as before but `recordings`, which is left out
(nil, as a host from before #284). The Desktop never was an entry in `windows`: it rides on `active` and the stops,
so a stock device reads the list as it reads a locked Mac's (no strip), and with nothing streaming asks for the
Desktop by itself (DiscoveryPolicy.autoDesktop's `.nothing`). No thumbnail, app icon or app list (kinds 3, 4, 5)
is made or sent: WindowCatalog lost its thumbnails, icons, installed apps' scan and volume watch, its `locked`
withholding and `takeWithheld`; the coordinator its `appsAndIconsSent`, `sendWithheldAppsAndIcons` and the
catalog's three callbacks; StreamServer its `onCatalogWithheld`. No menus (kind 24) either. A device's pick of a
`.window` source is ignored with one line ("Window N asked for by ‹device›: ignored; this Mac streams the Desktop
alone.", `pick.window.ignored`), and that device is sent the list again. StreamServer reads and drops kinds 7
(launchApp), 15 (windowCommand), 25 (pressMenuItem) and 27 (fetchMenu) beside 34, 45 and 49, so none acts, wakes a
display or counts as someone at the device; the coordinator lost their cases, their lock requests and the menus'
refusal. The CLI's window match (a bare argument) and `--no-virtual-desktop-apps` are gone, and so are the
coordinator's `pendingLaunch`, `launchOnVirtualDesktop`, `bringToVirtualDesktop`, `desktopLaunches`, the menus'
target, front-app watch and focus (`focusForMenus`), and SILL_TEST_MENU_PID. The recording's lines, the menu's
"‹iPad› is recording the stream." and its row's "Recording", `HostStatusSnapshot.Device.recording` and the bare
app's two recording preview samples went with RecordingNotice.

Sill.app's Settings: Displays lost Stream from a virtual display (it staged a picked window) and its Last window
row, and Open apps on the Virtual Desktop with its footnote (VirtualDesktopSection keeps its `apps` binding,
unshown); Permissions lost the Removable Volumes row (the Apps list's drives and a files folder on one are both
cut; RemovableVolumesPermission, its row view and the `permission-rows` check stay, unused). The status card's
"Pick a window on the device to start streaming." reads "The desktop starts streaming on the device." The menu
bar's items are unchanged.

The bundle ID: Packaging/Info.plist says `com.tosshub.sill.mac` (this fork's, kept), and codesign makes the bundle
ID the signing identifier, so `AppIdentity.sill` (Sources/SillMenuBar/AppIdentity.swift) now says it too:
otherwise this fork's own signed Sill.app would read as a test host and take TEST ONLY hooks. The check
`test-host` compares the two ("Sill's identifier is Packaging/Info.plist's"); its literals and its mutant moved to
the new ID, near misses the same shape as before. Not changed, and to look at before a signed release of the fork:
the update pin (UpdateInstallPolicy, sign-update.sh, sign-nightly.sh: `me.saffer.sill.mac`, team 9B2KKVM937), the
keychain access group in make-app.sh and SillRelease.entitlements, and AppModel's `.me.saffer.sill.mac` suffix.

Kept on purpose: WindowCatalog's window list (the Virtual Desktop, the stage, tab swaps), WindowCapture,
VirtualStage, WindowSizer, WindowRestore, DesktopWindowLedger, VirtualDesktopApps (its `moveAllOut` and the test
host's said windows still run; the vd-apps check pins the rest), the window-streaming paths inside `select` (no
device reaches them now), HostConfig's `virtualDisplay` and `virtualDesktopApps` (a stock device's panel still shows
both switches; neither does anything now), LockPolicy's launch, window-command and menu cases (its check pins
them), StreamProtocol untouched (kinds 3, 4, 5, 7, 15, 24, 25, 27 stay reserved), `Scripts/sillclient.py`'s
`--menus`, `--fetch`, `--press`, `--raw7`, `--raw25` and `--raw27` (a host now drops what they send). A stock device's Menus button
gets no answer to its kind 27 (it waits); this fork's iPhone sends none since stage 4.

## Blank Mac screen (the Mac side)

Yoonseok, 2026-12-13: "I would like the mac screen go blank, and the resolution change & match to what iphone has or
the external display has if attached". Built on the Mac alone (Sources/SillHost, Sources/SillMenuBar); the iPhone is
unchanged: it already sends the attached display's room as its viewport (ExternalPicture), and asks for the Desktop by
itself.

**Design, as built.** No new switch: Blank Mac screen is the Virtual Desktop (HostConfig.virtualDesktop) and Darken this
Mac's screen (HostConfig.darkenScreen) together (`BlankMacScreen.on`), and this fork's Sill.app turns both on by default
(HostConfig.app: `virtualDesktop` on at the device's size, `darkenScreen` `.any`, so every session darkens, not only one
away from home; HostSettings registers Only while a device is away from home off to match). Two more defaults differ from
upstream's in Sill.app only: A key or click on this Mac locks it is off (blank, not a privacy lock: a key passes to the
app in front and shows the hint), and Hide the pointer too is off (macOS hides the pointer on every display at once, the
Virtual Desktop's too, so the pointer drawn into the picture, `cursorInPicture`, would vanish). Each is still a switch in
Settings › Devices and Settings › Displays, and a saved key wins (on this Mac the fork's domain, com.tosshub.sill.mac,
had none of them saved on 2026-12-13). The CLI's `standard` is upstream's.
- **Resolution.** Before this, the Desktop began on the main display; the Virtual Desktop was only a stop to step to. Now
  a device's pick of the Desktop with no stop chosen starts on the Virtual Desktop's stop (`BlankMacScreen.firstStop`, in
  the coordinator's kind 1 handling, one line "Desktop: Virtual Desktop first (Blank Mac screen), asked by ‹device›."),
  so `ensureVirtualDesktop` makes it inside the Desktop's select at the asking device's size (VirtualDesktopSize.device:
  the phone's screen, or the attached display's room, `Sill.externalDisplayMaxSide` long, at 2x), and it follows the
  device in place after that as before. A stop a device stepped to (the Desktop button) is kept as before.
- **Main display.** After a make (`makeVirtualDesktop`'s end, `lookAtBlankScreen`, `BlankMacScreen.step`), unlocked and on
  the console: first every app window of layer 0 on a real screen (`BlankMacScreen.brings`) moves onto the Virtual
  Desktop through Accessibility (`bringRealScreenWindows`, VirtualDesktopApps.bring: the same share of its visible area,
  held to its size, its frame kept in `desktopHomes`), then every display is shifted by the same amount so the Virtual
  Desktop is at 0,0 (`BlankMacScreen.origins`, `configureOrigins`: CGBeginDisplayConfiguration, CGConfigureDisplayOrigin,
  no fade, CGCompleteDisplayConfiguration `.forAppOnly`). Moved before the shift, so the homes are in the coordinates
  the arrangement goes back to. The menu bar, the Dock and new windows are then on the Virtual Desktop; the pointer is
  warped to its centre if the shift left it on a real screen. One try per make (`blankTried`): a refusal is one line
  and the Virtual Desktop stays beside the screens. Only Sill.app itself acts (`blankForReal`, DarkenPolicy.darkensForReal);
  any other host says it would (one dry-run line) and changes nothing.
- **The never-main rule** (VirtualDesktopLife: "never the main display beside a real screen", from 2026-11-12 build 1411's
  night and #357's suspect, a picked window streaming black from the stage) stands aside while Sill made the Virtual
  Desktop main itself (`Seen.mainWanted`, set from `blankArranged`): then the Virtual Desktop is kept, graced and removed
  as any other. Why it no longer applies here: #357 was the stage's (a picked window on its own display) and the
  accidental main display; this fork streams no window since stage 5 (no stage, no pick), and a main display Sill chose
  is put back by Sill, and by macOS when Sill's process ends. A Virtual Desktop main by accident (macOS's choice, the
  person's in System Settings) still goes after 2 s as before; the headless display's rules are unchanged. The check
  `virtual-desktop` keeps every old case and adds Sill's own main (kept, its grace, locked, the lid closed and opened),
  and its random sessions run a third of them as Blank Mac screen's (made main after each make), the never-main
  invariant held for the rest.
- **Blank.** The darkening as it was (PrivacyScreen, DarkenPolicy): its black windows on every real screen (rule 13 never
  covers Sill's own displays), up at a device's connect, held after the last device leaves for its wait and then until
  Sill's display has gone and the displays settled ("the Virtual Desktop first", rule 6). No mirroring and no brightness:
  a mirror would freeze the picture. Why the windows keep repainting: they are on the Virtual Desktop, which no black
  window covers (ScreenCaptureKit sends a frame only when a window repaints); a window left on a real screen (full
  screen in its own Space, on another Space, minimized, refused by its app) is covered and does not stream, as before.
- **The end.** Every removal of the Virtual Desktop goes through `endBlank` first: `takeVirtualDesktopAway` (its grace
  after the last device leaves, switched off, off console, a follow that could not put it back), Quit (before the
  windows go out), `removeHeadlessDisplay`, and `desktopDisplayLost` (macOS removed it). `endBlank` puts the main display
  back (`BlankMacScreen.mainBack`: the one that was main if it is still a screen, else the first screen; `origins`
  again), then waits 0.5 s in the async removal for AppKit's screens to follow, then the windows go out
  (VirtualDesktopApps.moveAllOut: each brought one to its home exactly, any other, a window opened during the session, to
  the main display's share), then the display is removed, then the darkening lifts. Turning darkening or the Virtual
  Desktop off while a device streams puts the main display back at once (the windows at its removal). A crash, a kill
  or the watchdog's quit (a hung Sill, 10 s, rule 12): macOS undoes a `.forAppOnly` configuration as the process ends,
  the Virtual Desktop and the black windows go with the process, and macOS moves the windows that were on it to a real
  screen itself (not to their homes: the homes are in memory only, as the ledger's).
- **The sound** is built on a real screen (`WindowCatalog.audioDisplay`), not on the Virtual Desktop while it is main, so
  it never rides on a display that goes before the session ends.

**What changed.** Added Sources/SillHost/BlankMacScreen.swift (pure) and Tests/checks/blank-screen (README, module.txt,
run.sh, main.swift, mutants.py). StreamCoordinator: the "Blank Mac screen" section (`lookAtBlankScreen`, `beginBlank`,
`endBlank`, `bringRealScreenWindows`, `liveDisplays`, `configureOrigins`, `screenName`), the first stop at a pick, the calls
at the make, the removals, Quit, the lock change and `adopt`, `mainWanted` in `virtualDesktopSeen`, the sound's display.
VirtualDesktopLife: `Seen.mainWanted`. WindowCatalog: `audioDisplay`. HostConfig.app and HostSettings: the defaults
above. Checks: `virtual-desktop` (cases and random sessions, its mutants' patterns and three more), `away-quality`
(Sill.app's defaults). docs/LAYOUT.md.

**Verified here.** `swift build -c release`; the pure checks (`Tests/checks/run-all.sh`: all pass once `darken`'s Sill.app pointer default and `sill-displays`' text pin of `removeHeadlessDisplay` were updated); `blank-screen`'s mutants (27 of 27). Not run: the other checks' mutants (`virtual-desktop`'s patterns were updated and three added, not run). No
host, Sill.app, virtual display or display configuration was run on this Mac (Yoonseok was using it).

**Only live, on Yoonseok's Mac with the phone** (Sill.app built from this branch, Accessibility and Screen Recording
granted, the phone paired):
1. Connect the phone with nothing attached: Sill.log says `Desktop: Virtual Desktop first (Blank Mac screen)`, the
   Virtual Desktop's made line at the phone's size, then `Blank Mac screen: the Virtual Desktop is the main display now
   (was ‹built-in›); N of M windows moved onto it.`; the MacBook's screen goes black; the phone shows the desktop with
   the menu bar and Dock and the windows; they move and repaint.
2. Attach the monitor to the phone: the Virtual Desktop follows to the monitor's shape (its follow line), the picture
   fills it.
3. Disconnect: after about 5 s `Blank Mac screen: ‹built-in› is the main display again (the Virtual Desktop goes).`,
   the windows' line, the removal line; the MacBook's screen lights; every window back where it was.
4. Quit Sill.app while streaming: the same, at once. Force-quit it (Activity Monitor) while streaming: the screen lights,
   the built-in is main again, the windows are on it (not at their homes).
5. Lock the Mac from the phone and unlock it: the arrangement stays; the black stays under the lock screen.

**If the Mac's screen stays black.** The black windows are Sill's own and go with its process: quit Sill.app from its
menu bar item (on the black screen the menu bar is on the Virtual Desktop, so use the phone, or ⌘Q with Sill in front,
or `killall Sill` over ssh / from the phone's own picture of Terminal); with no device connected a click on the black
lights it (rule 7), and it lifts by itself after the wait. A hung Sill quits itself after 10 s (the watchdog). After any
end of Sill's process, macOS puts the display arrangement back (`.forAppOnly`). ⌃⌘Q locks the Mac whatever Sill does.
To stop it for good: Settings › Devices, Darken this Mac's screen off (the Virtual Desktop then stays beside the screens
and is not made main), or `defaults write com.tosshub.sill.mac darkenScreen -bool false`.

**Risks.** CGConfigureDisplayOrigin on a CGVirtualDisplay is untested on this Mac (other apps do make virtual displays
main); a macOS that refuses it says so in one line and the Virtual Desktop stays beside the screens. AppKit's screens
lag CoreGraphics' a moment after a change: the end waits 0.5 s before the windows go out, Quit cannot (a window opened
during the session may land at another share of the main display; brought windows go to their homes exactly whatever
AppKit says). The pointer can wander onto a black real screen from the Mac's own trackpad (a device's input is held to
the Virtual Desktop). A test host given both `--darken=any` and the Virtual Desktop now starts the Desktop on its said
Virtual Desktop stop.

## Desktop button removed

Yoonseok, 2026-12-13, after testing Blank Mac screen: "the top bar still has the Desktop/Virtual toggle button. remove
this button and any remnant code as well." The session always starts on the Virtual Desktop and stays there, so there
is no stop to step to.

- **iPhone.** The Desktop button is gone from the landscape top bar (StreamScreen's `TopBar`), the portrait window bar
  and a phone's row 1 (PortraitStreamScreen), with what fed only it: `desktopStops` and `DesktopStopDots`,
  StreamClient's `tapDesktop`, `desktopButton`, `desktopStopsChanged`, `hostDesktopDisplays`, `hostDesktopDisplay`,
  `hostDesktopDisplayNames`, `hostDesktopVirtual` and `desktopStepSentFrom`, and the harness hook `-SillDesktopTapAt`.
  The phone sends no kind 47. The bars now read Aa, Keyboard, Settings at their trailing end, no gap between them; a
  phone's row 1 keeps PhonePortraitLayout's five slots (its check pins five), the first two empty (Apps' since stage 4,
  the Desktop's now) and the three buttons in the last three. The Desktop is still asked for by itself
  (`askForDesktopByItself`, DiscoveryPolicy.autoDesktop), which never read the stops.
- **Mac.** StreamServer reads and drops kind 47 with kinds 7, 15, 25 and 27, so a stock device's Desktop button
  changes nothing, wakes no display and counts as no one at the device. Gone as unreachable: the coordinator's
  `nextDesktopDisplay` and its kind 47 cases (the message's and the lock's), WindowCatalog's `chooseNextDesktopDisplay`,
  PrivacyScreen's `stepped()`, `adoptVirtualDesktopDevice`'s `stepper`. Kept because a pure check pins them:
  DisplayWake's and LockPolicy's `.nextDisplay` (display-wake, lock-policy), DarkenPolicy's `.step` cause (darken).
  `BlankMacScreen.firstStop` and the window list's `desktopDisplays`, `desktopDisplay`, `desktopVirtual` (Sources/
  StreamProtocol, DesktopDisplays and its check, untouched) stay for stock devices.
- **Not updated:** the live scripts that step with kind 47 against test hosts (Scripts/desktop-check/live.py,
  Scripts/privacy-check/darken.py's renew cases, Scripts/recording-check's `--next-display-at`) no longer step with this
  fork's host; they are upstream's and not among the pure checks.

## Sound: still never heard on the iPhone

Sound from Sill has never played on the iPhone, in any session (Yoonseok, 2026-12-13). What is known:
- The Mac captures and sends: Sill.log shows "Audio: capturing the whole Mac's sound", the encoder line and
  `aud.sent` about 100 a second while a device is connected. That is the Mac's side only; whether the packets reach
  the phone, and what the phone does with them, has not been observed.
- The phone's own Mute was on (`Sill.soundMuted` true in the device's preferences, read with
  `devicectl device copy from`). AudioOutput muted on any `.oldDeviceUnavailable` route change, meant for
  headphones taken out, and unplugging the monitor is the same reason, so 735dd783 mutes only when headphones or a
  Bluetooth headset were in the previous route. With Mute turned off the sound still did not play: this was not the
  cause.
- The Mac's own speakers keep playing while it streams ("Silence this Mac's speakers too" is off).

Next: launch a Debug build on the phone with its console captured (`devicectl device process launch --console`)
and read its `audio:` lines while the Mac plays sound; then decide on silencing the Mac's speakers by default and
on where the sound should go while a monitor is attached.

## Sound only on the device

Yoonseok, 2026-12-13: Sill's sound should play only on the device, "the Screen Sharing way", not on both the Mac and
the iPhone. Static inspection of macOS's Screen Sharing (screensharingd) found an `AudioMuteController`
(`-[AudioMuteController muteAudioOutput:]`, `updateDefaultOutputAudioDevice`, `begin/endObservingDefaultOutputAudioDevice`,
`-[AudioDevice applyMute:]`, errors about the "output mute" state of an audio device): it sets the default output
device's own mute while a session runs, follows the default output device, and captures with ScreenCaptureKit. Sill now
does the same, on the Mac alone. SpeakerTap (Silence this Mac's speakers too, a muted process tap) is another, unverified
mechanism: left as it is, and off.

**Design, as built.** A switch, Play sound only on the device (HostConfig.soundOnlyOnDevice), in Settings › Streaming
under Send audio (greyed while Send audio is off; the footnote says the speakers are muted while a device plays the
sound). On in this fork's Sill.app (HostConfig.app, registered by HostSettings, so a saved `soundOnlyOnDevice` key wins),
off in `standard` (the CLI). The decisions are pure, `SoundOnlyOnDevice` (Tests/checks/sound-only-on-device); `OutputMute`
carries them out through a seam.
- **When.** Muted while the switch, Send Audio, at least one connected device that plays the sound (`audioListeners`)
  and the pipeline capturing without a problem all hold, and Sill is not quitting (`wanted`). The coordinator's
  `lookAtOutputMute` asks from `showAudio` (every change of the sound's status and of the listeners' count), `adopt` (either
  switch) and `shutdownForExit` (Quit and the signals, after `shuttingDown`). The last listening device leaving, Send
  Audio or the switch off, and Quit let go at once (`immediate`); anything else (the capture restarting with the picture,
  a lock, a source switch) waits 3 s (`hold`) so a restart does not make the speakers blip.
- **What.** Only the default output device (kAudioHardwarePropertyDefaultOutputDevice), its own output mute
  (kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput, main element), AudioObjectHasProperty and
  AudioObjectIsPropertySettable checked first. One playing is muted and remembered as Sill's; one muted already is
  remembered as its user's and never touched, so Sill never unmutes a device its user muted; one with no settable mute
  (some HDMI and USB outputs) is said once a sound and keeps playing (no volume is ever touched). The default output
  changing (a listener on the system object): the old device back as it was, then the new one. The person unmuting the
  held device on this Mac (the mute key, Control Center; a listener on the held device's mute), during the hold too, makes
  it theirs: never muted again by this sound, and left as they set it at the end.
- **Crash safety.** Before every mute the record (the UIDs Sill holds muted, with their names) is written atomically and
  synced to ~/Library/Application Support/Sill/sound-mute.json; a record that cannot be written means no mute. It is
  rewritten as each device goes back, removed when empty. At Sill.app's start (the coordinator's creation, after the
  wait for another Sill) a record left behind is acted on (`atLaunch`): each device still muted is unmuted, each already
  playing dropped, each not connected kept for the next launch. An `exit` (Quit's and the signals' timeouts) runs
  `CoreAudioOutputMute.restoreFromRecord` from atexit; the hang watchdog (PrivacyWatchdog, rule 12, armed while dark, so
  every session in this fork) calls it before its `_exit(70)`, and the Sill it reopens reads the record again. A SIGKILL
  or a crash leaves the device muted until Sill's next launch (see below for getting the sound back by hand).
- **Only Sill.app mutes** (DarkenPolicy.darkensForReal: Sill.app's own executable, never `--synthetic`). Every other host,
  the bare SillMenuBar binary included, gets `DryOutputMute`: a pretend device ("this Mac’s output") whose mute is a
  variable and a record in memory, so no test host touches a Core Audio device or writes the record a launch reads; its
  lines say "(dry run): would …". The CLI's `--sound-only-on-device` (with `--synthetic` only) turns the dry run on.
- **Lines** in Sill.log, one each: `Sound only on the device: ‹device› muted while a device plays this Mac’s sound (it was
  playing).`, `… ‹device› plays again (‹why›).` (why: no connected device plays the sound, Send Audio is off, Play sound
  only on the device is off, Sill is quitting, the sound stopped, the default output changed to ‹device›, Sill ended last
  time while it held it muted), `… ‹device› was muted already; Sill leaves it as it is.`, `… ‹device› stays as you set it
  (‹why›); Sill didn’t mute it.`, `… ‹device› was unmuted on this Mac; Sill leaves it to you.`, `… ‹device› has no mute
  Sill can set; it keeps playing (its volume is not touched).`, `… couldn’t mute|unmute ‹device› (Core Audio error N) …`,
  `… ‹device› is not connected; Sill will unmute it at its next launch.`, `… couldn’t write its record (…), so nothing is
  muted; this Mac keeps playing.` Plus `Settings: sound only on the device on → off` when switched.

**What changed.** Added Sources/SillHost/SoundOnlyOnDevice.swift (pure), Sources/SillHost/OutputMute.swift (the seams and
the controller), Tests/checks/sound-only-on-device (README, module.txt, run.sh, main.swift, mutants.py). HostConfig:
`soundOnlyOnDevice` (init's last parameter, default off; `app` on; its `changes` line). StreamCoordinator: `outputMute`,
`lookAtOutputMute` and its three callers. PrivacyWatchdog: the restore before the end. Sill.app: HostSettings (key,
registration, read, save), SettingsPanes (the switch and the footnote), DebugHooks (`-SillSetAfter` key
`soundOnlyOnDevice`). The CLI: `--sound-only-on-device`. Checks: `away-quality` (Sill.app's defaults now differ in this
switch too). docs/LAYOUT.md, docs/BUILD-AND-RUN.md.

**Verified here.** `swift build -c release`; `Tests/checks/run-all.sh` (all pass); the new check (case by case, `atLaunch`,
3,000 random sessions with crashes against a pretend Mac: never a mute before the record names it, never an unmute of a
device its user muted, at every end and after every crash's launch each user-muted device muted and every other
settable device playing) and its mutants (35 of 35 caught; the random sessions found a real hole first: a device the person
unmuted and muted again during the hold was unmuted at its end, fixed by noticing the person's unmute before the hold).
Nothing here called Core Audio: no Sill.app, host or test host was run, and no device of this Mac was muted.

**Only live** (Sill.app built from this branch, the phone paired):
1. Connect the phone, play sound on the Mac (Music, a video): Sill.log says `Audio: capturing the whole Mac's sound`,
   then `Sound only on the device: MacBook Pro Speakers muted while a device plays this Mac’s sound (it was playing).`;
   the Mac's speakers are silent, its menu bar's sound icon shows muted. Whether the phone then hears the sound is the
   open question: ScreenCaptureKit captures before the output device (Screen Sharing relies on it), so `aud.sent` should
   keep counting with the device muted; watch the stats line and the phone. If `aud.sent` falls to 0 once muted, the
   design does not hold for ScreenCaptureKit on this macOS: turn the switch off and say so.
2. Disconnect: at once `… MacBook Pro Speakers plays again (no connected device plays the sound).`
3. Switch the output (Control Center › Sound, or plug in headphones) while streaming: `… plays again (the default output
   changed to ‹new›).` then `… ‹new› muted …`; an HDMI monitor's output may say it has no mute Sill can set and keep
   playing.
4. Press the mute key while Sill holds the speakers muted (unmutes them): `… was unmuted on this Mac; Sill leaves it to
   you.`; they play, and stay as you leave them after the session.
5. Mute the speakers yourself before connecting: `… was muted already; Sill leaves it as it is.`, and after the session
   they are still muted.
6. Quit Sill.app while streaming: `… plays again (Sill is quitting).` Force-quit it (`kill -9`) while streaming: the
   speakers stay muted until Sill.app's next launch, whose first lines say `… plays again (Sill ended last time while it
   held it muted).`
7. Turn Play sound only on the device off in Settings › Streaming while streaming: `Settings: sound only on the device on
   → off`, then `… plays again (Play sound only on the device is off).`

**Getting the sound back by hand.** The mute key or Control Center › Sound unmutes the device as usual; or
`osascript -e 'set volume without output muted'` (the default output device's mute). Sill's record: `cat ~/Library/Application\
Support/Sill/sound-mute.json`; `rm` it so no later launch acts on it. To stop the feature: Settings › Streaming, Play
sound only on the device off, or `defaults write com.tosshub.sill.mac soundOnlyOnDevice -bool false`.

**Uncertain.** That ScreenCaptureKit keeps capturing while the output device is muted (Screen Sharing's design says yes;
not observed here). The main element alone: a device with only per-channel mutes counts as having no settable mute and
keeps playing. A Bluetooth headset that disconnects while muted is kept in the record and unmuted at the next launch it is
connected at; one that macOS forgets keeps its mute in macOS's own state until the person unmutes it. A person who unmutes
and mutes the held device again between two of Sill's looks (both listener calls coalesced) is not noticed, and Sill
unmutes it at the end.

## The Mac's own screen in landscape

Yoonseok, 2026-12-13: "when no monitor is connected, for the landscape mode, don't use the virtual desktop". His choice:
with no external monitor on the iPhone and the phone held sideways, the Mac's own main display streams as it is (no
Virtual Desktop made, the Mac's screen not darkened, its resolution and arrangement untouched). Upright without a monitor
stays as it was (Virtual Desktop at the phone's size, blanked); with a monitor nothing changes (Virtual Desktop at the
monitor's size, blanked).

**Design, as built.** The device says it; the Mac decides.
- **The device** (`MacScreen.asks`, Sources/StreamProtocol/MacScreen.swift): an iPhone whose picture's space is wider than
  tall (the viewport's `room`, else its panel) with no external display taking the picture (`ExternalPicture.takesPicture`)
  asks for the Mac's own screen; an iPad never does (the request named the phone; one line to change). It says so in its
  hello (`Hello.macScreen`, from its window scene's bounds as it connects, `StreamClient.macScreenNow`) and in every
  viewport (`Viewport.macScreen`, `StreamClient.sendViewport`, read from the pane's space before an external display's
  replaces it). A turn re-sends the viewport (the panel changes, 0.25 s after it settles), and a monitor attached or
  gone re-sends it (`ExternalPicture.settle` → `resendPaneViewport`), so both carry the word. Both fields are optional:
  an older host skips them, a host takes nil as false (docs/COMPATIBILITY.md). No kind, no new case.
- **The Mac** (`MacScreenChoice`, Sources/SillHost/MacScreenChoice.swift, pure): each connected device's word
  (`macScreenAsks`: from the hello, which StreamServer hands on through `onClientArriving` just before
  `onClientConnected`, so it is known before the session counts for the darkening; then from each viewport). Only while
  Blank Mac screen is on (BlankMacScreen.on); off, nothing here changes anything.
  - The Virtual Desktop is wanted (`virtualDesktopWanted`) unless every connected device asks for the Mac's own screen
    (one upright phone, one with a monitor, an iPad or an older device brings it back; no device: wanted, so the grace
    counts as before).
  - The stop (`stop`): wanted, BlankMacScreen.firstStop's choice (the Virtual Desktop's stop when none is chosen and it
    is listed); not wanted, the main display (the choice cleared) while the Virtual Desktop's stop is chosen. Asked at the
    Desktop's pick (kind 1, which replaces the bare `firstStop` call) and at every change of a device's word
    (`followMacScreen`: a viewport, a device gone). To the Virtual Desktop: chosen, then the Desktop picked again, which
    makes it at the asking device's size (as the switch turned on from a device does). To the main display: the choice
    cleared, so the catalog's change restarts the Desktop on it (`followDesktopDisplay`).
  - The Virtual Desktop no device wants goes now, not after its grace: VirtualDesktopLife's `Seen.wanted` false gives
    `.remove(.macScreen)`, still spaced (3 s after its make, 10 changes a minute) and never while shown or locked. The
    removal is the usual one (`takeVirtualDesktopAway`): the main display back (`endBlank`, 0.5 s for AppKit), the
    windows to their homes, the display removed. A made Virtual Desktop no longer wanted is never arranged
    (`lookAtBlankScreen`'s begin waits for `macScreenWantsVirtualDesktop`).
  - The darkening (`darkens`, `counts`): a session whose device asks is DarkenPolicy's new `plain` session (counted among
    the sessions, never darkening). While only plain sessions are connected the black is down at once, no wait or hold:
    a turn sideways, an upright device leaving one sideways behind, a sideways device connecting during the wait after
    the last one (line `Privacy: every device connected asks for this Mac’s own screen; this Mac’s screen is lit
    again.`). A turn upright raises it at once (rule 5's raise, as at a connect). The last device leaving still waits as
    before.
  - The order in a viewport: the word, the darkening, the stop, then the Virtual Desktop's follow of the turn in place
    (which then finds it no longer shown, so it does not resize the Virtual Desktop to the sideways shape first).
- **A turn mid-session.** Sideways → upright: the darkening up at once (the phone briefly sees the built-in screen's
  frozen picture under it), the Virtual Desktop made (about 0.4 s, then listed by ScreenCaptureKit) and the Desktop
  restarted on it, then the windows moved onto it and the displays shifted (a display reconfiguration). Upright →
  sideways: the Desktop restarts on the built-in screen at once and the darkening lifts, but the windows are still on the
  Virtual Desktop until it goes (the phone sees the bare desktop for that moment), then the main display back, 0.5 s, the
  windows home and the display removed (another reconfiguration). Each way is about 1 to 2 s of picture change plus
  macOS's own reconfiguration blink; a turn within 3 s of the last make or removal waits for the spacing (the Desktop
  shows the main display meanwhile). If that proves too costly: hold the switch on the Mac until the word has been steady
  1 s (as the in-place follow does for a turn), so a quick look sideways changes nothing.

**What changed.** Added Sources/StreamProtocol/MacScreen.swift and Sources/SillHost/MacScreenChoice.swift (pure),
Tests/checks/mac-screen (README, module.txt, run.sh, main.swift, mutants.py). Viewport and Hello: `macScreen`.
StreamServer: `onClientArriving`. StreamCoordinator: "The Mac's own screen" section (`macScreenWantsVirtualDesktop`,
`followMacScreen`), `macScreenAsks` (hello, viewport, departure), the kind 1 stop, `darkenSessions` through
`MacScreenChoice.counts`, `virtualDesktopSeen`'s `wanted`, the arrangement's guard. VirtualDesktopLife: `Seen.wanted`,
`Why.macScreen`. DarkenPolicy: `plain` sessions and their lift; PrivacyScreen passes them. iOS: StreamClient (the hello's
word, `macScreenSaid`), StreamClient+Viewport (each viewport's word, its console line), ExternalDisplay
(`takesPicture`). Checks: `blank-screen`'s text pin of the first stop, `virtual-desktop`'s random sessions know the new
reason. docs/LAYOUT.md, docs/COMPATIBILITY.md.

**Only live, on Yoonseok's Mac with the phone** (Sill.app and the iPhone app built from this branch):
1. Connect the phone held sideways, no monitor: Sill.log `Mac screen: ‹phone› asks for this Mac's own screen (held
   sideways, no external display).`, then `Desktop: this Mac's own screen first as it is (no Virtual Desktop, not
   darkened), asked by ‹phone›.`; no `Privacy: this Mac’s screen is dark…`, no Virtual Desktop made line, no `Blank Mac
   screen:` line; the MacBook's screen stays lit at its own resolution and the phone shows it. Phone console (Debug):
   `hello: sent … the Mac's own screen: asked`, `mac screen: asking for the Mac's own screen (an iPhone held sideways, no
   external display).`
2. Turn the phone upright: `Mac screen: ‹phone› asks for the Virtual Desktop.`, `Privacy: this Mac’s screen is dark while
   a device is connected (1 display).`, `Desktop: Virtual Desktop (Blank Mac screen), asked by ‹phone›.`, the Virtual
   Desktop's made line at the phone's upright size, `Blank Mac screen: the Virtual Desktop is the main display now …`.
   Phone: `mac screen: asking for the Virtual Desktop (upright, or not an iPhone).`
3. Turn it sideways again: `Mac screen: ‹phone› asks for this Mac's own screen …`, `Privacy: every device connected asks
   for this Mac’s own screen; this Mac’s screen is lit again.`, `Desktop: this Mac's own screen as it is …`, then `Blank
   Mac screen: ‹built-in› is the main display again (the Virtual Desktop goes).` and `Virtual Desktop: every device asks
   for this Mac's own screen; moved N windows to ‹built-in› and removed it.`; every window back where it was.
4. Attach the monitor to the phone (either way up): `Mac screen: ‹phone› asks for the Virtual Desktop.` and step 2's lines,
   the Virtual Desktop at the monitor's size. Phone: `mac screen: asking for the Virtual Desktop (an external display shows
   the picture).` Detach it while sideways: step 3's lines.
5. Connect upright, then disconnect and reconnect sideways within 30 s: the reconnect goes to the main display
   (`Desktop: this Mac's own screen first …`), and the Virtual Desktop goes.

**Verified here.** `swift build -c release`; the iOS app's Release build for a generic device; the pure checks
(`Tests/checks/run-all.sh`); `mac-screen`'s mutants. No host, Sill.app, virtual display or display configuration was run
on this Mac.

**Uncertain.** iPad excluded by choice (the request named the phone). The hello's word is read from the app's window scene
on the main thread; a connection made off it says nothing and the first viewport says (the darkening may rise a moment
at such a connect). Switching Blank Mac screen (the Virtual Desktop or darkening) on or off in Settings while a sideways
phone streams does not re-count the darkening until the next word or connect. Several devices: the one stream follows
the rule above (any device that does not ask brings the Virtual Desktop for all).

**Later the same day: darkened after all, and the mouse on the whole phone.** Yoonseok, after trying the Mac's own screen:
"the mac should not show the desktop due to the security since I'm not at the mac". `MacScreenChoice.darkens` is now
always true: the Mac's own screen is darkened as every session's, and the device still sees the desktop, since the
display capture leaves Sill's own windows out (the black among them). DarkenPolicy's `plain` sessions stay, counted as
none; the lines above that say "not darkened" and "lit again" describe the first build only.

The mouse through AssistiveTouch while the picture is on an external display (TrackpadView): AssistiveTouch's pointer
cannot be held to the dotted box, nor hidden or moved by an app, so the whole phone window, inset 16 pt for the rounded
corners, maps onto the desktop (`mouseMoved`), and a press anywhere in the window, the bar's buttons too, is the Mac's
(`WindowMouseClicks`, which every other recognizer waits on; it fails at once for a finger). AssistiveTouch hands a
press on as a finger's touch (`.direct`, no buttons), told apart by landing within 2 pt of the last live hover's place;
the hover that a press ends may carry a bogus place, which made every second click a finger's (683 pt off), so only
`.began`/`.changed` hovers and a drag's moves set it. The finger trackpad is unchanged.

## Code review fixes (2026-12-14)

A code review of the branch (Mac and devices, `2392d06a..572e451e`) found seven bugs and stale comments; six fixed, one kept by choice:
- **Muted everywhere: kept on purpose.** The review flagged that a device's own Play Sound off leaves the Mac muted, so
  no sound plays anywhere. A fix that let the Mac play again was made and taken back the same day (Yoonseok: "I don't want
  anyone to notice when I'm using it remotely"): the Mac stays silent while a device is sent the sound, whatever its own
  switch says. The device's footer says so ("…stays silent too").
- **A failed mute never tried again.** `saidCannot` was cleared only by a release that ran, and an idle `again()` ran none:
  it now calls `State.idle()`.
- **A crash's leftover taken as the person's mute.** A device the record named but launch could not reach, seen again still
  muted, is Sill's mute: held as Sill's while the sound plays, unmuted at once otherwise; seen playing, it leaves the record.
  `again()` looks while leftovers wait.
- **The hang watchdog** opens Sill again before it touches Core Audio, so a HAL hang cannot keep Sill closed.
- **The mouse on the on-screen trackpad** catches the cursor up (`catchUp`) before its press, as a finger's click does.
- **A press whose end never came** no longer leaves the Mac's button down: the press is held strongly, `mouseLost` lets go
  (a reset of `WindowMouseClicks` in the middle, the pad leaving its window, a new press over an ended one), and a landing
  is decided afresh, so a stale id at a reused address is never taken for the mouse.
- **Apple Pencil hover** (M2 iPads on) never moves the Mac's pointer: the window's hover takes direct and pointer touches only.
- Comments that still said the Mac's own screen is not darkened now say it is; DarkenPolicy's `plain` count stays, 0 today.
- **The Mac's speakers at its lock screen.** A lock stops the capture ("Audio stopped: this Mac is locked"), and `wanted`
  needed the capture, so 3 s after ⌃⌘Q at the Mac its speakers played again at the lock screen (Sill.log, 08:33–08:34).
  Yoonseok: the lock screen is good, the sound coming back to the Mac is not. `wanted` no longer needs the capture: the
  Mac stays muted while a device is sent the sound, and, once none is, while the Mac stays locked (or off console) with a
  device Sill muted held, so its sound comes back only at an unlock. `lockChanged` looks at each lock and unlock.
- **Locked when the device leaves.** Yoonseok: "when disconnecting or switching to other app on iphone, the desktop should
  stay not logged on". `HostConfig.app.lockAfterSession` is on in this fork (a saved key wins): the last device leaving
  starts the lock's wait (30 s, Wait before locking), the black holds until the lock screen is up (DarkenPolicy rule 6),
  and a key or click at the Mac in the wait locks at once.

## Every mouse button to the Mac (2026-12-14)

Yoonseok: "can we pass all mouse buttons natively?", so the Mac's own remapper (his Mousesmith, a session-level CGEventTap
on buttons 1–5, which skips only its own synthetic events) gives them their meaning, back and forward swapped and the
forward button's hold-and-move gestures included. Logged on yPhone: AssistiveTouch hands a mouse's other buttons on as a
pointer's touch (`.indirectPointer`) whose event's `buttonMask` names the button, 4 (`.button(3)`) the wheel's click, 8
back, 16 forward, 32 (button 6) the MX Master 3S's thumb button, with an MX Master 3S over Bolt and an MX Master 2S over
Bluetooth alike; an ordinary click is a finger's touch, mask 0. Its SmartShift button reports nothing (the mouse keeps it
for the wheel's mode). Before this, each was taken as the mouse and sent as a left click.
- The wire: `InputEvent.button(number, down:, x:, y:)`, any number a mouse reports (3…32, `MouseButtons.numbers`), and
  `WindowList.buttons` (1, `MouseButtons.generation`); a device sends it only to a host that says it takes it
  (`StreamClient.sendInput`). Sill names no button: it passes each by number, and whatever runs on the Mac gives it its
  meaning (Yoonseok: "SILL doesn't need to know mousesmith. just pass to the mac"). Any number held at once, on both sides
  (Yoonseok: "remove the limit, make it transparent"): the phone sends each button the event names as it goes down and up,
  on a touch of its own or on a left or right press (`TrackpadView.otherPress`, `otherSet`); the Mac keeps each button's
  own state (`InputInjector.others`), a move while any is held dragging with the lowest. Kept: an up goes only for a
  button that is down when the input has nowhere to land or its device is revoked, everything held comes up when a device
  leaves revoked or the host quits, and nothing goes to a Mac that does not say it takes them. A first version with a case per button
  (middle, back, forward, 6) was replaced the same day, before any build left this Mac.
- The Mac (InputInjector's `otherButton`): otherMouseDown/Up with the button's number, a move while one is held otherMouseDragged; one at
  a time; under the same rules as left and right (DroppedInput, RevokedInput, `releaseAll`), so none is left down.
- The phone (TrackpadView's `otherPress`): the button at the pointer, its travel while held, its up at the end or when lost.
- Out of reach: the SmartShift button, the thumb wheel and the wheel mode (HID++ to the mouse, which is paired with the
  phone; the thumb button turned out to reach the phone as button 6), and a mouse with AssistiveTouch off (Yoonseok: leave it out; he uses AssistiveTouch for the trackpad too).

## The mouse as it is (2026-12-14)

Yoonseok, 2026-12-14: "don't ever capture, interpret and act on it, rather just send them all to mac without doing
anything on the ipad if it is mouse event". GameController reports a mouse before iOS makes a pointer or touches of it
(GCMouse), so the device sends what it reports and the Mac does the rest.

- **The wire.** `InputEvent.mouseMove(dx:dy:)` (the mouse's travel, x right, y up), `.mouseButton(n, down:)` (1 left, 2
  right, 3 the wheel's click, 4 and up the rest; pressed where the Mac's pointer is), `.mouseWheel(dx:dy:)` (lines, up
  positive). Only to a host whose window list says `buttons` 2 (`MouseButtons.rawGeneration`).
- **The Mac** (Sources/SillHost/RawMouse.swift, pure; InputInjector's `rawMove`, `rawButton`, `rawWheel`): its pointer
  moves by the travel from where it is, sped up for a quick one (`RawMouse.travel`; `rawMouseGain` in Sill's defaults,
  1.0), held to the streamed rectangle, a drag while a button is down; buttons 1 and 2 as the pointer's, 3 and up as
  `otherButton`; the wheel as a line wheel event, turned around while the Mac scrolls naturally. The safety rules know
  the new buttons (DroppedInput, RevokedInput).
- **The device** (iOSClient/RawMouse.swift): on while a GCMouse is connected and the Mac takes it. An iPad asks for the
  pointer lock (PointerLock) and every pointer touch, hover and wheel event is left alone (TrackpadView, InputOverlay).
  **Not yet tried on the iPad.**
- **An iPhone cannot pass the whole mouse** (yPhone, iOS 27.2, an MX Master 3S on Bolt, logged with a catch-all on every
  control and the buttons' state read twice a second): with AssistiveTouch off GameController connects the mouse and
  delivers nothing; with it on, its travel and its right, back and forward buttons, never the left button, the wheel
  or its click, and it has no control for the thumb button. So on an iPhone (`RawMouse.movesOnly`) the travel is
  GCMouse's and every button and the wheel are AssistiveTouch's, each from one source so none goes twice: a tap is read
  only as "button N down or up" and sent as `.mouseButton` (where it landed is ignored), and the wheel is a pan that
  takes scroll events on the whole window (`handleMouseWheel`, `Sill.wheelPointsPerLine`, 10) sent as `.mouseWheel`.
  The left tap is still told from a finger by landing on AssistiveTouch's pointer (`isMouse`): iOS gives no better.
  Yoonseok on yPhone: "all button seems working", then the wheel "scrolls ok for me".

## Backlog

- **The Virtual Desktop never becomes the main display (error 1006).** Every session since 2026-12-13 09:00 (69 in
  Sill.log by 2026-12-14 10:00, not one success): `configureOrigins`' arrangement is refused with kCGErrorNotImplemented,
  first as `.forAppOnly`, then as `.forSession` (2392d06a). So the built-in screen stays main under the black: the menu
  bar, the Dock and every window opened after the session's start land there, unseen. Next: log which display and which
  call refuses; try other ways to make it main (`.permanently` only with Yoonseok's OK: a crash could leave the saved
  arrangement changed); and, whatever macOS says, move a window that appears on a blacked-out screen onto the Virtual
  Desktop as it appears. With that, Extended Display on the iPad (Yoonseok, 2026-12-14: the monitor on the Virtual
  Desktop, the iPad a second screen below it by default, movable in Settings, one pointer across both) can use a second
  virtual display sized to the iPad; the probe G0 (docs/steps/2026-11-18-privacy-darken.md, step 1) found windows under
  the black keep drawing, so the built-in screen is the other choice.
- **The iPad Pro 2018 feels slower than the iPhone 15 Pro (2026-12-14).** Its app is the optimized Release build
  (`-O -whole-module-optimization`). Sill.log: on the Dell at 3840×2160 the Mac's hardware encoder took about 50 ms a
  frame (about 20 fps of 45 to 57 captured) through the iPad's sessions; the iPhone's at the same size took 29 ms at
  times (about 30 fps) and 50 ms at others, so the encoder at 4K is the first limit. Why it takes 50 ms rather than 29
  is not known (a YouTube video playing on the Mac uses the same media hardware: a guess). On the iPad's own screen
  (2700×1780, 120 Hz, 30 Mbps) the round trip rose from about 10 ms to 300 to 970 ms with frames late: its Wi-Fi.
- **The sound breaks on the iPad while its Bluetooth mouse moves (2026-12-14).** Not yet tied: the log shows round-trip
  spikes and the sound 22 to 185 ms behind, not matched to the moves. Likely: Wi-Fi and Bluetooth share the iPad's
  radio. Test: still for 15 s, moving for 15 s, and the client lines matched to them; if it is the radio, the MX Master
  3S's Bolt receiver on a USB-C adapter avoids Bluetooth.

## Mirror trial (2026-12-14)

Yoonseok, 2026-12-14, about macOS's High Performance screen sharing: "it somehow seems to replace the current desktop
with it and place all app on it. it this can be implemented here, then the extended display scenario for the iPad seems
clearer", then "build the trial switch now". A switch for Sill.app only, off by default:
`defaults write com.tosshub.sill.mac blankByMirror -bool true` (read at each begin; `-bool false` or `defaults delete`
turns it off).

- **On** (`beginMirror`, in place of the windows' move and `configureOrigins`, which macOS refuses with 1006, see
  Backlog): every real screen is made a mirror of the Virtual Desktop (CGConfigureDisplayMirrorOfDisplay, `.forSession`),
  so macOS has one desktop and the Virtual Desktop is it; then each real screen's colour table is set black
  (CGSetDisplayTransferByFormula, all zero), again every second (`blackMirrors`), so its panel shows black and the
  picture captured is untouched. macOS refusing the mirror: one line, and the old arrangement goes on.
- **The end** (`endMirror`, first in `endBlank`): the colour tables back (CGDisplayRestoreColorSyncSettings), the mirrors
  undone. A crash or a kill: the Virtual Desktop goes with the process, so the mirror ends, and macOS puts the colour
  tables back as the process ends.
- **To find out live**: whether macOS takes the mirror; whether the main display is the Virtual Desktop then; whether new
  windows open on it; whether the panel stays black (Night Shift, True Tone, a display change); whether the sound still
  plays (it is built on a real screen, `WindowCatalog.audioDisplay`, which is a mirror now); what the black windows of
  the darkening do over a mirrored screen; the lock screen, which the black panel hides from a person at the Mac.
- Not built: the lock screen shown at the Mac while no device is connected; Extended Display's second virtual display.

### Error 1006 found, and the trial's first live session (2026-12-14, 13:10)

- **The cause of 1006**: `CGConfigureDisplayFadeEffect` in the change. The same no-op change (the main display's origin
  where it is) completes with 0 without that call and with 1006 with it, in a bare tool and in Sill alike. Ruled out
  first, each by a test: the thread, a registered reconfiguration callback, owning the virtual display, the hardened
  runtime, the signing identity, the bundle and its id. The call is gone (`DisplayArrange.ask`); every display change is
  `DisplayArrange`'s now (origins, mirror, unmirror), with a helper process (`Sill --display-change ‹spec›`) as a second
  try, built while the owner of the virtual display was the suspect and kept.
- **So the Backlog's 1006 item is solved in the code**: with the trial's switch off, `configureOrigins` should make the
  Virtual Desktop main again. Not yet seen live with the switch off.
- **The trial, live** (iPhone, 13:10:02): "the mirror was made by Sill itself", display 1 mirrors 122, the main display
  is the Virtual Desktop at 0,0, the built-in's colour table reads all zero and the Virtual Desktop's untouched, the
  picture and the sound go on (30 fps, sound captured and sent). Not yet checked by a person: the panel black to the
  eye, a new window's place, the end of the session (unmirror, colours back), a lock, an attached real monitor.

## One device at a time (2026-12-14)

Yoonseok: "allow only one connection. latest connection disconnect the existing one". At a device's first hello
(`StreamServer.took`) every other session gets a goodbye "replaced" and is closed, as a removed one is (revoked first).
Not its own other connection (the same key: a move between Wi-Fi, the cable and the remote door; `Goodbye.replaces`).
The goodbye carries the words and `reconnect: false` (`Goodbye.replacedBy`), since no device knows the reason by name
(GoodbyePolicy's notice): a device that reconnected would take the Mac back, and the two would go on for good. No
switch: this fork's rule. Checked in Tests/checks/goodbye; not yet tried with two devices.

## Thumb keyboard (2026-12-14)

Yoonseok: "i want the soft keyboard on th iphone/ipad side to be split into two and transparent so the screen content
can be seen", "quarter cicle each and thum friendly", "I want the keys rather to have the same size. for examle the
outer layer may have more keys than other", then a marked-up drawing of the key map and "on press show two more keys
and the user can swing to the target and release", "the pop up kor/eng and caps should appear right next to the shift
so teh finger move is minimized".

- iOSClient/ThumbKeyboard.swift: a view on the app's window, above the picture; only its keys take touches. A fan at
  each bottom corner: the corner key (space, return), then rings of 3, 5, 7 and 9 keys, each key the same size (44 × 56
  pt at the default reach of 280; smaller where the screen is narrow). On an iPhone in landscape the fan on the Dynamic
  Island's side starts past it.
- The map: left, edge to middle: `esc ` Q W E R T - =`, `shift tab A S D F G`, `Z X C V B`, `ctrl opt cmd`; right,
  middle to edge: `Y U I O P [ ] \ 123`, `H J K L ; ' delete`, `N M , . /`, `cmd opt shift`. 123: digits, arrows,
  forward delete, home, end, page up and down, F1 to F10.
- Keys are Mac keys (`InputEvent.key` through `KeyChord`, sent as the key row's): down at the touch, up at its end, so
  the Mac repeats a held key. A modifier held while another key goes down is a chord; tapped alone it latches for one
  key, a second tap locks it, a third lets go.
- The left shift, held: the next key of its ring shows 한/영 and the key outside it caps; the one under the thumb at
  the release counts. 한/영 sends Control-Space (this Mac's "Select the previous input source"). Caps is the keyboard's
  own: shift with every letter (a posted Caps Lock key does not surely turn the Mac's on).
- The switch: Settings, "Thumb Keyboard" (`Sill.thumbKeyboard`, off by default); the Keyboard button then shows this
  keyboard and iOS's stays down. `Sill.thumbKeyboardReach` and `Sill.thumbKeyboardOpacity` have no controls yet.
- Not done: the Keyboard button is not lit while it shows; the mouse's clicks on a key; VoiceOver; a check.

## Touch mode in the bar (2026-12-14)

Yoonseok: "i need to access the touchmode(direct touch / trackpad) often, so make it appear right next the font control
on the control bar on the top". A button before Aa in the landscape bar (StreamScreen's `TopBar`) and the two portrait
bars (PortraitStreamScreen's `windowBar`, `phoneRow1`, in one of its two empty slots): it shows the mode now ("Touch",
"Trackpad") and a tap changes it, through the Settings panel's own key (`TouchMode.defaultsKey`). While an external
display is attached the picture is a trackpad whatever it says (StreamScreen's `touchMode`).


### Thumb keyboard: iPad only (2026-12-14)

The user: "apply this keyboard only to ipad". `ThumbKeyboard.offered` is true on an iPad alone; `on` needs it, and
the Settings row shows only there. An iPhone keeps Apple's keyboard. Compiled, not yet tried on a device.

Later the same day: on an iPad the thumb keyboard is on unless turned off (`ThumbKeyboard.on`, the Settings row's default), so the Keyboard button shows it with no visit to Settings.

The fans moved in from the corners (the user's red arcs on an iPad screenshot: "they don't have to be at the corner"): each fan's corner is `ThumbKeyboard.inset` (88 pt, `Sill.thumbKeyboardInset`) in along both edges. The user also wrote "return" and "space" on the right fan; what they mean is asked, not yet answered.

Aa left the three bars (the user: "I don't need the font control there"); the text scale keeps whatever it was, with no control for it in this fork now.

Three rows of seven (the user, 2026-12-14: "let three lines have the same number of keys and rearrange them … the return
key needs to be changed to 'space' and place the return key at the right end of 3rd line from the fan tip"): the rings
are 1, 3, 7, 7, 7; every row key is one size, so the inner row spans 160°, the home row 115°, the outer 89°, each centred
on the diagonal (`ThumbLayout.span`), and the inset is 100 pt so the inner row fits. Left: `Z X C V B - =` / `⇧ ⇥ A S D F G`
/ ``esc ` Q W E R T``. Right: `N M , . / \ ⌫` / `H J K L ; ' ⏎` / `Y U I O P [ ]`; both corner keys are space; the right
modifiers are `⌘ ⇧ 123` (123 took ⌥'s place, my choice). "3rd line from the fan tip" is read as the home row.

Letters centred (the user: "have the alphabets cntered"): each row is one other key, its five letters, one other key. Left: `- Z X C V B =` / `⇧ A S D F G ⇥` / ``esc Q W E R T ` ``. Right: `\ N M , . / ⌫` / `' H J K L ; ⏎` / `[ Y U I O P ]`. The held shift's 한/영 now shows on the A key's place (it goes by position).

Corrected (the user: "meaning for example the top left row should be esc ` Q W E R T"): "centred" meant the letters toward the screen's middle, the other keys at the outer ends. Left: `- = Z X C V B` / `⇧ ⇥ A S D F G` / ``esc ` Q W E R T``. Right: `N M , . / \ ⌫` / `H J K L ; ' ⏎` / `Y U I O P [ ]`.

The keys are a little opaque (a dark backing of 0.35 under the 0.10 white face, `Sill.thumbKeyboardOpacity`) and the labels bold (the user, 2026-12-14).
