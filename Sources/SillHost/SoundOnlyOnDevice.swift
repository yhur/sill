import Foundation

/// Play sound only on the device (this fork; docs/steps/2026-12-13-desktop-only.md, "Sound only on the device"). Yoonseok,
/// 2026-12-13: the sound should play only on the device, "the Screen Sharing way", not on both the Mac and the iPhone.
/// macOS's own Screen Sharing (screensharingd's AudioMuteController, by static inspection) sets the default output device's
/// own mute (Core Audio's kAudioDevicePropertyMute, output scope) while a session runs, follows the default output device
/// as it changes, and captures the sound with ScreenCaptureKit; Sill does the same (OutputMute.swift carries it out). The
/// muted process tap of Silence this Mac's speakers too (SpeakerTap, DarkenPolicy.Speakers) is another mechanism, left as
/// it is and off.
///
/// - **When** (`wanted`): the switch on (HostConfig.soundOnlyOnDevice: on in this fork's Sill.app, off in `standard`), Send
///   Audio on, at least one connected device that plays the sound (the capture running or not: a lock stops it), and Sill
///   not quitting; or, with no device left, this Mac still locked while Sill holds a device it muted (back at the unlock). Whatever stops the sound for good (the last such device leaves, Send Audio or the switch off, Quit:
///   `immediate`) lets the device play at once; anything else (the capture restarting with the picture, a lock, a select
///   between sources) waits `hold` seconds first, so a restart does not make the speakers blip.
/// - **What** (`State.step`): only the default output device, one at a time. One whose mute is off is muted, and remembered
///   as Sill's (`Held.sillMuted`); one muted already is remembered as the person's and never touched, so Sill never unmutes
///   a device its user muted; one with no settable mute (some HDMI and USB outputs) is said once and keeps playing (its
///   volume is never touched). The default output changing while held: the old device back as it was, then the new one.
///   A held device unmuted on this Mac (the mute key, Control Center) is the person's from then on: Sill leaves it.
/// - **The record** (`Action.record`): before every mute, the devices Sill holds muted (their UIDs) are written where a
///   later launch reads them (Sill.app's ~/Library/Application Support/Sill/sound-mute.json), and rewritten as each goes
///   back; a crash, a kill or the watchdog's quit leaves it, and the next launch (`atLaunch`) unmutes each one still
///   muted, drops each one already playing, and keeps each one not connected for the launch after.
///
/// Pure (Foundation); checked by Tests/checks/sound-only-on-device. Only Sill.app itself mutes (DarkenPolicy.darkensForReal,
/// the darkening's and the lock's rule); every other host's seam only says what it would do, with a pretend device and a
/// record in memory, so no test host ever mutes this Mac's output or writes the record a launch reads.
enum SoundOnlyOnDevice {
    /// Seconds a device stays muted after the sound stopped for a reason that may pass at once (`immediate` false).
    static let hold: Double = 3

    /// Whether the default output device should be muted now: while a device is sent the sound, whether or not the capture
    /// runs (a lock stops it, and the Mac's speakers must not play at its lock screen: Yoonseok, 2026-12-14, "I don't want
    /// anyone to notice when I'm using it remotely"); and, once no device is, while this Mac stays locked (or off
    /// console) with a device Sill muted still held (`holding`), so its sound comes back only at an unlock.
    /// `lockComing` (this fork, 2026-12-16: "if I stop the iphone app while youtube is playing, then the macbook resume
    /// streaming audio"): the last device went and this Mac waits for it, or for its lock, still unlocked. As `locked`.
    static func wanted(on: Bool, sendAudio: Bool, listeners: Int, quitting: Bool, locked: Bool = false, holding: Bool = false,
                       lockComing: Bool = false) -> Bool {
        on && !quitting && (sendAudio && listeners > 0 || (locked || lockComing) && holding)
    }

    /// Whether a release lets the device play at once: the sound stopped for good, not for a moment.
    static func immediate(on: Bool, sendAudio: Bool, listeners: Int, quitting: Bool) -> Bool {
        !on || !sendAudio || listeners <= 0 || quitting
    }

    /// Why the device plays again, for its line.
    static func why(on: Bool, sendAudio: Bool, listeners: Int, quitting: Bool) -> String {
        if quitting { return "Sill is quitting" }
        if !on { return "Play sound only on the device is off" }
        if !sendAudio { return "Send Audio is off" }
        if listeners <= 0 { return "no connected device plays the sound and this Mac is unlocked" }
        return "the sound stopped"
    }

    /// A device's output mute as Core Audio has it.
    enum Mute: Equatable, Sendable {
        case playing, muted
        /// No output mute on its main element, or one that cannot be set.
        case unsettable
    }

