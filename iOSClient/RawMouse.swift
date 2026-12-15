import GameController
import UIKit
import StreamProtocol

/// An iPhone's mouse, its travel as it is (docs/steps/2026-12-13-desktop-only.md, "The mouse as it is"; the iPhone's
/// alone since branch `desktop-iphone`, 2026-12-15: an iPad's mouse is iPadOS's pointer again, and the iPad's raw mouse
/// with its pointer lock stays on branch `desktop-ipad`). GameController reports a connected mouse's travel (GCMouse)
/// while AssistiveTouch is on; while a session's Mac takes it (`MouseButtons.hostTakesRaw`) the travel goes to the Mac
/// as it comes (`InputEvent.mouseMove`), summed over at most `flushEvery`. Main thread (GameController's handlers run
/// on the main queue).
final class RawMouse {
    static let shared = RawMouse()

    /// The mouse is passed on as it is now: a GCMouse connected and the session's Mac takes it. The trackpad and the
    /// picture leave every mouse touch alone while this is true.
    private(set) var active = false
    /// Only the mouse's travel comes from GameController: iOS hands an app nothing of a mouse with AssistiveTouch off,
    /// and with it on only its travel and its right, back and forward buttons (yPhone's log, 2026-12-14). So its buttons
    /// and wheel are AssistiveTouch's taps, read only as "button N down or up" and pressed where the Mac's pointer is
    /// (TrackpadSurface), and none is sent from here, or right, back and forward would go twice. The same as `active`.
    var movesOnly: Bool { active }

    private weak var client: StreamClient?
    private var mouse: GCMouse?
    private var started = false
    private var travel = CGVector.zero
    private var flushQueued = false
    private static let flushEvery: TimeInterval = 1.0 / 240
    /// For the console: what went since the last line.
    private var counts = (moves: 0, buttons: 0, wheels: 0)   // buttons and wheels: none from here now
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
        let want = UIDevice.current.userInterfaceIdiom == .phone && mouse != nil && client?.connected == true
            && MouseButtons.hostTakesRaw(client?.hostButtons)
        guard want != active else { return }
        active = want
        if !want { travel = .zero }
        Self.say("rawmouse: \(want ? "on: the mouse's travel goes to the Mac as it is" : "off") (mouse \(mouse?.vendorName ?? "none"), Mac takes it: \(MouseButtons.hostTakesRaw(client?.hostButtons)))")
    }

    private func adopt(_ mouse: GCMouse) {
        self.mouse = mouse
        mouse.handlerQueue = .main
        Self.say("rawmouse: GCMouse connected (\(mouse.vendorName ?? "a mouse"); buttons: left\(mouse.mouseInput?.rightButton != nil ? ", right" : "")\(mouse.mouseInput?.middleButton != nil ? ", middle" : ""), \(mouse.mouseInput?.auxiliaryButtons?.count ?? 0) more)")
        guard let input = mouse.mouseInput else { refresh(); return }
        input.mouseMovedHandler = { [weak self] _, dx, dy in self?.moved(dx: Double(dx), dy: Double(dy)) }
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

    /// The travel summed so far, sent now.
    private func flush() {
        guard active, travel != .zero else { return }
        let t = travel
        travel = .zero
        client?.sendInput(.mouseMove(dx: t.dx, dy: t.dy))
        note()
    }

    /// One console line every 2 s while the mouse moves: how many moves went.
    private func note() {
        let now = CACurrentMediaTime()
        guard now - countsSince >= 2 else { return }
        Self.say("rawmouse: \(counts.moves) moves in \(String(format: "%.1f", now - countsSince)) s")
        counts = (0, 0, 0)
        countsSince = now
    }
}
