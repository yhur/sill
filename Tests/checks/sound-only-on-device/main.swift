// SoundOnlyOnDevice (Sources/SillHost/SoundOnlyOnDevice.swift; docs/steps/2026-12-13-desktop-only.md, "Sound only on the
// device"): this fork's Play sound only on the device (Yoonseok, 2026-12-13: the sound only on the device, "the Screen
// Sharing way"), compiled as one module (module.txt) with StreamProtocol's sources and HostConfig.
//
//   Tests/checks/sound-only-on-device/run.sh             compile and run the check
//   Tests/checks/sound-only-on-device/run.sh --mutants   one-line mutants; each must fail it
//
// What it checks: `wanted`, `immediate` and `why` for every combination; `State.step` case by case (a playing device muted
// after the record that names it, one muted already left and never unmuted, one with no settable mute said once a sound,
// the default output changing while held, the person unmuting a held device, the hold and its end, a release for good at
// once, a mute that failed not tried again this sound); `atLaunch` (still muted: unmuted; playing or unsettable: dropped;
// not connected: kept; the record last); 3,000 random sessions against a pretend Mac (the person muting and unmuting,
// the default output changing, the sound starting and stopping, time passing) with a crash at a random action: at every
// end and after every crash's launch, each device the person muted is muted, every other settable device plays, and the
// record is empty once all is let go; the lines; this fork's defaults (HostConfig.app on, `standard` off); and the
// wiring read as text (Sill.app's seam only for Sill.app, the dry seam touching no Core Audio device and no file, the
// coordinator's looks, Quit, the watchdog, the record before the mute, HostSettings).
import Foundation

var failures = 0, passes = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    if ok { passes += 1 } else { failures += 1; print("FAIL \(what())") }
}
func eq<T: Equatable>(_ a: T, _ b: T, _ what: String) { check(a == b, "\(what): \(a) ≠ \(b)") }

typealias S = SoundOnlyOnDevice
typealias H = SoundOnlyOnDevice.Held
typealias D = SoundOnlyOnDevice.Device

// MARK: wanted, immediate, why

for on in [false, true] { for send in [false, true] { for listeners in [0, 1, 2] { for quitting in [false, true] {
for locked in [false, true] { for holding in [false, true] {
    let w = S.wanted(on: on, sendAudio: send, listeners: listeners, quitting: quitting, locked: locked, holding: holding)
    eq(w, on && !quitting && (send && listeners > 0 || locked && holding),
       "wanted(on: \(on), send: \(send), listeners: \(listeners), quitting: \(quitting), locked: \(locked), holding: \(holding))")
}}
    let i = S.immediate(on: on, sendAudio: send, listeners: listeners, quitting: quitting)
    eq(i, !on || !send || listeners == 0 || quitting, "immediate(on: \(on), send: \(send), listeners: \(listeners), quitting: \(quitting))")
}}}}
check(!S.immediate(on: true, sendAudio: true, listeners: 1, quitting: false), "a capture restart alone waits out the hold")
eq(S.why(on: true, sendAudio: true, listeners: 1, quitting: true), "Sill is quitting", "why: quitting first")
eq(S.why(on: false, sendAudio: false, listeners: 0, quitting: false), "Play sound only on the device is off", "why: the switch")
eq(S.why(on: true, sendAudio: false, listeners: 0, quitting: false), "Send Audio is off", "why: Send Audio")
eq(S.why(on: true, sendAudio: true, listeners: 0, quitting: false), "no connected device plays the sound and this Mac is unlocked", "why: the last device left")
eq(S.why(on: true, sendAudio: true, listeners: 2, quitting: false), "the sound stopped", "why: the sound stopped")
check(S.wanted(on: true, sendAudio: true, listeners: 1, quitting: false, locked: true, holding: true),
      "a lock (which stops the capture) keeps this Mac muted while a device is connected")