    /// The default output device as a look found it.
    struct Device: Equatable, Sendable {
        var uid: String
        var name: String
        var mute: Mute
    }

    /// A device Sill holds: muted by Sill (`sillMuted`, so it goes back to playing), or found muted, or unmuted by the
    /// person meanwhile (left as it is). What the record keeps is the first kind.
    struct Held: Equatable, Codable, Sendable {
        var uid: String
        var name: String
        var sillMuted: Bool
    }

    /// What a step asks the seam to do, in order.
    enum Action: Equatable, Sendable {
        /// Write the record (the devices Sill holds muted now, and those a launch could not reach); empty: remove it.
        case record([Held])
        /// Set the device's mute on. Always after the record that names it.
        case mute(Held)
        /// Set the device's mute off (`why` for its line).
        case unmute(Held, why: String)
        /// Found muted already: nothing set, and never unmuted by Sill.
        case leaveMuted(Held)
        /// Let go of a device Sill did not mute (its line; nothing set).
        case letGo(Held, why: String)
        /// The person unmuted a held device on this Mac: theirs from now on.
        case tookOver(Held)
        /// No settable mute: said once while the sound plays; it keeps playing.
        case cannot(uid: String, name: String)
        /// Look again after this many seconds (the hold's end).
        case lookAgain(after: Double)
    }

    struct State: Equatable, Sendable {
        /// The device Sill holds now, if any.
        private(set) var held: Held?
        /// Devices a launch could not reach (not connected), kept in every record until one is reached.
        var leftovers: [Held] = []
        /// When a release waiting out `hold` lets go (on the caller's clock), if one waits.
        private(set) var releaseAt: Double?
        /// Devices said to have no settable mute while this sound plays.
        private(set) var saidCannot: Set<String> = []

        init(leftovers: [Held] = []) { self.leftovers = leftovers }

        /// The record as it should be: the leftovers, then the held device if Sill muted it.
        var record: [Held] {
            var r = leftovers.filter { $0.uid != held?.uid }
            if let held, held.sillMuted { r.append(held) }
            return r
        }

        /// A look: whether the sound should be off this Mac (`wanted`), whether a release is for good (`immediate`) and
        /// why (`why`), the default output device now (nil: none), and the time.
        mutating func step(wanted: Bool, immediate: Bool, why: String, device: Device?, now: Double) -> [Action] {
            if held == nil, let device, let l = leftovers.first(where: { $0.uid == device.uid }) {
                // A device a crash left muted (not connected at launch), seen again: still muted, it is Sill's mute,
                // never the person's. Held as Sill's while the sound plays (back to playing at the release), unmuted
                // at once otherwise; one playing or with no settable mute leaves the record.
                leftovers.removeAll { $0.uid == device.uid }
                guard device.mute == .muted else { return [.record(record)] + step(wanted: wanted, immediate: immediate, why: why, device: device, now: now) }
                if wanted {
                    releaseAt = nil
                    held = Held(uid: l.uid, name: device.name, sillMuted: true)
                    return [.record(record)]
                }
                return [.unmute(l, why: "Sill ended last time while it held it muted"), .record(record)]
                    + release(immediate: immediate, why: why, now: now)
            }
            if let h = held, h.sillMuted, let device, device.uid == h.uid, device.mute == .playing {
                // Unmuted on this Mac meanwhile (during a hold too): the person's now, never muted again by this sound,
                // and never unmuted by Sill if the person mutes it again.
                held = Held(uid: h.uid, name: h.name, sillMuted: false)
                var actions: [Action] = [.tookOver(held!), .record(record)]
                if !wanted { actions += release(immediate: immediate, why: why, now: now) }
                return actions
            }
            guard wanted else { return release(immediate: immediate, why: why, now: now) }
            releaseAt = nil
            var actions: [Action] = []
            if let h = held {
                guard let device, device.uid == h.uid else {
                    // The default output changed (or went): the old device back as it was first.
                    actions += letGo(h, why: "the default output changed" + (device.map { " to \($0.name)" } ?? ""))
                    if let device { actions += take(device) }
                    return actions
                }
                return []
            }
            guard let device else { return [] }
            return take(device)
        }

        /// Nothing held and nothing wanted (no look reads a device then): the devices said to have no settable mute, or
        /// whose mute failed, are forgotten, so the next sound tries each again.
        mutating func idle() {
            releaseAt = nil
            saidCannot = []
        }

        /// A mute the seam could not set: the device keeps playing, as one with no settable mute, and leaves the record.
        mutating func muteFailed(uid: String) -> [Action] {
            guard let h = held, h.uid == uid else { return [] }
            held = nil
            saidCannot.insert(uid)
            return [.record(record)]
        }

