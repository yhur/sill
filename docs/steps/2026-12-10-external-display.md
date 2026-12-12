**The picture full screen on an external display, iPad and iPhone (2026-12-10, branch `external-display` from main at 7327a7a).**
An iPhone, and an iPad that cannot extend to an external display (no M-series chip, such as the 2018 iPad Pro, or
Stage Manager off), mirrors its own screen there, letterboxed to the device's shape. iOS lets an app replace that
mirror with a scene of its own (`.windowExternalDisplayNonInteractive`); Sill now takes it for the picture.
- What: `iOSClient/ExternalDisplay.swift` (new; four pbxproj entries, IDs …AE0D and …FE0D). `ExternalPicture`
  keeps the display's scene and moves the session's one display view (video layer and pointer sprite) into the
  display's window, full screen; `PictureHolderView`, which `StreamView` now hosts, shows the picture's outline on
  the device meanwhile, the rect touches, Pencil and the iPad's pointer map into. `SillAppDelegate` names the
  scene's delegate for that role; every other scene gets a plain configuration, which SwiftUI fills in.
- The scene manifest: iOS offers the role only to an app whose Info.plist lists it, and Xcode's generated manifest
  (`INFOPLIST_KEY_UIApplicationSceneManifest_Generation`) listed none, so the display only mirrored. Info.plist and
  Info-Debug.plist now carry `UIApplicationSceneManifest` (multiple scenes, and the role with
  `$(PRODUCT_MODULE_NAME).ExternalDisplaySceneDelegate`); the generation is off in both configurations.
- iOS 27: the Info.plist's role is no longer enough. An app gets the display's scene only after registering a scene
  accessory (`UISceneAccessory.externalNonInteractive(sceneConfiguration:)`, `registerSceneAccessory(_:)` on a view
  controller of its main interface); without one an iPhone 15 Pro on iOS 27.2.1 mirrored, Sill's controls and all.
  `ExternalPicture.watchScenes` (from `SillAppDelegate`'s launch) registers one on each of Sill's windows' root view
  controller as its scene first becomes active; iOS 26 and earlier skip it and connect the scene by themselves.
- Launch crash avoided: returning `connectingSceneSession.configuration` for the other roles made SwiftUI's
  `AppSceneDelegate` wrap itself (`responds(to:)` recursed until the stack overflowed at launch). The other roles get
  `UISceneConfiguration(name: nil, sessionRole:)`.
- The display's mode: iOS drove a Samsung monitor at 2560×1440 while its preferred mode was 1920×1080, and the
  monitor letterboxed the signal itself. `useNativeMode` asks for the preferred mode as the display connects
  (`Sill.externalDisplayKeepMode` keeps iOS's choice).
- The Mac: no change. While the display shows the picture, `StreamClient.sendViewport` sends the display's
  viewport instead of the pane's (its bounds held to 1920 points on the long side by default, its shape, its
  refresh, a screen that is not an iPhone's), so a window or the Virtual Desktop (Resolution: Match the device) fills
  it with no bars; the pane's last viewport (`paneViewport`) goes again when the display goes (`resendPaneViewport`).
  The Mac's own screen is fit, so a 16:10 Mac on a 16:9 display keeps bars at the sides.
- Scene checks: every `displayView.window?.windowScene` (picture in front, Picture in Picture, recording, previews)
  asks `pictureScene`, the device's scene while the view is on the display. `screenFacts` and `screenMaximumFPS`
  skip the display's scene.
- The device as the display's controller: while the picture is on the display, StreamScreen and PortraitStreamScreen
  treat Touch Mode as Trackpad whatever it is set to (`touchMode`, from `ExternalPicture.active`): the outline is a
  trackpad, and the pointer sprite shows in every layout (`TouchMode.showsPointer`), landscape included. A finger on the
  outline as Direct Touch was hard to aim, a small copy of a large display. The outline's line says so.
  Meanwhile the Mac's pointer reports (kind 26) are not followed (`StreamClient.pictureOnExternalDisplay`, set by
  `settle`): followed, they re-seeded the pad's cursor from a position that came back off, so it jumped and clicked
  and dragged beside where it showed. Why they come back off with the display is not known yet (the Mac's side).
  And a drag is a laptop trackpad's (`ThumbDrag`, `TrackpadSurface.thumbDragOnly`), not a hold: a thumb rests, a
  second finger lands at least 0.1 s later, and as one has moved 6 pt the stroke is judged (`ThumbDrag.isScroll`): the
  two moving together (the thumb at least half as far as the finger, within about 45° of its way) stay a two-finger
  scroll; else, a thumb at most rolling under a moving finger, the button goes down and the finger drags, the thumb no
  longer looked at until its lift lets go (the finger alone may lift and land again). Deciding by the landing's timing
  alone (0.15 s) took scrolls for drags, since fingers seldom land together. While the drag holds, the pad's pan may not begin
  (`gestureRecognizerShouldBegin`): beginning, it took the touches from the view, which saw them cancelled as a lift,
  so the drag let go a few points in and the pan scrolled the rest.
- The pointer on the display is the Mac's own, drawn into the picture: Sill for Mac's `cursorInPicture` (this fork's,
  `defaults write me.saffer.sill.mac cursorInPicture -bool true`, read at each capture start), and the device draws
  no arrow while the picture is there (`StreamClient.renderPointer`). Whatever moves the pointer shows: the pad, a
  mouse, the Mac's own trackpad. Without that setting the display shows no pointer at all.
- Tried and taken out: a mouse paired with the iPhone, AssistiveTouch off, through GameController (`GCMouse`). On an
  iPhone 15 Pro, iOS 27.2.1, GameController listed the mouse (2 or 3 `GCMouse` objects) but sent no motion, button
  or wheel event while it moved; the iPhone gives a mouse's input to AssistiveTouch alone. The phone as trackpad is
  the way (Yoonseok, 2026-12-12: "I can use my iphone as the trackpad").
  A hold alone used to press the button, so a finger resting a moment before it moved dragged the Dock's icons and
  opened apps. A quick two-finger tap is still a right click.
- Settings, by UserDefaults only for now: `Sill.externalDisplayOff` (Bool) mirrors again; `Sill.externalDisplayMaxSide`
  (Int, 800…4096, default 1920) the long side the Mac is asked for, which the Mac makes at 2×.
- Not here: a mouse that drives the Mac's pointer on the display (GameController's `GCMouse`, tried on the
  `ipad-external-display` branch of the first clone, left out); a switch in the Settings panel.
- Verified on a 2018 iPad Pro (iPadOS 26.7.3) with the released Sill for Mac, on the first clone's branch, which had
  this and the mouse: the display's scene connects, the picture leaves the iPad for the display, and the Virtual
  Desktop fills a 16:9 display. Not yet on this branch as it stands, and never on an iPhone (its portrait layouts
  with the picture away are untested). A Debug build crashed opening Settings during a stream (stack overflow
  building `HostSettingsPanel.withDisconnect` at -Onone, no recursion); the Release build did not. Not looked into.