check(S.wanted(on: true, sendAudio: true, listeners: 0, quitting: false, locked: true, holding: true),
      "the last device gone while this Mac is locked: still muted until the unlock")
check(!S.wanted(on: true, sendAudio: true, listeners: 0, quitting: false, locked: true, holding: false),
      "a lock alone never mutes a device Sill does not hold")
check(S.hold > 0 && S.hold <= 10, "the hold is a few seconds: \(S.hold)")

// MARK: step, case by case

let speakers = D(uid: "BuiltInSpeakerDevice", name: "MacBook Pro Speakers", mute: .playing)
let speakersH = H(uid: speakers.uid, name: speakers.name, sillMuted: true)
let dell = D(uid: "DELL-HDMI", name: "DELL U2723QE", mute: .unsettable)
let airpods = D(uid: "AIRPODS", name: "AirPods Pro", mute: .playing)
let airpodsH = H(uid: airpods.uid, name: airpods.name, sillMuted: true)

do {   // a playing device: the record that names it, then the mute
    var st = S.State()
    eq(st.step(wanted: true, immediate: false, why: "", device: speakers, now: 0), [.record([speakersH]), .mute(speakersH)],
       "a playing device: recorded, then muted")
    eq(st.held, speakersH, "held as Sill's")
    var muted = speakers; muted.mute = .muted
    eq(st.step(wanted: true, immediate: false, why: "", device: muted, now: 1), [], "held and muted: nothing more")
    eq(st.step(wanted: false, immediate: true, why: "no connected device plays the sound", device: muted, now: 2),
       [.unmute(speakersH, why: "no connected device plays the sound"), .record([])], "the last device left: unmuted at once, the record emptied")
    eq(st.held, nil, "let go")
    eq(st.step(wanted: false, immediate: true, why: "x", device: speakers, now: 3), [], "nothing held, nothing wanted: nothing")
}
do {   // muted already: left, never unmuted
    var st = S.State()
    var muted = speakers; muted.mute = .muted
    let h = H(uid: speakers.uid, name: speakers.name, sillMuted: false)
    eq(st.step(wanted: true, immediate: false, why: "", device: muted, now: 0), [.leaveMuted(h)], "muted by its user: left, no record")
    eq(st.record, [], "nothing to restore after a crash")
    eq(st.step(wanted: false, immediate: true, why: "Sill is quitting", device: muted, now: 1),
       [.letGo(h, why: "Sill is quitting"), .record([])], "let go as it was: never unmuted")
}
do {   // no settable mute: said once a sound, its volume untouched
    var st = S.State()
    eq(st.step(wanted: true, immediate: false, why: "", device: dell, now: 0), [.cannot(uid: dell.uid, name: dell.name)], "no settable mute: said")
    eq(st.step(wanted: true, immediate: false, why: "", device: dell, now: 1), [], "said once")
    eq(st.held, nil, "not held")
    eq(st.step(wanted: false, immediate: true, why: "x", device: dell, now: 2), [], "nothing to let go")
    eq(st.step(wanted: true, immediate: false, why: "", device: dell, now: 3), [.cannot(uid: dell.uid, name: dell.name)], "a new sound says it again")
}
do {   // said on one device, then another held and let go: the next sound says it again
    var st = S.State()
    _ = st.step(wanted: true, immediate: false, why: "", device: dell, now: 0)
    _ = st.step(wanted: true, immediate: false, why: "", device: speakers, now: 1)
    var muted = speakers; muted.mute = .muted
    _ = st.step(wanted: false, immediate: true, why: "x", device: muted, now: 2)
    eq(st.step(wanted: true, immediate: false, why: "", device: dell, now: 3), [.cannot(uid: dell.uid, name: dell.name)],
       "a new sound after a held device's release says it again")
}
do {   // the default output changes while held
    var st = S.State()
    _ = st.step(wanted: true, immediate: false, why: "", device: speakers, now: 0)
    eq(st.step(wanted: true, immediate: false, why: "", device: airpods, now: 1),
       [.unmute(speakersH, why: "the default output changed to AirPods Pro"), .record([]), .record([airpodsH]), .mute(airpodsH)],
       "the old device back first, then the new one recorded and muted")
    eq(st.step(wanted: true, immediate: false, why: "", device: dell, now: 2),
       [.unmute(airpodsH, why: "the default output changed to DELL U2723QE"), .record([]), .cannot(uid: dell.uid, name: dell.name)],
       "to a device with no settable mute: the old one back, the new one said")
    eq(st.step(wanted: true, immediate: false, why: "", device: nil, now: 3), [], "no default output and nothing held: nothing")
    _ = st.step(wanted: true, immediate: false, why: "", device: speakers, now: 4)
    eq(st.step(wanted: true, immediate: false, why: "", device: nil, now: 5),
       [.unmute(speakersH, why: "the default output changed"), .record([])], "the default output gone: the held one back")
}
do {   // the person unmutes a held device
    var st = S.State()
    _ = st.step(wanted: true, immediate: false, why: "", device: speakers, now: 0)
    let theirs = H(uid: speakers.uid, name: speakers.name, sillMuted: false)
    eq(st.step(wanted: true, immediate: false, why: "", device: speakers, now: 1), [.tookOver(theirs), .record([])],
       "unmuted on this Mac: the person's, out of the record")
    eq(st.step(wanted: true, immediate: false, why: "", device: speakers, now: 2), [], "never muted again by this sound")
    var muted = speakers; muted.mute = .muted
    eq(st.step(wanted: true, immediate: false, why: "", device: muted, now: 3), [], "muted again by the person: theirs")
    eq(st.step(wanted: false, immediate: true, why: "Send Audio is off", device: muted, now: 4),
       [.letGo(theirs, why: "Send Audio is off"), .record([])], "let go: left muted as the person set it")
}
do {   // the hold
    var st = S.State()
    _ = st.step(wanted: true, immediate: false, why: "", device: speakers, now: 10)
    var muted = speakers; muted.mute = .muted
    eq(st.step(wanted: false, immediate: false, why: "the sound stopped", device: muted, now: 20), [.lookAgain(after: S.hold)],
       "a restart: held for the hold")
    eq(st.step(wanted: false, immediate: false, why: "the sound stopped", device: muted, now: 21), [.lookAgain(after: S.hold - 1)],
       "a look within it: the rest of it")
    eq(st.step(wanted: true, immediate: false, why: "", device: muted, now: 22), [], "the sound back within the hold: kept, nothing set")
    eq(st.releaseAt, nil, "the hold forgotten")
    eq(st.step(wanted: false, immediate: false, why: "the sound stopped", device: muted, now: 30), [.lookAgain(after: S.hold)],
       "a new stop: a whole hold again")
    eq(st.step(wanted: false, immediate: false, why: "the sound stopped", device: muted, now: 30 + S.hold),
       [.unmute(speakersH, why: "the sound stopped"), .record([])], "the hold over: unmuted")
    _ = st.step(wanted: true, immediate: false, why: "", device: speakers, now: 40)
    _ = st.step(wanted: false, immediate: false, why: "the sound stopped", device: muted, now: 41)
    eq(st.step(wanted: false, immediate: true, why: "Sill is quitting", device: muted, now: 41.5),
       [.unmute(speakersH, why: "Sill is quitting"), .record([])], "a quit during the hold: at once")
}
do {   // the person unmutes it during the hold, then mutes it again: theirs, never unmuted
    var st = S.State()
    _ = st.step(wanted: true, immediate: false, why: "", device: speakers, now: 0)
    let theirs = H(uid: speakers.uid, name: speakers.name, sillMuted: false)
    var muted = speakers; muted.mute = .muted
    _ = st.step(wanted: false, immediate: false, why: "the sound stopped", device: muted, now: 1)
    eq(st.step(wanted: false, immediate: false, why: "the sound stopped", device: speakers, now: 2),
       [.tookOver(theirs), .record([]), .lookAgain(after: S.hold - 1)], "unmuted during the hold: the person's")
    eq(st.step(wanted: false, immediate: false, why: "the sound stopped", device: muted, now: 1 + S.hold),
       [.letGo(theirs, why: "the sound stopped"), .record([])], "muted again by the person: left muted at the hold's end")
}
do {   // a mute that failed
    var st = S.State()
    _ = st.step(wanted: true, immediate: false, why: "", device: speakers, now: 0)
    eq(st.muteFailed(uid: speakers.uid), [.record([])], "failed: out of the record")
    eq(st.held, nil, "not held")
    eq(st.step(wanted: true, immediate: false, why: "", device: speakers, now: 1), [], "not tried again this sound")
    eq(st.muteFailed(uid: "OTHER"), [], "another device's failure changes nothing")
    _ = st.step(wanted: false, immediate: true, why: "x", device: speakers, now: 2)
    eq(st.step(wanted: true, immediate: false, why: "", device: speakers, now: 3), [.record([speakersH]), .mute(speakersH)],
       "tried again with the next sound")
}
do {   // leftovers from a launch stay in every record until reached
    let gone = H(uid: "USB-DAC", name: "USB DAC", sillMuted: true)
    var st = S.State(leftovers: [gone])
    eq(st.step(wanted: true, immediate: false, why: "", device: speakers, now: 0), [.record([gone, speakersH]), .mute(speakersH)],
       "a leftover kept beside the held device")
    var muted = speakers; muted.mute = .muted
    eq(st.step(wanted: false, immediate: true, why: "x", device: muted, now: 1), [.unmute(speakersH, why: "x"), .record([gone])],
       "and after it goes")
}
do {   // a leftover seen again, still muted, is Sill's mute, never the person's (code review, 2026-12-14)
    let gone = H(uid: "USB-DAC", name: "USB DAC", sillMuted: true)
    let dac = D(uid: gone.uid, name: gone.name, mute: .muted)
    var st = S.State(leftovers: [gone])
    eq(st.step(wanted: true, immediate: false, why: "", device: dac, now: 0), [.record([gone])], "seen muted while the sound plays: held as Sill's")
    eq(st.held, gone, "held as Sill's")
    eq(st.leftovers, [], "no longer a leftover")
    eq(st.step(wanted: false, immediate: true, why: "x", device: dac, now: 1), [.unmute(gone, why: "x"), .record([])], "back to playing at the release")
    var idle = S.State(leftovers: [gone])
    eq(idle.step(wanted: false, immediate: true, why: "x", device: dac, now: 0),
       [.unmute(gone, why: "Sill ended last time while it held it muted"), .record([])], "seen muted with no sound: unmuted at once")
    var played = S.State(leftovers: [gone])
    var playing = dac; playing.mute = .playing
    eq(played.step(wanted: false, immediate: true, why: "x", device: playing, now: 0), [.record([])], "seen playing: dropped, nothing set")
    var playedWanted = S.State(leftovers: [gone])
    eq(playedWanted.step(wanted: true, immediate: false, why: "", device: playing, now: 0), [.record([]), .record([gone]), .mute(gone)],
       "seen playing while the sound plays: dropped, then muted as any device")
}
do {   // a mute that failed is tried again once the sound has stopped with nothing held (OutputMute reads no device then)
    var st = S.State()
    _ = st.step(wanted: true, immediate: false, why: "", device: speakers, now: 0)
    _ = st.muteFailed(uid: speakers.uid)
    st.idle()
    eq(st.step(wanted: true, immediate: false, why: "", device: speakers, now: 1), [.record([speakersH]), .mute(speakersH)],
       "tried again after an idle")
}

