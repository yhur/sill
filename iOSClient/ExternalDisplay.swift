import UIKit
import Combine
import SwiftUI
import StreamProtocol

// MARK: - The picture on an external display (iPad and iPhone)
//
// An iPhone, and an iPad that cannot extend to an external display (every iPad without an M-series chip, the 2018 iPad
// Pro among them, and any iPad with Stage Manager off), mirrors its own screen there, letterboxed to the device's
// shape. iOS lets an app take that display over instead: it offers the app a scene of the role `.windowExternalDisplayNonInteractive`,
// and whatever the app puts in that scene's window replaces the mirror.
//
// Sill takes it for the picture alone:
// - the session's one display view (`StreamClient.displayView`, the video layer and the pointer sprite) moves into the
//   external window and fills it, the Mac's pointer drawn there as on the iPad;
// - the iPad keeps Sill's whole stream screen, its bar, keys and trackpad, and the picture's pane on it shows only the
//   picture's outline: touches, Apple Pencil and the iPad's pointer over that outline land where they would on the
//   picture (Touch Mode › Trackpad, in Settings, makes the whole pane a trackpad, the easiest way to work this way);
// - the viewport the Mac sizes the window or the Virtual Desktop to is the display's (its points, its shape, its
//   refresh), not the pane's, so the picture fills the display with no black bars.
//
// When the display goes, the view goes back into the pane and the pane's viewport goes to the Mac again.
//
// iPad and iPhone (`enabled`). `Sill.externalDisplayOff` (a Bool in UserDefaults) turns it off, so the device mirrors
// again.
// All of it main thread.

/// The external display's scene and the picture's place: the pane's holder on the iPad, or the display's window.
final class ExternalPicture: ObservableObject {
    static let shared = ExternalPicture()

    /// Whether Sill takes an external display over: on an iPad and an iPhone alike, unless `Sill.externalDisplayOff` is
    /// set. An iPad that extends to the display (an M-series iPad under Stage Manager) never gets this scene's role.
    static var enabled: Bool {
        !UserDefaults.standard.bool(forKey: "Sill.externalDisplayOff")
    }

    /// The longest side, in points, the viewport asks the Mac for. The Mac makes its displays at 2× (VirtualDesktopSize),
    /// so a 1080p display reported at 1920 × 1080 points streams at 3840 × 2160 pixels, which every iPad's decoder
    /// takes; a 4K display that reports 3840 × 2160 points would ask for 7680 pixels, more than an A12X decodes, so its
    /// shape is kept and its sides held to this. `Sill.externalDisplayMaxSide` (an Int in UserDefaults) changes it.
    static var maxSide: CGFloat {
        let set = UserDefaults.standard.integer(forKey: "Sill.externalDisplayMaxSide")
        return CGFloat(set >= 800 ? min(set, 4096) : 1920)
    }

    /// What the Mac is told about the external display.
    struct Display: Equatable {
        /// The picture's room, in points: the display's bounds, held to `maxSide`.
        var size: CGSize
        /// The display's own pixels and pixels a point (UIScreen's `nativeBounds` and `scale`).
        var pixels: CGSize
        var scale: CGFloat
        /// Its fastest rate (UIScreen's `maximumFramesPerSecond`): 60 on most monitors.
        var fps: Int
    }

    /// The external display, while Sill has its scene; nil otherwise.
    @Published private(set) var display: Display?
    /// Whether the picture is on the external display now (a display, and a session's view moved there). What the
    /// logic reads; `active` publishes it to SwiftUI a turn of the run loop later, since `settle` runs inside SwiftUI's
    /// own updates (StreamView.makeUIView), where publishing is not allowed.
    private(set) var onDisplay = false
    /// `onDisplay`, for SwiftUI (ZoomedStreamView resets the pane's zoom on it).
    @Published private(set) var active = false

    private weak var externalScene: UIWindowScene?
    private var externalWindow: UIWindow?
    private weak var externalHolder: ExternalPictureView?
    /// The session whose picture goes to the display: the one whose stream screen was hosted last.
    private weak var client: StreamClient?
    /// That session's pane on the iPad (the newest `StreamView`'s holder).
    private weak var paneHolder: PictureHolderView?
    private var videoSizeWatch: AnyCancellable?

    private init() {}

    // MARK: The display's scene

