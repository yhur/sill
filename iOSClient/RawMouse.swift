import GameController
import ObjectiveC
import UIKit
import StreamProtocol

/// The mouse as it is (Yoonseok, 2026-12-14: "don't ever capture, interpret and act on it, rather just send them all to
/// mac without doing anything on the ipad if it is mouse event"; docs/steps/2026-12-13-desktop-only.md, "The mouse as it
/// is"). GameController reports a connected mouse before iOS makes a pointer or touches of it (GCMouse): its travel,
/// every button and its wheel. While a session's Mac takes them (`MouseButtons.hostTakesRaw`), each goes to the Mac as it
/// comes (`InputEvent.mouseMove`, `.mouseButton`, `.mouseWheel`), the travel summed over at most `flushEvery`, and this
/// device acts on none of it: the trackpad and the picture leave every mouse touch alone (`active`), and an iPad locks its
/// own pointer (PointerLock), so iPadOS draws none and hands no touch on. An iPhone's AssistiveTouch must be off, or iOS
/// still draws its pointer and makes touches of its clicks. Main thread (GameController's handlers run on the main queue).
final class RawMouse {
    static let shared = RawMouse()

    /// The mouse is passed on as it is now: a GCMouse connected and the session's Mac takes it. The trackpad and the
    /// picture leave every mouse touch alone while this is true.
    private(set) var active = false
    /// On an iPhone only the mouse's travel comes from GameController. iOS hands an app there nothing of a mouse with
    /// AssistiveTouch off, and with it on only its travel and its right, back and forward buttons (yPhone's log,
    /// 2026-12-14: the left button, the wheel and its click never, read directly too; the thumb button has no control).
    /// So its buttons and wheel are AssistiveTouch's taps there, every one of them, read only as "button N down or up" and
    /// pressed where the Mac's pointer is (TrackpadSurface), and none is sent from here, or right, back and forward
    /// would go twice.
    var movesOnly: Bool { active && UIDevice.current.userInterfaceIdiom == .phone }

    private weak var client: StreamClient?
    private var mouse: GCMouse?
    private var started = false
    private var travel = CGVector.zero
    private var flushQueued = false
    private static let flushEvery: TimeInterval = 1.0 / 240
    /// For the console: what went since the last line.
    private var counts = (moves: 0, buttons: 0, wheels: 0)
    private var countsSince = CACurrentMediaTime()

    /// A line for a debug build's console only: a release build says nothing.
    static func say(_ line: @autoclosure () -> String) {
        #if DEBUG
        print(line())
        #endif
    }

    /// Begins watching for mice, once, at launch.
    func start() {
        guard !started else { return }
        started = true
        let center = NotificationCenter.default
        center.addObserver(forName: .GCMouseDidConnect, object: nil, queue: .main) { [weak self] note in
            guard let mouse = note.object as? GCMouse else { return }
            self?.adopt(mouse)
        }
        center.addObserver(forName: .GCMouseDidDisconnect, object: nil, queue: .main) { [weak self] note in
            guard let self, let gone = note.object as? GCMouse, gone === self.mouse else { return }
            Self.say("rawmouse: GCMouse disconnected (\(gone.vendorName ?? "a mouse"))")
            self.mouse = GCMouse.mice().first { $0 !== gone }
            if let next = self.mouse { self.adopt(next) } else { self.refresh() }
        }
        if let first = GCMouse.current ?? GCMouse.mice().first { adopt(first) }
    }

    /// The session's client after its Mac's window list or its end: whether its Mac takes the mouse as it is.
    func update(client: StreamClient) {
        DispatchQueue.main.async { [weak self] in
            self?.client = client
            self?.refresh()
        }
    }

    private func refresh() {
        let want = mouse != nil && client?.connected == true && MouseButtons.hostTakesRaw(client?.hostButtons)
        guard want != active else { return }
        active = want
        if !want { travel = .zero }
        Self.say("rawmouse: \(want ? "on: every mouse event goes to the Mac as it is" : "off") (mouse \(mouse?.vendorName ?? "none"), Mac takes it: \(MouseButtons.hostTakesRaw(client?.hostButtons)))")
        PointerLock.set(want && UIDevice.current.userInterfaceIdiom == .pad)
    }

