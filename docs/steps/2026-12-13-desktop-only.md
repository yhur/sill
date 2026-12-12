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