    /// iOS 27 offers an external display's scene only to an app that registered a scene accessory for it on a view
    /// controller of its main interface (`UISceneAccessory.externalNonInteractive`); without one the display mirrors
    /// the device, as an iPhone 15 Pro on iOS 27.2 did with only the Info.plist's role. iOS 26 and earlier connect the
    /// scene by themselves (the Info.plist's role), so this does nothing there. Each of Sill's own windows registers
    /// one on its root view controller as its scene first becomes active.
    func watchScenes() {
        guard #available(iOS 27.0, *) else { return }
        NotificationCenter.default.addObserver(forName: UIScene.didActivateNotification, object: nil,
                                               queue: .main) { [weak self] note in
            guard let scene = note.object as? UIWindowScene,
                  scene.session.role != .windowExternalDisplayNonInteractive else { return }
            self?.registerAccessory(in: scene)
        }
    }

    /// The root view controllers that registered one, so each does it once.
    private var accessoryRoots: [ObjectIdentifier: AnyObject] = [:]

    @available(iOS 27.0, *)
    private func registerAccessory(in scene: UIWindowScene) {
        guard Self.enabled else { return }
        for window in scene.windows {
            guard let root = window.rootViewController, accessoryRoots[ObjectIdentifier(root)] == nil else { continue }
            let configuration = UISceneConfiguration(name: "External Display",
                                                     sessionRole: .windowExternalDisplayNonInteractive)
            configuration.delegateClass = ExternalDisplaySceneDelegate.self
            let registration = root.registerSceneAccessory(.externalNonInteractive(sceneConfiguration: configuration))
            registration.isEnabled = true
            accessoryRoots[ObjectIdentifier(root)] = registration
            #if DEBUG
            print("external display: scene accessory registered on \(type(of: root)), available: \(registration.isAvailable)")
            #endif
        }
    }

    /// The external display's scene connected: a window of Sill's own fills it (the mirror ends), and the picture moves
    /// there if a session shows one. Returns the window for the scene delegate to keep.
    func connect(_ scene: UIWindowScene) -> UIWindow {
        let window = UIWindow(windowScene: scene)
        let controller = ExternalPictureController()
        window.rootViewController = controller
        window.backgroundColor = .black
        window.isHidden = false
        externalScene = scene
        externalWindow = window
        externalHolder = controller.holder
        Self.useNativeMode(scene.screen)
        #if DEBUG
        print("external display: connected, \(Self.describe(scene.screen))")
        #endif
        refresh()
        return window
    }

    /// The display's mode or size changed (another resolution chosen, the display re-detected).
    func screenChanged(_ scene: UIWindowScene) {
        guard scene === externalScene else { return }
        refresh()
    }

    /// The display went: the picture goes back into the pane, and the pane's viewport back to the Mac.
    func disconnect(_ scene: UIScene) {
        guard scene === externalScene else { return }
        #if DEBUG
        print("external display: disconnected")
        #endif
        externalWindow?.isHidden = true
        externalWindow = nil
        externalScene = nil
        externalHolder = nil
        refresh()
    }

    // MARK: The session

    /// A stream screen hosted `client`'s picture in `pane` (StreamView.makeUIView): the newest pane is where the
    /// picture goes back to, and `client` is the session whose picture the display shows.
    func register(client: StreamClient, pane: PictureHolderView) {
        if self.client !== client {
            // The session whose picture was on the display follows the Mac's pointer again.
            if let previous = self.client { previous.queue.async { previous.pictureOnExternalDisplay = false } }
            self.client = client
            videoSizeWatch = client.$videoSize.receive(on: DispatchQueue.main).sink { [weak self] _ in
                self?.paneHolder?.setNeedsLayout()
            }
        }
        paneHolder = pane
        settle()
    }

    /// The scene a session's picture belongs to: the iPad's pane while the picture shows on the display (whose own
    /// scene never takes input and never comes to the front), else nil (the view's own window says).
    func paneScene(for client: StreamClient) -> UIWindowScene? {
        guard onDisplay, client === self.client else { return nil }
        return paneHolder?.window?.windowScene
    }

    /// Whether an external display takes Sill's picture: Sill has its scene (`display`), and taking it over is on. The
    /// picture goes there as soon as a session's stream screen is hosted (`settle`), so a device never asks for the Mac's
    /// own screen while one is attached (MacScreen.asks; the hello and every viewport read this).
    var takesPicture: Bool { Self.enabled && display != nil }

