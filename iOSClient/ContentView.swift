import SwiftUI
import Network
import StreamProtocol

struct ContentView: View {
    @StateObject private var client = StreamClient()
    /// Tells the host what this device sees, once a second while connected.
    @StateObject private var statsReporter = ClientStatsReporter()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        root.onAppear { statsReporter.attach(to: client) }
            // This window's sound: a scene in the background is not heard, though another keeps the app
            // active (inactive is still on screen: Control Center over it, a headless simulator).
            .onChange(of: scenePhase, initial: true) { _, phase in client.sound.setSceneForeground(phase != .background) }
    }

    private var root: some View { app }

    private var app: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if client.connected {
                StreamScreen(client: client)
            } else {
                ConnectScreen(client: client)
            }
        }
        .preferredColorScheme(.dark)
        // Tells MacMenuHub which window shows this session: the iPad's menu bar shows its menus while
        // it is the app's one window.
        .background(WindowSessionObserver(client: client))
        .onAppear {
            #if DEBUG
            SecondWindow.openFromLaunchArgument()   // -SillSecondWindow 1
            #endif
            client.startBrowsing()
            client.startRemote()                 // saved Macs without a key are cleared; DEBUG pairing arguments
            #if DEBUG
            client.connectFromLaunchArgument()   // -SillConnect host:port, for the off-Bonjour test hosts
            Self.orientFromLaunchArgument()      // -SillOrientation landscape|portrait
            #endif
        }
        // sill://pair from the Camera, Messages or `xcrun simctl openurl`: a confirmation first.
        .onOpenURL { client.handleOpenURL($0) }
    }

    #if DEBUG
    /// `-SillOrientation landscape|portrait`: the normal app asks its window scene for that
    /// orientation at launch, so a phone simulator shows the real layout sideways, its safe areas
    /// included, with no hand on the simulator (the harness's fake screen has no insets).
    private static func orientFromLaunchArgument() {
        guard let raw = UserDefaults.standard.string(forKey: "SillOrientation") else { return }
        let mask: UIInterfaceOrientationMask = raw == "portrait" ? .portrait : .landscapeRight
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { error in
                print("orientation: \(raw) refused: \(error.localizedDescription)")
            }
        }
    }
    #endif
}

#if DEBUG
/// `-SillInputScript '<t> <step>; …'` (with `-SillLive 1`): input for the simulator gates of
/// docs/pointer-visibility-plan.md (S2–S5), which cannot put a finger on the simulator. `t` is
/// seconds since the session's first window list; a step is
/// * `down` — a finger lands on the portrait pad: a stroke starts, its cursor from the anchor;
/// * `pad DX,DY` — that finger moves DX, DY points (a stroke starts first if none is down);
/// * `lift` — it comes up;
/// * `click` — a tap on the pad: a click where its cursor is;
/// * `padscroll DX,DY` — two fingers on the pad: a scroll of DX, DY points in five steps, lifted at
///   600 pt/s (so it coasts), through the pad's own scroll path (Reverse Scrolling turns it around);
/// * `tap X,Y` — a finger's tap on the stream at that fraction of the frame (where the picture's zoom
///   shows it);
/// * `touch X,Y` — a finger's tap at that fraction of the picture's pane on screen, whatever the zoom
///   shows there; the console says where in the frame it went out (StreamZoom);
/// * `pinch FACTOR[@X,Y]` — two fingers 60 pt apart about that fraction of the pane (its middle without
///   one) moving to FACTOR times that apart, then lifted, through the stroke rule's own path (who owns
///   the stroke, the pinch, the settle at the lift: StreamZoom.Stroke); the console gives the zoom after;
/// * `drag DX,DY` — a finger dragged over the stream: a scroll of DX, DY points in five steps at the
///   picture's middle, lifted at 600 pt/s (so it coasts), through the finger pan's scroll path
///   (Reverse Scrolling turns it around);
/// * `key USAGE` — a hardware key (a HID usage), down and up: this device's pointer hides;
/// * `type TEXT` — the on-screen keyboard's typing: TEXT (one word) handed to the input view as the
///   keyboard hands it its keys (`insertText`), typed text for the Mac;
/// * `row USAGE` — a key of the portrait key row: what the sprite shows stays;
/// * `gesture NAME[,FINGERS]` — a three-finger (or four-finger) gesture a surface decided, through
///   `StreamClient.sendGesture` as a surface's decision goes (the switch, the Mac's `gestures`, the
///   Desktop first while a window streams): swipeUp, swipeDown, swipeLeft, swipeRight, pinch or
///   spread; the console says whether it went ("input script: t=… gesture swipeUp: sent");
/// * `esc [MODS]` — Esc through the stream's key command, as UIKit hands it the command, with MODS
///   (`shift+command` and the like), only while the input view takes Esc (it holds the keyboard and no
///   EscapeKey is on screen in its window); the console says whether it went;
/// * `scroll DX,DY` — the iPad's trackpad: a two-finger scroll of DX, DY points in five steps, lifted at
///   600 pt/s (so it coasts), through the scroll path its recognizer takes (iPadOS's own Natural
///   Scrolling has set its direction: Reverse Scrolling leaves it);
/// * `wheel DX,DY` — a mouse's wheel: the same steps as plain deltas, no gesture, no coast (and, as a
///   trackpad's, never turned around);
/// * `keyboard attach|detach` — a hardware keyboard attaching or going, as GameController says it;
/// * `orient landscape|portrait` — the scene asked for that orientation (an iPhone's);
/// * `pen hover|down|move|up,X,Y[,P[,ALT,AZ]]` and `pen away` — an Apple Pencil over the stream at
///   that fraction of the frame, with a pressure (0…1) and its altitude and azimuth in radians,
///   through the overlay's own Pencil path under its touch callbacks (docs/pencil-pressure-plan.md
///   §5.2): as a pen's (kind 45) or, with the switch off or a Mac that takes no pen, as the mouse
///   events those callbacks send; `away` ends its hover. The console says which ("input script:
///   t=… pen down,0.3,0.5,0.2: a pen's").
/// The pad and the overlay register themselves as they join a window, and each step calls their
/// own methods, so the feed, the anchor and the sprite get what a finger would give them. The
/// console prints "input script: t=… <step>" as each runs. Once per launch.
///
/// Only against a test host on this Mac (`refusal`): the steps send real input, and Sill.app, whose
/// home door admits loopback, would post it, clicking, typing and moving the Mac's real pointer. So
/// the session must have been dialled to a loopback address, and its first window list must carry
/// no `hostVersion` (Sill.app always sends one; SillHost and the bare SillMenuBar never do). The
/// gates start only `--synthetic` hosts, which post nothing; SillHost or the bare SillMenuBar without
/// `--synthetic` would post the input, so never point a script at one.
enum InputScript {
    enum Step: Equatable, CustomStringConvertible {
        case down, pad(dx: Double, dy: Double), lift, click, padScroll(dx: Double, dy: Double)
        case tap(x: Double, y: Double), drag(dx: Double, dy: Double), key(UInt16), type(String), row(UInt16)
        case touch(x: Double, y: Double), pinch(factor: Double, x: Double, y: Double)
        case gesture(TrackpadGestures.Gesture, fingers: Int)
        case esc(modifiers: String), scroll(dx: Double, dy: Double), wheel(dx: Double, dy: Double)
        case keyboard(attached: Bool), orient(String)
        /// hover, down, move, up or away, then X, Y and optionally P, ALT, AZ.
        case pen(String, [Double])