// MARK: atLaunch

do {
    let a = H(uid: "A", name: "Speakers", sillMuted: true)
    let b = H(uid: "B", name: "AirPods", sillMuted: true)
    let c = H(uid: "C", name: "USB DAC", sillMuted: true)
    let d = H(uid: "D", name: "HDMI", sillMuted: true)
    let e = H(uid: "E", name: "Theirs", sillMuted: false)
    let got = S.atLaunch(record: [a, b, c, d, e], devices: ["A": .muted, "B": .playing, "D": .unsettable, "E": .muted])
    eq(got.actions, [.unmute(a, why: "Sill ended last time while it held it muted"), .record([c])],
       "still muted: unmuted; playing, unsettable or not Sill's: dropped; not connected: kept; the record last")
    eq(got.leftovers, [c], "the one not connected kept for the next launch")
    let none = S.atLaunch(record: [], devices: [:])
    eq(none.actions, [.record([])], "no record: only its removal")
}

// MARK: 3,000 random sessions against a pretend Mac, with crashes

struct Mac {
    var mutes: [String: S.Mute]
    var names: [String: String]
    var defaultUID: String?
    var personMuted: Set<String>
    var record: [H] = []
    func device() -> D? { defaultUID.map { D(uid: $0, name: names[$0]!, mute: mutes[$0]!) } }
    /// Applies an action as the seam would; returns false for one that must never happen.
    mutating func apply(_ a: S.Action) -> String? {
        switch a {
        case .record(let r): record = r
        case .mute(let h):
            guard mutes[h.uid] == .playing else { return "muted a device that was not playing: \(h.uid)" }
            guard record.contains(h) else { return "muted \(h.uid) before the record named it" }
            mutes[h.uid] = .muted
        case .unmute(let h, _):
            guard !personMuted.contains(h.uid) else { return "unmuted \(h.uid), which its user muted" }
            if mutes[h.uid] != .unsettable { mutes[h.uid] = .playing }
        case .leaveMuted, .letGo, .tookOver, .cannot, .lookAgain: break
        }
        return nil
    }
    /// What must hold once Sill lets go: each device its user muted is muted, every other settable one plays.
    func settled() -> String? {
        for (uid, m) in mutes where m != .unsettable {
            if personMuted.contains(uid), m != .muted { return "\(uid), muted by its user, plays" }
            if !personMuted.contains(uid), m != .playing { return "\(uid) left muted by Sill" }
        }
        return nil
    }
}

