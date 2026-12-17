import SwiftUI
import Combine
import StreamProtocol

// MARK: - Palette

extension Color {
    /// 0xRRGGBB, the way the design boards write colours.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

enum Palette {
    static let bar = Color(hex: 0x16181C)          // top bar and drawer background
    static let control = Color(hex: 0x23262C)      // bar buttons, search field, selected row
    static let controlOpen = Color(hex: 0x2C3550)  // a bar button whose thing is showing
    static let accent = Color(hex: 0x9BB7FF)
    /// A button that takes no tap now (the Keyboard button with a hardware keyboard, the touch mode with a monitor or
    /// upright): 0.35 until 2026-12-15, when Yoonseok found it "too dim" to notice, then 0.55 ("make them more visible").
    static let greyedOut = 0.75
    static let text = Color(hex: 0xEEF0F3)
    static let barLabel = Color(hex: 0xC4C9D1)     // the 11pt labels under the bar icons
    static let muted = Color(hex: 0xA4ABB5)        // section headers, window counts, placeholder
    static let panel = Color(hex: 0x1F2126)        // the stream panel behind the video
    static let trackpad = Color(hex: 0x101215)     // the portrait trackpad's well
    static let thumbBody = Color(hex: 0x26282D)    // thumbnail placeholder
    static let thumbTitleBar = Color(hex: 0x34373D)
    static let iconFallback = Color(hex: 0x3A3D44) // two-letter app badge
}

// MARK: - Layout selection

/// Which layout a screen gets, decided from its size in points alone: no device check, no idiom,
/// so an iPad at an odd split size and an iPhone each get the layout their dimensions deserve (only
/// the arrangement `.outerPortrait` draws depends on the device; below). The numbers are written
/// for the iPhone Duo (first guessed at 1000×710 and 500×710; the real sizes, from the iOS 27.1
/// simulator, are these, the stream screen's: docs/iphone-duo-plan.md):
///
/// * inner display sideways, open flat or half-folded (the book pose) — 951×669 → `.innerLandscape`
///   (top bar over the stream)
/// * inner display upright, open flat or half-folded (the laptop pose) — 669×951 → `.innerPortrait`
///   (stream over controls)
/// * the cover on its side — 594×466 (678×466 less the camera's strip) → `.outerLandscape`
/// * the cover upright — 382×678 (466×678 less that strip) → `.outerPortrait`
///
/// The outer display is not a different app: it is the same two layouts at compact sizes, because
/// the posture only changed how much room there is, not what the screen is for. The thresholds sit
/// between those sizes with room to spare — 600 separates the cover's 382 pt width from the inner
/// 669, and 560 the cover's 466 pt height from the inner 669. Where the fold runs across the inner
/// display, and whether it is in the way, is the device's word (iOS 27.1, DuoPosture), not the size's.
///
/// The same sizes catch the phones: every iPhone held upright (375–440 pt wide, 320 with Display
/// Zoom) is `.outerPortrait` and on its side `.outerLandscape`, and so is an iPad window narrower
/// than 600 pt held upright (Slide Over, a narrow Split View). On an iPhone `.outerPortrait` draws
/// the phone's arrangement (Noah, 2026-09-27: the picture in a fixed 16:10 pane on top, then the
/// Keyboard button's row, the thumbnails, six keys and the trackpad; `PhonePortraitLayout`), the
/// Duo's outer display included: it has a phone's shape and the same keyboard over its key row. An
/// iPad keeps the compact halves in such a window, as before: the approval covered iPhones and left
/// the iPad as it was (`phoneArrangement`, the one place the layout reads the idiom). To give the
/// Duo's outer display back the halves, draw `.compact` from 480 pt wide (phones are at most 440;
/// docs/iphone-portrait-plan.md, Detection).
enum DuoLayout {
    case innerLandscape, innerPortrait, outerPortrait, outerLandscape

    /// Narrower than this and taller than wide: the outer display held upright.
    static let outerMaxWidth: CGFloat = 600
    /// Shorter than this and wider than tall: the outer display on its side.
    static let outerMaxHeight: CGFloat = 560

    static func of(_ size: CGSize) -> DuoLayout {
        if size.height > size.width, size.width < outerMaxWidth { return .outerPortrait }
        if size.width > size.height, size.height < outerMaxHeight { return .outerLandscape }
        return size.width > size.height ? .innerLandscape : .innerPortrait
    }

    /// The laptop layout, inner or outer: stream on top, the key row and the trackpad below. Only
    /// there does the device draw its own pointer, for the trackpad (PointerPresence).
    var isPortrait: Bool { self == .innerPortrait || self == .outerPortrait }

    /// Whether `.outerPortrait` draws the phone's arrangement: on an iPhone, yes; on an iPad (a
    /// window narrower than 600 pt held upright), no: the compact halves, as before. DEBUG:
    /// `-SillIdiom pad` (or `phone`) draws the other device's, so the harness can photograph an
    /// iPad window's on an iPhone simulator (ContentView's contract).
    static var phoneArrangement: Bool {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "SillIdiom") {
        case "pad"?: return false
        case "phone"?: return true
        default: break
        }
        #endif
        // One arrangement for every device since 2026-12-15 (Yoonseok: "we remove the ipad specific things away and
        // develop just iphone only code"): an iPad draws the iPhone's, upright and on its side, and runs its code.
        return true
    }

    /// Whether a screen of this size draws the phone's arrangement.
    /// Whether the bar stays on a device on its side (Yoonseok, 2026-12-15: "for ipad landscape, let's remove left-right
    /// swipe in and keep the top bar permenent"): an iPad's does, having the room and no margin for the buttons; an
    /// iPhone's goes away by itself and comes in at a swipe. The one thing asked of the device's kind.
    static var barStays: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// Any upright window: an iPad's too, at its own size (it was the outer display's shape alone while an iPad kept the
    /// halves).
    static func drawsPhone(_ size: CGSize) -> Bool { of(size).isPortrait && phoneArrangement }
}

// MARK: - Screen

/// Sill's hold on the device's own auto-lock (UIApplication.isIdleTimerDisabled) across its windows
/// (DeviceIdlePolicy, PR #230). Each window's WindowSessionObserver says which session it shows and
/// in which UIWindow, both weak, so a window that closed leaves nothing, whether
/// or not its stream screen ran its onDisappear; every look lists them afresh: whether a window's
/// scene is foreground active now, whether its session is connected and streaming, and when the
/// person last used it (DeviceIdlePolicy.lastUse: input the person sent the Mac, one of the stream
/// screen's controls, the start of a session the person started, the moment the window came to the
/// front; nothing the device did by itself). It looks again when a scene comes, goes or changes its
/// activation, when a session connects, disconnects or changes its source, when the person uses a
/// session while nothing holds, and when the hold would end. Main thread.
final class DeviceIdleTimer {
    static let shared = DeviceIdleTimer()

    private struct Entry {
        weak var client: StreamClient?
        weak var window: UIWindow?
        /// When its window's scene last came to the front (systemUptime); nil while it is not there.
        var frontSince: Double?
    }
    private var entries: [Entry] = []
    private var observers: [NSObjectProtocol] = []
    private var recheck: Timer?
    /// Whether auto-lock is held off now.
    private(set) var holding = false

    private init() {
        for name in [UIScene.willConnectNotification, UIScene.didDisconnectNotification, UIScene.didActivateNotification,
                     UIScene.willDeactivateNotification, UIScene.didEnterBackgroundNotification,
                     UIScene.willEnterForegroundNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                // A scene's activation state reads its new value once its notification has gone out.
                DispatchQueue.main.async { self?.update() }
            })
        }
    }

    /// A session's screen moved into `window` (nil: out of every window).
    func session(_ client: StreamClient, window: UIWindow?) {
        let kept = entries.first { $0.client === client }
        entries.removeAll { $0.client == nil || $0.client === client }
        if let window {
            entries.append(Entry(client: client, window: window, frontSince: kept?.window === window ? kept?.frontSince : nil))
        }
        update()
    }

    /// The person used a session (input to the Mac, one of the stream screen's controls). While
    /// auto-lock is held off its timer looks again when the hold would end; while it is not, now.
    func used() { if !holding { update() } }

    /// Lists the windows afresh and applies DeviceIdlePolicy.
    func update() {
        let now = ProcessInfo.processInfo.systemUptime
        entries.removeAll { $0.client == nil || $0.window == nil }
        var windows: [DeviceIdlePolicy.Window] = []
        for i in entries.indices {
            guard let client = entries[i].client, let window = entries[i].window else { continue }
            let streaming = client.connected && client.active != .none
            let front = window.windowScene?.activationState == .foregroundActive
            if !front { entries[i].frontSince = nil } else if entries[i].frontSince == nil { entries[i].frontSince = now }
            let used = DeviceIdlePolicy.lastUse(.init(input: client.lastPersonInputAt, control: client.lastActionAt,
                                                      session: client.personSessionAt, front: entries[i].frontSince,
                                                      transfer: nil))
            windows.append(DeviceIdlePolicy.Window(foregroundActive: front, streaming: streaming, lastUsedAt: used))
        }
        let ends = DeviceIdlePolicy.holdEnds(windows, now: now, limit: Self.limit)
        recheck?.invalidate()
        recheck = nil
        if let ends {
            let timer = Timer(timeInterval: max(ends - now, 0.5), repeats: false) { [weak self] _ in self?.update() }
            RunLoop.main.add(timer, forMode: .common)
            recheck = timer
        }
        let hold = ends != nil
        guard hold != holding || UIApplication.shared.isIdleTimerDisabled != hold else { return }
        holding = hold
        UIApplication.shared.isIdleTimerDisabled = hold
        #if DEBUG
        if let ends {
            print("idle: auto-lock held off while a window streams, \(Int((ends - now).rounded())) s more without use")
        } else {
            print("idle: auto-lock is the device's own again")
        }
        #endif
    }

    /// DEBUG `-SillIdleLimit <s>`: the hold's limit for one run, to see it end without waiting ten
    /// minutes; DeviceIdlePolicy.idleLimit otherwise, and always in a Release build.
    #if DEBUG
    private static let limit: Double = {
        let s = UserDefaults.standard.double(forKey: "SillIdleLimit")
        return s > 0 ? s : DeviceIdlePolicy.idleLimit
    }()
    #else
    private static let limit = DeviceIdlePolicy.idleLimit
    #endif
}

/// A zero-size view beside a session's screen that tells `DeviceIdleTimer` which window shows that
/// session, when it moves into one (one per scene, next to its StreamClient). It told the iPad's menu
/// bar too, which is cut (docs/steps/2026-12-13-desktop-only.md, "Stage 4").
struct WindowSessionObserver: UIViewRepresentable {
    let client: StreamClient

    func makeUIView(context: Context) -> WindowSessionObserverView {
        let view = WindowSessionObserverView()
        view.client = client
        return view
    }

    func updateUIView(_ view: WindowSessionObserverView, context: Context) {
        view.client = client
    }
}

final class WindowSessionObserverView: UIView {
    weak var client: StreamClient? {
        didSet { if client !== oldValue { report() } }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        report()
    }

    private func report() {
        guard let client else { return }
        DeviceIdleTimer.shared.session(client, window: window)     // auto-lock across windows (PR #230)
    }
}

/// The stream screen's coordinate space (`StreamScreen` names it): the stream panel's frame and the
/// Keyboard toggle's are in it.
enum ScreenSpace {
    static let name = "sill.screen"
}

/// The stream screen's arrangement: sideways, upright on an iPad, or a phone's upright layout.
/// An iPad on its side with its software keyboard up and no monitor (StreamScreen's `keyboardFit`): whether the picture
/// is lifted, its size against its usual one, how far up its area moves, the room it shows in (the screen's y, from
/// under the status bar to the keyboard's top) and how much taller than that room the picture is.
private struct KeyboardFit: Equatable {
    var active = false
    var scale: CGFloat = 1
    var lift: CGFloat = 0
    var top: CGFloat = 0
    var bottom: CGFloat = 0
    var overflow: CGFloat = 0
    /// An iPhone on its side (no monitor): the picture stays as it lies and only moves up at a drag in the margin at
    /// its left, which ends at `left` (the screen's x).
    var phone = false
    var left: CGFloat = 0
}

enum ScreenLayout: Hashable {
    case landscape, portrait, phone
}

/// Where the stream panel is on the screen now (ScreenSpace), for the clipboard's chip.
struct StreamPanelKey: PreferenceKey {
    static let defaultValue: CGRect? = nil
    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        if let next = nextValue() { value = next }
    }
}

extension View {
    /// Reports this view's frame as the stream panel's (StreamPanelKey). A clear background: nothing drawn,
    /// nothing hit-tested.
    func streamPanelFrame() -> some View {
        background {
            GeometryReader { g in
                Color.clear.preference(key: StreamPanelKey.self, value: g.frame(in: .named(ScreenSpace.name)))
            }
        }
    }
}

/// The iPad experiment's edge stroke while the picture is lifted over the software keyboard, on the window as full
/// screen's swipe in is (RevealEdgePan: a touch in the band is held only until it is judged, so a tap or any other
/// stroke at the edge goes on to the Mac): a swipe in from the right edge, which may then go up or down (`onSide`:
/// its state and how far down the finger has gone since it began).
private struct KeyboardEdgePans: UIViewRepresentable {
    var enabled: Bool
    var onSide: (UIGestureRecognizer.State, CGFloat) -> Void

    func makeUIView(context: Context) -> Anchor { Anchor() }

    func updateUIView(_ anchor: Anchor, context: Context) {
        anchor.side.isEnabled = enabled
        anchor.onSide = onSide
    }

    static func dismantleUIView(_ anchor: Anchor, coordinator: ()) { anchor.detach() }

    final class Anchor: UIView {
        let side = RevealEdgePan(target: nil, action: nil)
        var onSide: (UIGestureRecognizer.State, CGFloat) -> Void = { _, _ in }
        private weak var host: UIWindow?

        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            side.kind = .rightIn
            side.isEnabled = false
            side.addTarget(self, action: #selector(sideChanged))
        }
        required init?(coder: NSCoder) { fatalError("not used") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window else { detach(); return }
            guard host !== window else { return }
            detach()
            window.addGestureRecognizer(side)
            host = window
        }

        func detach() {
            host?.removeGestureRecognizer(side)
            host = nil
        }

        @objc private func sideChanged() { onSide(side.state, side.translation(in: host).y) }
    }
}

struct StreamScreen: View {
    @ObservedObject var client: StreamClient
    /// Where the software keyboard is (the iPad on its side lifts its picture over it: `keyboardLift`).
    @ObservedObject private var keyboardFrame = KeyboardFrameMonitor.shared
    /// An iPad on its side with no monitor, its software keyboard docked at the foot: how far the picture moves up, so
    /// that its bottom edge sits on the keyboard's top; it goes over the bar, its top out of sight (Yoonseok,
    /// 2026-12-15: "on ipad landscale no monitor mode, when the soft keyboard pops up, move the desktop area up above
    /// and hiding top area", then "cover the top bar and place the bottom of screen on the edge of keyboard"). The
    /// picture is fitted in the middle of its panel (`restPanel`, as it lies with no lift). Zero otherwise: no
    /// keyboard, a floating one, a monitor, an iPhone.
    /// Then "make the screen smaller to fit in the height", and then his last word on it, which this is: "when moving
    /// the screen up, move the top bar up away. and reduce the screen width to leave one control icon sized vertical
    /// bars on left and the right. on right, have the trackpad/touch control. on left, have a long scroll bar to move
    /// the screen up and down since the screen is not showing whole height". So: the bar goes, the picture is as wide
    /// as the screen less `keyboardBar` each side, its bottom on the keyboard's edge, and what of it is above the
    /// screen's top comes down with the scroll bar (`keyboardScroll`: 0, the picture's foot on the keyboard).
    private var keyboardFit: KeyboardFit {
        guard DuoLayout.barStays || soloLandscape, !external.active, keyboardShown, let frame = keyboardFrame.frame, restPanel.height > 0 else { return KeyboardFit() }
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        guard let window, frame.maxY >= window.bounds.height - 1 else { return KeyboardFit() }
        // An app shown alone in the desktop's place has its own picture and shape (Yoonseok, 2026-12-15: "for the App
        // display ... the taken resolution seems larger so placed under the keyboard").
        let video = client.sideShown != nil && client.sideVideoSize != .zero ? client.sideVideoSize : client.videoSize
        // Zoomed, the picture fills its whole panel, which is taller than the picture fitted in it: the panel's foot
        // goes on the keyboard then (his screenshots, 2026-12-15: zoomed in, "the bottom of screen area is covered so I
        // can't see what's typed in"; the fitted picture's foot was on the keyboard and the panel's 70 pt under it).
        let known = video.width > 0 && video.height > 0 && !zoomedNow
        let high = known ? min(restPanel.height, restPanel.width * video.height / video.width) : restPanel.height
        let wide = known ? high * video.width / video.height : restPanel.width
        let top = window.safeAreaInsets.top, bottom = frame.minY
        guard high > 0, wide > 0, bottom > top, restPanel.midY + high / 2 > bottom else { return KeyboardFit() }
        // An iPhone on its side with no monitor (Yoonseok, 2026-12-17: "for the iphone landscale with no moniter, we
        // just need to add 'move up/down' gesture. and for iphone, the left vertical strip is already there, so finger
        // there moving up/down moves the screen"): the picture lies as it did, the keyboard over its foot, and a drag
        // in the margin at its left (`keyboardPhoneHandle`) brings it up, to its foot on the keyboard at most.
        if !DuoLayout.barStays {
            let under = restPanel.midY + high / 2 - bottom
            return KeyboardFit(active: true, scale: 1, lift: min(max(0, keyboardScroll), under).rounded(),
                               top: 0, bottom: bottom, overflow: under, phone: true, left: restPanel.midX - wide / 2)
        }
        // The iPad experiment (Yoonseok, 2026-12-17: "not to resize the screen for the keyboard ... just shifted up to
        // show the full desktop from the top edge of the pad. Rather, make left margin the handle to move the entire
        // desktop screen up/down"): the picture keeps its size, its top goes to the screen's top (the bar away, as
        // before), and `keyboardScroll` is how far the left edge's handle has moved it further up, to its foot on the
        // keyboard at most.
        // Then "just make the screeb takes full width": the picture grows to the panel's width where the panel's
        // height had held it narrower, and what that adds to its height is the handle's to bring up.
        let scale = restPanel.width / wide, tall = high * scale
        let overflow = max(0, tall - (bottom - top))
        let up = min(max(0, keyboardScroll), overflow)
        return KeyboardFit(active: true, scale: scale, lift: (restPanel.midY - tall / 2 - top + up).rounded(),
                           top: top, bottom: bottom, overflow: overflow)
    }
    private static let keyboardBar: CGFloat = 56
    /// How far the lifted picture is brought down from its foot on the keyboard, and the drag's start.
    @State private var keyboardScroll: CGFloat = 0
    @State private var keyboardScrollFrom: CGFloat?
    /// Whether the picture is zoomed, as the zoom's model last said (it is held, not watched: `zoom`).
    @State private var zoomedNow = false