        var description: String {
            switch self {
            case .down: return "down"
            case .pad(let dx, let dy): return "pad \(dx),\(dy)"
            case .lift: return "lift"
            case .click: return "click"
            case .padScroll(let dx, let dy): return "padscroll \(dx),\(dy)"
            case .tap(let x, let y): return "tap \(x),\(y)"
            case .touch(let x, let y): return "touch \(x),\(y)"
            case .pinch(let factor, let x, let y): return "pinch \(factor)@\(x),\(y)"
            case .drag(let dx, let dy): return "drag \(dx),\(dy)"
            case .key(let usage): return "key \(usage)"
            case .type(let text): return "type \(text)"
            case .row(let usage): return "row \(usage)"
            case .gesture(let g, let fingers): return "gesture \(g.rawValue)" + (fingers == 3 ? "" : ",\(fingers)")
            case .esc(let modifiers): return "esc" + (modifiers.isEmpty ? "" : " \(modifiers)")
            case .scroll(let dx, let dy): return "scroll \(dx),\(dy)"
            case .wheel(let dx, let dy): return "wheel \(dx),\(dy)"
            case .keyboard(let attached): return "keyboard \(attached ? "attach" : "detach")"
            case .orient(let orientation): return "orient \(orientation)"
            case .pen(let what, let values): return "pen \(([what] + values.map { "\($0)" }).joined(separator: ","))"
            }
        }

        /// `esc`'s modifiers, "shift+command" and the like, as the key command's flags; nil when a name
        /// does not read.
        static func flags(_ names: String) -> UIKeyModifierFlags? {
            var flags = UIKeyModifierFlags()
            for name in names.split(separator: "+") where !name.isEmpty {
                switch name {
                case "shift": flags.insert(.shift)
                case "control", "ctrl": flags.insert(.control)
                case "option", "opt": flags.insert(.alternate)
                case "command", "cmd": flags.insert(.command)
                default: return nil
                }
            }
            return flags
        }
    }

    /// The portrait pad and the stream's overlay now in a window (TrackpadSurface, InputOverlayView).
    static weak var pad: TrackpadSurface?
    static weak var overlay: InputOverlayView?
    private static var started = false

    /// The steps of a script, in its order; nil when a step does not read.
    static func parse(_ text: String) -> [(at: Double, step: Step)]? {
        var steps: [(at: Double, step: Step)] = []
        for item in text.split(separator: ";") {
            let words = item.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard words.count >= 2, let at = Double(words[0]), at.isFinite, at >= 0 else { return nil }
            let pair = words.count == 3 ? words[2].split(separator: ",").compactMap { Double($0) } : []
            let step: Step
            switch (words[1], words.count) {
            case ("down", 2): step = .down
            case ("lift", 2): step = .lift
            case ("click", 2): step = .click
            case ("pad", 3) where pair.count == 2: step = .pad(dx: pair[0], dy: pair[1])
            case ("padscroll", 3) where pair.count == 2: step = .padScroll(dx: pair[0], dy: pair[1])
            case ("tap", 3) where pair.count == 2: step = .tap(x: pair[0], y: pair[1])
            case ("touch", 3) where pair.count == 2: step = .touch(x: pair[0], y: pair[1])
            case ("pinch", 3):
                let parts = words[2].split(separator: "@")
                guard parts.count <= 2, let factor = Double(parts[0]), factor > 0 else { return nil }
                let xy = parts.count == 2 ? parts[1].split(separator: ",").compactMap { Double($0) } : [0.5, 0.5]
                guard xy.count == 2 else { return nil }
                step = .pinch(factor: factor, x: xy[0], y: xy[1])
            case ("drag", 3) where pair.count == 2: step = .drag(dx: pair[0], dy: pair[1])
            case ("key", 3): guard let usage = UInt16(words[2]) else { return nil }; step = .key(usage)
            case ("type", 3): step = .type(words[2])
            case ("row", 3): guard let usage = UInt16(words[2]) else { return nil }; step = .row(usage)
            case ("gesture", 3):
                let parts = words[2].split(separator: ",").map(String.init)
                guard let g = TrackpadGestures.Gesture(rawValue: parts[0]), parts.count <= 2 else { return nil }
                let fingers = parts.count == 2 ? Int(parts[1]) : 3
                guard let fingers, fingers == 3 || fingers == 4 else { return nil }
                step = .gesture(g, fingers: fingers)
            case ("esc", 2): step = .esc(modifiers: "")
            case ("esc", 3): guard Step.flags(words[2]) != nil else { return nil }; step = .esc(modifiers: words[2])
            case ("scroll", 3) where pair.count == 2: step = .scroll(dx: pair[0], dy: pair[1])
            case ("wheel", 3) where pair.count == 2: step = .wheel(dx: pair[0], dy: pair[1])
            case ("keyboard", 3) where words[2] == "attach" || words[2] == "detach": step = .keyboard(attached: words[2] == "attach")
            case ("orient", 3) where words[2] == "landscape" || words[2] == "portrait": step = .orient(words[2])
            case ("pen", 3):
                let parts = words[2].split(separator: ",").map(String.init)
                let values = parts.dropFirst().compactMap { Double($0) }
                guard let what = parts.first, ["hover", "down", "move", "up", "away"].contains(what), values.count == parts.count - 1,
                      what == "away" ? values.isEmpty : [2, 3, 5].contains(values.count), values.allSatisfy(\.isFinite) else { return nil }
                step = .pen(what, values)
            default: return nil
            }
            steps.append((at, step))
        }
        return steps
    }

    /// Why the script must not run against this session, or nil when it may: it runs only when the
    /// session was dialled to a loopback address (`-SillConnect 127.0.0.1:PORT`, `::1:PORT`,
    /// `[::1]:PORT` or `localhost:PORT`; a Bonjour row, a saved Mac or any other address never is)
    /// and the host's first window list carries no `hostVersion`, which Sill.app always sends.
    /// (UserDefaults drops `[::1]:PORT`, a launch argument that starts like a property list but is
    /// not one; StreamClient.init puts it back from the command line.)
    static func refusal(endpoint: NWEndpoint?, hostVersion: String?) -> String? {
        guard let endpoint, isLoopback(endpoint) else {
            return "the session was not dialled to a loopback address (-SillConnect 127.0.0.1:PORT)"
        }
        if let hostVersion { return "the host says it is Sill \(hostVersion), which posts input to this Mac" }
        return nil
    }

    /// An address on this Mac's loopback: 127.0.0.0/8, ::1 (also as an IPv4-mapped address), or
    /// the name localhost.
    static func isLoopback(_ endpoint: NWEndpoint) -> Bool {
        guard case .hostPort(let host, _) = endpoint else { return false }
        switch host {
        case .ipv4(let address): return address.isLoopback
        case .ipv6(let address): return address.isLoopback || address.asIPv4?.isLoopback == true
        case .name(let name, _): return name.lowercased() == "localhost"
        @unknown default: return false
        }
    }