var rng = SystemRandomNumberGenerator()
var crashes = 0
for trial in 0..<3_000 {
    let uids = ["S", "H", "A", "U"]
    var mac = Mac(mutes: [:], names: [:], defaultUID: "S", personMuted: [])
    for u in uids {
        mac.names[u] = "device \(u)"
        let r = Int.random(in: 0..<4, using: &rng)
        mac.mutes[u] = u == "U" ? .unsettable : (r == 0 ? .muted : .playing)
        if mac.mutes[u] == .muted { mac.personMuted.insert(u) }
    }
    var st = S.State()
    var now = 0.0
    var wanted = false
    var problem: String?
    let crashAt = Bool.random(using: &rng) ? Int.random(in: 0..<60, using: &rng) : -1
    var actionCount = 0
    var crashed = false
    steps: for _ in 0..<40 {
        switch Int.random(in: 0..<7, using: &rng) {
        case 0, 1: wanted.toggle()
        case 2: mac.defaultUID = Int.random(in: 0..<8, using: &rng) == 0 ? nil : uids.randomElement(using: &rng)
        case 3:   // the person's mute key on the default device
            if let u = mac.defaultUID, mac.mutes[u] != .unsettable {
                if mac.mutes[u] == .muted { mac.mutes[u] = .playing; mac.personMuted.remove(u) }
                else { mac.mutes[u] = .muted; mac.personMuted.insert(u) }
            }
        default: now += Double.random(in: 0...4, using: &rng)
        }
        let immediate = Bool.random(using: &rng)
        for a in st.step(wanted: wanted, immediate: immediate, why: "w", device: mac.device(), now: now) {
            if actionCount == crashAt { crashed = true; break steps }
            actionCount += 1
            if let p = mac.apply(a) { problem = p; break steps }
        }
    }
    if let problem { check(false, "trial \(trial): \(problem)"); continue }
    if crashed {
        crashes += 1
        // The next launch: the record left, read against the devices as they are.
        let launch = S.atLaunch(record: mac.record, devices: mac.mutes)
        for a in launch.actions { if let p = mac.apply(a) { check(false, "trial \(trial), launch: \(p)") } }
        if let p = mac.settled() { check(false, "trial \(trial), after a crash and a launch: \(p)") } else { passes += 1 }
        eq(mac.record, [], "trial \(trial): the launch's record empty (every device connected)")
        continue
    }
    for a in st.step(wanted: false, immediate: true, why: "Sill is quitting", device: mac.device(), now: now) {
        if let p = mac.apply(a) { check(false, "trial \(trial), quit: \(p)") }
    }
    if let p = mac.settled() { check(false, "trial \(trial), after quitting: \(p)") } else { passes += 1 }
    eq(mac.record, [], "trial \(trial): the record empty after quitting")
    eq(st.held, nil, "trial \(trial): nothing held after quitting")
}
check(crashes > 500, "enough crashes among the sessions: \(crashes)")