        private mutating func take(_ device: Device) -> [Action] {
            switch device.mute {
            case .unsettable:
                guard !saidCannot.contains(device.uid) else { return [] }
                saidCannot.insert(device.uid)
                return [.cannot(uid: device.uid, name: device.name)]
            case .muted:
                let h = Held(uid: device.uid, name: device.name, sillMuted: false)
                held = h
                return [.leaveMuted(h)]
            case .playing:
                guard !saidCannot.contains(device.uid) else { return [] }    // a mute that failed this sound
                let h = Held(uid: device.uid, name: device.name, sillMuted: true)
                held = h
                return [.record(record), .mute(h)]
            }
        }

        private mutating func letGo(_ h: Held, why: String) -> [Action] {
            held = nil
            leftovers.removeAll { $0.uid == h.uid }
            let first: Action = h.sillMuted ? .unmute(h, why: why) : .letGo(h, why: why)
            return [first, .record(record)]
        }

        private mutating func release(immediate: Bool, why: String, now: Double) -> [Action] {
            guard let h = held else {
                releaseAt = nil
                saidCannot = []
                return []
            }
            if !immediate {
                if releaseAt == nil { releaseAt = now + SoundOnlyOnDevice.hold }
                if let at = releaseAt, now < at { return [.lookAgain(after: at - now)] }
            }
            releaseAt = nil
            saidCannot = []
            return letGo(h, why: why)
        }
    }

    /// At Sill.app's launch, from the record a Sill that ended without letting go left: each device in it as a look finds
    /// it now (nil: not connected). Unmutes those still muted, drops those already playing (someone turned it back on) or
    /// that cannot be set, and keeps the rest for the next launch. The record is rewritten (empty: removed) after.
    static func atLaunch(record: [Held], devices: [String: Mute]) -> (actions: [Action], leftovers: [Held]) {
        var actions: [Action] = []
        var kept: [Held] = []
        for h in record where h.sillMuted {
            switch devices[h.uid] {
            case .muted?: actions.append(.unmute(h, why: "Sill ended last time while it held it muted"))
            case .playing?, .unsettable?: break
            case nil: kept.append(h)
            }
        }
        actions.append(.record(kept))
        return (actions, kept)
    }

    // MARK: Sill.log, one line each

    enum Words {
        static let prefix = "Sound only on the device"
        private static func head(_ dry: Bool) -> String { dry ? "\(prefix) (dry run): would" : "\(prefix):" }

        static func muted(_ name: String, dry: Bool) -> String {
            dry ? "\(head(dry)) mute \(name) while a device plays this Mac’s sound; nothing is muted."
                : "\(head(dry)) \(name) muted while a device plays this Mac’s sound (it was playing)."
        }
        static func unmuted(_ name: String, why: String, dry: Bool) -> String {
            dry ? "\(head(dry)) unmute \(name) (\(why)); nothing was muted."
                : "\(head(dry)) \(name) plays again (\(why))."
        }
        static func leftMuted(_ name: String, dry: Bool) -> String {
            dry ? "\(head(dry)) leave \(name) muted as it was; nothing is set."
                : "\(head(dry)) \(name) was muted already; Sill leaves it as it is."
        }
        static func letGo(_ name: String, why: String, dry: Bool) -> String {
            dry ? "\(head(dry)) leave \(name) as it is (\(why)); nothing is set."
                : "\(head(dry)) \(name) stays as you set it (\(why)); Sill didn’t mute it."
        }
        static func tookOver(_ name: String, dry: Bool) -> String {
            dry ? "\(head(dry)) leave \(name) to you (unmuted on this Mac); nothing is set."
                : "\(head(dry)) \(name) was unmuted on this Mac; Sill leaves it to you."
        }
        static func cannot(_ name: String, dry: Bool) -> String {
            "\(dry ? "\(prefix) (dry run)" : prefix): \(name) has no mute Sill can set; it keeps playing (its volume is not touched)."
        }
        static func couldNotMute(_ name: String, status: Int32) -> String {
            "\(prefix): couldn’t mute \(name) (Core Audio error \(status)); it keeps playing."
        }
        static func couldNotUnmute(_ name: String, status: Int32) -> String {
            "\(prefix): couldn’t unmute \(name) (Core Audio error \(status)); turn its sound on in Control Center or System Settings › Sound."
        }
        static func kept(_ name: String) -> String {
            "\(prefix): \(name) is not connected; Sill will unmute it at its next launch."
        }
        static func couldNotRecord(_ why: String) -> String {
            "\(prefix): couldn’t write its record (\(why)), so nothing is muted; this Mac keeps playing."
        }
    }
}
