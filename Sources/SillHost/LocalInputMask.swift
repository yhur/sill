import Foundation
import CoreGraphics

/// This fork (docs/steps/2026-12-15-desktop-iphone.md, "The Mac's own keyboard and trackpad masked"; Yoonseok, 2026-12-15: "the
/// local keyboar/trackpad should be masked so not entered to the mac while some remote connection is on"): while a
/// device is connected and the Mac reads unlocked, an active event tap where the keyboard's and trackpad's events enter
/// the window server keeps every event of the keyboard's and the trackpad's own from the Mac: keys, clicks, moves,
/// scrolls, gestures. Sill's own posts pass (DarkenPolicy.ownEvent: its tag or its process), and so does what another
/// program posts (a source process: a mouse remapper's answer to a button Sill pressed). What passes: the system's own keys (sound,
/// brightness, power). ⌃⌘Q is kept out too and begins the take-back: the Mac's password typed after it, then
/// Return, which lets the device go if it is right and changes nothing if not (TakeBack). Off at the lock screen, so a login
/// takes the keyboard and the trackpad.
///
/// Upstream chose never to do this (DarkenPolicy, rule 7's notes: an active tap "freezes all of the Mac's input when
/// Accessibility is revoked while it is active"); that risk is taken here. The tap ends with Sill's process, macOS
/// turns a tap off whose owner does not answer (turned on again here at the next event), and
/// `defaults write com.tosshub.sill.mac maskLocalInput -bool false` keeps it from ever starting. Its own thread and run
/// loop, so a busy main thread never holds the device's own input, which passes through it too. Sill.app's alone (the
/// coordinator's `blankForReal`): a test host never makes one.
final class LocalInputMask: @unchecked Sendable {
    private let lock = NSLock()
    private var masking = false
    private var port: CFMachPort?
    private var kept = 0
    /// The tap's thread alone: other programs' events let through, for the line.
    private var passed = 0

    /// Whether the switch allows it (on unless turned off).
    static var allowed: Bool { UserDefaults.standard.object(forKey: "maskLocalInput") as? Bool ?? true }

    /// Masks or passes from now on; the tap is made at the first mask and stays, passing everything while off.
    func set(_ on: Bool) {
        lock.lock()
        let was = masking
        masking = on
        let have = port != nil
        let said = kept
        if !on { kept = 0 }
        lock.unlock()
        guard on != was else { return }
        // The tap is in the path of every event only while it masks: off, the Mac's own keyboard and trackpad go
        // straight to macOS again, with no trip through this process's thread for each event (it stayed on once made,
        // until the performance review of 2026-12-15).
        lock.lock(); let made = port; lock.unlock()
        if let made { CGEvent.tapEnable(tap: made, enable: on) }
        if on, !have { start() }
        print(on ? "This Mac's own keyboard and trackpad are masked while a device is connected (⌃⌘Q, this Mac's password, then Return takes it back)."
                 : "This Mac's own keyboard and trackpad work again (\(said) of their events were kept from it).")
    }