// MARK: The lines

typealias W = S.Words
check(W.muted("MacBook Pro Speakers", dry: false).hasPrefix("Sound only on the device: MacBook Pro Speakers muted"), "the mute's line")
check(W.muted("x", dry: true).contains("(dry run): would mute") && W.muted("x", dry: true).contains("nothing is muted"), "the dry mute's line")
check(W.unmuted("x", why: "Sill is quitting", dry: false) == "Sound only on the device: x plays again (Sill is quitting).", "the unmute's line")
check(W.unmuted("x", why: "y", dry: true).contains("(dry run): would unmute x"), "the dry unmute's line")
check(W.cannot("DELL", dry: false).contains("no mute Sill can set") && W.cannot("DELL", dry: false).contains("volume is not touched"), "the cannot line")
check(W.couldNotUnmute("x", status: -1).contains("Control Center"), "a failed unmute says how to get the sound back")
for line in [W.muted("x", dry: false), W.unmuted("x", why: "y", dry: false), W.leftMuted("x", dry: false), W.letGo("x", why: "y", dry: false),
             W.tookOver("x", dry: false), W.cannot("x", dry: false), W.couldNotMute("x", status: 1), W.kept("x"), W.couldNotRecord("y")] {
    check(line.hasPrefix("Sound only on the device") && !line.contains("\n"), "one line, in the feature's words: \(line)")
}