    /// The session's first window list is in (StreamClient): the script starts, once per launch,
    /// if `refusal` lets it.
    static func sessionListed(_ client: StreamClient) {
        let defaults = UserDefaults.standard
        guard !started, defaults.bool(forKey: "SillLive"), let text = defaults.string(forKey: "SillInputScript") else { return }
        started = true
        if let why = refusal(endpoint: client.connection?.endpoint, hostVersion: client.hostVersion) {
            print("input script: refused: \(why)")
            return
        }
        guard let steps = parse(text) else {
            print("input script: cannot read it: \(text)")
            return
        }
        print("input script: \(steps.count) steps")
        for (at, step) in steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + at) { [weak client] in
                guard let client else { return }
                run(step, at: at, client: client)
            }
        }
    }

    private static func run(_ step: Step, at: Double, client: StreamClient) {
        var done = true
        switch step {
        case .down: if let pad { pad.scriptDown() } else { done = false }
        case .pad(let dx, let dy): if let pad { pad.scriptMove(dx: dx, dy: dy) } else { done = false }
        case .lift: if let pad { pad.scriptLift() } else { done = false }
        case .click: if let pad { pad.scriptClick() } else { done = false }
        case .padScroll(let dx, let dy): if let pad { pad.scriptScroll(dx: dx, dy: dy) } else { done = false }
        case .tap(let x, let y): if let overlay { overlay.scriptTap(x: x, y: y) } else { done = false }
        case .touch(let x, let y):
            guard let overlay else { done = false; break }
            let went = overlay.scriptTouch(x: x, y: y)
            print(String(format: "input script: t=%.2f ", at) + "\(step): "
                  + (went.map { String(format: "went out at (%.4f, %.4f) of the frame", $0.x, $0.y) } ?? "the letterbox, or no picture: nothing sent")
                  + ", the zoom " + StreamScreen.zoomLine(overlay.zoom))
            return
        case .pinch(let factor, let x, let y):
            guard let overlay else { done = false; break }
            let zoom = overlay.scriptPinch(factor: factor, x: x, y: y)
            print(String(format: "input script: t=%.2f ", at) + "\(step): the zoom " + StreamScreen.zoomLine(zoom))
            return
        case .drag(let dx, let dy): if let overlay { overlay.scriptScroll(dx: dx, dy: dy, from: .finger) } else { done = false }
        case .key(let usage): if let overlay { overlay.scriptKey(usage) } else { done = false }
        case .type(let text): if let overlay { overlay.scriptType(text) } else { done = false }
        case .row(let usage):
            client.sendFromKeyRow(.key(hidUsage: usage, down: true, modifiers: 0))
            client.sendFromKeyRow(.key(hidUsage: usage, down: false, modifiers: 0))
        case .pen(let what, let v):
            guard let overlay else { done = false; break }
            let went = overlay.scriptPen(what, x: v.count > 1 ? v[0] : 0, y: v.count > 1 ? v[1] : 0, pressure: v.count > 2 ? v[2] : nil,
                                         altitude: v.count > 4 ? v[3] : nil, azimuth: v.count > 4 ? v[4] : nil)
            print(String(format: "input script: t=%.2f ", at) + "\(step): \(went)")
            return
        case .gesture(let g, let fingers):
            let went = client.sendGesture(g, fingers: fingers)
            print(String(format: "input script: t=%.2f ", at) + "\(step): " + (went ? "sent" : "not sent (the switch is off, or the Mac takes none)"))
            return
        case .esc(let names):
            let taken = overlay?.scriptEscape(Step.flags(names) ?? []) ?? false
            print(String(format: "input script: t=%.2f ", at) + "\(step): "
                  + (taken ? "the stream's key command sent it" : "not the stream's (it does not hold the keyboard, or an EscapeKey is on screen in its window)"))
            return
        case .scroll(let dx, let dy): if let overlay { overlay.scriptScroll(dx: dx, dy: dy, from: .trackpad) } else { done = false }
        case .wheel(let dx, let dy): if let overlay { overlay.scriptScroll(dx: dx, dy: dy, from: .wheel) } else { done = false }
        case .keyboard(let attached): HardwareKeyboardMonitor.shared.scriptSet(attached: attached)
        case .orient(let orientation):
            let mask: UIInterfaceOrientationMask = orientation == "portrait" ? .portrait : .landscapeRight
            for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { error in
                    print("input script: orient \(orientation) refused: \(error.localizedDescription)")
                }
            }
        }
        print(String(format: "input script: t=%.2f ", at) + (done ? "\(step)" : "\(step): nothing to take it in this layout"))
    }
}

/// `-SillSettingsScript '<t> <step>; …'`: the Settings panel's controls for the simulator gates, which
/// have no finger (docs/remote-bundle-plan.md S3): `t` is seconds since the session's first window
/// list; a step is `set K=V[,K=V]` (maxFPS, bitrate, captureScale, prioritizeSpeed, virtualDisplay,
/// sendAudio: a control's change, through `changeSettings` as the panel sends it), `suggestion` (the link
/// callout's button: the Mac's suggestion as the panel offers it, or nothing when it offers none),
/// `paste TEXT` (the clipboard's Paste, as the system's Paste control hands TEXT over, through
/// `sendClipboard`, the receipt, the ⌘V after it while Paste on ‹Mac› Right Away is on, and the note
/// included: docs/clipboard-plan.md) or `disconnect` (the panel's Disconnect, through `disconnect`:
/// with tiles on, the tile's fresh keyframe first). The console says "settings script: …" at each.
/// It runs in the normal app too, under InputScript's
/// guard: only a session dialled to a loopback address (a remote dial's winner through a relay
/// counts) whose host's first window list has no version, so never Sill.app's settings.
enum SettingsScript {
    private static var started = false

    static func sessionListed(_ client: StreamClient) {
        guard !started, let text = UserDefaults.standard.string(forKey: "SillSettingsScript") else { return }
        started = true
        if let why = InputScript.refusal(endpoint: client.connection?.endpoint, hostVersion: client.hostVersion) {
            print("settings script: refused: \(why)")
            return
        }
        for item in text.split(separator: ";") {
            let words = item.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard words.count >= 2, let at = Double(words[0]), at >= 0 else { print("settings script: cannot read \(item)"); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + at) { [weak client] in
                guard let client else { return }
                run(Array(words.dropFirst()), at: at, client: client)
            }
        }
    }