    /// `v`, a viewport for `client`, as the Mac should have it: the display's while the picture shows there (its
    /// points held to `maxSide`, its shape, its rate, its screen; the Aa scale and the pointer flag as they were),
    /// else `v` itself.
    func viewport(_ v: Viewport, for client: StreamClient) -> Viewport {
        guard onDisplay, client === self.client, let display else { return v }
        var out = v
        out.width = Double(display.size.width)
        out.height = Double(display.size.height)
        // Sill's controls never cover the display: the room is the whole of it.
        out.room = ViewportRoom(width: out.width, height: out.height)
        out.fps = min(v.fps ?? 60, max(30, display.fps))
        out.screen = displayScreen
        return out
    }

    /// The display's facts for the viewport's `screen`: not an iPhone's, so the Mac sizes it by points.
    var displayScreen: ViewportScreen? {
        guard let display else { return nil }
        return ViewportBounds.screen(ViewportScreen(pixelWidth: Int(display.pixels.width.rounded()),
                                                    pixelHeight: Int(display.pixels.height.rounded()),
                                                    scale: Double(display.scale), phone: false))
    }

    // MARK: Placing the picture

    /// Measures the display again and puts the picture where it belongs; tells the Mac when that changed.
    private func refresh() {
        let measured = externalScene.map { Self.measure($0.screen) }
        if measured != display { display = measured }
        settle()
    }

    /// Puts the session's display view in the display's window while there is one, else back in the newest pane, and
    /// re-sends the session's viewport when the picture changed places (or the display its size).
    private func settle() {
        let wasOnDisplay = onDisplay
        let old = lastSent
        guard let client else {
            externalHolder?.showsIdle = true
            publish(false)
            return
        }
        let view = client.displayView
        let there = display != nil && externalHolder != nil
        let target: UIView? = there ? externalHolder : paneHolder
        if let target, view.superview !== target {
            view.removeFromSuperview()
            view.frame = target.bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            target.insertSubview(view, at: 0)
            // A layer moved to another screen may have been interrupted: looked at on the render queue, as when its
            // window becomes active, so a still window's picture is asked for again (KeyframeRecovery).
            client.queue.async { view.checkLayer("as it moved to " + (there ? "the external display" : "the iPad")) }
        }
        externalHolder?.showsIdle = !there
        paneHolder?.showsOutline = there
        if there {
            // The pointer sprite at its own size: the display shows the whole picture, never the pane's zoom.
            view.setZoom(StreamZoom())
        }
        publish(there)
        client.queue.async { client.pictureOnExternalDisplay = there }
        client.renderPointer()   // the device's arrow goes as the picture moves to the display, and comes back
        lastSent = there ? display : nil
        if wasOnDisplay != there || old != lastSent {
            #if DEBUG
            print("external display: the picture " + (there ? "on the display, \(display.map { "\(Int($0.size.width))×\(Int($0.size.height)) pt at \($0.fps) Hz" } ?? "")" : "back in the pane"))
            #endif
            client.resendPaneViewport()
        }
    }
    /// The display the Mac was last told about through `settle` (nil: the pane).
    private var lastSent: Display?

    private func publish(_ now: Bool) {
        onDisplay = now
        DispatchQueue.main.async { [weak self] in
            guard let self, self.active != self.onDisplay else { return }
            self.active = self.onDisplay
        }
    }

    /// iOS may drive a display in a mode of another shape than its panel (a 2560×1440 signal to a monitor whose own mode is
    /// 1920×1080), which the monitor then letterboxes itself, black bars Sill cannot see. The display's preferred mode
    /// is asked for instead (`Sill.externalDisplayKeepMode` keeps iOS's choice). Seen on a Samsung monitor with a 2018
    /// iPad Pro: 2560×1440 at first, 1920×1080 preferred.
    private static func useNativeMode(_ screen: UIScreen) {
        guard !UserDefaults.standard.bool(forKey: "Sill.externalDisplayKeepMode"),
              let preferred = screen.preferredMode, screen.currentMode != preferred,
              screen.availableModes.contains(preferred) else { return }
        screen.currentMode = preferred
    }

    private static func measure(_ screen: UIScreen) -> Display {
        var size = screen.bounds.size
        let long = max(size.width, size.height)
        if long > maxSide {
            let shrink = maxSide / long
            size = CGSize(width: (size.width * shrink).rounded(), height: (size.height * shrink).rounded())
        }
        let native = screen.nativeBounds.size
        let pixels = native.width > 0 && native.height > 0 ? native
            : CGSize(width: screen.bounds.width * screen.scale, height: screen.bounds.height * screen.scale)
        return Display(size: size, pixels: pixels, scale: screen.scale, fps: max(30, screen.maximumFramesPerSecond))
    }