    /// The lifted picture's right edge (the iPad experiment), with nothing drawn until it is used: one finger's swipe
    /// in from the right edge brings in a strip with the touch mode's and the keyboard's buttons, and the same stroke
    /// going on up or down, or a drag up or down on the strip, moves the picture (Yoonseok, 2026-12-17: "the user
    /// swipe one finger in from the right edge then it reveals the trackpad/touch mode control and the keyboard
    /// control", then "let's remove the left swipe in, and merge the up/down gesture to the right one"). `origin`:
    /// this view's on the screen, as the fit's room is the screen's.
    private func keyboardEdges(_ fit: KeyboardFit, size: CGSize, origin: CGPoint) -> some View {
        let top = fit.top - origin.y, height = max(0, fit.bottom - fit.top)
        let mode = TouchMode.stored(touchModeRaw)
        let side = Self.keyboardBar
        return ZStack(alignment: .topLeading) {
            if keyboardSideIn {
                VStack(spacing: 4) {
                    Button { touchModeRaw = mode.other.rawValue; holdKeyboardSide() } label: {
                        Image(systemName: mode.barSymbol)
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(Palette.text)
                            .frame(width: side, height: side)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Touch mode: \(mode.title). Tap to change.")
                    Button { keyboardSideIn = false; overlay.toggleKeyboard() } label: {
                        Image(systemName: "keyboard.chevron.compact.down")
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(Palette.text)
                            .frame(width: side, height: side)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Hide the keyboard")
                }
                .padding(.top, 6)
                // The whole height above the keyboard, the controls from its top (Yoonseok, 2026-12-17: "make the
                // right slide in menu a full height and have the control show. from the top").
                .frame(width: side, height: height, alignment: .top)
                // No grips at either edge, and the strip lets the picture show through (Yoonseok, 2026-12-17: "you
                // don't need to show the handles on both side" and "I want the right strip a little transparent").
                .background(Palette.bar.opacity(0.7))
                .contentShape(Rectangle())
                // On the strip: a drag up or down moves the picture, a swipe to the right sends the strip away.
                .gesture(DragGesture(minimumDistance: 12)
                    .onChanged { drag in
                        guard abs(drag.translation.height) > abs(drag.translation.width) || keyboardScrollFrom != nil else { return }
                        keyboardScrolled(by: drag.translation.height, overflow: fit.overflow)
                        holdKeyboardSide()
                    }
                    .onEnded { drag in
                        let scrolled = keyboardScrollFrom != nil
                        keyboardScrollFrom = nil
                        if !scrolled, drag.translation.width > 24 { withAnimation(.easeOut(duration: 0.2)) { keyboardSideIn = false } }
                    })
                .offset(x: size.width - side, y: top)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
    /// An iPhone's handle (`keyboardFit`): the margin at the picture's left, from the screen's top to the keyboard,
    /// where a finger going up or down moves the picture. Nothing is drawn. `origin`: this view's on the screen.
    private func keyboardPhoneHandle(_ fit: KeyboardFit, size: CGSize, origin: CGPoint) -> some View {
        Color.clear
            .frame(width: max(0, fit.left), height: max(0, fit.bottom - fit.top))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 4)
                .onChanged { keyboardScrolled(by: $0.translation.height, overflow: fit.overflow) }
                .onEnded { _ in keyboardScrollFrom = nil })
            .accessibilityHidden(true)
            .offset(x: -origin.x, y: fit.top - origin.y)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
    /// The right edge's controls are in (`keyboardEdges`); they go again five seconds after the last use.
    @State private var keyboardSideIn = false
    @State private var keyboardSideUse = 0
    private func holdKeyboardSide() {
        keyboardSideUse += 1
        let use = keyboardSideUse
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            if use == keyboardSideUse { withAnimation(.easeOut(duration: 0.2)) { keyboardSideIn = false } }
        }
    }
    /// The picture follows a finger that has gone `travel` down since its drag began: up to its foot on the keyboard
    /// and down to its top at the screen's.
    private func keyboardScrolled(by travel: CGFloat, overflow: CGFloat) {
        let from = keyboardScrollFrom ?? min(max(0, keyboardScroll), overflow)
        keyboardScrollFrom = from
        keyboardScroll = min(max(0, from - travel), overflow)
    }
    /// The swipe in from the right edge (KeyboardEdgePans): the controls come in as it begins, the picture follows
    /// the finger up and down while it lasts, and the controls stay five seconds after its lift.
    private func keyboardSideMoved(_ state: UIGestureRecognizer.State, travel: CGFloat, overflow: CGFloat) {
        switch state {
        case .began, .changed:
            if !keyboardSideIn { withAnimation(.easeOut(duration: 0.2)) { keyboardSideIn = true } }
            keyboardSideUse += 1   // no going away under the finger
            keyboardScrolled(by: travel, overflow: overflow)
        default:
            keyboardScrollFrom = nil
            holdKeyboardSide()
        }
    }
    /// The landscape panel's frame on the screen while nothing lifts it.
    @State private var restPanel: CGRect = .zero
    @State private var keyboardShown = false
    /// Modifiers held down by the portrait key row until the next key, character or click uses
    /// them. Lives up here so rotating the iPad does not drop a half-typed shortcut: while no key row is on
    /// screen to show it (on its side, full screen) nothing carries it, and upright again the row shows it
    /// as it was (ModifierLock.carried, #268).
    @State private var latched: KeyModifiers = []
    /// The part of `latched` a use does not spend: a modifier locked by a long press on its cap
    /// (ModifierLock, with Hold to Lock Modifiers on). Lives here with `latched`, for the same reason.
    @State private var locked: KeyModifiers = []
    /// Hold to Lock Modifiers (Settings › This iPad › Keys; ModifierLock.switchKey): turned off, every lock
    /// is let go (ModifierLock.switchedOff).
    @AppStorage(ModifierLock.switchKey) private var holdToLock = ModifierLock.defaultOn
    /// The bar's Keyboard button drives the overlay's first responder through this.
    @State private var overlay = InputOverlayProxy()
    /// The Aa control's text scale, device points per Mac point; nil means the Mac window has never
    /// been asked to fit (the control shows 1× for it). Up here, like `latched`, so it survives
    /// rotation and both layouts share it.
    @State private var textScale: Double? = nil
    /// The Aa slider is unfolded (finger down): the bars fade their other buttons meanwhile.
    @State private var scaleOpen = false
    /// The Settings panel (the Mac's streaming settings) is open. Up here, so a
    /// rotation keeps it open and it re-anchors in the other layout.
    @State private var settingsOpen = false
    /// The keyboard was up (the overlay first responder) when the panel opened: closing the panel
    /// puts it back.
    @State private var keyboardBeforeSettings = false
    /// Pair This iPad… (the panel's Away from home group): the pairing overlay covers the stream.
    /// Up here, like the panel, so a rotation keeps it. An outside sill://pair link shows the same
    /// overlay with its confirmation.
    @State private var pairingOverlay = false
    /// The DEBUG harness's stand-in for the camera (the simulator has none); nil on a device.
    private var scannerOverride: CodeScanner.Mode? = nil
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The stream panel's size in points, reported by whichever layout is showing.
    @State private var panelSize: CGSize = .zero
    /// The room the picture has with the controls hidden (Full Screen's, FullScreenPolicy.hiddenRoom), in points, measured
    /// whether they show now or not: the viewport's `room` (phase 2b), by which the Mac tells a turn from a tap on Full
    /// Screen; its Virtual Desktop is sized to the panel, the space the picture has.
    @State private var hiddenRoomSize: CGSize = .zero
    /// The picture's pinch zoom (StreamZoom, issue #65): one per stream screen, so a turn keeps it and
    /// the next session starts at 1×. Held, not watched (`@State`, as `overlay` is; a `@StateObject`
    /// would redraw this whole screen at every step of a pinch): only the picture's own view watches it
    /// (ZoomedStreamView).
    @State private var zoom = StreamZoomModel()
    /// The viewport send waiting out its debounce, if any.
    @State private var pendingViewport: Task<Void, Never>? = nil
    /// The line over the stream while the link cannot carry the quality (docs/remote-bundle-plan.md
    /// §6.7; AwayCopy's LinkLine), and its next look (the linger's end).
    @State private var linkLine = LinkLine()
    @State private var linkLineCheck: Task<Void, Never>? = nil

    /// Where the stream panel is, as the layout on screen reports it (StreamPanelKey): the chips' place.
    @State private var streamPanel: CGRect? = nil
    /// The Keyboard toggle on the Duo's inner display (#215), while it shows: the clipboard's chip keeps clear.
    @State private var keyboardToggleFrame: CGRect? = nil
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    /// The Duo's hinge (iOS 27.1, DuoPostureReader): with the fold, the book and laptop poses.
    @Environment(\.duoEnvironment) private var duoEnvironment
    /// This device's Larger Picture switch (the Settings panel's This iPhone; docs/larger-picture-plan.md).
    /// It acts only while a window streams (`largerPictureNow`).
    @AppStorage(StreamClient.largerPictureKey) private var largerPicture = false
    /// This device's touch mode on the stream picture (`TouchMode`, issue #178): Direct Touch by default.
    @AppStorage(TouchMode.defaultsKey) private var touchModeRaw = TouchMode.direct.rawValue
    /// While the picture is on an external display (ExternalPicture), the picture's place here is a trackpad whatever
    /// Touch Mode says: the device is the display's controller, and a finger on the outline has no picture under it.
    @ObservedObject private var external = ExternalPicture.shared
    /// An app beside the monitor (SideApp): the room it gets, this screen less its safe area, and whether the bar
    /// has been swiped in over it.
    @State private var sideRoom: CGSize = .zero
    @State private var sideBarIn = false
    /// This iPhone on its side with the picture on its own screen (`body` sets it): the controls stay hidden, and what
    /// would bring them back brings the bar in over the picture instead (`showChrome`).
    @State private var soloLandscape = false
    /// The controls are hidden because this iPhone is on its side (`AutoHide`), not by Settings' Full Screen.
    @State private var autoHidden = false
    @Environment(\.displayScale) private var screenScale
    private var touchMode: TouchMode { external.active ? .trackpad : TouchMode.stored(touchModeRaw) }
    /// Larger Picture as it was in effect when the Settings panel opened (`largerPictureNow`), which
    /// the arrangement keeps until the panel closes; nil while it is closed. The panel hangs under row
    /// 1, which the arrangement moves by the picture's growth (157 pt on an 18 Pro Max), so a change
    /// applied at once would move the panel under the finger: the switch flipped there, or what
    /// streams changing meanwhile (a window closed on the Mac, another device's pick). It applies as
    /// the panel goes, in the same motion.
    @State private var largerPictureHeld: Bool? = nil

    // Full screen (docs/full-screen-plan.md; FullScreenPolicy, FullScreen.swift): Sill's interface hidden, the
    // picture in the screen's room. Up here, as Settings is, so a rotation and a trip to another app keep it;
    // a new session's screen (a launch, a reconnect) starts with everything shown, and nothing is stored.
    /// How much of the interface shows.
    @State private var chrome: ChromeLevel = .shown
    /// An iPhone on its side with the picture on its own screen hides the controls by itself (`autoHide`): how long
    /// after they show, a moment at first and when they came back by themselves, longer after the person's swipe.
    @State private var autoHideDelay = 0.05
    /// The swipe in from the left bezel while it drags: how far the interface has come in (0…1), drawn over
    /// the hidden picture (`revealPreview`); nil otherwise.
    @State private var reveal: CGFloat? = nil
    /// Whether the controls slide in and out with the left edge as they come and go; off for the moment an
    /// interactive swipe in lands, whose preview has brought them in already.
    @State private var chromeSlides = true
    /// Sill's window covers the screen (FullScreenEdges; FullScreenPolicy.offered): full screen is offered.
    @State private var coversScreen = true
    /// The window's safe area while the controls last showed (its status bar's room included): where the swipe
    /// in's preview lays them out, so they land where the shown layout puts them; nil before any was read.
    @State private var shownInsets: FullScreenPolicy.Insets? = nil
    /// The window's safe area as UIKit has it now (FullScreenEdges): full screen's room is measured by it, since
    /// this screen's reader, which ignores the safe area while hidden, then reports none (`deviceInsets`).
    @State private var windowInsets: FullScreenPolicy.Insets? = nil
    /// The harness's fake screen's safe area (ContentView's LayoutHarness, DEBUG), which stands for the window's
    /// there; nil on a device.
    @Environment(\.harnessSafeArea) private var harnessSafeArea
    /// The person's own software keyboard was up when the interface hid: it comes back with the interface.
    @State private var keyboardBeforeHide = false
    /// The hint over the hidden picture (FullScreenHint), the first few times, and its fade.
    @State private var hintShown = false
    @State private var hintFade: Task<Void, Never>? = nil
    /// How many times the hint has shown on this device (FullScreenPolicy.showsHint).
    @AppStorage(StreamScreen.fullScreenHintsKey) private var hintsShown = 0
    /// Shake to Show Controls (Settings › This iPad): on unless turned off (FullScreenPolicy.shakeShows).
    @AppStorage(FullScreenPolicy.shakeKey) private var shakeShowsControls = true
    /// Pinch (Settings › This iPad, PinchRouting, PR #261): Zoom Picture unless Zoom on ‹Mac› is chosen. Watched to
    /// undo the picture's zoom as fingers' pinch changes hands (`fingersPinch`), and for the tour's pinch row.
    @AppStorage(PinchRouting.zoomOnMacKey) private var pinchZoomsMac = PinchRouting.zoomOnMacDefault
    /// Rotate on ‹Mac› (PinchRouting): off unless turned on; for the tour's pinch row.
    @AppStorage(PinchRouting.rotateKey) private var rotateOnMac = PinchRouting.rotateDefault
    /// This screen turned iOS's Shake to Undo off for the app (FullScreenPolicy.shakeToUndoOff), so it is the
    /// one to turn it back on.
    @State private var shakeToUndoTurnedOff = false
    static let fullScreenHintsKey = "Sill.fullScreenHints"
    #if DEBUG
    /// DEBUG only, for the layout harness: start on a given state so a posture can be photographed
    /// with Settings already open. `StreamScreen(client:)` still means exactly what it did.
    init(client: StreamClient, keyboardShown: Bool = false,
         scaleOpen: Bool = false, textScale: Double? = nil, settingsOpen: Bool = false,
         pairingOverlay: Bool = false, scannerOverride: CodeScanner.Mode? = nil) {
        self.client = client
        _keyboardShown = State(initialValue: keyboardShown)
        _scaleOpen = State(initialValue: scaleOpen)
        _textScale = State(initialValue: textScale)
        _settingsOpen = State(initialValue: settingsOpen)
        // The panel open over the keyboard, as in a session: it took the keyboard down, and closing
        // it puts it back (`-SillSettings 1 -SillKeyboard 1`).
        _keyboardBeforeSettings = State(initialValue: settingsOpen && keyboardShown)
        // And it holds the Larger Picture it opened with, as `openSettings` does.
        _largerPictureHeld = State(initialValue: settingsOpen
            ? PhonePortraitLayout.largerPicture(switchOn: UserDefaults.standard.bool(forKey: StreamClient.largerPictureKey),
                                                streaming: .init(client.active))
            : nil)
        _pairingOverlay = State(initialValue: pairingOverlay)
        self.scannerOverride = scannerOverride
        // `-SillFullScreen 1`: the interface hidden from the start (FullScreenDebug), and `-SillFullScreenReveal
        // P` the swipe in caught at P of the way, so each can be photographed.
        let debug = FullScreenDebug.current
        _chrome = State(initialValue: debug.startHidden ? .hidden : .shown)
        _reveal = State(initialValue: debug.startHidden ? debug.reveal : nil)
        _hintShown = State(initialValue: debug.startHidden && debug.hint != .off)
        // `-SillLocked cmd` and `-SillLatched shift`: the key row's modifiers as a hold and a tap leave them,
        // so a photo shows a lock and a latch (the harness never touches a cap).
        let keys = Self.debugModifiers
        _latched = State(initialValue: keys.latched.union(keys.locked))
        _locked = State(initialValue: keys.locked)
    }

    /// DEBUG `-SillLatched` and `-SillLocked`: the modifiers each names (ctrl, opt, cmd and shift, comma
    /// separated, the caps' own words), latched for their one use and locked (a lock is latched too).
    private static var debugModifiers: (latched: KeyModifiers, locked: KeyModifiers) {
        let caps: [String: KeyModifiers] = ["ctrl": .control, "opt": .option, "cmd": .command, "shift": .shift]
        func read(_ key: String) -> KeyModifiers {
            (UserDefaults.standard.string(forKey: key) ?? "").split(separator: ",").reduce(into: KeyModifiers()) { set, word in
                if let flag = caps[word.trimmingCharacters(in: .whitespaces).lowercased()] { set.insert(flag) }
            }
        }
        return (read("SillLatched"), read("SillLocked"))
    }
    #endif

    var body: some View {
        // Which layout, and at which size — see `DuoLayout` for the thresholds and the Duo posture
        // behind each one.
        GeometryReader { geo in
            let duo = DuoLayout.of(geo.size)
            let layout: ScreenLayout = duo == .innerLandscape || duo == .outerLandscape ? .landscape
                : (DuoLayout.drawsPhone(geo.size) ? .phone : .portrait)
            // The fold across this screen, in its own space (iOS 27.1 on the Duo; else as before).
            let posture = DuoPosture.read(geo, duoEnvironment)
            // Larger Picture on a phone held upright: the software keyboard its rows are kept above;
            // none with the switch off, while the Desktop or nothing streams (`largerPictureNow`),
            // sideways, on an iPad, on the iPhone Duo (a hinge), and where the picture would be no
            // larger (Display Zoom at 320 pt wide). While the Settings panel is open, Larger Picture
            // as it was in effect when it opened (`largerPictureHeld`). The arrangement, its viewport
            // (PortraitStreamScreen's picture) follow from this.
            let largerKeyboard = layout == .phone
                ? PhonePortraitLayout.keyboard(for: geo.size, largerPicture: largerPictureHeld ?? largerPictureNow,
                                               foldable: posture.hinge != .unknown) : nil
            // The Settings panel's switch: on an iPhone without a hinge whose picture Larger Picture
            // makes larger, judged on this screen held upright, whichever way it is held now.
            let offersLarger = DuoLayout.phoneArrangement && posture.hinge == .unknown
                && PhonePortraitLayout.offersLargerPicture(screen: geo.size)
            // Full screen (docs/full-screen-plan.md): while hidden this reader takes the whole screen (the
            // safe area ignored), and the picture goes in the room FullScreenPolicy gives (clear of the
            // sensor housing, down to the bottom edge; above the fold in the Duo's laptop pose).
            let hidden = chromeHidden
            let insets = deviceInsets(geo)
            let room = FullScreenPolicy.room(size: geo.size, insets: insets, choice: Self.roomChoice,
                                             topIsStatusBar: !DuoLayout.phoneArrangement,
                                             foldTop: posture.info(in: geo.size).horizontalBand?.minY)
            // The same room measured whether the controls show or not, for the Mac's Virtual Desktop (`Viewport.room`).
            let hiddenRoom = FullScreenPolicy.hiddenRoom(reader: geo.size, readerInsets: Self.insets(geo.safeAreaInsets), insets: insets,
                                                         choice: Self.roomChoice, topIsStatusBar: !DuoLayout.phoneArrangement,
                                                         foldTop: posture.info(in: geo.size).horizontalBand?.minY)
            ZStack {
                Group {
                    layouts(duo, size: geo.size, posture: posture, largerKeyboard: largerKeyboard, hidden: hidden, room: room)
                }
                // Under the pairing overlay and Settings nothing takes a touch: not the bar, and
                // not the stream's UIKit input view (nor, so, the Pencil, a hover or a key).
                .allowsHitTesting(!overlayShown && !settingsOpen)
                // Under Settings, which covers all of it, nothing for VoiceOver either (the pane is modal too).
                .modifier(HiddenUnderSettings(hidden: settingsOpen))
                // The pointer sprite follows the layout and touch mode: the trackpad's arrow shows in
                // the laptop layout (unless full screen hides the trackpad) or when Trackpad mode is chosen
                // (#178), and a rotation or mode change re-renders it at once; the Mac's arrow stays.
                .onChange(of: TouchMode.showsPointer(isPortrait: DuoLayout.of(geo.size).isPortrait && !hidden,
                                                     mode: touchMode), initial: true) { _, show in
                    client.setPointerLayout(portrait: show)
                }
                // The clipboard's chip on screen or not: its 20 s run only while it is, and VoiceOver
                // is told when it first shows (ClipboardPolicy.chipCounts).
                .onChange(of: clipboardChipOnScreen, initial: true) { _, onScreen in
                    client.clipboardChipShown(onScreen)
                }
                // The swipe in from the left bezel, while it drags: the interface as it will be, coming in
                // with the finger over the hidden picture, which shows through its picture's pane.
                if hidden, let progress = reveal {
                    revealPreview(progress, size: geo.size, posture: posture, insets: insets)
                }
                // The hint, the first few times the interface hides: how to bring it back, by the left edge.
                if hidden, hintShown {
                    FullScreenHint()
                        .padding(.leading, room.minX + 18)
                        .padding(.trailing, 18)
                        .frame(width: geo.size.width, alignment: .leading)
                        .position(x: geo.size.width / 2, y: room.midY)
                        .transition(.opacity)
                }
                // The clipboard's chip (docs/clipboard-plan.md): a sibling after the layouts, so its
                // Paste button and Dismiss take their touches over the stream's UIKit input view, and
                // nothing else does (the frame around it is empty). Near the bar, off the link's line,
                // inside the stream panel's corner; never while something is open over the stream.
                if clipboardChipAllowed, client.clipboardChip || client.clipboardNote != nil, let panel = streamPanel {
                    let corner = ClipboardPolicy.chipCorner(landscape: layout == .landscape, linkLineShown: streamLine != nil)
                    // Never over the Keyboard toggle in the pane's other bottom corner (#215).
                    let widest = corner == .bottomTrailing ? DuoPosture.clipboardChipMaxWidth(panel: panel, toggle: keyboardToggleFrame)
                                                           : max(0, panel.width - 16)
                    ClipboardChip(client: client)
                        .frame(maxWidth: widest, alignment: .trailing)
                        .padding(8)
                        .frame(width: panel.width, height: panel.height,
                               alignment: corner == .topTrailing ? .topTrailing : .bottomTrailing)
                        .position(x: panel.midX, y: panel.midY)
                        .transition(.opacity)
                }
                // Settings (docs/settings-pane-plan.md): a whole-screen pane over everything above, a sibling after
                // the layouts so it takes every touch over the stream's UIKit input view, as the pairing overlay
                // does. The layouts stay as they are under it (no viewport changes, the picture keeps decoding).
                // The pairing overlay closes it before it comes (its zIndex keeps it over them while
                // it slides away). Its bottom inset, the home indicator's, is the window's (`deviceInsets`): this
                // reader ignores the bottom edge and so reports none there (the review of #393: Disconnect sat
                // 16 pt from the edge, in the home indicator's 34).
                if settingsOpen {
                    HostSettingsPanel(client: client, close: { closeSettings(.done) }, pairThisDevice: openPairingOverlay,
                                      fullScreen: fullScreenRow, bottomInset: insets.bottom)
                        .transition(settingsTransition)
                        .zIndex(1)
                }
                // A sibling in the same stack, not an `.overlay`: over the stream's UIKit input
                // view, only a sibling drawn after it received the touches (measured on the
                // simulator: an overlay's buttons were drawn but never tapped).
                if overlayShown {
                    PairingOverlay(client: client, scannerMode: scannerOverride ?? CodeScanner.currentMode,
                                   close: { withAnimation(.easeOut(duration: 0.2)) { pairingOverlay = false } })
                }
            }
            .coordinateSpace(.named(ScreenSpace.name))
            // This fork (Yoonseok, 2026-12-15: "the default is the title bar is hidden when it shows the desktop when no
            // monitor is connected"): an iPhone on its side, its picture on its own screen, is full screen by itself.
            // The swipe in from the left edge brings the controls back (full screen's own), and they go again a few
            // seconds later; never with the keyboard up, Settings open or anything full screen itself waits for.
            .task(id: AutoHide(wanted: layout == .landscape && DuoLayout.phoneArrangement && !external.active,
                               shown: chrome == .shown, allowed: FullScreenPolicy.hideAllowed(fullScreenSituation),
                               keyboard: keyboardShown)) {
                guard layout == .landscape, DuoLayout.phoneArrangement, !DuoLayout.barStays, !external.active, chrome == .shown, !keyboardShown,
                      FullScreenPolicy.hideAllowed(fullScreenSituation) else { return }
                try? await Task.sleep(for: .seconds(autoHideDelay))
                guard !Task.isCancelled else { return }
                hideChrome(by: "an iPhone on its side")
                if chrome != .shown { autoHidden = true }
                autoHideDelay = 0.05
            }
            .onChange(of: layout == .landscape && DuoLayout.phoneArrangement && !DuoLayout.barStays && !external.active, initial: true) { _, solo in
                soloLandscape = solo
                if !solo {
                    sideBarIn = false
                    // Turned upright, or a display joined: the controls this mode hid by itself come back (the upright
                    // layout showed the picture alone, 2026-12-15).
                    if autoHidden, chrome != .shown { showChrome(by: "an iPhone no longer on its side", person: false) }
                    autoHidden = false
                }
            }
            .onPreferenceChange(StreamPanelKey.self) { streamPanel = $0 }
            .onPreferenceChange(KeyboardToggleFrameKey.self) { keyboardToggleFrame = $0 }
            .onChange(of: hiddenRoom.size, initial: true) { _, size in hiddenRoomSize = size }
            // Full screen's edges on the window: the swipe in from the left edge and the pointer at the edge
            // while the interface is hidden (nothing while it shows), the shake, and whether the window covers
            // the screen.
            .background(fullScreenEdges)
            // The layouts and the overlays share this screen's space, and so its fold; the inner
            // display gives the picture the status bar's strip in every pose.
            .duoFold(posture, size: geo.size, screen: "stream screen")
            .duoStatusBar(posture, size: geo.size)
            .modifier(FullScreenSystem(hidden: hidden))
            .environment(\.largerPictureOffered, offersLarger)
            // Whether the Mac takes a pinch, for every trackpad on this screen (TrackpadView: Pinch's Zoom on ‹Mac›).
            .environment(\.macTakesPinch, PinchRouting.macTakes(client.hostPinch))
            #if DEBUG
            // The console's line for the gates: what Larger Picture's rule made of the switch and of
            // what streams, on a phone held upright, each time one of them or the outcome changes.
            .onChange(of: layout == .phone ? largerPictureLine(largerKeyboard) : "", initial: true) { _, line in
                if !line.isEmpty { print(line) }
            }
            #endif
        }
        .background(Color.black)
        .onChange(of: client.pendingLink) { _, link in
            // An outside link while streaming: the panel and the keyboard go first, as for Pair This iPad….
            if link != nil { openLinkOverlay() }
        }
        .onChange(of: scenePhase) { _, phase in
            // A gesture cut short by a scene change never ends: put the transient UI away.
            if phase != .active { scaleOpen = false }
        }
        // One thing open at a time: the Aa ruler puts Settings away (it is under the pane while it shows).
        // (Opening Settings closes it and the keyboard.)
        .onChange(of: scaleOpen) { _, open in if open { closeSettings(.bar) } }
        // Full screen takes the whole screen; otherwise the bottom alone, under the home indicator, as before.
        .ignoresSafeArea(edges: chromeHidden ? .all : .bottom)
        .onAppear {
            // Where the software keyboard is, from now on: the laptop pose's key row follows it (#215).
            _ = KeyboardFrameMonitor.shared
            // A click, a key, a pick, a menu item or a gesture from anywhere on this screen, before it
            // goes out: the input view sends what is still composed, then forgets what was typed, which
            // dictation and an input method may revise (#138).
            let proxy = overlay
            client.onCaretMayMove = { [weak proxy] in proxy?.caretMayHaveMoved() }
            // A fresh connection starts on the Desktop: the client asks for it as soon as the host
            // reports nothing streaming (DiscoveryPolicy.autoDesktop).
            sendViewport()
            // A link that came in before this connection did waits here now.
            if client.pendingLink != nil { openLinkOverlay() }
            #if DEBUG
            runLaunchArguments()
            #endif
        }
        // Trackpad mode lies over the picture, so no pinch could undo a zoom made before it (#178): upstream reset the
        // zoom at each change. This fork keeps it (Yoonseok, 2026-12-15: "if I switch to trackpad, the zoom is reset. I
        // want the zoom to stay"): zoom in Touch, work the zoomed part in Trackpad, and back in Touch to zoom out.
        .onChange(of: client.active) { _, source in
            // Another source, whoever picked it: the whole picture again (a new frame size of the same
            // source keeps the zoom where it is on the pane).
            zoom.reset()
            // Another source, whoever picked it: the Mac's caret is in another window (#138). A pick or a
            // launch from this device has let go of what was typed already, before it went out.
            overlay.caretMayHaveMoved()
            // The host sizes a window as it selects it, from the last viewport it has; this repeat
            // is for a host that restarted, or a window that was picked from the Mac's side.
            sendViewport()
        }
        .onChange(of: client.connected) { _, up in
            if up { sendViewport() }
        }
        // Who two fingers' pinch on the picture belongs to (PinchRouting): under Zoom on ‹Mac› the picture never
        // zooms, so nothing could undo a zoom made before; it is the whole picture again as the choice changes,
        // or as a Mac that takes the pinch comes or goes (the review of #261: a picture left stuck zoomed).
        .onChange(of: fingersPinch) { _, _ in zoom.reset() }
        // A hardware keyboard (docs/hardware-keyboard-plan.md §2): the input view takes the keyboard by
        // itself while one is attached and nothing open takes it, never as the person's own.
        .onReceive(HardwareKeyboardMonitor.shared.$attached) { overlay.update(attached: $0) }
        .onChange(of: keyboardTakers, initial: true) { _, takers in overlay.update(takers: takers) }
        // Rotation animates, and a Mac window resize restarts the stream, so let the size settle.
        .onChange(of: panelSize) { _, _ in sendViewport(after: 0.25) }
        // The room with the controls hidden (a turn, a fold, a resized window): the Mac tells a turn from a tap by it.
        .onChange(of: hiddenRoomSize) { _, _ in sendViewport(after: 0.25) }
        // Same wait for Aa: cycling from Off to 0.8× passes three sizes nobody wants the Mac to try.
        .onChange(of: textScale) { _, _ in sendViewport(after: 0.25) }
        // Hold to Lock Modifiers turned off (Settings): every lock on the key row is let go, as a tap on its
        // cap lets it go; a modifier only latched stays for its one use (ModifierLock.switchedOff, #268).
        .onChange(of: holdToLock) { _, on in
            if !on { (latched, locked) = ModifierLock.switchedOff(latched: latched, locked: locked) }
        }
        // Full screen: the interface comes back by itself whenever something needs it (FullScreenPolicy.mustShow).
        // Shake to Show Controls turned on or off (Settings): Shake to Undo follows while hidden.
        .onChange(of: shakeShowsControls) { _, _ in applyShakeToUndo() }
        .onChange(of: FullScreenPolicy.mustShow(fullScreenSituation)) { _, reason in
            if let reason, chrome != .shown { showChrome(by: reason.rawValue, person: false) }
        }
        // The stream rate follows the panel (`StreamClient.wantedFPS`): re-send when Low Power Mode
        // toggles or the screen's mode changes. Both notifications can arrive off the main thread.
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
            sendViewport(after: 0.25)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIScreen.modeDidChangeNotification).receive(on: RunLoop.main)) { _ in
            sendViewport(after: 0.25)
        }
        // Away from home the stream rate follows the route (60 fps through a VPN or the internet): a
        // session that stops being away (the move home) asks for its full rate whatever path it took
        // (docs/remote-bundle-plan.md §7.3).
        .onChange(of: client.remoteRoute) { _, _ in sendViewport() }
        // The link's line over the stream (§6.7): a report arriving or clearing, or the panel, the
        // or the pairing overlay opening or closing over it.
        .onChange(of: linkReportLine, initial: true) { _, _ in updateLinkLine() }
        .onChange(of: linkLineAllowed) { _, _ in updateLinkLine() }
        // The off-console view (docs/off-console-plan.md): VoiceOver hears what the picture is, once, as it comes.
        .onChange(of: client.lockView) { _, on in if on { AccessibilityNotification.Announcement(LockedMac.viewLine).post() } }
        // The bar's own controls used, by a tap or by VoiceOver, Switch Control, Voice Control or
        // Full Keyboard Access (none of which makes a touch): something happening, for its rule.
        .onChange(of: settingsOpen) { _, _ in client.noteAction() }
        .onChange(of: keyboardShown) { _, _ in client.noteAction() }
        .onChange(of: scaleOpen) { _, _ in client.noteAction() }
        .onChange(of: textScale) { _, _ in client.noteAction() }
        .onDisappear {
            // Shake to Undo back for the rest of the app, should this screen go while hidden.
            if shakeToUndoTurnedOff {
                UIApplication.shared.applicationSupportsShakeToEdit = true
                shakeToUndoTurnedOff = false
            }
        }
    }

    // MARK: The link's line

    /// What the Mac's report says for the line now: nil while the link keeps up.
    private var linkReportLine: String? {
        let host = client.settings.host
        return AwayCopy.streamLine(link: host?.link, away: host?.away, mac: client.macName.isEmpty ? "the Mac" : client.macName)
    }

    /// Nothing open over the stream: the Settings panel (which has the callout), the pairing
    /// overlay.
    private var linkLineAllowed: Bool { !settingsOpen && !overlayShown }

    /// The clipboard's chip shows where the link's line may, and not over the Aa ruler
    /// either (the Settings panel has its own Paste).
    private var clipboardChipAllowed: Bool { linkLineAllowed && !scaleOpen }

    /// The chip itself on screen, not its note in its place: its time runs only then.
    private var clipboardChipOnScreen: Bool {
        clipboardChipAllowed && client.clipboardChip && client.clipboardNote == nil && streamPanel != nil
    }

    /// Runs LinkLine on the report and what is open, says the line once a spell, and looks again at
    /// the linger's end.
    private func updateLinkLine() {
        if let words = linkLine.update(report: linkReportLine, allowed: linkLineAllowed, now: ProcessInfo.processInfo.systemUptime) {
            AccessibilityNotification.Announcement(words).post()
            #if DEBUG
            print("link: the stream's line “\(words)” (announced)")
            #endif
        }
        linkLineCheck?.cancel()
        linkLineCheck = nil
        guard let at = linkLine.recheckAt else { return }
        linkLineCheck = Task { @MainActor in
            try? await Task.sleep(for: .seconds(max(0.01, at - ProcessInfo.processInfo.systemUptime)))
            if !Task.isCancelled { updateLinkLine() }
        }
    }

    /// The line as it shows over the stream now, or nil.
    private var shownLinkLine: String? { linkLine.visible ? linkLine.text : nil }

    /// The line over the stream: the off-console view's while it lasts and nothing is open over the stream
    /// (LockedMac.viewLine; docs/off-console-plan.md), else the link's.
    private var streamLine: String? {
        if client.lockView { return linkLineAllowed ? LockedMac.viewLine : nil }
        return shownLinkLine
    }
    /// The off-console view's line takes three lines at most, the link's two.
    private var streamLineLines: Int { client.lockView ? 3 : 2 }

    // MARK: Viewport

    /// Tells the host the panel size and text scale, now or after `delay` seconds. A newer call
    /// replaces a pending one, so a burst of changes sends only the last. Nothing goes out until the
    /// panel has been measured, or while disconnected.
    private func sendViewport(after delay: Double = 0) {
        pendingViewport?.cancel()
        pendingViewport = Task { @MainActor in
            if delay > 0 {
                try? await Task.sleep(for: .seconds(delay))
                if Task.isCancelled { return }
            }
            guard client.connected, panelSize.width > 0, panelSize.height > 0 else { return }
            let fps = StreamClient.wantedFPS(remote: client.awayCapsFrameRate)
            // The room with the controls hidden (phase 2b): none before the screen has measured one.
            let room = hiddenRoomSize.width > 0 && hiddenRoomSize.height > 0
                ? ViewportRoom(width: Double(hiddenRoomSize.width), height: Double(hiddenRoomSize.height)) : nil
            #if DEBUG
            print("viewport: \(Self.points(panelSize.width))×\(Self.points(panelSize.height)) pt, scale "
                  + (textScale.map { TextScaleControl.label($0) } ?? "off") + ", \(fps) fps"
                  + (room.map { ", room \(Self.points(CGFloat($0.width)))×\(Self.points(CGFloat($0.height))) pt" } ?? ""))
            #endif
            client.sendViewport(Viewport(width: Double(panelSize.width),
                                         height: Double(panelSize.height),
                                         scale: textScale,
                                         fps: fps,
                                         room: room))
        }
    }

    #if DEBUG
    /// A length for the console: whole points as whole numbers (within a hundredth: a scaled harness
    /// screen measures 693.99…), anything else to a tenth.
    private static func points(_ value: CGFloat) -> String {
        abs(value - value.rounded()) < 0.01 ? "\(Int(value.rounded()))" : String(format: "%.1f", value)
    }

    /// `larger picture: the switch on, the Desktop streams: the standard arrangement`, or `…, a window
    /// streams: Larger Picture above a 301 pt keyboard`, with `(held … while Settings is open)` while
    /// the panel holds it; nothing while the switch is off and nothing is held (the other gates'
    /// consoles stay as they were).
    private func largerPictureLine(_ keyboard: CGFloat?) -> String {
        guard largerPicture || largerPictureHeld != nil || keyboard != nil else { return "" }
        let streaming: String
        switch client.active {
        case .none: streaming = "nothing streams"
        case .desktop: streaming = "the Desktop streams"
        case .window: streaming = "a window streams"
        }
        var line = "larger picture: the switch " + (largerPicture ? "on" : "off") + ", " + streaming + ": "
        line += keyboard.map { "Larger Picture above a \(Self.points($0)) pt keyboard" } ?? "the standard arrangement"
        if let held = largerPictureHeld { line += " (held " + (held ? "on" : "off") + " while Settings is open)" }
        return line
    }

    /// The harness's arguments that act once the stream screen shows (ContentView's contract), once
    /// per launch. `-SillKeyboard 1` brings the software keyboard up for real in a live session (the
    /// mock only lights the button, from its init); `-SillKeyboardToggle <s>[,<s>…]` toggles it at
    /// those seconds as the Keyboard button does, a stand-in for a tap. In a live session (the
    /// normal app with `-SillConnect`, or `-SillLive 1`) `-SillSettings 1` and
    /// `-SillScaleOpen 1` (with `-SillScale`) open theirs 1.5 s in, once the Desktop has started
    /// (`-SillSettingsCloseAt <s>` closes the panel again s seconds in):
    /// the normal app has no harness to pass them
    /// in at the start.
    private func runLaunchArguments() {
        guard !Self.launchArgumentsRan else { return }
        Self.launchArgumentsRan = true
        let defaults = UserDefaults.standard
        func after(_ seconds: Double, _ step: @escaping () -> Void) {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: step)
        }
        if defaults.bool(forKey: "SillKeyboard") {
            after(0.5) {
                print("keyboard: -SillKeyboard 1, the input view takes first responder")
                overlay.setKeyboard(shown: true)
            }
        }
        let times = (defaults.string(forKey: "SillKeyboardToggle") ?? "")
            .split(whereSeparator: { $0 == "," || $0 == " " }).compactMap { Double($0) }.filter { $0 >= 0 }
        for time in times {
            after(time) {
                print("keyboard: toggled at \(Self.points(CGFloat(time))) s, as the Keyboard button does (it was "
                      + (keyboardShown ? "up" : "down") + ")")
                closeSettings(.bar)
                overlay.toggleKeyboard()
            }
        }
        // `-SillTurnAt <s>[,<s>…]`: at each second the scene is asked for the other orientation (upright
        // or sideways, from the screen's shape then), a turn mid-session with no hand on the simulator
        // (an iPhone's; iPadOS's windowing refuses it, and says so).
        let turns = (defaults.string(forKey: "SillTurnAt") ?? "")
            .split(whereSeparator: { $0 == "," || $0 == " " }).compactMap { Double($0) }.filter { $0 >= 0 }
        for time in turns {
            after(time) {
                for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                    let bounds = scene.keyWindow?.bounds ?? .zero
                    let mask: UIInterfaceOrientationMask = bounds.width > bounds.height ? .portrait : .landscapeRight
                    print("turn: at \(Self.points(CGFloat(time))) s, asking for " + (mask == .portrait ? "portrait" : "landscape"))
                    scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { error in
                        print("turn: refused: \(error.localizedDescription)")
                    }
                }
            }
        }
        // `-SillAXDump <s>`: s seconds in, the screen's accessibility elements in the order the
        // accessibility tree hands them out (VoiceOver's order, without VoiceOver), labels and frames.
        let dump = defaults.double(forKey: "SillAXDump")
        if dump > 0 { after(dump) { Self.accessibilityDump() } }
        // `-SillAXAction '<label>|<action>'`: half a second after the dump, that element's custom action.
        if dump > 0, let spec = defaults.string(forKey: "SillAXAction") { after(dump + 0.5) { Self.accessibilityPerform(spec) } }
        // `-SillLargerPictureToggle <s>[,<s>…]`: Larger Picture switched at those seconds, as the
        // Settings panel's switch does (saved; without `-Sill.largerPicture`, which would hold it).
        let toggles = (defaults.string(forKey: "SillLargerPictureToggle") ?? "")
            .split(whereSeparator: { $0 == "," || $0 == " " }).compactMap { Double($0) }.filter { $0 >= 0 }
        for time in toggles {
            after(time) {
                largerPicture.toggle()
                print("harness: Larger Picture switched " + (largerPicture ? "on" : "off") + " at " + Self.points(CGFloat(time)) + " s"
                      + (largerPictureHeld != nil ? "; the Settings panel is open, so it applies when the panel closes" : ""))
            }
        }
        // `-SillZoom 'S@X,Y[; T S@X,Y …]'`: the picture's zoom for photos (StreamZoom): at T seconds (1
        // without one), one pinch step of factor S about that fraction of the picture's pane (its middle
        // without one), then the lift's settle, as two fingers would leave it: `2.5@0.3,0.4`, then
        // `3 0.1` for a pinch all the way out. In the mock too.
        for (time, factor, point) in Self.zoomSteps(defaults.string(forKey: "SillZoom") ?? "") {
            after(time) {
                var z = zoom.zoom
                let size = z.pane
                guard size.width > 0, size.height > 0 else { print("harness: -SillZoom: no picture pane yet"); return }
                let at = CGPoint(x: point.x * size.width, y: point.y * size.height)
                z.pinch(factor: factor, from: at, to: at, in: size)
                z.settle()
                zoom.set(z)
                print("harness: -SillZoom \(factor)@\(point.x),\(point.y): " + Self.zoomLine(z))
            }
        }
        // `-SillHitTest 'S x,y[; x,y …]'`: at S seconds, what UIKit's hit test finds at each point of the
        // window (its points), for the zoom's gate: a zoomed picture never under the bar's or the keys'
        // touches (StreamZoom; HEVCDisplayView takes none).
        let probe = (defaults.string(forKey: "SillHitTest") ?? "").split(separator: ";").map { $0.split(separator: " ").map(String.init) }
        if let first = probe.first, first.count == 2, let time = Double(first[0]) {
            let points = ([first[1]] + probe.dropFirst().compactMap { $0.first }).compactMap { item -> CGPoint? in
                let xy = item.split(separator: ",").compactMap { Double($0) }
                return xy.count == 2 ? CGPoint(x: xy[0], y: xy[1]) : nil
            }
            after(time) {
                guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return }
                for point in points {
                    let hit = window.hitTest(point, with: nil)
                    print("harness: hit test at (\(Self.points(point.x)), \(Self.points(point.y))): "
                          + (hit.map { String(describing: type(of: $0)) } ?? "nothing") + ", the zoom " + Self.zoomLine(zoom.zoom))
                }
            }
        }
        // Full screen (FullScreenDebug; docs/full-screen-plan.md): hidden or shown at these seconds, as Settings ›
        // Full Screen and the swipe in do; a swipe in played; a shake.
        let fullScreen = FullScreenDebug.current
        for time in fullScreen.toggles {
            after(time) {
                print("harness: full screen toggled at " + Self.points(CGFloat(time)) + " s (the controls were " + (chrome == .shown ? "shown" : "hidden") + ")")
                if chrome == .shown { hideChrome(by: "the harness") } else { showChrome(by: "the harness") }
            }
        }
        for time in fullScreen.swipes {
            // Its progress in five steps of 0.1, 30 ms apart, then its lift at a flick's speed.
            for step in 1...5 {
                after(time + Double(step) * 0.03) {
                    let width = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.bounds.width }.first ?? 1000
                    revealMoved(step == 1 ? .began : .changed, travel: width * 0.1 * CGFloat(step), speed: 0, width: width)
                }
            }
            after(time + 0.2) {
                let width = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.bounds.width }.first ?? 1000
                print("harness: a swipe in from the left edge played at " + Self.points(CGFloat(time)) + " s")
                revealMoved(.ended, travel: width * 0.5, speed: 600, width: width)
            }
        }
        for time in fullScreen.takeBacks {
            // In 60 % of the width in six steps 30 ms apart, then lifted moving back at 1,500 pt/s: it springs back.
            for step in 1...6 {
                after(time + Double(step) * 0.03) {
                    let width = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.bounds.width }.first ?? 1000
                    revealMoved(step == 1 ? .began : .changed, travel: width * 0.1 * CGFloat(step), speed: 0, width: width)
                }
            }
            after(time + 0.25) {
                let width = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.bounds.width }.first ?? 1000
                print("harness: a swipe in taken back at " + Self.points(CGFloat(time)) + " s")
                revealMoved(.ended, travel: width * 0.6, speed: -1500, width: width)
            }
        }
        for time in fullScreen.shakes {
            after(time) {
                print("harness: a shake at " + Self.points(CGFloat(time)) + " s")
                let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
                NotificationCenter.default.post(name: .sillDeviceShaken, object: window)
            }
        }
        if fullScreen.startHidden, fullScreen.hint == .every { showHint() }
        client.runSoundArguments()
        if defaults.bool(forKey: "SillSettings") {
            after(1.5) { print("harness: the Settings panel opened"); openSettings() }
            // `-SillSettingsCloseAt <s>`: closed again s seconds in, as Done does (the clipboard's chip
            // waiting under it, then showing: docs/clipboard-plan.md).
            let closeAt = defaults.double(forKey: "SillSettingsCloseAt")
            if closeAt > 1.5 { after(closeAt) { print("harness: the Settings panel closed"); closeSettings(.harness) } }
        }
        if defaults.bool(forKey: "SillScaleOpen") {
            after(1.5) {
                let scale = defaults.double(forKey: "SillScale")
                if scale > 0 { textScale = TextScale.scale(at: scale) }     // 0.25 is Off's place: no scale
                // Aa sizes a window: over the Desktop, or nothing, its ruler does not open (TextScale.selectable).
                guard client.textScaleSelectable else {
                    print("harness: the Aa ruler stays closed: Aa is for a window, and none streams")
                    return
                }
                print("harness: the Aa ruler opened")
                scaleOpen = true
            }
        }
        // `-SillScaleScript '<s> <scale|off>[; …]'`: Aa's value set s seconds in, as the ruler's release
        // sets it, whatever streams (a synthetic host streams only the Desktop, over which Aa is dimmed):
        // the viewport it sends (the console's `viewport: …` line), and the host's `win.fitOff` for a
        // scale then Off (issue #179). A test hook: the bars never send a scale while Aa is dimmed.
        for step in (defaults.string(forKey: "SillScaleScript") ?? "").split(separator: ";") {
            let parts = step.split(separator: " ")
            let time = parts.count == 2 ? Double(parts[0]) : nil
            let off = parts.count == 2 && parts[1].lowercased() == "off"
            let scale = parts.count == 2 ? Double(parts[1]).map { TextScale.snap($0, offered: false) } : nil
            guard let time, time >= 0, off || scale != nil else {
                print("harness: -SillScaleScript: “\(step.trimmingCharacters(in: .whitespaces))” is not “<s> <scale|off>”; skipped")
                continue
            }
            after(time) {
                print("harness: Aa set to " + (off ? "Off" : TextScale.title(at: scale!)) + " at " + Self.points(CGFloat(time)) + " s")
                textScale = off ? nil : scale
            }
        }
    }
    private static var launchArgumentsRan = false

    /// `-SillZoom`'s steps: (seconds, factor, the fraction of the pane); none for what does not read.
    static func zoomSteps(_ text: String) -> [(Double, CGFloat, CGPoint)] {
        text.split(separator: ";").compactMap { item in
            let words = item.split(separator: " ", omittingEmptySubsequences: true)
            guard words.count == 1 || words.count == 2 else { return nil }
            let time = words.count == 2 ? Double(words[0]) : 1
            let parts = words[words.count - 1].split(separator: "@")
            guard let time, time >= 0, let factor = Double(parts[0]), factor > 0, parts.count <= 2 else { return nil }
            let xy = parts.count == 2 ? parts[1].split(separator: ",").compactMap { Double($0) } : [0.5, 0.5]
            guard xy.count == 2 else { return nil }
            return (time, CGFloat(factor), CGPoint(x: xy[0], y: xy[1]))
        }
    }

    /// "2.50×, offset (125.0, 60.0) in a 1000×650 pt pane", for the console.
    static func zoomLine(_ z: StreamZoom) -> String {
        String(format: "%.2f×, offset (%.1f, %.1f) in a %@×%@ pt pane", z.scale, z.offset.width, z.offset.height,
               points(z.pane.width), points(z.pane.height))
    }

    /// `-SillAXDump`: walks the key window as an assistive technology does (an element, else its
    /// `accessibilityElements`, else its element count, else its subviews) and prints one line per
    /// element: "ax: 1 Apps (14,454 76×50)".
    static func accessibilityDump() {
        guard let elements = accessibilityElementsInOrder() else { print("ax: no key window"); return }
        for (i, element) in elements.enumerated() {
            let f = element.accessibilityFrame
            let label = element.accessibilityLabel ?? element.accessibilityValue ?? "(no label)"
            // What VoiceOver says after the name: the value, the hint, dimmed and adjustable (Aa's
            // Off and its dimmed state over the Desktop, issue #179); and its actions (the version's Copy).
            var said: [String] = []
            if element.accessibilityLabel != nil, let value = element.accessibilityValue, !value.isEmpty { said.append("value “\(value)”") }
            if let hint = element.accessibilityHint, !hint.isEmpty { said.append("hint “\(hint)”") }
            if element.accessibilityTraits.contains(.notEnabled) { said.append("dimmed") }
            if element.accessibilityTraits.contains(.adjustable) { said.append("adjustable") }
            if let actions = element.accessibilityCustomActions, !actions.isEmpty {
                said.append("actions " + actions.map { "“\($0.name)”" }.joined(separator: ", "))
            }
            print("ax: \(i + 1) \(label) (\(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))×\(Int(f.height)))"
                  + (said.isEmpty ? "" : ": " + said.joined(separator: ", ")))
        }
    }

    /// The key window's accessibility elements in the order the tree hands them out.
    private static func accessibilityElementsInOrder() -> [NSObject]? {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return nil }
        var elements: [NSObject] = []
        var seen = Set<ObjectIdentifier>()
        func visit(_ object: Any, _ depth: Int) {
            guard depth < 60, seen.count < 5000, let element = object as? NSObject, !element.accessibilityElementsHidden,
                  seen.insert(ObjectIdentifier(element)).inserted else { return }
            if element.isAccessibilityElement { elements.append(element); return }
            if let children = element.accessibilityElements, !children.isEmpty {
                children.forEach { visit($0, depth + 1) }
                return
            }
            let count = element.accessibilityElementCount()
            if count != NSNotFound, count > 0 {
                (0..<count).forEach { if let child = element.accessibilityElement(at: $0) { visit(child, depth + 1) } }
                return
            }
            if let view = element as? UIView {
                view.subviews.filter { !$0.isHidden && $0.alpha > 0 }.forEach { visit($0, depth + 1) }
            }
        }
        visit(window, 0)
        return elements
    }

    /// `-SillAXAction '<label>|<action>'`: performs the custom action of that name on the first element
    /// whose label begins with that label, as VoiceOver's actions rotor does, and says what the
    /// clipboard holds after it (the version's Copy: docs/version-label-plan.md).
    static func accessibilityPerform(_ spec: String) {
        let parts = spec.split(separator: "|", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { print("ax: -SillAXAction wants '<label>|<action>'"); return }
        guard let element = accessibilityElementsInOrder()?.first(where: { ($0.accessibilityLabel ?? "").hasPrefix(parts[0]) }) else {
            print("ax: no element whose label begins “\(parts[0])”"); return
        }
        guard let action = element.accessibilityCustomActions?.first(where: { $0.name == parts[1] }) else {
            print("ax: “\(element.accessibilityLabel ?? "")” has no action “\(parts[1])”"); return
        }
        let done: Bool
        if let handler = action.actionHandler { done = handler(action) }
        else if let target = action.target as? NSObject { _ = target.perform(action.selector, with: action); done = true }
        else { done = false }
        print("ax: performed “\(action.name)” on “\(element.accessibilityLabel ?? "")”: \(done); the clipboard holds "
              + (UIPasteboard.general.string.map { "“\($0)”" } ?? "no text"))
    }
    #endif

    /// Pair This iPad…, or an outside link waiting for its confirmation.
    private var overlayShown: Bool { pairingOverlay || client.pendingLink != nil }

    /// Who two fingers' pinch on the picture belongs to now: the picture's zoom, or the Mac's own pinch under
    /// Zoom on ‹Mac› for a Mac that takes it (PinchRouting).
    private var fingersPinch: PinchRouting.Owner {
        PinchRouting.owner(.fingers, zoomOnMac: pinchZoomsMac, macTakesPinch: PinchRouting.macTakes(client.hostPinch))
    }

    /// What is open over the stream that takes the keyboard for itself or must keep keys from the Mac
    /// (HardwareKeyboardPolicy.Taker): while any is, a hardware keyboard's hold lets go, and it comes
    /// back when the last closes.
    private var keyboardTakers: Set<HardwareKeyboardPolicy.Taker> {
        var takers: Set<HardwareKeyboardPolicy.Taker> = []
        if settingsOpen { takers.insert(.settings) }
        if overlayShown { takers.insert(.pairing) }
        return takers
    }

    /// Pair This iPad…: the panel and the keyboard are put away first, so no key reaches the Mac
    /// while the code is typed, then the overlay covers the stream. What an earlier pairing left
    /// (a "Paired with…" whose fade never ran, an error) goes first: the overlay would show it,
    /// and a stale "Paired" closed it after a second.
    private func openPairingOverlay() {
        putAwayForOverlay()
        client.cancelPairing()
        withAnimation(.easeOut(duration: 0.2)) { pairingOverlay = true }
    }

    /// An outside link to confirm over the stream. The overlay is held open, not shown only while
    /// the link waits: Pair clears the link, and the overlay went with it, before "Pairing with…",
    /// any error or "Paired with…" could show. A pairing still running is left alone; one that
    /// ended earlier leaves nothing behind.
    private func openLinkOverlay() {
        putAwayForOverlay()
        if !pairingOverlay {
            switch client.pairing {
            case .working, .idle: break
            case .failed, .paired: client.pairing = .idle
            }
        }
        withAnimation(.easeOut(duration: 0.2)) { pairingOverlay = true }
    }

    private func putAwayForOverlay() {
        closeSettings(.overlay)
        scaleOpen = false
        overlay.setKeyboard(shown: false)
    }

    /// Larger Picture in effect now (PhonePortraitLayout's rule): the switch, while a window streams.
    /// The Desktop, which Aa never resizes, and nothing streaming keep the standard arrangement.
    private var largerPictureNow: Bool {
        PhonePortraitLayout.largerPicture(switchOn: largerPicture, streaming: .init(client.active))
    }

    /// Opens Settings, the whole-screen pane (docs/settings-pane-plan.md): the Aa ruler goes, and the keyboard goes down: with the overlay not first responder no hardware key
    /// reaches the Mac, and Esc (or ⌘.) reaches the pane's Done instead. It comes up from the bottom edge (a
    /// fade under Reduce Motion). While it is open the arrangement under it keeps the Larger Picture it opened
    /// with (`largerPictureHeld`): a change of the switch, or of what streams, applies as it closes, so the
    /// layouts under the pane never change, and no viewport goes to the Mac, while it shows.
    private func openSettings() {
        guard !settingsOpen else { return }
        scaleOpen = false
        keyboardBeforeSettings = keyboardShown
        overlay.setKeyboard(shown: false)
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: SettingsPane.openSeconds, bounce: 0)) {
            settingsOpen = true
            largerPictureHeld = largerPictureNow
        }
    }

    /// Closes Settings for `why` (SettingsPane.Close): back to the stream screen (Done, Esc, ⌘., the VoiceOver
    /// escape gesture, the harness), the keyboard comes back if the pane took it down and VoiceOver reads the
    /// screen afresh once the pane has gone; otherwise what comes next decides about the keyboard (the pairing
    /// overlay, the tour, full screen, a bar's control). It goes down to the bottom edge.
    private func closeSettings(_ why: SettingsPane.Close) {
        guard settingsOpen else { return }
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .easeInOut(duration: SettingsPane.closeSeconds)) {
            settingsOpen = false
            largerPictureHeld = nil
        } completion: {
            if why.backToStream, !settingsOpen { AccessibilityNotification.ScreenChanged().post() }
        }
        if why.backToStream, keyboardBeforeSettings { overlay.setKeyboard(shown: true) }
        keyboardBeforeSettings = false
    }

    /// The bars' way to Settings (TopBar, PortraitStreamScreen): open, or close; `restoreKeyboard` false from
    /// the Apps and Keyboard buttons, which decide about the keyboard themselves (a bar's control), true from
    /// the Settings button (the person's own close; under the pane, as are they).
    private func setSettings(_ open: Bool, restoreKeyboard: Bool = true) {
        if open { openSettings() } else { closeSettings(restoreKeyboard ? .done : .bar) }
    }

    /// `then`, once Settings, closed for `why`, has gone, when what follows waits for it (SettingsPane.Close's
    /// `waitsForClose`: the tour, full screen), and only if the session is still the one it closed in.
    private func afterSettings(_ why: SettingsPane.Close, _ then: @escaping @MainActor () -> Void) {
        guard why.waitsForClose else { then(); return }
        let mark = client.connectedAt
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(SettingsPane.closeSeconds))
            guard sameSession(mark) else { return }         // the session ended meanwhile
            then()
        }
    }

    // MARK: Full screen

    /// What an iPhone's hiding of its controls by itself waits on (`body`'s task): any change starts the wait again.
    private struct AutoHide: Equatable { let wanted, shown, allowed, keyboard: Bool }

    /// The interface is hidden (docs/full-screen-plan.md): the picture alone, in the screen's room.
    private var chromeHidden: Bool { chrome == .hidden }

    /// Full screen's edges on the window: the swipe in from the left edge and the pointer at the edge while the
    /// interface is hidden (while it shows nothing of full screen's listens), the shake, whether the window
    /// covers the screen, and its safe area.
    private var fullScreenEdges: FullScreenEdges {
        FullScreenEdges(
            hidden: chrome != .shown,
            onReveal: { state, travel, speed, width in revealMoved(state, travel: travel, speed: speed, width: width) },
            onDwell: { showChrome(by: "the pointer at the left edge") },
            onShake: {
                if FullScreenPolicy.shakeShows(chrome, switchOn: shakeShowsControls) {
                    showChrome(by: "a shake")
                } else if chrome != .shown {
                    #if DEBUG
                    print("full screen: a shake, and Shake to Show Controls is off: the controls stay hidden")
                    #endif
                }
            },
            onCoverage: { coversScreen = $0 },
            onInsets: { e in
                let now = FullScreenPolicy.Insets(top: e.top, left: e.left, bottom: e.bottom, right: e.right)
                windowInsets = now
                if chrome == .shown { shownInsets = now }
            })
    }

    /// What FullScreenPolicy weighs: whether a hide may start, and the interface must come back by itself (the
    /// tour, a pairing, the link's line, the Mac's cover or off-console view, nothing streaming, the window no
    /// longer filling the screen).
    private var fullScreenSituation: FullScreenPolicy.Situation {
        FullScreenPolicy.Situation(coversScreen: coversScreen,
                                   streaming: client.active != .none,
                                   somethingOpen: settingsOpen || scaleOpen,
                                   tour: false,
                                   pairing: overlayShown,
                                   linkLine: linkReportLine != nil,
                                   lockCover: client.lockShade != nil,
                                   offConsoleView: client.lockView)
    }

    /// Settings › Full Screen's row: dimmed while a hide could not start (nothing streams, the window does
    /// not fill the screen, something that would bring the controls straight back); the panel itself is
    /// not counted, as the row closes it first.
    private var fullScreenRow: HostSettingsPanel.FullScreenRow {
        var s = fullScreenSituation
        s.somethingOpen = false
        return HostSettingsPanel.FullScreenRow(offered: FullScreenPolicy.hideAllowed(s), coversScreen: coversScreen,
                                               hide: hideFromSettings)
    }

    /// The safe area as FullScreenPolicy takes it.
    private static func insets(_ e: EdgeInsets) -> FullScreenPolicy.Insets {
        FullScreenPolicy.Insets(top: e.top, left: e.leading, bottom: e.bottom, right: e.trailing)
    }

    /// The screen's safe area as full screen measures its room and the swipe in's preview by (the sensor
    /// housing's side, the status bar's room, the home indicator's): the window's, as UIKit gives it, or in the
    /// harness its fake screen's. Not this screen's reader's: a GeometryReader that ignores the safe area, as
    /// this one does while hidden, reports none (the live gate measured the hidden room at 393×852 on a
    /// 393×852 screen with a 59 pt Dynamic Island), so the picture would have gone under the island. The
    /// reader's own only before the window has said.
    private func deviceInsets(_ geo: GeometryProxy) -> FullScreenPolicy.Insets {
        if let harnessSafeArea { return Self.insets(harnessSafeArea) }
        return windowInsets ?? Self.insets(geo.safeAreaInsets)
    }

    /// Where the hidden picture goes: clear of the sensor housing, down to the bottom edge (open question 5;
    /// DEBUG `-SillFullScreenRoom` photographs the others).
    private static var roomChoice: FullScreenPolicy.Room {
        #if DEBUG
        return FullScreenDebug.current.room ?? .clearOfHousing
        #else
        return .clearOfHousing
        #endif
    }

    /// The motion of the controls going and coming: they slide with the left edge, the picture's pane grows
    /// and shrinks; a fade under Reduce Motion.
    private var chromeMotion: Animation {
        reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.34, bounce: 0.06)
    }

    /// The controls' own transition as they go and come: out by the left edge and back from it, but not while
    /// an interactive swipe in lands (its preview brought them in already).
    private var chromeTransition: AnyTransition {
        guard chromeSlides else { return .identity }
        return reduceMotion ? .opacity : .move(edge: .leading).combined(with: .opacity)
    }

    /// Hides the interface: Settings › Full Screen, or the harness. Only while a hide
    /// may start (FullScreenPolicy.hideAllowed). The person's own software keyboard goes with it (a hardware
    /// keyboard's hold stays, and keeps typing to the Mac: HardwareKeyboardPolicy.toggled), and comes back with
    /// the interface. The hint the first few times; VoiceOver hears where the controls went every time.
    private func hideChrome(by how: String, keyboardWasUp: Bool? = nil) {
        guard chrome == .shown else { return }
        guard FullScreenPolicy.hideAllowed(fullScreenSituation) else {
            #if DEBUG
            print("full screen: \(how): not now (" + (FullScreenPolicy.mustShow(fullScreenSituation)?.rawValue ?? "something is open") + ")")
            #endif
            return
        }
        keyboardBeforeHide = keyboardWasUp ?? keyboardShown
        if keyboardShown { overlay.toggleKeyboard() }
        chromeSlides = true
        reveal = nil
        withAnimation(chromeMotion) { chrome = chrome.afterHide }
        applyShakeToUndo()
        client.noteAction()
        if FullScreenPolicy.showsHint(shownBefore: hintsShown, forced: hintForced) {
            hintsShown += 1
            showHint()
        }
        // The screen is new to VoiceOver (the picture alone): it reads it afresh, and says where the controls went.
        UIAccessibility.post(notification: .screenChanged, argument: FullScreenPolicy.Copy.announcement)
        #if DEBUG
        print("full screen: hidden by \(how)" + (keyboardBeforeHide ? "; the keyboard comes back with the controls" : ""))
        #endif
    }

    /// Brings the interface back: the swipe in, a shake, an assistive technology, the pointer at the edge, the
    /// harness, or by itself (`person` false: FullScreenPolicy.mustShow).
    private func showChrome(by why: String, person: Bool = true) {
        guard chrome != .shown else { return }
        // This iPhone on its side (Yoonseok, 2026-12-15: the original swipe out, and no resize): what a person does to
        // bring the controls back brings the bar in over the picture, which stays as it is.
        if soloLandscape, person {
            reveal = nil
            withAnimation(.easeOut(duration: 0.2)) { sideBarIn = true }
            return
        }
        autoHideDelay = person ? 5 : 0.05
        hintFade?.cancel()
        hintFade = nil
        withAnimation(chromeMotion) {
            chrome = chrome.afterReveal
            reveal = nil
            hintShown = false
        }
        applyShakeToUndo()
        if keyboardBeforeHide { overlay.setKeyboard(shown: true) }
        keyboardBeforeHide = false
        if person { client.noteAction() }
        if voiceOverEnabled { UIAccessibility.post(notification: .screenChanged, argument: FullScreenPolicy.Copy.shownAnnouncement) }
        #if DEBUG
        print("full screen: shown by \(why)")
        #endif
    }

    /// iOS's Shake to Undo for the app: off only while the interface is hidden and a shake is Sill's
    /// (FullScreenPolicy.shakeToUndoOff), so a shake never brings an Undo alert then; otherwise as it was.
    private func applyShakeToUndo() {
        let off = FullScreenPolicy.shakeToUndoOff(chrome, switchOn: shakeShowsControls)
        guard off != shakeToUndoTurnedOff else { return }
        UIApplication.shared.applicationSupportsShakeToEdit = !off
        shakeToUndoTurnedOff = off
    }

    /// Settings › Full Screen: the pane closes (the keyboard it took down stays down, and comes back with the
    /// controls if it was up before the pane), then, once it has gone, the interface hides.
    private func hideFromSettings() {
        let keyboard = keyboardBeforeSettings
        closeSettings(.fullScreen)
        afterSettings(.fullScreen) { hideChrome(by: "Settings › Full Screen", keyboardWasUp: keyboard) }
    }

    /// The hint: on, then faded after `hintSeconds` (DEBUG `-SillFullScreenHint hold` keeps it).
    private func showHint() {
        hintFade?.cancel()
        withAnimation(.easeOut(duration: 0.2)) { hintShown = true }
        #if DEBUG
        if FullScreenDebug.current.hint == .hold { return }
        #endif
        hintFade = Task { @MainActor in
            try? await Task.sleep(for: .seconds(FullScreenPolicy.hintSeconds))
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.35)) { hintShown = false } }
        }
    }

    /// DEBUG `-SillFullScreenHint 1`: the hint every time.
    private var hintForced: Bool {
        #if DEBUG
        return FullScreenDebug.current.hint != .off
        #else
        return false
        #endif
    }

    /// The swipe in from the left bezel (RevealEdgePan): the preview follows the finger, and at the lift it
    /// finishes or springs back (EdgeReveal).
    private func revealMoved(_ state: UIGestureRecognizer.State, travel: CGFloat, speed: CGFloat, width: CGFloat) {
        guard chrome != .shown else { return }
        // This iPhone on its side: no preview of the interface coming in and no picture resized; a swipe that goes
        // far enough brings the bar in over the picture (`showChrome`).
        if soloLandscape {
            if state == .ended, travel > 40 { showChrome(by: "the swipe in from the left edge") }
            return
        }
        switch state {
        case .began, .changed:
            reveal = CGFloat(EdgeReveal.progress(translation: Double(travel), width: Double(width)))
        case .ended:
            let finishes = EdgeReveal.finishes(translation: Double(travel), velocity: Double(speed), width: Double(width))
            #if DEBUG
            print(String(format: "reveal: lifted after %.0f pt at %.0f pt/s on a screen %.0f pt wide: %@ (it finishes past %.0f pt)",
                         Double(travel), Double(speed), Double(width), finishes ? "comes in" : "springs back",
                         EdgeReveal.distance(width: Double(width))))
            #endif
            if finishes { landReveal() } else { springBack() }
        default:
            #if DEBUG
            print(String(format: "reveal: cancelled after %.0f pt", Double(travel)))
            #endif
            springBack()
        }
    }

    /// The swipe in finished: the preview the rest of the way in, then the controls in its place with no slide
    /// of their own, and the picture into its pane.
    private func landReveal() {
        withAnimation(.easeOut(duration: 0.14 * revealSlow)) { reveal = 1 }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.14 * revealSlow))
            guard chrome != .shown, reveal != nil else { return }
            chromeSlides = false
            showChrome(by: "the swipe in from the left edge")
            try? await Task.sleep(for: .seconds(0.4))
            chromeSlides = true
        }
    }

    /// The swipe in's own animations at their speed (1), or slower for photos mid-way (DEBUG `-SillRevealSlow`).
    private var revealSlow: Double {
        #if DEBUG
        return FullScreenDebug.current.slow
        #else
        return 1
        #endif
    }

    /// The swipe in sprang back: the preview out by the left edge, then gone.
    private func springBack() {
        withAnimation(.easeOut(duration: 0.2 * revealSlow)) { reveal = 0 }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.22 * revealSlow))
            if chrome != .shown, reveal == 0 { reveal = nil }
        }
    }

    /// The layout for a screen of `size`: the real one, or (`preview`) the swipe in's picture of it.
    @ViewBuilder
    private func layouts(_ duo: DuoLayout, size: CGSize, posture: DuoPosture, largerKeyboard: CGFloat?, hidden: Bool,
                         room: CGRect, preview: Bool = false) -> some View {
        switch duo {
        case .innerLandscape:
            landscape(bar: .regular, width: size.width, fold: posture.info(in: size), screen: size, hidden: hidden,
                      room: room, preview: preview)
        case .outerLandscape:
            landscape(bar: .compact, width: size.width, fold: posture.info(in: size), screen: size, hidden: hidden,
                      room: room, preview: preview)
        case .innerPortrait:
            // A wide upright window (an iPad's whole screen) draws the phone's arrangement too: it kept the halves,
            // whose picture takes a finger (Yoonseok, 2026-12-15: "the ipad portrait screen area is toucheable while
            // iphone allows only zoom in/out"), because only the narrow case below read `phoneArrangement`.
            portrait(metrics: DuoLayout.phoneArrangement ? .phone : .regular, largerKeyboard: largerKeyboard,
                     hidden: hidden, room: room, preview: preview)
        case .outerPortrait:
            portrait(metrics: DuoLayout.phoneArrangement ? .phone : .compact, largerKeyboard: largerKeyboard,
                     hidden: hidden, room: room, preview: preview)
        }
    }

    /// The swipe in's preview: the interface as it will show, laid out where it will be (the safe area, down to
    /// the bottom edge, as the stream screen is while shown), `progress` of the way in from the left edge, over
    /// the hidden picture. Each layout's preview draws its controls with the background they sit on and nothing
    /// of the picture's place (RevealCut): no pane, panel, rim, margin or black there, by construction, and no
    /// mask or measurement that could arrive a frame late, so the hidden picture is all there is around the
    /// controls until they land. It takes no touch, says nothing to VoiceOver and reports no tour target.
    private func revealPreview(_ progress: CGFloat, size: CGSize, posture: DuoPosture, insets now: FullScreenPolicy.Insets) -> some View {
        // Where the shown layout will be: the safe area now, down to the bottom edge; on an iPad with the status
        // bar's room it had while shown (hidden now, the status bar comes back as the controls land). An iPhone's
        // top inset is its sensor housing's, the same either way, and a turn while hidden changes it.
        let pad = !DuoLayout.phoneArrangement      // an iPad's idiom (DEBUG `-SillIdiom` changes it, as for the layouts)
        let insets = FullScreenPolicy.Insets(top: pad ? (shownInsets?.top ?? now.top) : now.top, left: now.left,
                                             bottom: now.bottom, right: now.right)
        let shown = CGRect(x: insets.left, y: insets.top, width: max(0, size.width - insets.left - insets.right),
                           height: max(0, size.height - insets.top))
        let duo = DuoLayout.of(shown.size)
        let keyboard = DuoLayout.drawsPhone(shown.size)
            ? PhonePortraitLayout.keyboard(for: shown.size, largerPicture: largerPictureNow, foldable: posture.hinge != .unknown) : nil
        return layouts(duo, size: shown.size, posture: posture, largerKeyboard: keyboard, hidden: false, room: .zero, preview: true)
            .frame(width: shown.width, height: shown.height)
            .transformPreference(StreamPanelKey.self) { $0 = nil }
            .transformPreference(KeyboardToggleFrameKey.self) { $0 = nil }
            .offset(x: shown.minX - (1 - progress) * size.width, y: shown.minY)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .transition(.identity)
    }

    /// Whether the session that delayed work began in (`client.connectedAt` then) is still the one on screen.
    private func sameSession(_ mark: Date?) -> Bool { client.connected && client.connectedAt == mark }

    /// Settings comes up from the bottom edge and goes back down, as a whole-screen page does
    /// (SettingsPane.openSeconds, closeSeconds); a plain fade under Reduce Motion.
    private var settingsTransition: AnyTransition { reduceMotion ? .opacity : .move(edge: .bottom) }

    /// `hidden`: full screen (docs/full-screen-plan.md): no bar, and the stream panel at `room` with no
    /// margin, corner or rim, its letterbox black; the panel is the same view either way (its input view stays
    /// first responder, a composition and a coast go on), so its frame animates. `screen`: this layout's size.
    /// `preview`: the swipe in's picture of the shown layout: the bar alone, which carries its own background;
    /// nothing under it, the picture's place (RevealCut.landscape), is drawn.
    private func landscape(bar plain: BarMetrics, width: CGFloat, fold: FoldInfo, screen: CGSize, hidden: Bool = false,
                           room: CGRect = .zero, preview: Bool = false) -> some View {
        // The book pose (docs/iphone-duo-plan.md, (a)): nothing on the fold's band; elsewhere as before.
        // The buttons sit at the bar's trailing end, past the fold's band, so only the bar's numbers are used.
        let (bar, _) = plain.clearing(fold, width: width)
        // An app beside the monitor (SideApp): with the desktop on an external display, the bar lists the Mac's apps.
        // This iPhone on its side without one ("solo"): the bar is away and comes in over the picture, which never
        // resizes for it; the list has a Desktop item, and a picked app shows alone in the desktop's place.
        let solo = soloLandscape && !preview
        // An iPad lists the apps too (Yoonseok, 2026-12-15, of the iPad: "it doesn't show the app list"): with a display
        // as an iPhone, and without one a picked app shows alone in the desktop's place, its bar staying as it is.
        let alone = solo || (DuoLayout.barStays && !external.active && !preview)
        let sideOffered = (external.active || alone) && client.hostSide && !preview
        let sideSpace = alone ? room.size : sideRoom
        let topBar = TopBar(client: client, metrics: bar,
                            keyboardShown: $keyboardShown,
                            textScale: $textScale, scaleOpen: $scaleOpen,
                            settingsOpen: settingsOpen,
                            // Aa, Keyboard, Desktop, Settings. The Mac's sound has no button: Send Audio and Mute
                            // are the Settings panel's switches (Noah, 2026-10-27).
                            toggleKeyboard: { overlay.toggleKeyboard() },
                            setSettings: { setSettings($0, restoreKeyboard: $1) },
                            pickSide: sideOffered ? { id in
                                if alone { zoom.reset() }
                                client.pickSide(id, room: sideSpace, only: alone)
                                withAnimation(.easeOut(duration: 0.2)) { sideBarIn = false }
                            } : nil,
                            sideDesktop: true, sideHomeIsDesktop: alone)
        let sideOn = sideOffered && !alone && client.sideShown != nil
        let fit = preview ? KeyboardFit() : keyboardFit
        return ZStack(alignment: .top) {
            // The desktop's side stays under the app, covered by it and as it was: its input view keeps the hardware
            // keyboard. Not hidden or closed to touches by SwiftUI: with `allowsHitTesting(false)` the input view gave
            // the keyboard up, and no key reached the Mac while an app was shown (the Mac's log, 2026-12-15: 0 keys in
            // each minute an app was shown). The catcher below, drawn after it, takes every touch instead.
            VStack(spacing: 0) {
                // Lifted over the keyboard (`keyboardFit`), the bar is away, up off the screen.
                if !hidden, !sideOn {
                    topBar.transition(chromeTransition)
                        .offset(y: fit.active ? -240 : 0)
                        .opacity(fit.active ? 0 : 1)
                        .allowsHitTesting(!fit.active)
                }
                contentArea(screen: screen, hidden: hidden, room: room, preview: preview)
                    .scaleEffect(fit.scale)
                    .offset(y: -fit.lift)
                    .zIndex(fit.active ? 1 : 0)
            }
            // The keyboard's coming and going moves it; the scroll bar's drag does not wait for an animation.
            .animation(.easeOut(duration: 0.25), value: fit.active)
            .onChange(of: fit.active) { _, _ in keyboardScroll = 0; keyboardScrollFrom = nil; keyboardSideIn = false }
            .background(KeyboardEdgePans(enabled: fit.active && !fit.phone,
                                         onSide: { keyboardSideMoved($0, travel: $1, overflow: fit.overflow) }))
            .onReceive(zoom.objectWillChange) { _ in
                DispatchQueue.main.async { let now = zoom.zoom.isZoomed; if now != zoomedNow { zoomedNow = now } }
            }
            .onAppear { zoomedNow = zoom.zoom.isZoomed }
            .overlay {
                if fit.active {
                    GeometryReader { g in
                        if fit.phone {
                            keyboardPhoneHandle(fit, size: g.size, origin: g.frame(in: .global).origin)
                        } else {
                            keyboardEdges(fit, size: g.size, origin: g.frame(in: .global).origin)
                        }
                    }
                }
            }
            // Solo: the bar over the picture, in from the left at the swipe from the left edge (`showChrome`), away
            // again five seconds later, at a swipe back along it or at a pick.
            if solo, hidden, sideBarIn {
                topBar
                    .padding(.leading, room.minX)
                    .padding(.trailing, max(0, screen.width - room.maxX))
                    .background(Palette.bar)
                    .gesture(DragGesture(minimumDistance: 20).onEnded { drag in
                        if drag.translation.width < -50 { withAnimation(.easeOut(duration: 0.2)) { sideBarIn = false } }
                    })
                    .transition(.move(edge: .leading))
                    .task(id: settingsOpen || keyboardShown) {
                        guard !settingsOpen, !keyboardShown else { return }
                        try? await Task.sleep(for: .seconds(5))
                        guard !Task.isCancelled else { return }
                        withAnimation(.easeOut(duration: 0.2)) { sideBarIn = false }
                    }
            }
            if sideOn {
                // The app takes the whole screen, the bar away; a swipe from left to right along the top brings the
                // bar in over it (Yoonseok, 2026-12-15), a tap on the picture or a swipe back sends it away.
                Color.black.ignoresSafeArea()
                SidePicture(client: client)
                if client.sideVideoSize == .zero {
                    Text("Moving the app here…").font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.barLabel)
                        .frame(maxHeight: .infinity)
                }
                // UIKit's own recognizers over the picture (SideSwipeCatcher): SwiftUI's gestures took no swipe here on
                // the phone, twice (2026-12-15), as an overlay over the stream's UIKit input view takes no tap.
                SideSwipeCatcher(right: { withAnimation(.easeOut(duration: 0.2)) { sideBarIn = true } },
                                 left: { withAnimation(.easeOut(duration: 0.2)) { sideBarIn = false } },
                                 tap: { if sideBarIn { withAnimation(.easeOut(duration: 0.2)) { sideBarIn = false } } })
                    // To the screen's edges: a swipe that starts at the very left counts too.
                    .ignoresSafeArea()
                if sideBarIn {
                    topBar.transition(.move(edge: .leading))
                }
            }
        }
        // This iPhone on its side, its picture zoomed (Yoonseok, 2026-12-15: "while zoomed, move the screen if the
        // mouse/pointer move out"): the picture follows the Mac's pointer near the pane's edges (StreamZoom's
        // `followTrackpadPointer`, as Follow the Pointer does upright), looked at thirty times a second. In Trackpad mode
        // or with a mouse; in Touch mode with none the picture stays where two fingers put it.
        .task(id: solo) {
            guard solo else { return }
            var last: CGPoint?
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(33))
                guard zoom.zoom.isZoomed, client.sideShown == nil, touchMode == .trackpad || RawMouse.shared.active,
                      let at = (client.echoHeard ? client.macTruth : nil) ?? client.pointerFeedState.anchor else { last = nil; continue }
                if at != last {
                    last = at
                    zoom.followTrackpadPointer(at, videoSize: client.videoSize, screenScale: screenScale)
                }
            }
        }
        // An iPhone on its side: Trackpad/Touch and Keyboard always at hand, in the screen's unused margins beside the
        // picture (MarginButtons). Drawn last, over the catcher and the bar.
        .overlay {
            if DuoLayout.phoneArrangement, !preview {
                MarginButtons(keyboardShown: keyboardShown,
                              toggleKeyboard: { setSettings(false, restoreKeyboard: false); overlay.toggleKeyboard() },
                              sendHome: nil,
                              settingsOpen: settingsOpen, toggleSettings: { setSettings(!settingsOpen) })
            }
        }
        .onChange(of: sideOn) { _, on in if !on { sideBarIn = false } }
        // A display joined or left: an app shown the other way goes home.
        .onChange(of: external.active) { _, _ in
            sideBarIn = false
            if client.sideShown != nil { client.pickSide(nil, room: sideSpace) }
        }
        // Turned upright (this layout goes): the app goes home.
        .onDisappear { if client.sideShown != nil { client.pickSide(nil, room: sideRoom) } }
        // The display went, or this Mac shows none: the app goes home.
        .onChange(of: sideOffered) { _, offered in
            if !offered, client.sideShown != nil { client.pickSide(nil, room: sideRoom) }
        }
        .onGeometryChange(for: CGSize.self, of: { $0.size }, action: { sideRoom = $0 })
    }

    /// `largerKeyboard`: Larger Picture's keyboard on a phone (see `body`), nil otherwise. `hidden`, `room`,
    /// `preview`: full screen's, as `landscape`'s.
    private func portrait(metrics: PortraitMetrics, largerKeyboard: CGFloat? = nil, hidden: Bool = false,
                          room: CGRect = .zero, preview: Bool = false) -> some View {
        PortraitStreamScreen(client: client, metrics: metrics,
                             keyboardShown: $keyboardShown,
                             textScale: $textScale, scaleOpen: $scaleOpen,
                             latched: $latched, locked: $locked, overlay: overlay,
                             settingsOpen: settingsOpen,
                             setSettings: { setSettings($0, restoreKeyboard: $1) },
                             onPanelSize: { if !preview { panelSize = $0 } },
                             linkLine: streamLine,
                             linkLineLines: streamLineLines,
                             largerKeyboard: largerKeyboard,
                             zoom: zoom,
                             hidden: hidden, room: room, preview: preview,
                             chromeTransition: chromeTransition,
                             showChrome: { showChrome(by: "an assistive technology") })
    }

    /// The stream panel's shape: rounded inside its margin, square while full screen.
    private func streamShape(_ hidden: Bool) -> RoundedRectangle { RoundedRectangle(cornerRadius: hidden ? 0 : 12, style: .continuous) }

    /// Under the bar: the stream panel (Settings covers the whole screen: StreamScreen's `body`).
    /// In the swipe in's preview, nothing at
    /// all: it is the picture's place (RevealCut.landscape), so no pane, rim, margin or black can come in with
    /// the bar, by construction (Noah, 2026-11-12: "no bezel gets rendered above or below the controls until
    /// they are fully summoned").
    @ViewBuilder
    private func contentArea(screen: CGSize, hidden: Bool, room: CGRect, preview: Bool) -> some View {
        if preview {
            Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            liveContentArea(screen: screen, hidden: hidden, room: room)
        }
    }

    private func liveContentArea(screen: CGSize, hidden: Bool, room: CGRect) -> some View {
        // A layout on its side has no key row, so nothing typed or clicked in it carries what the portrait
        // row latched or locked (ModifierLock.carried, #268).
        let keys = ModifierLock.keyRowOnScreen(upright: false, controlsHidden: hidden, rowDisplaced: false)
        let sideAlone = !external.active && client.sideShown != nil
        return ZStack(alignment: .topLeading) {
            Color.black

            ZStack {
                // Scaled and moved by the picture's zoom, inside the clip below.
                ZoomedStreamView(client: client, zoom: zoom, videoSize: client.videoSize)
                // An app alone in the desktop's place (SideApp, no external display): its picture over the desktop's,
                // and the input view's frame is its frame, so touches, the trackpad and the mouse land on its window.
                if sideAlone { Color.black; SidePicture(client: client) }
                // Same frame as the video, so a touch maps straight onto the streamed frame (through the
                // zoom, StreamZoom.unzoomedPoint).
                InputOverlay(videoSize: sideAlone && client.sideVideoSize != .zero ? client.sideVideoSize : client.videoSize,
                             send: { client.sendInput($0) },
                             setOwnPointer: { client.setOwnPointer($0, from: $1) },
                             proxy: overlay,
                             isKeyboardShown: $keyboardShown,
                             latchedModifiers: ModifierLock.carried(latched, keyRowOnScreen: keys),
                             lockedModifiers: ModifierLock.carried(locked, keyRowOnScreen: keys),
                             onModifiersConsumed: { latched = ModifierLock.spent(locked: locked) },
                             sendGesture: { client.sendGesture($0, fingers: $1) },
                             macRepeatsKeys: { KeyTyping.macRepeats(keyRepeat: client.hostKeyRepeat) },
                             macTakesPinch: { PinchRouting.macTakes(client.hostPinch) },
                             macHasISOKeys: { ISOKeys.macHasThem(keyRepeat: client.hostKeyRepeat) },
                             readZoom: { [zoom] in zoom.zoom },
                             writeZoom: { [zoom] in zoom.set($0) })
                // Trackpad mode (TouchMode, #178): the whole picture is the Mac's trackpad, over the input view,
                // which still takes the Pencil, iPadOS's pointer and the keyboard (`pointerTouch`). Its clicks carry
                // the key row's latch and lock as the input view's touches do: none here, on the device's side (#268).
                if touchMode == .trackpad {
                    TrackpadView(send: { client.sendInput($0) },
                                 setPointer: { client.setOwnPointer($0, from: .trackpad) },
                                 feed: { let f = client.pointerFeedState; return (f.anchor, f.reseeds) },
                                 onFingers: { client.trackpadFingers($0) },
                                 latched: ModifierLock.carried(latched, keyRowOnScreen: keys),
                                 onModifiersConsumed: { latched = ModifierLock.spent(locked: locked) },
                                 locked: ModifierLock.carried(locked, keyRowOnScreen: keys),
                                 verticalSpan: nil,
                                 sendGesture: { client.sendGesture($0, fingers: $1) },
                                 overPicture: true,
                                 pointerTouch: { [overlay] in overlay.view?.takePointerTouch($0, $1, with: $2) })
                }
            }
            // Full screen's letterbox is black, as a film's; the panel's own grey otherwise.
            .background(hidden ? Color.black : Palette.panel)
            // A locked Mac: its cover over the picture (LockedMac), under the link's line.
            .overlay { LockedMacShade(client: client) }
            .overlay(alignment: .top) { LinkLineView(text: streamLine, lines: streamLineLines) }
            // Full screen: the picture as one element for VoiceOver, Switch Control and Voice Control.
            .overlay { HiddenPictureElement(hidden: hidden, mac: client.macName.isEmpty ? "The Mac" : client.macName,
                                            show: { showChrome(by: "an assistive technology") }) }
            .clipShape(streamShape(hidden))
            .overlay(streamShape(hidden).strokeBorder(Color.white.opacity(hidden ? 0 : 0.09), lineWidth: 1))
            // The panel itself, inside the padding: the size the host fits the Mac window to.
            .onGeometryChange(for: CGSize.self, of: { $0.size }, action: { panelSize = $0 })
            // Where it lies, for the lift over the keyboard: read only while nothing lifts it.
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }, action: { if !keyboardFit.active { restPanel = $0 } })
            .streamPanelFrame()
            // 8 pt all round; full screen, the room (the panel's frame is the room, in this area's space).
            .padding(hidden ? EdgeInsets(top: room.minY, leading: room.minX, bottom: max(0, screen.height - room.maxY),
                                         trailing: max(0, screen.width - room.maxX))
                            : EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - The link's line

/// The line over the stream while the link cannot carry the quality (docs/remote-bundle-plan.md §6.7):
/// a capsule at the top centre of the stream panel, 8 pt inside its top edge and at most the panel's
/// width less 32 pt, footnote text on the bar's colour; two lines at most, the text no larger than
/// xxLarge. It never takes a touch meant for the Mac, and comes and goes with a fade (with Reduce
/// Motion too). VoiceOver hears it once a spell (StreamScreen.updateLinkLine) and can read it here.
/// In the iPhone Duo's book pose it is centred on the leading page instead, off the fold
/// (docs/iphone-duo-plan.md).
struct LinkLineView: View {
    let text: String?
    /// Two lines for the link's words; the off-console view's take three (docs/off-console-plan.md).
    var lines = 2
    /// The Duo's hinge (iOS 27.1): with the fold, where the line goes.
    @Environment(\.duoEnvironment) private var duoEnvironment
    var body: some View {
        GeometryReader { geo in
            let page = DuoPosture.leadingPage(DuoPosture.read(geo, duoEnvironment).info(in: geo.size))
            line
                .frame(width: page ?? geo.size.width)
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .allowsHitTesting(false)
    }

    private var line: some View {
        ZStack {
            if let text {
                Text(text)
                    .font(.footnote)
                    .foregroundStyle(Palette.text)
                    .multilineTextAlignment(.center)
                    .lineLimit(lines)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule(style: .continuous).fill(Palette.bar.opacity(0.92)))
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .transition(.opacity)
                    .accessibilityAddTraits(.isStaticText)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, alignment: .top)
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.2), value: text)
    }
}

