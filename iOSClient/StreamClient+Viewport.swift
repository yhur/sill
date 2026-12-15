import Foundation
import ObjectiveC
import UIKit
import StreamProtocol

// Viewport reporting: the stream panel's size in points and the text scale the user picked with
// the Aa button. The host resizes the Mac window to match (milestone 3's fallback path; see
// `Viewport` for what the scale means). `StreamScreen` decides when to call this.
//
// The same message carries the local-cursor flag: whether this client draws its own pointer, so
// the host leaves the Mac cursor out of the video. The display view reports hidden ↔ shown
// through `setLocalCursor`. Everything here is main thread.
extension StreamClient {
    /// Tell the host how big the stream panel is and how the Mac window should be sized to it.
    /// A viewport that leaves `localCursor` nil (StreamScreen measures panels and knows nothing
    /// about pointers) gets the current flag filled in, so a rotation or an Aa change never puts
    /// the Mac cursor back under a client-drawn one. Remembers what went out in `lastViewport`.
    /// Held to what a Mac takes (ViewportBounds.held: each side 1 to 16384 points, a scale 0.25 to 4),
    /// so no Mac refuses it; a panel not measured yet sends nothing. A no-op on the wire without a
    /// connection. Main thread.
    func sendViewport(_ v: Viewport) {
        guard var v = ViewportBounds.held(v) else { return }
        if v.localCursor == nil { v.localCursor = localCursorState.wanted }
        // The pane's own viewport, measured by the stream screen (it never names a screen), is kept for when an
        // external display stops showing the picture; a re-send of one already sent (the pointer flag's) only
        // updates its flag.
        if v.screen == nil { paneViewport = v } else { paneViewport?.localCursor = v.localCursor }
        // The Mac's own screen or the Virtual Desktop (MacScreen.asks; this fork's "The Mac's own screen in landscape"): an
        // iPhone held sideways with no external display showing the picture asks for the Mac's own screen. Read from the
        // pane's space before an external display's takes its place, so a turn and the display coming or going carry it.
        let external = ExternalPicture.shared.takesPicture
        let shape = v.room ?? ViewportRoom(width: v.width, height: v.height)
        // This fork since 2026-12-15 (`SoloDesktop`): an iPhone with no external display asks for the Virtual Desktop too,
        // at one size whichever way it is held, so the Mac's own screen is never the picture (its pointer showed on the
        // dark screen) and a turn resizes nothing. MacScreen.asks is no longer what the device says.
        _ = shape
        let asks = false
        #if DEBUG
        if macScreenSaid != asks { print(MacScreen.line(asks: asks, onExternalDisplay: external)) }
        #endif
        macScreenSaid = asks
        // While an external display shows the picture, the Mac sizes to the display, not the pane (ExternalPicture).
        v = ExternalPicture.shared.viewport(v, for: self)
        if !external { v = SoloDesktop.viewport(v) }
        v.macScreen = asks
        // The screen the picture is on (2026-11-25): a Mac makes an iPhone's Virtual Desktop pixel for pixel from it.
        if v.screen == nil { v.screen = Self.screenFacts().flatMap { ViewportBounds.screen($0) } }
        lastViewport = v
        send(.viewport, payload: Wire.encode(v))
    }