// MARK: This fork's defaults

check(HostConfig.app.soundOnlyOnDevice, "Sill.app: on by default")
check(!HostConfig.standard.soundOnlyOnDevice, "the CLI's `standard`: off")
var turned = HostConfig.app; turned.soundOnlyOnDevice = false
eq(HostConfig.app.changes(to: turned), "sound only on the device on → off", "its Settings line")

// MARK: The wiring, read as text (the repository is the working directory: common.sh)

func source(_ path: String) -> String { (try? String(contentsOfFile: path, encoding: .utf8)) ?? "" }
func section(_ text: String, from a: String, to b: String) -> String {
    guard let ra = text.range(of: a), let rb = text.range(of: b, range: ra.upperBound..<text.endIndex) else { return "" }
    return String(text[ra.lowerBound..<rb.lowerBound])
}
let coordinator = source("Sources/SillHost/StreamCoordinator.swift")
let mute = source("Sources/SillHost/OutputMute.swift")
check(!coordinator.isEmpty && !mute.isEmpty, "the sources read")
check(coordinator.contains("outputMute = OutputMute(real: DarkenPolicy.darkensForReal(synthetic: synthetic, bundled: !testHooks))"),
      "only Sill.app itself mutes (the darkening's rule)")
check(mute.contains("seam = real ? CoreAudioOutputMute() : DryOutputMute()"), "every other host's seam is the dry one")
let drySeam = section(mute, from: "final class DryOutputMute", to: "final class CoreAudioOutputMute")
check(!drySeam.isEmpty && !drySeam.contains("AudioObject") && !drySeam.contains("FileManager") && !drySeam.contains(".write("),
      "the dry seam touches no Core Audio device and writes no file")
