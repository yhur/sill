import Foundation

/// How long this Mac waits, dark and unlocked, for a device that went without its person choosing Disconnect (Sill in the
/// background on it, a broken connection) before it locks: this fork's (Yoonseok, 2026-12-16: "30 min is good. can this be
/// configurable?", "can it be configured via the mac SILL app settings?"). Settings › Devices writes the key; the
/// coordinator reads it (StreamCoordinator's `awayHold`).
package enum AwayHold {
    package static let key = "awayHold"
    /// With the key unset.
    package static let unset: Double = 1800
    /// Settings' choices, in seconds; 0 locks at once.
    package static let choices: [Double] = [0, 300, 900, 1800, 3600, 7200]
    package static let picker = "Wait for a device in the background"
    package static func name(_ seconds: Double) -> String {
        if seconds <= 0 { return "Lock at once" }
        if seconds < 3600 { return "\(Int(seconds / 60)) minutes" }
        return seconds == 3600 ? "1 hour" : "\(Int(seconds / 3600)) hours"
    }
    package static func footnote(_ seconds: Double) -> String {
        seconds <= 0
            ? "This Mac locks as soon as its last device leaves, Sill going to the background on it included."
            : "When Sill goes to the background on the device, this Mac stays dark and silent and waits \(name(seconds)) for it before it locks: back in that time, the device needs no password. Disconnect on the device locks this Mac at once. While it waits, this Mac’s own keyboard and trackpad are kept from it; ⌃⌘Q, then its password and Return, take it back."
    }
}

/// This fork's switches that were `defaults write` alone, for Settings › Devices (Yoonseok, 2026-12-16: "if this option
/// can be included in the settings, what about other 'default write' things?"). Each row writes the key its reader
/// already reads (the key's name, where it is read): none needs a restart, each counts from the next connection.
/// `cursorInPicture` has no row (2026-12-16: "I guess these two are for one feature, right? can this be just one config
/// button"): the pointer is drawn into the picture for every device that is not sent its position, unless the key says no.
package enum ForkSwitch: String, CaseIterable {
    /// StreamCoordinator's `blankByMirror`.
    case blankByMirror
    /// LocalInputMask's `allowed`.
    case maskLocalInput
    /// StreamServer's `pointerEchoOn`.
    case pointerEcho
    /// AudioCapture's `sendsSilence`.
    case sendSilence

    package var key: String { rawValue }
    /// With the key unset.
    package var unset: Bool { self == .maskLocalInput || self == .pointerEcho }
    package var title: String {
        switch self {
        case .blankByMirror: "Hide this Mac’s screens by mirroring"
        case .maskLocalInput: "Keep this Mac’s keyboard and trackpad out"
        case .pointerEcho: "Smooth pointer"
        case .sendSilence: "Send sound while this Mac is silent"
        }
    }
    package var detail: String {
        switch self {
        case .blankByMirror: "This Mac’s screens show nothing during a session either way. On, they mirror Sill’s Virtual Desktop, so the Dock, the menu bar and new windows are on the device. Off, they are covered in black and the Virtual Desktop is beside them."
        case .maskLocalInput: "While a device is connected, keys and clicks at this Mac do nothing. ⌃⌘Q, then the password and Return, take it back."
        case .pointerEcho: "On, this Mac sends its pointer’s position and the device draws it between frames. Off, the pointer is part of the picture and moves only when a frame comes."
        case .sendSilence: "Off, a silent Mac sends no sound, which spares the device’s battery."
        }
    }
    package static let header = "Remote use"
    package static let footnote = "A change counts from the next time a device connects."
}
