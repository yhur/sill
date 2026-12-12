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