    private func start() {
        let me = Unmanaged.passUnretained(self).toOpaque()
        guard let made = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: ~CGEventMask(0), callback: localInputMaskTap, userInfo: me) else {
            print("This Mac's own keyboard and trackpad could not be masked: macOS made no event tap (Accessibility?).")
            lock.lock(); masking = false; lock.unlock()
            return
        }
        lock.lock(); port = made; lock.unlock()
        let thread = Thread {
            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, made, 0)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            self.lock.lock(); let on = self.masking; self.lock.unlock()
            CGEvent.tapEnable(tap: made, enable: on)
            CFRunLoopRun()
        }
        thread.name = "sill.inputmask"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    /// The tap's thread: whether this event stays out of the Mac.
    fileprivate func keeps(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            lock.lock(); let made = port; let on = masking; lock.unlock()
            if let made, on { CGEvent.tapEnable(tap: made, enable: true) }
            return false
        }
        lock.lock(); let on = masking; lock.unlock()
        guard on else { return false }
        let sourcePID = event.getIntegerValueField(.eventSourceUnixProcessID)
        if DarkenPolicy.ownEvent(userData: event.getIntegerValueField(.eventSourceUserData),
                                 sourcePID: sourcePID, ownPID: Int64(getpid())) { return false }
        // An event another program posted (its process is the source; the keyboard's and trackpad's own have none): a
        // remapper's answer to a button Sill pressed for the device, as the Mac's own back and forward are (the mouse's
        // back and forward did nothing while this kept them out, 2026-12-15). Nobody at the Mac made it.
        if sourcePID != 0 { passed &+= 1; return false }
        let key = event.getIntegerValueField(.keyboardEventKeycode), flags = event.flags.rawValue
        if Self.passes(type: type.rawValue, key: key, flags: flags) { return false }
        // ⌃⌘Q at the Mac, then the Mac's password and Return: kept from the Mac as every key is, and handed to the
        // coordinator to check (TakeBack). Nothing shows anywhere, so the device's person is not disturbed.
        if type == .keyDown, event.getIntegerValueField(.keyboardEventAutorepeat) == 0 { typed(key: key, flags: flags) }
        lock.lock(); kept += 1; lock.unlock()
        return true
    }

    /// What of a person's passes: the system's own keys alone (type 14: sound, brightness, power). ⌃⌘Q passed until
    /// 2026-12-15 and locked the one session, the device's too, so anyone at the Mac could interrupt it (Yoonseok);
    /// it asks for the take-back now (`asksTakeBack`), and nothing of it reaches the Mac.
    static func passes(type: UInt32, key: Int64, flags: UInt64) -> Bool {
        type == 14
    }

    /// ⌃⌘Q: key 12 with Control and Command and neither Option nor Shift.
    static func asksTakeBack(key: Int64, flags: UInt64) -> Bool {
        let control = CGEventFlags.maskControl.rawValue, command = CGEventFlags.maskCommand.rawValue
        let others = CGEventFlags.maskAlternate.rawValue | CGEventFlags.maskShift.rawValue
        return key == 12 && flags & control != 0 && flags & command != 0 && flags & others == 0
    }

    /// The coordinator's: after ⌃⌘Q at the Mac, the keys typed up to Return, each with Shift, Caps Lock and Option as
    /// they were. Called on the main queue. Never logged.
    var onTakeBack: (@MainActor @Sendable ([TakeBack.Key]) -> Void)?

    /// The tap's thread alone: the keys since ⌃⌘Q, and when the last came (nil: not collecting).
    private var collected: [TakeBack.Key] = []
    private var collectingSince: CFAbsoluteTime?

    /// The tap's thread: one key down at the Mac while masked. ⌃⌘Q starts afresh; Return hands over what was typed;
    /// Escape, `TakeBack.typingWindow` without a key, or more than `TakeBack.longestPassword` keys, forgets it.
    private func typed(key: Int64, flags: UInt64) {
        let now = CFAbsoluteTimeGetCurrent()
        if Self.asksTakeBack(key: key, flags: flags) {
            collected = []
            collectingSince = now
            return
        }
        guard let since = collectingSince else { return }
        guard now - since <= TakeBack.typingWindow, collected.count < TakeBack.longestPassword, key != 53 else {
            collected = []
            collectingSince = nil
            return
        }
        collectingSince = now
        switch key {
        case 36, 76:        // Return, Enter
            let keys = collected
            collected = []
            collectingSince = nil
            let hand = onTakeBack
            if !keys.isEmpty { DispatchQueue.main.async { hand?(keys) } }
        case 51:            // Delete
            if !collected.isEmpty { collected.removeLast() }
        default:
            collected.append(TakeBack.Key(code: UInt16(truncatingIfNeeded: key),
                                          shift: flags & CGEventFlags.maskShift.rawValue != 0,
                                          caps: flags & CGEventFlags.maskAlphaShift.rawValue != 0,
                                          option: flags & CGEventFlags.maskAlternate.rawValue != 0))
        }
    }

}

private func localInputMaskTap(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    return Unmanaged<LocalInputMask>.fromOpaque(refcon).takeUnretainedValue().keeps(type, event) ? nil : Unmanaged.passUnretained(event)
}