// MARK: - Under Settings

/// The stream screen's layouts while Settings covers them (docs/settings-pane-plan.md): hidden from VoiceOver and
/// the other assistive technologies, and otherwise as if the modifier were not there (iOS 18's `isEnabled:`, as
/// PortraitStreamScreen's `accessibilityHidden(while:)`: a plain `accessibilityHidden(false)` would show what the
/// layouts hide themselves). The same views either way, so nothing under the pane is built anew. Before iOS 18
/// the pane's modal trait alone keeps VoiceOver in it, as it kept it in the panel.
private struct HiddenUnderSettings: ViewModifier {
    let hidden: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.accessibilityHidden(true, isEnabled: hidden)
        } else {
            content
        }
    }
}

// MARK: - A locked Mac's cover

/// What covers the stream while the Mac shows nothing of itself (`StreamClient.lockShade`, LockedMac,
/// docs/locked-mac-plan.md): an opaque panel with why, then after the unlock "Unlocking…" until its
/// picture's first keyframe. The picture under it was removed at the lock (HEVCDisplayView.blank), and the
/// Mac streams a black placeholder meanwhile. It takes no touch: a paired device's keys and taps still
/// reach a locked screen, where the Mac takes them; off console the Mac drops them. VoiceOver reads it as
/// one element.
struct LockedMacShade: View {
    @ObservedObject var client: StreamClient