    private static func run(_ words: [String], at: Double, client: StreamClient) {
        let when = String(format: "settings script: t=%.2f ", at)
        switch words[0] {
        case "suggestion":
            let host = client.settings.host
            guard let callout = AwayCopy.callout(link: host?.link, away: host?.away, mac: client.macName), let button = callout.button else {
                print(when + "suggestion: the panel offers none now")
                return
            }
            print(when + "suggestion: the callout's button, “\(button.title)”")
            client.changeSettings(button.change)
        case "disconnect":
            // The panel's Disconnect, as its button calls it: with tiles on, the fresh keyframe first
            // (ConnectionList.freshPicture), then the session's end and the tile's picture.
            print(when + "disconnect")
            client.disconnect()
        case "paste" where words.count >= 2:
            // The Settings group's Paste (or the chip's), as the system's Paste control hands over
            // what it read: the rest of the step is the text (docs/clipboard-plan.md, the receipt).
            let text = words.dropFirst().joined(separator: " ")
            print(when + "paste \(text.utf8.count) bytes")
            client.sendClipboard([text])
        case "set" where words.count == 2:
            var change = HostSettingsChange()
            for pair in words[1].split(separator: ",") {
                let kv = pair.split(separator: "=", maxSplits: 1).map(String.init)
                guard kv.count == 2 else { continue }
                let on = ["1", "true", "on"].contains(kv[1])
                switch kv[0] {
                case "maxFPS": change.maxFPS = Int(kv[1])
                case "bitrate": change.bitrate = Int(kv[1])
                case "captureScale": change.captureScale = Double(kv[1])
                case "prioritizeSpeed": change.prioritizeSpeed = on
                case "virtualDisplay": change.virtualDisplay = on
                case "sendAudio": change.sendAudio = on
                default: print(when + "no setting \(kv[0])")
                }
            }
            print(when + "set \(words[1])")
            client.changeSettings(change)
        default:
            print(when + "cannot read \(words.joined(separator: " "))")
        }
    }
}
#endif

/// Before a Mac is picked: the Macs the browsers found and the saved ones they do not list, as
/// drawer-style rows that end in how each is reachable ("Wired", "Wi-Fi", or "Direct" for one
/// reached over peer-to-peer Wi-Fi; "Remote" for a saved Mac dialed through its VPN or the internet;
/// nothing when the device cannot tell), or, at home, in what a tap does first: "Not paired" (the
/// Mac shows a code), "Wired" for an unpaired Mac on the USB cable (it pairs by itself), "Update
/// Sill" (its Sill is too old for this build) (docs/home-pairing-plan.md §7.3); when none turns up
/// on the network, why, with Search Nearby; and Add a Mac… last, which unfolds the pairing card in
/// the column's place (docs/remote-access-plan.md §7.8, §7.10). When a tap's ask makes the Mac show
/// its code, the home card unfolds there instead, for that row (§7.5, §7.8). A saved Mac's row has a
/// menu: Connect or Connect Remotely, and Forget. Along the bottom, a footer says Sill needs its
/// free Mac app and where to get it, and links support and the privacy policy (App Review
/// guidelines 1.5, 2.1 and 5.1.1(i)). None of it shows while connected: the stream screen takes
/// this one's place (`ContentView`).
struct ConnectScreen: View {
    @ObservedObject var client: StreamClient
    @State private var adding: Bool
    /// The home card's Mac: a tap on its row asked, and the Mac shows its code (`homeAsk`). Kept
    /// through the pairing's end, "Paired with…", while the session after it comes up.
    @State private var homeCard: String?
    @State private var typed: Bool
    /// A field of the card has the keyboard.
    @State private var editing = false
    /// The DEBUG harness's stand-in for the camera (the simulator has none); nil on a device.
    let scannerOverride: CodeScanner.Mode?
    @AccessibilityFocusState private var titleFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The Duo's hinge (iOS 27.1): with the fold, where the column goes (ConnectLayout).
    @Environment(\.duoEnvironment) private var duoEnvironment
    /// Rows or tiles on the connect screen (ConnectionList): what the switch beside the title or a saved
    /// Mac's menu stored, nil while nothing is, which `ConnectionList.storedStyle` reads as the default
    /// (tiles). Written only by `toggleStyle`.
    @AppStorage(ConnectionList.styleKey) private var styleRaw: String?
    /// The saved Mac whose New Group… alert is up, and the name typed there.
    @State private var newGroupFor: String?
    @State private var newGroupName = ""