    /// Say whether this client draws its own pointer: true takes the Mac cursor out of the video,
    /// false puts it back. Re-sends `lastViewport` with the flag, 200 ms after the last call, since
    /// Pencil hover and touch can flip the pointer several times a second and each viewport makes
    /// the host re-check the window. Nothing goes out when the host already has this value, or
    /// before any viewport has been sent (the first `sendViewport` then carries it). Main thread.
    func setLocalCursor(_ wanted: Bool) {
        let state = localCursorState
        state.wanted = wanted
        state.pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.localCursorState.pending = nil
            // The newest viewport sent.
            guard var v = self.lastViewport, (v.localCursor ?? false) != wanted else { return }
            v.localCursor = wanted
            self.sendViewport(v)
        }
        state.pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.localCursorDebounce, execute: work)
    }

    private static let localCursorDebounce: TimeInterval = 0.2

    /// Whether Aa's ruler has Off (`TextScale.offersOff`): not while the window streams on the Mac's
    /// virtual display, by the running stream the Mac reports while a window streams (Virtual Display
    /// can be on while the window streams in place), else by the Mac's Virtual Display setting as this
    /// device knows it. Every bar's Aa asks here.
    var textScaleOffersOff: Bool {
        TextScale.offersOff(virtualDisplay: settings.displayed?.virtualDisplay, streaming: active,
                            onVirtualDisplay: settings.host?.stream?.onVirtualDisplay)
    }

    /// Whether Aa can be used now: only while a window streams (`TextScale.selectable`; Noah,
    /// 2026-10-29). Every bar's Aa asks here, and the harness's `-SillScaleOpen`.
    var textScaleSelectable: Bool { TextScale.selectable(streaming: active) && !lockView }

    /// What VoiceOver hears after a dimmed Aa: in the off-console view no window is sized (docs/off-console-plan.md).
    var textScaleUnavailableHint: String { lockView ? LockedMac.viewTextScaleHint : TextScale.unavailableHint }

    /// The session ended (`tearDown`): its last viewport and a pointer re-send still waiting go with
    /// it, so neither reaches the next connection, whose stream screen sends a viewport of its own
    /// once connected. The pointer flag stays, for that viewport to carry. Main thread.
    func forgetViewport() {
        localCursorState.pending?.cancel()
        localCursorState.pending = nil
        lastViewport = nil
        paneViewport = nil
        macScreenSaid = nil
    }

    /// The picture moved to an external display or back (ExternalPicture.settle), or the display changed: the Mac
    /// gets the viewport that fits where the picture is now, from the pane's last one. Nothing before the stream
    /// screen has measured its pane, or without a connection. Main thread.
    func resendPaneViewport() {
        guard connected, var v = paneViewport else { return }
        v.screen = nil
        v.localCursor = nil
        sendViewport(v)
    }

    /// The rate the host should stream at for this device: the panel's ceiling (120 on ProMotion
    /// iPads and iPhones, 60 on the iPad mini and other 60 Hz panels), or 60 while Low Power Mode
    /// is on, which caps the panel at 60 anyway, or while `remote` (away from home through a VPN or
    /// over the internet: `RemoteRoute.capsFrameRate`). `StreamScreen` re-sends the viewport when
    /// the first two change, and the host restarts its capture and encoder at the new rate. A LAN
    /// device at 120 beside a remote one still keeps the shared stream at 120.
    static func wantedFPS(remote: Bool = false) -> Int {
        let ceiling = screenMaximumFPS()
        let rate = ProcessInfo.processInfo.isLowPowerModeEnabled ? min(60, ceiling) : ceiling
        return remote ? min(60, rate) : rate
    }

    /// The screen this device's picture is on now, for every viewport (`Viewport.screen`): its own pixels held upright
    /// (`nativeBounds`: an iPhone 15 Pro's 1179 × 2556), the pixels a point Sill draws the picture at (`scale`: 3 there),
    /// and whether it is an iPhone's (the idiom; the iPhone Duo's both screens, whichever its window is on as it folds).
    /// A Mac makes an iPhone's Virtual Desktop pixel for pixel from it (Noah, 2026-11-24), the picture's space counted in
    /// those pixels. Nil before a scene is connected.
    static func screenFacts() -> ViewportScreen? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.session.role != .windowExternalDisplayNonInteractive }   // the external display's (ExternalPicture)
        guard let screen = (scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)?.screen else { return nil }
        let px = screen.nativeBounds.size
        return ViewportScreen(pixelWidth: Int(px.width.rounded()), pixelHeight: Int(px.height.rounded()), scale: Double(screen.scale),
                              phone: UIDevice.current.userInterfaceIdiom == .phone)
    }

    /// This session is away from home through a VPN or over the internet, so it asks for 60 fps.
    var awayCapsFrameRate: Bool { remoteRoute?.capsFrameRate ?? false }

    /// The fastest rate this device's screen shows, Low Power Mode aside: 120 on ProMotion, 60 on
    /// the iPad mini and other 60 Hz panels. The Settings panel's frame rate note tells the two
    /// reasons for a 60 fps stream apart with it.
    static func screenMaximumFPS() -> Int {
        #if DEBUG
        // `-SillScreenFPS 120`: the simulator's 60 Hz screen stands in for a ProMotion one, so the
        // 60 fps request away from home and its footnote can be checked there (S8).
        let forced = UserDefaults.standard.integer(forKey: "SillScreenFPS")
        if forced > 0 { return forced }
        #endif
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.session.role != .windowExternalDisplayNonInteractive }   // the external display's (ExternalPicture)
        // `connectedScenes` is unordered: prefer the scene the user is looking at.
        let screen = (scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)?.screen
        return max(30, screen?.maximumFramesPerSecond ?? 60)
    }
}

