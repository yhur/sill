import UIKit
import StreamProtocol

/// The thumb keyboard (this fork; Yoonseok, 2026-12-14: "i want the soft keyboard on th iphone/ipad side to be split
/// into two and transparent so the screen content can be seen", "quarter cicle each and thum friendly", "I want the
/// keys rather to have the same size"; docs/steps/2026-12-13-desktop-only.md, "Thumb keyboard"): Sill's own keys, drawn
/// as outlines over the picture in a quarter circle at each bottom corner, in place of iOS's keyboard while its switch
/// is on (`ThumbKeyboard.key`). Each key is a Mac key (InputEvent.key, as the key row's), so a shortcut is typed as on a
/// keyboard and the Mac's own input source makes the characters (Korean too); no autocorrection, no dictation.
///
/// The fan: the corner key (space on the left, return on the right), then four rings of 3, 5, 7 and 9 keys. A ring's
/// middle radius is `c` × its key count and each ring is 2`c` deep, so every key is the same size (π/2 × `c` along its
/// arc: 44 × 56 pt at the default reach of 280).
///
/// Touches off the keys go through to the picture (`point(inside:)`), so the trackpad works between the fans.
final class ThumbKeyboard {
    static let shared = ThumbKeyboard()

    /// The switch (Settings, "Thumb Keyboard"): the Keyboard button shows this keyboard, not iOS's.
    static let key = "Sill.thumbKeyboard"
    /// On an iPad alone (the user, 2026-12-14: "apply this keyboard only to ipad"): an iPhone keeps Apple's keyboard
    /// whatever the switch says, and its Settings panel has no row for it.
    static var offered: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    /// On unless turned off (the user, 2026-12-14: "now do the keyboard", after the iPad had it only behind a switch).
    static var on: Bool { offered && (UserDefaults.standard.object(forKey: key) as? Bool ?? true) }
    /// How far a fan reaches from its corner, in points (a Double in UserDefaults; else 280), and how solid a key's
    /// dark backing is (0…1; else 0.35: the user, 2026-12-14, "make the keys a little opaque"). No controls yet.
    static var reach: CGFloat {
        let set = UserDefaults.standard.double(forKey: "Sill.thumbKeyboardReach")
        return set >= 120 ? CGFloat(set) : 280
    }
    /// How far each fan's corner sits in from the screen's bottom corner, along both edges, in points (a Double in
    /// UserDefaults; else 100: the user's red arcs on the iPad, 2026-12-14, "they don't have to be at the corner"; 100 rather than the arcs' 88 so the inner row of seven keys fits under and beside the fan).
    static var inset: CGFloat {
        guard UserDefaults.standard.object(forKey: "Sill.thumbKeyboardInset") != nil else { return 100 }
        return CGFloat(min(max(UserDefaults.standard.double(forKey: "Sill.thumbKeyboardInset"), 0), 300))
    }
    static var opacity: CGFloat {
        guard UserDefaults.standard.object(forKey: "Sill.thumbKeyboardOpacity") != nil else { return 0.35 }
        return CGFloat(min(max(UserDefaults.standard.double(forKey: "Sill.thumbKeyboardOpacity"), 0), 1))
    }

    private weak var client: StreamClient?
    private var view: ThumbKeyboardView?
    var shown: Bool { view != nil }

    /// The session's client, and its end: the keyboard goes with the session. Any thread.
    func update(client: StreamClient) {
        DispatchQueue.main.async { [weak self] in
            self?.client = client
            if !client.connected { self?.hide() }
        }
    }

    /// The Keyboard button, while the switch is on. Main thread.
    func toggle() { shown ? hide() : show() }

    func show() {
        guard view == nil, let window = Self.window() else { return }
        let v = ThumbKeyboardView(frame: window.bounds)
        v.send = { [weak self] in self?.client?.sendFromKeyRow($0) }
        window.addSubview(v)
        view = v
    }

    func hide() {
        view?.letGoOfEverything()
        view?.removeFromSuperview()
        view = nil
    }

    /// The app's own window on the device's screen (never the external display's).
    private static func window() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.session.role == .windowApplication }
        let windows = scenes.flatMap(\.windows)
        return windows.first(where: \.isKeyWindow) ?? windows.first
    }
}

