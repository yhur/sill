import Foundation
import Carbon.HIToolbox
import OpenDirectory

/// This fork (docs/steps/2026-12-15-desktop-iphone.md, "Taking the Mac back without locking it"; Yoonseok, 2026-12-15):
/// the person at the Mac takes it back from a connected device without the session locking and without anything showing
/// to the device's person: ⌃⌘Q, the Mac's own password, Return, typed at the masked keyboard (LocalInputMask hands the
/// keys here; none reaches the Mac). The password is checked against this account by OpenDirectory, held only for that
/// check and never logged. Right: the coordinator lets the device go. Wrong: nothing changes.
///
/// macOS's own Touch ID prompt was tried first the same day and dropped: it showed on the one desktop, the device's
/// picture, to someone who "can't press ok there", and Touch ID failed at it four times of four (the Mac's log).
///
/// Tries are held back so nobody at the Mac guesses fast or locks the account: one check at a time, `gap` seconds
/// between checks, and after `tries` wrong in a row none for `rest` seconds.
@MainActor
final class TakeBack {
    /// One key typed at the Mac: its virtual key code and the modifiers that choose its character.
    struct Key: Sendable {
        var code: UInt16
        var shift: Bool
        var caps: Bool
        var option: Bool
    }

    /// Seconds without a key after which what was typed is forgotten, and the most keys kept.
    nonisolated static let typingWindow = 30.0
    nonisolated static let longestPassword = 128
    static let gap = 3.0
    static let tries = 5
    static let rest = 300.0

    private var checking = false
    private var lastCheckAt = -Double.infinity
    private var wrongInARow = 0
    private var restUntil = -Double.infinity

    /// Checks what was typed; `done(true)` when it is this account's password. Nothing while one is being checked,
    /// within `gap` of the last, or while resting.
    func check(_ keys: [Key], done: @escaping @MainActor (Bool) -> Void) {
        let now = CFAbsoluteTimeGetCurrent()
        guard !checking else { return }
        guard now >= restUntil else { print("Take back: too many wrong tries; none is checked for a while."); return }
        guard now - lastCheckAt >= Self.gap else { return }
        guard let password = Self.text(keys), !password.isEmpty else { return }
        lastCheckAt = now
        checking = true
        let user = NSUserName()
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = Self.verify(password, user: user)
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.checking = false
                if ok {
                    self.wrongInARow = 0
                    print("Take back: this Mac's password was typed at the Mac.")
                } else {
                    self.wrongInARow += 1
                    if self.wrongInARow >= Self.tries {
                        self.wrongInARow = 0
                        self.restUntil = CFAbsoluteTimeGetCurrent() + Self.rest
                    }
                    print("Take back: what was typed at the Mac is not its password; nothing changed.")
                }
                done(ok)
            }
        }
    }

    /// The characters the keys type on the Mac's ASCII-capable layout (as a password field reads them, whatever input
    /// source is chosen), nil when macOS gives no layout. Main thread (Text Input Sources).
    static func text(_ keys: [Key]) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let layout = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        var out = ""
        var dead: UInt32 = 0
        layout.withUnsafeBytes { raw in
            guard let base = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return }
            for key in keys {
                var modifiers: UInt32 = 0
                if key.shift { modifiers |= UInt32(shiftKey >> 8) }
                if key.caps { modifiers |= UInt32(alphaLock >> 8) }
                if key.option { modifiers |= UInt32(optionKey >> 8) }
                var length = 0
                var chars = [UniChar](repeating: 0, count: 4)
                let status = UCKeyTranslate(base, key.code, UInt16(kUCKeyActionDown), modifiers, UInt32(LMGetKbdType()),
                                            OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &length, &chars)
                if status == noErr, length > 0 { out += String(utf16CodeUnits: chars, count: length) }
            }
        }
        return out
    }

    /// Whether `password` is `user`'s on this Mac (OpenDirectory's authentication node). Any thread.
    nonisolated static func verify(_ password: String, user: String) -> Bool {
        guard let node = try? ODNode(session: ODSession.default(), type: ODNodeType(kODNodeTypeAuthentication)),
              let record = try? node.record(withRecordType: kODRecordTypeUsers, name: user, attributes: nil) else { return false }
        return (try? record.verifyPassword(password)) != nil
    }
}