/// `setLocalCursor`'s bookkeeping. An extension cannot add stored properties, so it hangs off the
/// client as an associated object. Main thread only.
private final class LocalCursorState {
    /// The latest request, sent or not; what `sendViewport` fills in. nil until the pointer first shows.
    var wanted: Bool?
    /// The debounced re-send, if one is waiting.
    var pending: DispatchWorkItem?
}

private var localCursorStateKey: UInt8 = 0

private extension StreamClient {
    var localCursorState: LocalCursorState {
        if let state = objc_getAssociatedObject(self, &localCursorStateKey) as? LocalCursorState { return state }
        let state = LocalCursorState()
        objc_setAssociatedObject(self, &localCursorStateKey, state, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return state
    }
}

/// An iPhone's desktop with no external display (Yoonseok, 2026-12-15: "let's use the same for the no monitor case"): the
/// Mac's Virtual Desktop, as with a display, at one size whichever way the iPhone is held: 1600 × 900
/// points at 2× (16:9; a MacBook's own 1512 × 982 until he asked for 16:9), which the picture shows whole and a pinch zooms. Not an iPhone's screen to the Mac (`phone` false), so it
/// sizes the Virtual Desktop by these points.
enum SoloDesktop {
    // 16:9 (Yoonseok, 2026-12-15: "on portrait no monitor mode, keep the 16:9 ratio"), as a monitor's picture is.
    static let width = 1600.0, height = 900.0, scale = 2.0
    /// Held upright: 4:3 at the same height, 1200 × 900 points (Yoonseok, 2026-12-15: "on portrait mode, make the
    /// screen 4:3 ratio"), so the picture is taller on the screen and its text larger. A turn makes the Mac's
    /// Virtual Desktop anew at the other size.
    /// An iPad upright keeps 16:9 (Yoonseok, the same day: "the screen size can be 16:9 for ipad portrait area. that
    /// is better since the portrait is shorter"): its screen is 3:4, an iPhone's nearer 9:19.
    static var uprightShape: Double { UIDevice.current.userInterfaceIdiom == .pad ? width / height : 4.0 / 3.0 }

    /// Whether the app's window is upright now. Main thread.
    static var upright: Bool {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.session.role == .windowApplication }
        return scene?.interfaceOrientation.isPortrait ?? false
    }

    static func viewport(_ v: Viewport) -> Viewport {
        var out = v
        let width = upright ? height * uprightShape : Self.width
        out.width = width
        out.height = height
        out.room = ViewportRoom(width: width, height: height)
        out.screen = ViewportBounds.screen(ViewportScreen(pixelWidth: Int(width * scale), pixelHeight: Int(height * scale),
                                                          scale: scale, phone: false))
        return out
    }
}