    private var style: ConnectionList.Style {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "SillConnectCase") == "tiles" { return .tiles }
        #endif
        return ConnectionList.storedStyle(styleRaw)
    }

    init(client: StreamClient, adding: Bool = false, typed: Bool = false, scannerOverride: CodeScanner.Mode? = nil) {
        self.client = client
        self.scannerOverride = scannerOverride
        _adding = State(initialValue: adding)
        _homeCard = State(initialValue: client.homeAsk.flatMap { $0.phase == .shown ? $0.name : nil })
        _typed = State(initialValue: typed)
    }

    /// A card is up in the rows' place: Add a Mac, or the home card.
    private var carded: Bool { adding || homeCard != nil }

    /// "Pair with Mac mini" over the home card; "Add a Mac" over Add a Mac and an outside link's
    /// confirmation.
    private var title: String {
        if client.pendingLink != nil || adding { return "Add a Mac" }
        if let mac = homeCard { return DiscoveryPolicy.HomeCopy.cardTitle(mac: mac) }
        return "Connect to a Mac"
    }

    private var device: String { StreamClient.deviceWord }
    private var scannerMode: CodeScanner.Mode { scannerOverride ?? CodeScanner.currentMode }
    /// Where the scanner cannot run (the simulator), the card starts on the typed path.
    private var scannerUsable: Bool { scannerOverride != nil || CodeScanner.isSupported }

    /// The least room between the column and the footer.
    private static let footerGap: CGFloat = 24
    /// How far a footer link's tap area reaches above and below its words: a footnote line is about
    /// 16 pt, so the area is about 44 pt tall at the default size. The layout never sees it (the
    /// Settings panel's Done does the same).
    private static let linkReach: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            let posture = DuoPosture.read(geo, duoEnvironment)
            let layout = ConnectLayout(size: geo.size, fold: posture.info(in: geo.size))
            // A field has the keyboard: the column goes to the top (the half-folded Duo's is already
            // in the top half), so Pair stays above the keyboard. The screen ignores the keyboard's
            // safe area below, so nothing else moves (the footer stays under the keyboard).
            let toTop = editing && !layout.topHalf
            // The column where it sat before there was a footer, and the footer along the bottom:
            // the footer never moves the title. Only a column that would come within the gap of the
            // footer rises to keep it; one too tall for that even at the top (many Macs on a phone
            // held sideways) scrolls above the footer, which stays in reach, as the Settings panel
            // keeps its header and foot. One scroll view whatever the fit, so a fit that changes
            // (the card's words folding while a field has the keyboard, a row more) never builds
            // the column anew: the card keeps its fields and its camera.
            VStack(spacing: 0) {
                ScrollView(.vertical) {
                    ColumnOverFooter(
                        // The Duo half-folded: centred above the fold, at most 500 pt tall, so nothing
                        // crosses it and the keyboard has the lower half (the footer stays along the
                        // bottom, under the keyboard while it is up); where the device reports the
                        // fold (iOS 27.1) the room above it is the scroll view's, so a long list
                        // scrolls there rather than run onto it. Elsewhere centred in the whole
                        // height, as before.
                        centreHeight: layout.topRoom.map { min($0, 500) } ?? geo.size.height,
                        visibleHeight: geo.size.height, scrollHeight: layout.roomAboveFold,
                        gap: Self.footerGap, atTop: toTop) {
                        column(layout)
                            .frame(width: carded && layout.short && !typed ? layout.sideBySideWidth : layout.columnWidth,
                                   alignment: .leading)
                            // Placed by its leading edge, not centred: the side-by-side card is wider
                            // than the rows, and centring it moved the title sideways as the card
                            // unfolded.
                            .padding(.leading, layout.columnX)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        // The footer's height, measured here; the one shown is the one below.
                        footer(layout)
                            .hidden()
                            .accessibilityHidden(true)
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicatorsFlash(onAppear: true)
                // A column that scrolls fades out above the footer instead of being cut off at it, and
                // keeps a little room before it. Both are in the gap, which a column that fits keeps
                // clear, so neither ever reaches one.
                .mask {
                    VStack(spacing: 0) {
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: Self.footerGap / 2)
                        Color.clear.frame(height: Self.footerGap / 2)
                    }
                }
                // The laptop pose: the room above the fold, and nothing between it and the footer.
                .frame(height: layout.roomAboveFold)
                if layout.roomAboveFold != nil { Spacer(minLength: 0) }
                footer(layout)
            }
            .duoLog(posture, size: geo.size, screen: "connect screen")
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .alert("New Group", isPresented: Binding(get: { newGroupFor != nil }, set: { if !$0 { newGroupFor = nil } })) {
            TextField("Name", text: $newGroupName)
            // A blank name, or Other (where the Macs with no group already are), names no group: Add
            // would only take the Mac out of the one it is in.
            Button("Add") { if let id = newGroupFor { client.setGroup(newGroupName, for: id) } }
                .disabled(ConnectionList.cleanGroup(newGroupName) == nil)
            Button("Cancel", role: .cancel) {}
        }
        // The switch beside the title or a saved Mac's menu: the list hides the pictures and keeps their
        // files, and tiles show them again at once (ConnectionList.previewPlan); none is taken while the
        // list shows (ConnectionList.takesPreview).
        .onChange(of: styleRaw) { _, raw in
            client.syncPreviews(to: ConnectionList.storedStyle(raw))
        }
        .onChange(of: client.pairing) { old, new in
            // Paired but no session came (10 s): the card closes, and the Mac is a saved row.
            if case .paired = old, new == .idle, !client.connected { fold() }
        }
        .onChange(of: client.homeAsk) { _, ask in
            if let ask, ask.phase == .shown {
                // The Mac shows its code: the home card for that row.
                if homeCard != ask.name { unfoldHome(ask.name) }
            } else if ask == nil, homeCard != nil {
                // The ask ended while the card was up. A pairing that went through keeps the card
                // ("Paired with…") until the session comes, or the 10 s above fold it.
                switch client.pairing {
                case .working, .paired: break
                case .idle, .failed: foldHome()
                }
            }
        }
        // VoiceOver hears each status line (§7.8): a remote dial and why it failed, a reconnect,
        // "Stopped trying…", "… is saved", Forget, and the line a session ended with (why the Mac
        // closed it), which is already set when this screen comes back. A changed Text alone is
        // never spoken, and the rows keep the focus.
        .onAppear {
            announce(client.status)
            // The style changed in another Sill window while this one streamed: its pictures follow it.
            client.syncPreviews(to: ConnectionList.storedStyle(styleRaw))
            #if DEBUG
            print("connect: \(style.rawValue) (Sill.connectionStyle \(styleRaw ?? "unset"))")
            scheduleStyleToggles()
            // `-SillAXDump <s>`: the connect screen's accessibility elements too, s seconds after it shows,
            // and `-SillAXAction '<label>|<action>'` half a second later.
            // Not once a session has taken the screen: the stream screen dumps itself.
            let dump = UserDefaults.standard.double(forKey: "SillAXDump")
            if dump > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + dump) { [client] in
                    if !client.connected { StreamScreen.accessibilityDump() }
                }
            }
            if dump > 0, let spec = UserDefaults.standard.string(forKey: "SillAXAction") {
                DispatchQueue.main.asyncAfter(deadline: .now() + dump + 0.5) { [client] in
                    if !client.connected { StreamScreen.accessibilityPerform(spec) }
                }
            }
            #endif
        }
        .onChange(of: client.status) { _, line in announce(line) }
    }

    /// Not the idle "Looking for Macs…" lines, which change as the search does.
    private func announce(_ line: String) {
        guard !line.isEmpty, line != StreamClient.lookingOnNetwork, line != StreamClient.lookingNearby else { return }
        AccessibilityNotification.Announcement(line).post()
    }

    /// The switch beside the title, and Show as List/Tiles in a saved Mac's menu: stores the other style,
    /// the person's choice from then on (ConnectionList.storedStyle), in every Sill window.
    private func toggleStyle() {
        styleRaw = style.toggled.rawValue
    }

    #if DEBUG
    /// `-SillStyleToggleAt <s>[,<s>…]`: at each of these seconds after the connect screen shows, the
    /// style is toggled as the switch beside the title toggles it (`toggleStyle`), so the gates, which
    /// have no finger, store a choice and see it across a relaunch. Once per run.
    private static var styleTogglesScheduled = false

    private func scheduleStyleToggles() {
        guard !Self.styleTogglesScheduled, let spec = UserDefaults.standard.string(forKey: "SillStyleToggleAt") else { return }
        Self.styleTogglesScheduled = true
        let times = spec.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        for at in times {
            DispatchQueue.main.asyncAfter(deadline: .now() + at) { [self] in
                let from = style
                toggleStyle()
                print("connect: \(from.rawValue) → \(from.toggled.rawValue) at \(at) s, as the switch beside the title does (Sill.connectionStyle \(UserDefaults.standard.string(forKey: ConnectionList.styleKey) ?? "unset"))")
            }
        }
    }
    #endif

    private func column(_ layout: ConnectLayout) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            // Leading, so the title never jumps sideways when the hint, a row or the card widens the
            // column. Vertically it is still centred (ColumnOverFooter): what adds height moves it up
            // by half as much. It wraps, never truncates, under the home card ("Pair with" and a
            // long Mac name).
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
                .accessibilityAddTraits(carded ? .isHeader : [])
                .accessibilityFocused($titleFocused)
                .frame(maxWidth: .infinity, alignment: .leading)
                // The switch between rows and tiles: a 44 pt target over the title's line, which it
                // overhangs above and below (an overlay, so the column is laid out as before it). Always
                // (Noah, 2026-10-27: "The list/tiles switch should always show"), whichever style is on
                // and whether or not a Mac is listed; only the card, which takes the title's place, and a
                // link's confirmation leave it out. #117 showed it for tiles alone while the list was the
                // default, which with tiles the default left someone with no Mac who chose the list no way
                // back.
                .overlay(alignment: .trailing) {
                    if !carded, client.pendingLink == nil {
                        Button {
                            toggleStyle()
                        } label: {
                            Image(systemName: style == .tiles ? "list.bullet" : "square.grid.2x2")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Palette.accent)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(style == .tiles ? "Show as list" : "Show as tiles")
                    }
                }

            if let link = client.pendingLink {
                LinkConfirmation(link: link, pair: {
                    // The card shows the pairing's progress; should it fail, the scanner (or the
                    // typed path where there is none) is there to try again. Add a Mac's card, even
                    // over the home card: the link may name another Mac.
                    typed = !scannerUsable
                    adding = true
                    client.confirmPendingLink()
                }, cancel: { client.cancelPendingLink() })
                .padding(.horizontal, 10)
                .padding(.top, 4)
            } else if adding {
                AddMacCard(client: client, layout: layout, typed: $typed, scannerMode: scannerMode, close: fold, editing: $editing)
                    .padding(.horizontal, 10)
                    .padding(.top, 4)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            } else if let mac = homeCard {
                AddMacCard(client: client, layout: layout, typed: $typed, scannerMode: scannerMode, close: fold, editing: $editing,
                           home: mac)
                    .padding(.horizontal, 10)
                    .padding(.top, 4)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            } else {
                rows(layout)
            }
        }
    }

    @ViewBuilder private func rows(_ layout: ConnectLayout) -> some View {
        Text(client.status)
            .font(.system(size: 13))
            .foregroundStyle(Palette.muted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
            .padding(.bottom, 4)

        // A file shared into Sill (StreamClient+Files) waits for a session that takes files: once there is one,
        // the stream's chip asks to send it; until then this line says so, with Cancel.
        if let shared = client.filesShared, !client.connected {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "square.and.arrow.up").foregroundStyle(Palette.muted).accessibilityHidden(true)
                Text(DeviceFilesCopy.sharedWaits(shared.names))
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.text)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button(DeviceFilesCopy.cancel) { client.cancelShared() }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .accessibilityLabel("Don’t send \(DeviceFilesCopy.what(shared.names))")
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 6)
        }

        // A Mac that no longer serves this version said so (GoodbyePolicy's "update", its words the
        // status line above): where to get the new one, while the status line still says why. Not
        // before Sill's App Store address is known (SillLinks): the words say what to do anyway.
        if let notice = client.notice, notice.storeLink, notice.text == client.status, let url = SillLinks.appStore {
            Link(destination: url) {
                Text("Update Sill in the App Store")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, 10)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the App Store.")
        }

        // Every row of one Mac in its group, a row taken for it by its name too (ConnectionList.tileMac).
        let sections = ConnectionList.sections(for: client.macs, macID: { ConnectionList.tileMac(macID: $0.macID, savedByName: $0.savedByName) },
                                               groups: client.macGroups)
        if style == .list, sections.count <= 1, sections.first?.title == nil {
            ForEach(client.macs) { mac in
                macRow(mac)
            }
        } else {
            ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                if let sectionTitle = section.title {
                    Text(sectionTitle)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                        .padding(.horizontal, 10)
                        .padding(.top, 4)
                        .accessibilityAddTraits(.isHeader)
                }
                if style == .tiles {
                    let cols = ConnectionList.columns(forWidth: layout.columnWidth, accessibleText: typeSize.isAccessibilitySize)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: cols), spacing: 10) {
                        ForEach(section.items) { mac in
                            macTile(mac)
                        }
                    }
                    .padding(.horizontal, 10)
                } else {
                    ForEach(section.items) { mac in
                        macRow(mac)
                    }
                }
            }
        }

        if client.showsNearbyHint {
            Text("Your Mac has to be on the same Wi\u{2011}Fi network as this \(device), or have Direct Wireless Connection turned on in Sill. Away from home, add it once with a code from your Mac.")
                .font(.system(size: 13))
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
            // Once the nearby search runs, a line in the button's place says so, whatever the
            // status line says (a disconnect's message stays there), at the button's height so
            // nothing moves.
            if client.searchingNearby {
                Text("Also looking nearby")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, 10)
            } else {
                Button(action: {
                    client.searchNearby()
                    // The button leaves from under VoiceOver's cursor: say what it started.
                    AccessibilityNotification.Announcement("Also looking nearby").post()
                }) {
                    Text("Search Nearby")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.horizontal, 10)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Also looks for a Mac with Direct Wireless Connection turned on, without a Wi\u{2011}Fi network.")
            }
        }

        // Always the last line, from the first frame, so nothing moves when it is needed.
        Button(action: unfold) {
            Text("Add a Mac…")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.accent)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.horizontal, 10)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Pairs this \(device) with a Mac so you can reach it away from home.")
    }

    /// A saved Mac's row or tile: Connect (a Remote row) or Connect Remotely (its network row, to
    /// try the VPN path at home), Group, Show as Tiles/List, Remove Preview Picture, and Forget.
    /// Other Macs' rows have no menu.
    @ViewBuilder private func menu(for mac: FoundMac) -> some View {
        if let id = mac.macID {
            if mac.route == .remote {
                Button { client.connect(to: mac) } label: { Label("Connect", systemImage: "globe") }
            } else if mac.route == .network {
                Button { client.connectRemotely(id) } label: { Label("Connect Remotely", systemImage: "globe") }
            }
            let currentGroup = ConnectionList.cleanGroup(client.macGroups[id])
            Menu {
                // One choice of None and the groups: the system's checkmark on the current one, and
                // VoiceOver's "selected".
                Picker("Group", selection: Binding(get: { currentGroup }, set: { client.setGroup($0, for: id) })) {
                    Text("None").tag(String?.none)
                    ForEach(ConnectionList.availableGroups(in: client.macGroups), id: \.self) { group in
                        Text(group).tag(String?.some(group))
                    }
                }
                .pickerStyle(.inline)
                Divider()
                Button { newGroupName = ""; newGroupFor = id } label: {
                    Label("New Group…", systemImage: "folder.badge.plus")
                }
            } label: {
                Label(currentGroup.map { "Group: \($0)" } ?? "Group", systemImage: "folder")
            }
            Button {
                toggleStyle()
            } label: {
                Label(style == .tiles ? "Show as List" : "Show as Tiles",
                      systemImage: style == .tiles ? "list.bullet" : "square.grid.2x2")
            }
            if style == .tiles, client.macPreviews[id] != nil {
                Button(role: .destructive) { client.removePreview(for: id) } label: {
                    Label("Remove Preview Picture", systemImage: "photo.badge.minus")
                }
            }
            let name = client.savedMac(id) != nil ? client.displayName(id) : mac.name
            Button(role: .destructive) { client.forget(id) } label: { Label("Forget \(name)", systemImage: "trash") }
        }
    }

    private func macRow(_ mac: FoundMac) -> some View {
        // The kind of link, never the Wi-Fi network's name: that needs Location access, which
        // Sill does not ask for (DiscoveryPolicy.method); "Remote" for a saved Mac dialed away
        // from home; at home, what a tap does first when it pairs ("Not paired", "Wired" over
        // the cable) or cannot connect ("Update Sill"), with VoiceOver's label and hint for it
        // (DiscoveryPolicy.RowWord). The row a tap's ask is waiting on is lit, as the drawer
        // lights the app on screen, while the status line says "Pairing with…".
        DrawerRow(height: 50, highlighted: asking(mac),
                  title: mac.name, trailing: mac.word,
                  action: { client.connect(to: mac) }) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.iconFallback)
                Image(systemName: "desktopcomputer")
                    .font(.system(size: 16))
                    .foregroundStyle(.white)
            }
            .frame(width: 32, height: 32)
        }
        .accessibilityLabel(rowLabel(mac))
        .accessibilityHint(rowHint(mac))
        .contextMenu { menu(for: mac) }
    }

    /// The row or tile a tap's ask is waiting on.
    private func asking(_ mac: FoundMac) -> Bool {
        client.homeAsk.map { $0.phase == .asking && $0.target.row == mac.id } ?? false
    }

    private func rowLabel(_ mac: FoundMac) -> String {
        mac.route == .remote ? "\(mac.name), Remote" : mac.homeWord.label(name: mac.name)
    }

    private func rowHint(_ mac: FoundMac) -> String {
        mac.route == .remote ? "Connects through your VPN or the internet."
            : mac.homeWord.hint(name: mac.name, device: device, direct: mac.direct)
    }

    private func macTile(_ mac: FoundMac) -> some View {
        let highlighted = asking(mac)
        // Every row of one Mac shows its one picture: Wired, Wi-Fi, Direct and Remote (ConnectionList.tileMac).
        let preview = ConnectionList.tileMac(macID: mac.macID, savedByName: mac.savedByName).flatMap { client.macPreviews[$0] }
        return Button(action: { client.connect(to: mac) }) {
            VStack(alignment: .leading, spacing: 0) {
                // The band sets the size; the picture fills it as an overlay, which never sizes the
                // tile, and is clipped to it. In the band's place, a picture wider than its cell (a
                // 16:9 or 2.39:1 screen) made the tile wider than its column.
                Rectangle()
                    .fill(Palette.iconFallback.opacity(0.35))
                    .frame(height: 92)
                    .overlay {
                        if let preview {
                            Image(uiImage: preview)
                                .resizable()
                                .scaledToFill()
                        } else {
                            Image(systemName: "desktopcomputer")
                                .font(.system(size: 24))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }
                    .clipped()
                VStack(alignment: .leading, spacing: 2) {
                    Text(mac.name)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if let word = mac.word {
                        Text(word)
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(highlighted ? Palette.accent.opacity(0.22) : Palette.control))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(highlighted ? Palette.accent.opacity(0.55) : Color.white.opacity(0.08), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(rowLabel(mac))
        .accessibilityHint(rowHint(mac))
        .contextMenu { menu(for: mac) }
    }

    private func unfold() {
        client.cancelHomeAsk()      // a tap's ask still waiting for its answer: Add a Mac is another way
        client.pairing = .idle
        typed = !scannerUsable
        withAnimation(reduceMotion ? .easeOut(duration: 0.18) : .spring(duration: 0.3, bounce: 0.1)) { adding = true }
        titleFocused = true
    }

    /// The Mac shows its code: its card, on the scanner (the typed path where there is none). The
    /// pairing is left as it is: the DEBUG gates type the code as the answer arrives.
    private func unfoldHome(_ mac: String) {
        typed = !scannerUsable
        editing = false
        withAnimation(reduceMotion ? .easeOut(duration: 0.18) : .spring(duration: 0.3, bounce: 0.1)) {
            adding = false
            homeCard = mac
        }
        titleFocused = true
    }

    /// Cancel, Esc and the escape gesture, on either card: the ask or pairing in flight stops, and
    /// the rows come back.
    private func fold() {
        client.cancelPairing()
        editing = false
        withAnimation(.easeOut(duration: 0.18)) {
            adding = false
            homeCard = nil
        }
        titleFocused = true
    }

    /// The home card's ask ended some other way: nothing left to cancel.
    private func foldHome() {
        editing = false
        withAnimation(.easeOut(duration: 0.18)) { homeCard = nil }
        titleFocused = true
    }

    // MARK: The footer

    /// For someone who found Sill here first, and for App Review: what else it needs, where to get
    /// it, where to get help, and the privacy policy; and this app's version, for a bug report. Muted
    /// and 13 pt like the status line, but it follows the text size, up to the Settings panel's cap
    /// (the column keeps its fixed sizes); it wraps, never truncates. Each link opens in Safari (a
    /// Link hands its URL to the environment's openURL), and VoiceOver reads it as a link. The
    /// addresses are SillLinks'.
    ///
    /// The version (VersionLine, docs/version-label-plan.md) sits at the footer's trailing edge, on a
    /// line the footer has wherever it fits there, so the footer is no taller for it and the column
    /// never moves for it (ColumnOverFooter measures this view): after "Needs the free Sill app on your
    /// Mac." (every screen from 390 pt wide at the default text size); else a line of its own under
    /// the links on one line; else, the links on two lines, beside Support and the privacy policy, or
    /// beside the download link, the shorter; else a line of its own under those. VoiceOver reads it
    /// last in the footer, wherever it is.
    private func footer(_ layout: ConnectLayout) -> some View {
        Group {
            if let version = VersionLabel.shown {
                ViewThatFits(in: .horizontal) {
                    // After the sentence; the links are on one line whenever this fits.
                    VStack(alignment: .leading, spacing: 8) {
                        atLineEnd(needsMac, version)
                        linksOnOneLine
                    }
                    // A line of its own under the links on one line.
                    VStack(alignment: .leading, spacing: 8) {
                        needsMac
                        linksOnOneLine
                        onItsOwnLine(version)
                    }
                    // The links on two lines: beside Support and the privacy policy, else beside the
                    // download link, the shorter.
                    VStack(alignment: .leading, spacing: 8) {
                        needsMac
                        VStack(alignment: .leading, spacing: 2 * Self.linkReach) {
                            downloadLink
                            atLineEnd(supportAndPrivacy, version)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        needsMac
                        VStack(alignment: .leading, spacing: 2 * Self.linkReach) {
                            atLineEnd(downloadLink, version)
                            supportAndPrivacy
                        }
                    }
                    // A line of its own under the two lines of links.
                    VStack(alignment: .leading, spacing: 8) {
                        needsMac
                        linksOnTwoLines
                        onItsOwnLine(version)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    needsMac
                    links
                }
            }
        }
        // One container, so VoiceOver can read the version after the links (VersionLine's sort
        // priority) where it is drawn beside the sentence above them.
        .accessibilityElement(children: .contain)
        .font(.footnote)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, 10)
        // Under the column's own edge and as wide as the rows, so the two line up; on a screen
        // narrower than 412 pt (a phone, a window in Slide Over) that is the screen's width less
        // the margins, so the links go to a second line rather than past the edge.
        .frame(width: layout.columnWidth, alignment: .leading)
        .padding(.leading, layout.columnX)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Room for the last link's tap area, which then stays on the screen.
        .padding(.bottom, Self.linkReach)
    }

    /// The least room between the version and the words before it on their line.
    private static let versionGap: CGFloat = 12

    /// The version at the end of a line of the footer, at its trailing edge. The gap is the version's
    /// own padding, so it is part of the line's width when ViewThatFits asks whether the line fits
    /// (the Spacer beside it asks for none). Read after the links (the footer is one container).
    private func atLineEnd(_ words: some View, _ version: VersionLabel) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            words
            Spacer(minLength: 0)
            VersionLine(label: version).padding(.leading, Self.versionGap).accessibilitySortPriority(-1)
        }
    }

    /// The version on a line of its own under the links, at the trailing edge, and behind them: the
    /// links' tap areas reach 14 pt below their words, into this line, as they reached below the
    /// footer's last line before.
    private func onItsOwnLine(_ version: VersionLabel) -> some View {
        VersionLine(label: version)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilitySortPriority(-1)
            .zIndex(-1)
    }

    private var needsMac: some View {
        Text("Needs the free Sill app on your Mac.")
            .foregroundStyle(Palette.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// All three on one line while they fit, else the download link over the other two, the lines
    /// far enough apart that their tap areas meet without overlapping. Upward the areas reach a
    /// little into the line above, which is plain text.
    private var links: some View {
        ViewThatFits(in: .horizontal) {
            linksOnOneLine
            linksOnTwoLines
        }
    }

    private var linksOnOneLine: some View {
        HStack(spacing: 0) {
            downloadLink
            linkSeparator
            supportAndPrivacy
        }
    }

    private var linksOnTwoLines: some View {
        VStack(alignment: .leading, spacing: 2 * Self.linkReach) {
            downloadLink
            supportAndPrivacy
        }
    }

    private var downloadLink: some View {
        footerLink("Get it at \(SillLinks.siteName)", to: SillLinks.download)
    }

    /// Support, then the privacy policy, on one line.
    private var supportAndPrivacy: some View {
        HStack(spacing: 0) {
            footerLink("Support", to: SillLinks.support)
            linkSeparator
            footerLink("Privacy Policy", to: SillLinks.privacy)
        }
    }

    /// The dot between two links on a line. VoiceOver skips it.
    private var linkSeparator: some View {
        Text(" · ")
            .foregroundStyle(Palette.muted)
            .accessibilityHidden(true)
    }

    private func footerLink(_ title: LocalizedStringKey, to url: URL) -> some View {
        Link(destination: url) {
            Text(title)
                .foregroundStyle(Palette.accent)
                // A link centres a label that wraps (a longer address); keep it on the footer's edge.
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, Self.linkReach)
                .contentShape(Rectangle())
        }
        .padding(.vertical, -Self.linkReach)
    }
}

/// This app's version and build, "Sill 0.6.2 (1400)" (VersionLabel), at the bottom of the connect
/// screen's footer and as the Settings panel's last line (Noah, 2026-11-11; docs/version-label-plan.md),
/// in the muted colour, at the size of the text around it (the footnote style both give it). One
/// element for VoiceOver, "Sill version 0.6.2, build 1400". A long press offers Copy (a context menu:
/// a tap and a scroll pass by), which puts the words shown on the clipboard for a bug report;
/// VoiceOver has it as an action. It wraps rather than truncate, on a screen too narrow for it.
struct VersionLine: View {
    let label: VersionLabel

    var body: some View {
        Text(label.text)
            .foregroundStyle(Palette.muted)
            .fixedSize(horizontal: false, vertical: true)
            .contextMenu {
                Button("Copy", systemImage: "doc.on.doc", action: copy)
            }
            .accessibilityLabel(label.spoken)
            .accessibilityAction(named: "Copy", copy)
    }

    private func copy() {
        UIPasteboard.general.string = label.text
    }
}

extension VersionLabel {
    /// This app's, from its bundle's Info.plist. DEBUG: `-SillAppVersion <v>` and `-SillAppBuild <b>`
    /// stand in for the bundle's values in the label alone (not the hello), so the harness photographs
    /// a long version or a missing one (an empty value) without another build.
    static let shown: VersionLabel? = {
        var info = Bundle.main.infoDictionary ?? [:]
        #if DEBUG
        if let v = UserDefaults.standard.string(forKey: "SillAppVersion") { info["CFBundleShortVersionString"] = v }
        if let b = UserDefaults.standard.string(forKey: "SillAppBuild") { info["CFBundleVersion"] = b }
        #endif
        return VersionLabel(info: info)
    }()
}

/// The connect screen's column inside the scroll view that sits above its footer. The column sits
/// where it would without a footer: centred in `centreHeight` (the whole height, or the Duo's top
/// half) or, while a field has the keyboard, at the top. A column that would come within `gap` of
/// the footer rises to keep it, but never closer than 16 pt to the top. The content is then exactly
/// the scroll view's height, so nothing scrolls; a column that cannot keep both makes the content
/// taller, with the same 16 pt above it, and scrolls. So at the switch the column neither moves nor
/// jumps: it rises until it is 16 pt from the top, and from there it scrolls.
///
/// The second subview is the footer again, hidden, which only gives the footer's height: the scroll
/// view is `visibleHeight` less that, and its content never learns its container's height. In the
/// Duo's laptop pose the scroll view is the room above the fold instead (`scrollHeight`).
private struct ColumnOverFooter: Layout {
    /// The height the column is centred in, from the top.
    let centreHeight: CGFloat
    /// The scroll view and the footer together: the screen's height.
    let visibleHeight: CGFloat
    /// The scroll view's own height when it is not the screen less the footer: the laptop pose's
    /// room above the fold.
    var scrollHeight: CGFloat? = nil
    let gap: CGFloat
    /// A field has the keyboard: the column at the top.
    let atTop: Bool
    /// The least room above the column, however it sits: risen, at the top or scrolling.
    private let topRoom: CGFloat = 16

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let (column, footer) = sizes(width: proposal.width, subviews) else { return .zero }
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? max(column.width, footer.width)
        let room = scrollHeight ?? (visibleHeight - footer.height)
        // A point short of the scroll view while it fits, so no rounding ever lets it scroll.
        return CGSize(width: width, height: fits(column: column.height, room: room) ? max(0, room - 1)
                                                                                   : topRoom + column.height + gap)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let (column, footer) = sizes(width: bounds.width, subviews) else { return }
        let room = scrollHeight ?? (visibleHeight - footer.height)
        let y: CGFloat
        if !fits(column: column.height, room: room) || atTop {
            y = topRoom
        } else {
            let centred = centreHeight / 2 - column.height / 2
            let clear = room - gap - column.height
            y = max(topRoom, min(centred, clear))
        }
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY + y), anchor: .topLeading,
                          proposal: ProposedViewSize(width: bounds.width, height: column.height))
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY), anchor: .topLeading,
                          proposal: ProposedViewSize(width: bounds.width, height: footer.height))
    }

    /// Whether the column keeps the room above it and the gap below without scrolling.
    private func fits(column: CGFloat, room: CGFloat) -> Bool {
        topRoom + column + gap <= room
    }

    /// The column's and the footer's heights at this width, each as tall as it wants.
    private func sizes(width: CGFloat?, _ subviews: Subviews) -> (CGSize, CGSize)? {
        guard subviews.count == 2 else { return nil }
        let proposal = ProposedViewSize(width: width, height: nil)
        return (subviews[0].sizeThatFits(proposal), subviews[1].sizeThatFits(proposal))
    }
}