    private func adopt(_ mouse: GCMouse) {
        self.mouse = mouse
        mouse.handlerQueue = .main
        Self.say("rawmouse: GCMouse connected (\(mouse.vendorName ?? "a mouse"); buttons: left\(mouse.mouseInput?.rightButton != nil ? ", right" : "")\(mouse.mouseInput?.middleButton != nil ? ", middle" : ""), \(mouse.mouseInput?.auxiliaryButtons?.count ?? 0) more)")
        guard let input = mouse.mouseInput else { refresh(); return }
        input.mouseMovedHandler = { [weak self] _, dx, dy in self?.moved(dx: Double(dx), dy: Double(dy)) }
        input.leftButton.pressedChangedHandler = { [weak self] _, _, down in self?.button(1, down) }
        input.rightButton?.pressedChangedHandler = { [weak self] _, _, down in self?.button(2, down) }
        input.middleButton?.pressedChangedHandler = { [weak self] _, _, down in self?.button(3, down) }
        for (i, aux) in (input.auxiliaryButtons ?? []).enumerated() {
            let number = 4 + i
            aux.pressedChangedHandler = { [weak self] _, _, down in self?.button(number, down) }
        }
        input.scroll.valueChangedHandler = { [weak self] _, x, y in self?.wheel(dx: Double(x), dy: Double(y)) }
        refresh()
    }

    private func moved(dx: Double, dy: Double) {
        guard active else { return }
        travel.dx += dx
        travel.dy += dy
        counts.moves += 1
        guard !flushQueued else { return }
        flushQueued = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.flushEvery) { [weak self] in
            self?.flushQueued = false
            self?.flush()
        }
    }

    /// The travel summed so far, sent now (before a button or the wheel, so the order holds).
    private func flush() {
        guard active, travel != .zero else { return }
        let t = travel
        travel = .zero
        client?.sendInput(.mouseMove(dx: t.dx, dy: t.dy))
        note()
    }

    private func button(_ number: Int, _ down: Bool) {
        guard active, !movesOnly else { return }
        flush()
        counts.buttons += 1
        Self.say("rawmouse: button \(number) \(down ? "down" : "up")")
        client?.sendInput(.mouseButton(number, down: down))
    }

    private func wheel(dx: Double, dy: Double) {
        guard active, !movesOnly, dx != 0 || dy != 0 else { return }
        flush()
        counts.wheels += 1
        client?.sendInput(.mouseWheel(dx: dx, dy: dy))
        note()
    }

    /// One console line every 2 s while the mouse moves: how many moves, buttons and wheel turns went.
    private func note() {
        let now = CACurrentMediaTime()
        guard now - countsSince >= 2 else { return }
        Self.say("rawmouse: \(counts.moves) moves, \(counts.buttons) buttons, \(counts.wheels) wheel turns in \(String(format: "%.1f", now - countsSince)) s")
        counts = (0, 0, 0)
        countsSince = now
    }
}

/// An iPad's own pointer locked while the mouse goes to the Mac as it is (RawMouse): iPadOS then draws no pointer and
/// hands no touch on, and GameController still reports the mouse. SwiftUI's window gives no place to say so, so every
/// view controller answers `prefersPointerLocked` with `wanted` (installed once); iPadOS grants it to a full-screen
/// scene in front. An iPhone has no pointer to lock.
enum PointerLock {
    private static var wanted = false
    private static var installed = false

    static func set(_ on: Bool) {
        install()
        guard wanted != on else { return }
        wanted = on
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { window.rootViewController?.setNeedsUpdateOfPrefersPointerLocked() }
            RawMouse.say("rawmouse: pointer lock \(on ? "asked" : "let go") (granted now: \(scene.pointerLockState?.isLocked ?? false))")
        }
    }

    private static func install() {
        guard !installed else { return }
        installed = true
        let selector = #selector(getter: UIViewController.prefersPointerLocked)
        guard let method = class_getInstanceMethod(UIViewController.self, selector) else { return }
        let block: @convention(block) (UIViewController) -> Bool = { _ in PointerLock.wanted }
        method_setImplementation(method, imp_implementationWithBlock(block))
        NotificationCenter.default.addObserver(forName: UIPointerLockState.didChangeNotification, object: nil, queue: .main) { note in
            let locked = (note.object as? UIPointerLockState)?.isLocked ?? false
            RawMouse.say("rawmouse: pointer lock \(locked ? "granted" : "not held")")
        }
    }
}