/// What a key does.
private enum ThumbKey: Equatable {
    case key(UInt16)
    case modifier(KeyModifiers)
    /// The left shift: a modifier that, held, offers 한/영 and caps on the two keys beside it.
    case leftShift
    case layer
    case empty
}

private struct ThumbSlot: Hashable {
    /// -1 the left fan, 1 the right.
    var side: Int
    /// 0 the corner key, 1…4 the rings outward.
    var ring: Int
    /// Along the ring from the bottom edge (0) up to the side edge.
    var index: Int
}

private enum ThumbLayout {
    /// The corner key, the modifiers' ring of three, and three rows of seven (the user, 2026-12-14: "let three lines
    /// have the same number of keys"). The rows' keys are all one size, so an inner row spans a wider angle than a
    /// quarter circle, into the room the fans' inset leaves beside and under them (`span`).
    static let counts = [1, 3, 7, 7, 7]

    /// A ring's first angle and each key's angle, from the bottom edge (0) up to the side edge (π/2): the corner key
    /// and the modifiers share the quarter; a row's key is as wide at its mid radius as the ring is deep, and the
    /// row is centred on the diagonal.
    static func span(_ ring: Int) -> (start: CGFloat, key: CGFloat) {
        let n = CGFloat(counts[ring])
        guard ring >= 2 else { return (0, .pi / 2 / n) }
        let key = 2 / CGFloat(2 * ring + 1)
        return (.pi / 4 - key * n / 2, key)
    }

    /// Each ring's labels: the left fan's from the side edge to the middle, the right's from the middle to the edge
    /// (so both read as a keyboard's rows do). Letters, then the 123 layer. Space is each fan's corner key and
    /// return ends the right fan's home row (the user, 2026-12-14); 123 took the right fan's ⌥ (my choice: the left
    /// fan has one).
    static let left: [[[String]]] = [
        [["space"], ["⌃", "⌥", "⌘"], ["-", "=", "Z", "X", "C", "V", "B"], ["⇧L", "⇥", "A", "S", "D", "F", "G"],
         ["esc", "`", "Q", "W", "E", "R", "T"]],
        [["space"], ["⌃", "⌥", "⌘"], ["-", "=", "F1", "F2", "F3", "F4", "F5"], ["⇧L", "⇥", "←", "↑", "↓", "→", "⌦"],
         ["esc", "`", "1", "2", "3", "4", "5"]],
    ]
    static let right: [[[String]]] = [
        [["space"], ["⌘", "⇧", "123"], ["N", "M", ",", ".", "/", "\\", "⌫"], ["H", "J", "K", "L", ";", "'", "⏎"],
         ["Y", "U", "I", "O", "P", "[", "]"]],
        [["space"], ["⌘", "⇧", "ABC"], ["F6", "F7", "F8", "F9", "F10", "\\", "⌫"], ["home", "end", "pg↑", "pg↓", ";", "'", "⏎"],
         ["6", "7", "8", "9", "0", "[", "]"]],
    ]

    static func label(_ slot: ThumbSlot, layer: Int) -> String {
        let rings = (slot.side < 0 ? left : right)[layer]
        let keys = rings[slot.ring]
        return slot.side < 0 ? keys[keys.count - 1 - slot.index] : keys[slot.index]
    }

    /// USB HID usages (keyboard page), as InputEvent.key carries them.
    static let usages: [String: UInt16] = {
        var u: [String: UInt16] = [
            "space": 0x2C, "⏎": 0x28, "esc": 0x29, "⌫": 0x2A, "⇥": 0x2B, "-": 0x2D, "=": 0x2E, "[": 0x2F, "]": 0x30,
            "\\": 0x31, ";": 0x33, "'": 0x34, "`": 0x35, ",": 0x36, ".": 0x37, "/": 0x38,
            "→": 0x4F, "←": 0x50, "↓": 0x51, "↑": 0x52, "home": 0x4A, "pg↑": 0x4B, "⌦": 0x4C, "end": 0x4D, "pg↓": 0x4E,
            "0": 0x27,
        ]
        for (i, c) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ".enumerated() { u[String(c)] = 0x04 + UInt16(i) }
        for i in 1...9 { u[String(i)] = 0x1D + UInt16(i) }
        for i in 1...10 { u["F\(i)"] = 0x39 + UInt16(i) }
        return u
    }()