    #if DEBUG
    private static func describe(_ screen: UIScreen) -> String {
        "\(Int(screen.bounds.width))×\(Int(screen.bounds.height)) pt at \(screen.scale)×, "
            + "\(Int(screen.nativeBounds.width))×\(Int(screen.nativeBounds.height)) px, \(screen.maximumFramesPerSecond) Hz"
    }
    #endif
}

// MARK: - The display's scene delegate

/// The delegate of the external display's scene (`SillAppDelegate.application(_:configurationForConnecting:options:)`
/// names it for the `.windowExternalDisplayNonInteractive` role).
final class ExternalDisplaySceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        window = ExternalPicture.shared.connect(scene)
    }

    func windowScene(_ windowScene: UIWindowScene, didUpdate previousCoordinateSpace: UICoordinateSpace,
                     interfaceOrientation previousInterfaceOrientation: UIInterfaceOrientation,
                     traitCollection previousTraitCollection: UITraitCollection) {
        ExternalPicture.shared.screenChanged(windowScene)
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        ExternalPicture.shared.disconnect(scene)
        window = nil
    }
}

// MARK: - The display's window

/// The external display's root: black, the picture filling it, and a line while no session shows a picture.
final class ExternalPictureController: UIViewController {
    let holder = ExternalPictureView()

    override func loadView() { view = holder }
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
}

/// The external display's view: the session's display view fills it (ExternalPicture.settle adds it).
final class ExternalPictureView: UIView {
    private let idle = UILabel()

    /// The line while no session's picture is here.
    var showsIdle = true {
        didSet { idle.isHidden = !showsIdle }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        idle.text = "Connect to a Mac in Sill on your iPad"
        idle.textColor = UIColor(white: 0.6, alpha: 1)
        idle.font = .preferredFont(forTextStyle: .title2)
        idle.textAlignment = .center
        idle.numberOfLines = 0
        addSubview(idle)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        idle.frame = bounds.insetBy(dx: 40, dy: 40)
        bringSubviewToFront(idle)
        for sub in subviews where sub is HEVCDisplayView { sub.frame = bounds }
    }
}

// MARK: - The pane's holder on the iPad

/// What `StreamView` hosts: the session's display view while the picture shows on the iPad; while it shows on the
/// external display, the picture's outline (the rect a touch or the pointer maps into: InputOverlay's `videoRect`) and
/// a line saying where the picture is.
final class PictureHolderView: UIView {
    weak var client: StreamClient?
    private let outline = CAShapeLayer()
    private let note = UILabel()

    var showsOutline = false {
        didSet {
            guard showsOutline != oldValue else { return }
            outline.isHidden = !showsOutline
            note.isHidden = !showsOutline
            setNeedsLayout()
        }
    }

    init(client: StreamClient) {
        self.client = client
        super.init(frame: .zero)
        backgroundColor = .black
        // As the display view: the input view over the pane takes every touch.
        isUserInteractionEnabled = false
        outline.fillColor = UIColor(white: 0.08, alpha: 1).cgColor
        outline.strokeColor = UIColor(white: 0.35, alpha: 1).cgColor
        outline.lineWidth = 1
        outline.lineDashPattern = [6, 4]
        outline.isHidden = true
        layer.addSublayer(outline)
        note.text = "Showing on the external display. Use this as a trackpad."
        note.textColor = UIColor(white: 0.55, alpha: 1)
        note.font = .preferredFont(forTextStyle: .callout)
        note.textAlignment = .center
        note.numberOfLines = 0
        note.isHidden = true
        addSubview(note)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        for sub in subviews where sub is HEVCDisplayView { sub.frame = bounds }
        guard showsOutline else { return }
        let size = client?.videoSize ?? .zero
        var rect = HEVCDisplayView.videoRect(in: bounds, videoSize: size, screenScale: window?.screen.scale)
        if rect.width <= 0 || rect.height <= 0 { rect = bounds.insetBy(dx: 8, dy: 8) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        outline.path = UIBezierPath(rect: rect.insetBy(dx: 0.5, dy: 0.5)).cgPath
        CATransaction.commit()
        note.frame = rect.insetBy(dx: 16, dy: 16)
        bringSubviewToFront(note)
    }
}

// MARK: - The session's side

extension StreamClient {
    /// The window scene this session's picture belongs to: the iPad's, also while the picture itself shows on the
    /// external display (whose scene never takes input). What every "is the picture in front" check asks.
    var pictureScene: UIWindowScene? {
        ExternalPicture.shared.paneScene(for: self) ?? displayView.window?.windowScene
    }
}