check(section(coordinator, from: "private func showAudio()", to: "/// Play sound only on the device: this Mac's output").contains("lookAtOutputMute()"),
      "every change of the sound's status or its devices' count looks")
check(section(coordinator, from: "private func lookAtOutputMute()", to: "}").contains("quitting: shuttingDown"), "the look knows Sill is quitting")
check(section(coordinator, from: "private func lookAtOutputMute()", to: "}").contains("locked: lockReading.locked"), "the look knows this Mac is locked")
check(section(coordinator, from: "private func lockChanged()", to: "let now = lockReading").contains("lookAtOutputMute()"),
      "every lock and unlock looks")
check(mute.contains("holding: state.held?.sillMuted == true"), "only a device Sill muted stays muted through a lock")
let quit = section(coordinator, from: "package func shutdownForExit()", to: "audio.shutdown()")
check(quit.contains("shuttingDown = true") && quit.contains("lookAtOutputMute()")
      && quit.range(of: "shuttingDown = true")!.lowerBound < quit.range(of: "lookAtOutputMute()")!.lowerBound,
      "Quit and the signals let go of the output at once")
check(section(coordinator, from: "private func adopt(", to: "// A Mac with no screen's switch").contains("old.soundOnlyOnDevice != next.soundOnlyOnDevice"),
      "the switch turned off lets go at once")
let runActions = section(mute, from: "private func run(_ actions", to: "case .unmute")
check(runActions.contains("if recordFailed {"), "no mute the record does not name")
check(mute.contains("atexit { CoreAudioOutputMute.restoreFromRecord() }"), "an exit lets go of what the record names")
let watchdog = section(source("Sources/SillHost/PrivacyWatchdog.swift"), from: "private func end(bundlePath", to: "static func uptime()")
check(watchdog.contains("CoreAudioOutputMute.restoreFromRecord()"), "the hang watchdog lets go before its end")
check(watchdog.range(of: "try? p.run()").map { r in watchdog.range(of: "CoreAudioOutputMute.restoreFromRecord()").map { r.lowerBound < $0.lowerBound } ?? false } ?? false,
      "the watchdog opens Sill again before it touches Core Audio (a HAL hang cannot keep Sill closed)")
check(section(mute, from: "private func again()", to: "private func run(").contains("state.idle()"),
      "an idle look forgets the devices whose mute failed")
check(section(coordinator, from: "private func lookAtOutputMute()", to: "}").contains("listeners: audioListeners"),
      "every device sent the sound keeps this Mac silent, its own Play Sound off too (no one at the Mac notices)")
check(mute.contains("mScope: kAudioDevicePropertyScopeOutput") && mute.contains("AudioObjectIsPropertySettable"),
      "the output mute, settable checked first")
check(!mute.contains("kAudioDevicePropertyVolumeScalar") && !mute.contains("VolumeScalar"), "the volume never touched")
let settings = source("Sources/SillMenuBar/HostSettings.swift")
check(settings.contains("Key.soundOnlyOnDevice: base.soundOnlyOnDevice"), "Sill.app registers HostConfig.app's default")
check(source("Sources/SillMenuBar/SettingsPanes.swift").contains("Toggle(\"Play sound only on the device\""), "its switch in Settings")

print("sound-only-on-device: \(passes) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