    static func action(_ label: String) -> ThumbKey {
        switch label {
        case "⇧L": return .leftShift
        case "⇧": return .modifier(.shift)
        case "⌃": return .modifier(.control)
        case "⌥": return .modifier(.option)
        case "⌘": return .modifier(.command)
        case "123", "ABC": return .layer
        default: return usages[label].map { .key($0) } ?? .empty
        }
    }

    static func isLetter(_ usage: UInt16) -> Bool { (0x04...0x1D).contains(usage) }

    /// The left shift's own slot and, while it is held, the two beside it: 한/영 on the next key of its ring, caps on
    /// the key outside it (each one key away, so the thumb hardly moves).
    static let leftShift = ThumbSlot(side: -1, ring: 3, index: 6)
    static let inputSwitch = ThumbSlot(side: -1, ring: 3, index: 5)
    static let caps = ThumbSlot(side: -1, ring: 4, index: 6)
}

private final class ThumbKeyboardView: UIView {
    var send: ((InputEvent) -> Void)?

    private var layer_ = 0
    private var capsOn = false
    private var latched: KeyModifiers = []
    private var locked: KeyModifiers = []

    private struct Press {
        var slot: ThumbSlot
        var action: ThumbKey
        /// A key's down as it was sent, for its up.
        var usage: UInt16 = 0
        var modifiers: KeyModifiers = []
        /// A modifier's hold during which another key went down: no latch at its release.
        var used = false
        /// The left shift's finger: where it is now.
        var over: ThumbSlot?
    }
    private var presses: [ObjectIdentifier: Press] = [:]
    private let haptic = UIImpactFeedbackGenerator(style: .light)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isMultipleTouchEnabled = true
        contentMode = .redraw
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        isAccessibilityElement = false
    }
    required init?(coder: NSCoder) { fatalError() }

    // MARK: Geometry

    private struct Fans {
        var left: CGPoint
        var right: CGPoint
        var c: CGFloat
        var leftInset: CGFloat
        var rightInset: CGFloat
    }

    /// The fans' corners and size: at the screen's bottom corners, moved in past the Dynamic Island on the side an
    /// iPhone in landscape has it, and no larger than half the width or the height.
    private var fans: Fans {
        let safe = safeAreaInsets
        var l: CGFloat = 0, r: CGFloat = 0
        if UIDevice.current.userInterfaceIdiom == .phone, bounds.width > bounds.height {
            switch window?.windowScene?.interfaceOrientation {
            case .landscapeRight: l = max(0, safe.left - 7)
            case .landscapeLeft: r = max(0, safe.right - 7)
            default: break
            }
        }
        // Moved in from the corner by `inset`, less where the screen is too small for it and a fan of 200 points.
        let d = max(0, min(ThumbKeyboard.inset, (bounds.width - l - r) / 2 - 204, bounds.height - safe.top - 208))
        let reach = min(ThumbKeyboard.reach, (bounds.width - l - r) / 2 - d - 4, bounds.height - safe.top - d - 8)
        return Fans(left: CGPoint(x: l + d, y: bounds.height - d),
                    right: CGPoint(x: bounds.width - r - d, y: bounds.height - d),
                    c: max(reach, 100) / 10, leftInset: l, rightInset: r)
    }

    private func radii(_ ring: Int, _ c: CGFloat) -> (inner: CGFloat, outer: CGFloat) {
        ring == 0 ? (0, 2 * c) : (2 * c * CGFloat(ring), 2 * c * CGFloat(ring + 1))
    }

    private func slot(at p: CGPoint) -> ThumbSlot? {
        let f = fans
        for side in [-1, 1] {
            let o = side < 0 ? f.left : f.right
            var dx = side < 0 ? p.x - o.x : o.x - p.x
            let dy = o.y - p.y
            let inset = side < 0 ? f.leftInset : f.rightInset
            if dx < 0, dx >= -inset { dx = 0 }     // beside the island: the keys at the fan's edge
            let r = hypot(dx, dy)
            guard r <= 10 * f.c else { continue }
            let ring = r < 2 * f.c ? 0 : min(4, Int(r / (2 * f.c)))
            let n = ThumbLayout.counts[ring]
            let (start, key) = ThumbLayout.span(ring)
            let i = Int(((atan2(dy, dx) - start) / key).rounded(.down))
            guard i >= 0, i < n else { continue }
            return ThumbSlot(side: side, ring: ring, index: i)
        }
        return nil
    }

    /// Only the keys take touches: anything else goes to the picture under this view.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { slot(at: point) != nil }

    private func path(_ slot: ThumbSlot, _ f: Fans) -> (path: UIBezierPath, centre: CGPoint) {
        let o = slot.side < 0 ? f.left : f.right
        let (inner, outer) = radii(slot.ring, f.c)
        let (start, key) = ThumbLayout.span(slot.ring)
        let gap: CGFloat = 1.8
        let a = inner + (slot.ring == 0 ? 0 : gap), b = outer - gap
        let ga = slot.ring == 0 ? 0 : gap / ((a + b) / 2)
        let a0 = start + key * CGFloat(slot.index) + ga, a1 = start + key * CGFloat(slot.index + 1) - ga
        func pt(_ r: CGFloat, _ t: CGFloat) -> CGPoint {
            CGPoint(x: o.x + CGFloat(-slot.side) * r * cos(t), y: o.y - r * sin(t))
        }
        let p = UIBezierPath()
        let steps = 10
        for i in 0...steps {
            let t = a0 + (a1 - a0) * CGFloat(i) / CGFloat(steps)
            i == 0 ? p.move(to: pt(b, t)) : p.addLine(to: pt(b, t))
        }
        if slot.ring == 0 {
            p.addLine(to: o)
        } else {
            for i in 0...steps { p.addLine(to: pt(a, a1 + (a0 - a1) * CGFloat(i) / CGFloat(steps))) }
        }
        p.close()
        p.lineJoinStyle = .round
        return (p, pt(slot.ring == 0 ? b * 0.52 : (a + b) / 2, (a0 + a1) / 2))
    }

    // MARK: Drawing

    /// The finger on the left shift, if any: its two choices show.
    private var shiftPress: Press? { presses.values.first { $0.action == .leftShift } }

    private func shownLabel(_ slot: ThumbSlot) -> String {
        if shiftPress != nil {
            if slot == ThumbLayout.inputSwitch { return "한/영" }
            if slot == ThumbLayout.caps { return "caps" }
        }
        let l = ThumbLayout.label(slot, layer: layer_)
        return l == "⇧L" ? "⇧" : l
    }

    private var heldModifiers: KeyModifiers {
        presses.values.reduce(into: KeyModifiers()) { set, p in
            switch p.action {
            case .modifier(let m): set.formUnion(m)
            case .leftShift: set.formUnion(.shift)
            default: break
            }
        }
    }

    override func draw(_ rect: CGRect) {
        let f = fans
        let face = ThumbKeyboard.opacity
        let pressed = Set(presses.values.map(\.slot))
        let shift = shiftPress
        let held = heldModifiers
        let fontScale = f.c / 28
        for side in [-1, 1] {
            for ring in 0...4 {
                for index in 0..<ThumbLayout.counts[ring] {
                    let slot = ThumbSlot(side: side, ring: ring, index: index)
                    let (p, centre) = path(slot, f)
                    let label = shownLabel(slot)
                    var fill = UIColor.white.withAlphaComponent(0.10)
                    var dark = false
                    let choice = shift != nil && (slot == ThumbLayout.inputSwitch || slot == ThumbLayout.caps)
                    if choice {
                        fill = shift?.over == slot ? UIColor.systemBlue.withAlphaComponent(0.95) : UIColor.black.withAlphaComponent(0.75)
                    } else if pressed.contains(slot) {
                        fill = UIColor.white.withAlphaComponent(0.65); dark = true
                    }
                    switch ThumbLayout.action(ThumbLayout.label(slot, layer: layer_)) {
                    case .modifier(let m) where !choice:
                        if locked.contains(m) { fill = UIColor.systemBlue.withAlphaComponent(0.9); dark = false }
                        else if latched.contains(m) || held.contains(m) { fill = UIColor.systemBlue.withAlphaComponent(0.55); dark = false }
                    case .leftShift:
                        if locked.contains(.shift) || capsOn { fill = UIColor.systemBlue.withAlphaComponent(0.9); dark = false }
                        else if latched.contains(.shift) || held.contains(.shift) { fill = UIColor.systemBlue.withAlphaComponent(0.55); dark = false }
                    case .layer where layer_ == 1:
                        fill = UIColor.systemBlue.withAlphaComponent(0.55)
                    default: break
                    }
                    // A dark line under the light one, so a key shows over a white window and a dark one alike.
                    UIColor.black.withAlphaComponent(face).setFill(); p.fill()
                    UIColor.black.withAlphaComponent(0.45).setStroke(); p.lineWidth = 2.4; p.stroke()
                    fill.setFill(); p.fill()
                    UIColor.white.withAlphaComponent(0.92).setStroke(); p.lineWidth = 0.9; p.stroke()
                    var text = label
                    if slot == ThumbLayout.leftShift, capsOn { text = "⇪" }
                    let size: CGFloat = (text.count > 1 ? 12 : ("⇧⌃⌥⌘⏎⌫⇥⇪⌦".contains(text) ? 19 : 17)) * fontScale
                    let font = UIFont.systemFont(ofSize: max(size, 9), weight: .bold)
                    let box = (text as NSString).size(withAttributes: [.font: font])
                    let at = CGPoint(x: centre.x - box.width / 2, y: centre.y - box.height / 2)
                    if !dark {
                        (text as NSString).draw(at: at, withAttributes: [.font: font, .strokeColor: UIColor.black.withAlphaComponent(0.8),
                                                                         .strokeWidth: 18, .foregroundColor: UIColor.clear])
                    }
                    (text as NSString).draw(at: at, withAttributes: [.font: font, .foregroundColor: dark ? UIColor.black : UIColor.white])
                }
            }
        }
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let slot = slot(at: touch.location(in: self)) else { continue }
            let action = ThumbLayout.action(ThumbLayout.label(slot, layer: layer_))
            var press = Press(slot: slot, action: action)
            switch action {
            case .key(let usage):
                var modifiers = latched.union(locked).union(heldModifiers)
                if capsOn, ThumbLayout.isLetter(usage) { modifiers.insert(.shift) }
                press.usage = usage
                press.modifiers = modifiers
                KeyChord.down(usage, with: modifiers).forEach { send?($0) }
                latched = []
                for id in presses.keys { presses[id]?.used = true }   // a held modifier was used: no latch
            case .leftShift:
                press.over = slot
            case .layer:
                layer_ = 1 - layer_
            case .modifier, .empty:
                break
            }
            presses[ObjectIdentifier(touch)] = press
            haptic.impactOccurred()
        }
        setNeedsDisplay()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        var changed = false
        for touch in touches {
            let id = ObjectIdentifier(touch)
            guard let press = presses[id], press.action == .leftShift else { continue }
            let over = slot(at: touch.location(in: self))
            if over != press.over {
                presses[id]?.over = over
                changed = true
                if over == ThumbLayout.inputSwitch || over == ThumbLayout.caps { haptic.impactOccurred() }
            }
        }
        if changed { setNeedsDisplay() }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { end(touches, cancelled: false) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { end(touches, cancelled: true) }

    private func end(_ touches: Set<UITouch>, cancelled: Bool) {
        for touch in touches {
            guard let press = presses.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
            switch press.action {
            case .key:
                KeyChord.up(press.usage, with: press.modifiers).forEach { send?($0) }
            case .modifier(let m):
                if !cancelled, !press.used { tapped(m) }
            case .leftShift:
                guard !cancelled else { break }
                if press.over == ThumbLayout.inputSwitch {
                    // The Mac's "Select the previous input source": Control-Space.
                    KeyChord.press(0x2C, with: .control).forEach { send?($0) }
                } else if press.over == ThumbLayout.caps {
                    capsOn.toggle()      // this keyboard's own: shift with every letter
                } else if !press.used, press.over == press.slot {
                    tapped(.shift)
                }
            case .layer, .empty:
                break
            }
        }
        setNeedsDisplay()
    }

    /// A modifier tapped by itself: latched for the next key, locked at a second tap, off at a third.
    private func tapped(_ m: KeyModifiers) {
        if locked.contains(m) { locked.remove(m) }
        else if latched.contains(m) { latched.remove(m); locked.insert(m) }
        else { latched.insert(m) }
    }

    /// Every key this keyboard holds down on the Mac, up (the keyboard goes).
    func letGoOfEverything() {
        for press in presses.values {
            if case .key = press.action { KeyChord.up(press.usage, with: press.modifiers).forEach { send?($0) } }
        }
        presses = [:]
    }
}