    var body: some View {
        ZStack {
            if let shade = client.lockShade {
                Palette.panel
                VStack(spacing: 10) {
                    if shade == .unlocking {
                        ProgressView().tint(Palette.muted)
                    } else {
                        Image(systemName: shade == .locked(.otherUser) ? "person.2.fill" : "lock.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(Palette.muted)
                            .accessibilityHidden(true)
                    }
                    Text(LockedMac.title(mac: client.macName, shade: shade))
                        .font(.headline)
                        .foregroundStyle(Palette.text)
                        .multilineTextAlignment(.center)
                    if let detail = LockedMac.detail(shade: shade, paired: client.settings.host?.sessionPaired) {
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(Palette.muted)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(24)
                .frame(maxWidth: 440)
                .accessibilityElement(children: .combine)
                .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.2), value: client.lockShade)
    }
}

// MARK: - Top bar

/// The landscape top bar's numbers. The inner display gets the Main board's roomy bar; the outer
/// display gets the Laptop board's compact one, which is 8 pt shorter and tighter all round — on a
/// 500 pt tall screen the bar is a sixth of everything there is, so every point it gives back is a
/// point of Mac. Every bar carries the Aa control (Noah, 2026-09-22: both orientations); it takes
/// one button's width and unfolds over its neighbours only while touched.
struct BarMetrics {
    let height: CGFloat
    let padding: CGFloat
    let gap: CGFloat
    let buttonWidth: CGFloat
    let buttonHeight: CGFloat
    let buttonSpacing: CGFloat      // between a button's icon and its label
    let thumbWidth: CGFloat
    let thumbHeight: CGFloat
    let thumbRadius: CGFloat
    let thumbSpacing: CGFloat
    let thumbPad: CGFloat
    let thumbFade: Double
    let showsTextSize: Bool

    static let regular = BarMetrics(height: 86, padding: 22, gap: 12,
                                    buttonWidth: 66, buttonHeight: 66, buttonSpacing: 4,
                                    thumbWidth: 104, thumbHeight: 66, thumbRadius: 10,
                                    thumbSpacing: 16, thumbPad: 10, thumbFade: 0.86,
                                    showsTextSize: true)

    static let compact = BarMetrics(height: 78, padding: 14, gap: 12,
                                    buttonWidth: 64, buttonHeight: 58, buttonSpacing: 3,
                                    thumbWidth: 92, thumbHeight: 58, thumbRadius: 9,
                                    thumbSpacing: 14, thumbPad: 10, thumbFade: 0.88,
                                    showsTextSize: true)
}

/// An iPhone on its side (Yoonseok, 2026-12-15: "some area not used around the curved edges on both side. I would like to
/// have the keyboard icon and the trackpad/touch icon statically appear here"): the touch mode in the left margin and the
/// keyboard in the right, the strips beside the picture that the sensor housing and the corners keep clear, below the
/// housing's middle. Whatever the bar does, they stay. `sendHome`: with an app beside the monitor shown, the touch-mode
/// button sends it home (as the bar's does).
private struct MarginButtons: View {
    let keyboardShown: Bool
    let toggleKeyboard: () -> Void
    let sendHome: (() -> Void)?
    /// Settings, at the strip's bottom (Yoonseok, 2026-12-15: "let's move the Settings icon on the bottom of the right
    /// strip"): the top bar leaves its own out while these show.
    var settingsOpen = false
    var toggleSettings: (() -> Void)? = nil
    @AppStorage(TouchMode.defaultsKey) private var touchModeRaw = TouchMode.direct.rawValue
    @ObservedObject private var external = ExternalPicture.shared

    /// The narrowest right margin that holds them.
    static let least: CGFloat = 36
    /// Whether they show now: an iPhone whose window has that margin on its right (on its side, by the housing or the
    /// corners). The top bar then leaves its own two out.
    static var shown: Bool {
        guard DuoLayout.phoneArrangement else { return false }
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        return (window?.safeAreaInsets.right ?? 0) >= least
    }

    var body: some View {
        GeometryReader { geo in
            // The reader ignores the safe area, so its insets are zero: the window's own.
            let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
            let right = window?.safeAreaInsets.right ?? 0
            // Both in the right strip, from the top: under the corner's curve and above the sensor housing's middle.
            if right >= MarginButtons.least {
                let x = geo.size.width - right / 2 - 2
                // With a monitor the picture's place is the trackpad whatever is stored: the button says so, greyed and
                // without a tap (Yoonseok, 2026-12-15: "on landscape with monitor, make it trackpad only with grayed out").
                let mode = external.active ? TouchMode.trackpad : TouchMode.stored(touchModeRaw)
                icon(mode.barSymbol, lit: false,
                     label: external.active ? "Touch mode: \(mode.title), with a display" : "Touch mode: \(mode.title). Tap to change.") {
                    if let sendHome { sendHome() } else { touchModeRaw = TouchMode.stored(touchModeRaw).other.rawValue }
                }
                .opacity(external.active ? Palette.greyedOut : 1)
                .disabled(external.active)
                .position(x: x, y: 32)   // level with the top bar's icons
                icon("keyboard", lit: keyboardShown, label: keyboardShown ? "Hide the keyboard" : "Show the keyboard",
                     action: toggleKeyboard)
                    .modifier(KeyboardButtonGate())
                    .position(x: x, y: 82)
                if let toggleSettings {
                    icon("gearshape", lit: settingsOpen, label: settingsOpen ? "Close settings" : "Settings",
                         action: toggleSettings)
                        .position(x: x, y: geo.size.height - 32)   // as far from the bottom as the first is from the top
                }
            }
        }
        .ignoresSafeArea()
    }

    private func icon(_ symbol: String, lit: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(lit ? Palette.accent : Palette.text.opacity(0.75))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

private struct TopBar: View {
    @ObservedObject var client: StreamClient
    let metrics: BarMetrics
    @Binding var keyboardShown: Bool
    @Binding var textScale: Double?
    @Binding var scaleOpen: Bool
    let settingsOpen: Bool
    let toggleKeyboard: () -> Void
    /// Opens or closes the Settings panel; the second argument says whether closing puts the
    /// keyboard back (see `StreamScreen.setSettings`).
    let setSettings: (_ open: Bool, _ restoreKeyboard: Bool) -> Void
    /// An app beside the monitor (SideApp): shows the app of that bundle id on this iPhone, or sends the shown one
    /// home with nil. Nil while there is none to pick (no external display, or a Mac that shows none).
    var pickSide: ((String?) -> Void)? = nil
    /// The list has a Desktop item, and the touch-mode button keeps its own work (an iPhone on its side with the
    /// picture on its own screen, where a touch or the trackpad works the shown app).
    var sideDesktop = false
    /// What the list's first item is: the desktop (no display: the desktop comes back to this screen), or an empty
    /// dashed square (with a display: nothing on this screen, the trackpad again).
    var sideHomeIsDesktop = true
    @AppStorage(TouchMode.defaultsKey) private var touchModeRaw = TouchMode.direct.rawValue
    @ObservedObject private var external = ExternalPicture.shared
    /// With a monitor: the trackpad whatever is stored, the button greyed (MarginButtons' note).
    private var barMode: TouchMode { external.active ? .trackpad : TouchMode.stored(touchModeRaw) }

    var body: some View {
        HStack(spacing: metrics.gap) {
            // The Apps button, the window thumbnails and the Menus button were here; this fork streams only the
            // Desktop (docs/steps/2026-12-13-desktop-only.md, "Stage 4"), so the buttons keep to the trailing end,
            // past the book pose's fold. With the desktop on an external display, the Mac's running apps (SideAppRow).
            if let pickSide {
                SideAppRow(client: client, height: metrics.buttonHeight, desktop: sideDesktop, homeIsDesktop: sideHomeIsDesktop, pick: pickSide)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer(minLength: 0)
            }

            // On an iPhone on its side both are in the right margin instead (MarginButtons; Yoonseok, 2026-12-15).
            if !MarginButtons.shown {
                // This fork (Yoonseok, 2026-12-14: "i need to access the touchmode(direct touch / trackpad) often"): the touch
                // mode, where Aa was; a tap changes it, as the Settings panel's control does (TouchMode.defaultsKey).
                button(open: false, symbol: barMode.barSymbol, label: barMode.barLabel,
                       accessibilityLabel: external.active ? "Touch mode: \(barMode.title), with a display" : "Touch mode: \(barMode.title). Tap to change.",
                       action: {
                           // An app beside the monitor on this iPhone (SideApp): the button sends it home, and the
                           // trackpad is back (Yoonseok, 2026-12-15).
                           // The list's Desktop item sends a shown app home, with or without a display (Yoonseok,
                       // 2026-12-15: "freeing the trackpad/touch"); this button only changes the mode.
                       if let pickSide, !sideDesktop, client.sideShown != nil { pickSide(nil); return }
                           touchModeRaw = TouchMode.stored(touchModeRaw).other.rawValue
                       })
                    .opacity(external.active ? Palette.greyedOut : 1)
                    .disabled(external.active)

                // No Aa here in this fork (Yoonseok, 2026-12-14: "I don't need the font control there"); `scaleOpen` stays false.

                button(open: keyboardShown, symbol: "keyboard", label: "Keyboard",
                       accessibilityLabel: keyboardShown ? "Hide the keyboard" : "Show the keyboard",
                       action: { setSettings(false, false); toggleKeyboard() })
                    .modifier(KeyboardButtonGate())

            }

            // The Desktop button was here; this fork streams only the Virtual Desktop, so there is no stop to step to
            // (docs/steps/2026-12-13-desktop-only.md, "Desktop button removed").

            // Leave's old slot: Disconnect is the Settings panel's pinned last row now. An iPhone on its side has it at
            // the bottom of the right margin (MarginButtons).
            if !MarginButtons.shown {
            button(open: settingsOpen, symbol: "gearshape", label: "Settings",
                   accessibilityLabel: settingsOpen ? "Close settings" : "Settings for \(client.macName.isEmpty ? "the Mac" : client.macName)",
                   action: { setSettings(!settingsOpen, true) })
                .opacity(scaleOpen ? 0 : 1)
                .allowsHitTesting(!scaleOpen)
            }
        }
        .animation(.easeOut(duration: 0.16), value: scaleOpen)
        .frame(height: metrics.height)
        .padding(.horizontal, metrics.padding)
        // The bar's colour runs to the screen edge; its contents stay inside the safe area.
        .background(Palette.bar.ignoresSafeArea(edges: .top))
    }

    private func button(open: Bool, symbol: String, label: String, accessibilityLabel: String,
                        action: @escaping () -> Void) -> some View {
        BarButton(open: open, width: metrics.buttonWidth, height: metrics.buttonHeight,
                  accessibilityLabel: accessibilityLabel, action: action) {
            VStack(spacing: metrics.buttonSpacing) {
                Image(systemName: symbol)
                    .font(.system(size: 22))
                    .foregroundStyle(open ? Palette.accent : Palette.text)
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(open ? Palette.accent : Palette.barLabel)
            }
        }
    }
}

// MARK: - Spotlight

/// Spotlight on the Mac: exactly ⌘Space, down then up. Whatever modifiers are latched never join
/// it — the button means Spotlight, not "space with whatever happens to be held".
enum Spotlight {
    /// The sparkle magnifier where the system has it. The Apps button already uses the plain
    /// magnifier, so the fallback must still look different from it.
    static let symbol: String = UIImage(systemName: "sparkle.magnifyingglass") != nil
        ? "sparkle.magnifyingglass" : "magnifyingglass.circle"

    static func press(send: (InputEvent) -> Void) {
        KeyChord.spotlight.forEach(send)
    }
}

/// A bar button: 66×66 in the roomy top bar, 64×58 in the compact one and the portrait window bar,
/// 56×50 with a 14 pt radius in the outer display's portrait bar, and 50 pt tall with its share of
/// the row's width in a phone's row 1.
struct BarButton<Content: View>: View {
    let open: Bool
    let width: CGFloat
    let height: CGFloat
    let radius: CGFloat
    let accessibilityLabel: String
    let action: () -> Void
    let content: () -> Content

    init(open: Bool, width: CGFloat = 66, height: CGFloat = 66, radius: CGFloat = 16,
         accessibilityLabel: String,
         action: @escaping () -> Void, @ViewBuilder content: @escaping () -> Content) {
        self.open = open
        self.width = width
        self.height = height
        self.radius = radius
        self.accessibilityLabel = accessibilityLabel
        self.action = action
        self.content = content
    }

    var body: some View {
        Button(action: action) {
            content()
                .frame(width: width, height: height)
                .background(RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(open ? Palette.controlOpen : Palette.control))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}

// MARK: - Text size control

/// The Aa control: a bar button that opens into a ruler while the finger is down, the way the
/// camera's zoom button opens into its dial and the Dynamic Island timer scrubs. The thumb stays
/// put at the button's centre and the ruler slides under it: six detents, Off and then 0.5× to 1.5×
/// in 0.25 steps, a tick of haptic at each. The bar fades the buttons next to it while `open` and
/// brings them back on release, when the chosen value is applied once (every change restarts the
/// stream, so nothing is sent mid-drag). A nil scale means the Mac window is not fitted: the leftmost
/// detent, Off, one step below 0.5× (`TextScale`; issue #179). Off is not offered while the virtual
/// display is on, where a nil scale is 1× (`offered`). Only a window is sized by it: while anything
/// else streams it is dimmed, its ruler never opens and VoiceOver hears why (`available`,
/// `TextScale.selectable`; Noah, 2026-10-29).
struct TextScaleControl: View {
    @Binding var scale: Double?
    @Binding var open: Bool
    var width: CGFloat = 66
    var height: CGFloat = 66
    var radius: CGFloat = 16
    /// Finger travel (and ruler spacing) per detent; smaller in the tighter bars so the ruler,
    /// centred on the button, stays inside the screen.
    var pointsPerStep: CGFloat = 44
    /// A fixed height for "Aa", and the space under it, so its value lines up with the labels of
    /// bar buttons whose symbols sit in a box of that height (a phone's row 1); nil: as tall as the
    /// text, 2 pt over the value (every bar that has always had it).
    var iconBox: CGFloat? = nil
    var iconSpacing: CGFloat = 2
    /// Whether the ruler has an Off detent (`TextScale.detents`, `TextScale.offersOff`).
    var offered = true
    /// Whether Aa can be used now (`TextScale.selectable`: only while a window streams). Otherwise
    /// dimmed, no ruler, a VoiceOver swipe changes nothing, and VoiceOver hears
    /// `TextScale.unavailableHint`; its value stays, for the next window.
    var available = true
    /// What VoiceOver hears while Aa cannot be used (the off-console view's own, else `TextScale.unavailableHint`).
    var unavailableHint = TextScale.unavailableHint

    var steps: [Double] { TextScale.detents(offered: offered) }
    /// Padding either side of the visible ruler; two detents show each side of the thumb.
    static let sliderInset: CGFloat = 30
    /// The ruler's frame shows two detents either side of the thumb, whatever the detents: Off's
    /// sixth slides in as the finger nears it. So every bar's ruler keeps the width it had with five,
    /// and a phone's row 1 the room it was laid out for (PhonePortraitLayout's `rulerSpans`).
    static let detentsEachSide = 2
    var sliderWidth: CGFloat { pointsPerStep * CGFloat(2 * Self.detentsEachSide) + Self.sliderInset * 2 }
    /// How much of itself a dimmed Aa shows.
    static let unavailableOpacity = 0.35

    @State private var live: Double = 1.0
    @State private var startValue: Double = 1.0
    /// Where the ruler has the scale now.
    private var position: Double { TextScale.position(of: scale, offered: offered) }
    @State private var startX: CGFloat = 0

    var body: some View {
        VStack(spacing: iconBox == nil ? 2 : iconSpacing) {
            if let iconBox {
                Text("Aa")
                    .font(.system(size: height >= 60 ? 19 : 17, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .frame(height: iconBox)
            } else {
                Text("Aa")
                    .font(.system(size: height >= 60 ? 19 : 17, weight: .semibold))
                    .foregroundStyle(Palette.text)
            }
            Text(TextScale.title(at: position))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.barLabel)
        }
        .opacity(available ? 1 : Self.unavailableOpacity)     // dimmed: Aa sizes a window, and none streams
        .frame(width: width, height: height)
        .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Palette.control))
        .opacity(open ? 0 : 1)
        .overlay {
            // Centred on the button: the thumb is where the finger came down.
            slider
                .opacity(open ? 1 : 0)
                .scaleEffect(open ? 1 : 0.6)
                .allowsHitTesting(false)
        }
        .zIndex(open ? 1 : 0)
        // A ruler asked open while Aa cannot be used (the harness's `-SillScaleOpen` over the Desktop)
        // folds at once; one open when the window stops streaming (closed on the Mac, the Desktop
        // picked from another device) folds without applying (`onChange(of: available)`, and `onEnded`
        // applies nothing while Aa cannot be used).
        .onChange(of: open, initial: true) { _, isOpen in
            guard isOpen else { return }
            if available { live = position } else { open = false }
        }
        .onChange(of: available) { _, now in if !now, open { withAnimation(.easeOut(duration: 0.2)) { open = false } } }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { g in
                    if !open {
                        startValue = position
                        live = startValue
                        startX = g.location.x
                        withAnimation(.spring(duration: 0.22, bounce: 0.15)) { open = true }
                    }
                    // The ruler follows the finger: dragging right raises the value, and the ticks
                    // slide left under the fixed thumb.
                    let dx = g.location.x - startX
                    let snapped = TextScale.snap(startValue + Double(dx / pointsPerStep) * 0.25, offered: offered)
                    if snapped != live {
                        UISelectionFeedbackGenerator().selectionChanged()
                        withAnimation(.easeOut(duration: 0.1)) { live = snapped }
                    }
                }
                .onEnded { _ in
                    // A plain tap on an untouched control changes nothing, and nor does a drag the
                    // stream left a window during.
                    if available, position != live { scale = TextScale.scale(at: live) }
                    withAnimation(.easeOut(duration: 0.2)) { open = false }
                },
            including: available ? .all : .none      // dimmed: a touch opens nothing
        )
        .onDisappear { open = false }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Text size")
        .accessibilityValue(TextScale.spoken(at: position))
        .accessibilityHint(available ? "" : unavailableHint)
        // Always adjustable, so Aa stays one view and one accessibility element when a window starts or
        // stops streaming: VoiceOver keeps its place on it, and the ruler's fold above runs. Dimmed, it
        // is what a disabled slider is ("dimmed, adjustable"): a swipe changes nothing. (Adding the
        // action only while Aa can be used made a new view and element at every change: the review of
        // #181.)
        .accessibilityAdjustableAction { direction in
            guard available else { return }
            switch direction {
            case .increment: scale = TextScale.scale(at: TextScale.step(from: position, up: true, offered: offered))
            case .decrement: scale = TextScale.scale(at: TextScale.step(from: position, up: false, offered: offered))
            @unknown default: break
            }
        }
        .disabled(!available)     // VoiceOver: "dimmed"
    }

    /// The ruler: a track with a tick and a label at each detent that slides so the live value sits
    /// under the fixed thumb; the ends fade out where they run past the frame (two detents each side).
    private var slider: some View {
        let w = sliderWidth
        let step = pointsPerStep
        let midX = w / 2
        let midY = height / 2 + 4
        func x(_ value: Double) -> CGFloat { midX + CGFloat((value - live) / 0.25) * step }
        let steps = self.steps
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Palette.controlOpen)
            ZStack(alignment: .topLeading) {
                Capsule().fill(Palette.barLabel.opacity(0.35))
                    .frame(width: step * CGFloat(steps.count - 1), height: 3)
                    .offset(x: x(steps[0]), y: midY - 1.5)
                ForEach(steps, id: \.self) { value in
                    Rectangle().fill(Palette.barLabel.opacity(0.6))
                        .frame(width: 2, height: 9)
                        .offset(x: x(value) - 1, y: midY - 4.5)
                    Text(value == TextScale.off ? "Off" : TextScale.number(value))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(value == live ? Palette.text : Palette.barLabel)
                        .frame(width: step, alignment: .center)
                        .offset(x: x(value) - step / 2, y: midY + 9)
                }
            }
            .frame(width: w, height: height, alignment: .topLeading)   // the mask below is sized to this
            .mask(
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                       .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                               startPoint: .leading, endPoint: .trailing)
            )
            Circle().fill(Palette.accent)
                .frame(width: 22, height: 22)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                .offset(x: midX - 11, y: midY - 11)
            // The live value over the thumb, where the finger does not cover it. In a 50 pt ruler
            // (a phone's row 1, the compact window bar) `midY - 34` put the top of its digits 2 pt
            // outside the clip; it sits where the 58 pt bars put it (1 pt above the frame's top,
            // the digits 2 pt inside), and in the taller bars as it always has.
            Text(TextScale.title(at: live))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.text)
                .frame(width: 60, alignment: .center)
                .offset(x: midX - 30, y: max(midY - 34, -1))
        }
        .frame(width: w, height: height, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    /// 0.5, 0.75, 1, 1.25, 1.5: trailing zeros dropped, and "1" rather than "1.0".
    static func label(_ scale: Double) -> String { TextScale.number(scale) }
}

// MARK: - Rows

/// One app row: icon, name, optional trailing count.
struct DrawerRow<Leading: View>: View {
    let height: CGFloat
    let highlighted: Bool
    let title: String
    let trailing: String?
    let action: () -> Void
    let leading: () -> Leading

    init(height: CGFloat, highlighted: Bool, title: String, trailing: String?,
         action: @escaping () -> Void, @ViewBuilder leading: @escaping () -> Leading) {
        self.height = height
        self.highlighted = highlighted
        self.title = title
        self.trailing = trailing
        self.action = action
        self.leading = leading
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                leading()
                Text(title)
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let trailing {
                    // Whole, on one line, whatever the title's length: the title truncates instead
                    // ("Not paired", "Update Sill" and "3 windows" hold a space).
                    Text(trailing)
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.muted)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 10)
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(highlighted ? Palette.control : Color.clear))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Larger Picture's view of what streams

extension PhonePortraitLayout.Streaming {
    /// What the Mac's window list says streams (`StreamClient.active`), as Larger Picture's rule
    /// (`PhonePortraitLayout.largerPicture(switchOn:streaming:)`) reads it.
    init(_ source: StreamSource) {
        switch source {
        case .none: self = .nothing
        case .desktop: self = .desktop
        case .window: self = .window
        }
    }
}
