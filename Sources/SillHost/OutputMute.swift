import CoreAudio
import Foundation
import StreamProtocol

/// Play sound only on the device (SoundOnlyOnDevice decides; docs/steps/2026-12-13-desktop-only.md, "Sound only on the
/// device"): the seam that reads and sets the default output device's mute, follows it, and keeps the record. Sill.app's is
/// CoreAudioOutputMute; every other host's is DryOutputMute, a pretend device with its record in memory, which touches no
/// Core Audio device and writes no file. On the main actor, as OutputMute calls it.
protocol OutputMuteSeam: AnyObject {
    /// Whether this seam only says what it would do.
    var dry: Bool { get }
    /// The default output device now, its mute as Core Audio has it.
    func defaultDevice() -> SoundOnlyOnDevice.Device?
    /// The mute of the device with this UID, or nil when it is not connected.
    func mute(of uid: String) -> SoundOnlyOnDevice.Mute?
    /// Sets the device's output mute; noErr (0) or Core Audio's error.
    func setMute(_ uid: String, _ on: Bool) -> Int32
    /// The record a Sill that ended without letting go left; empty for none.
    func loadRecord() -> [SoundOnlyOnDevice.Held]
    /// Writes the record (empty: removes it), synced before it returns; nil, or why it could not.
    func saveRecord(_ record: [SoundOnlyOnDevice.Held]) -> String?
    /// Called on the main actor when the default output device changes, or the watched device's mute does.
    var onChange: (@MainActor () -> Void)? { get set }
    /// Follow this device's mute (nil: none).
    func watch(_ uid: String?)
}

/// Every host but Sill.app itself: one pretend device whose mute is a variable, and the record in memory.
final class DryOutputMute: OutputMuteSeam {
    let dry = true
    private var muted = false
    private var record: [SoundOnlyOnDevice.Held] = []
    var onChange: (@MainActor () -> Void)?
    static let uid = "dry-run-output"
    func defaultDevice() -> SoundOnlyOnDevice.Device? {
        SoundOnlyOnDevice.Device(uid: Self.uid, name: "this Mac’s output", mute: muted ? .muted : .playing)
    }
    func mute(of uid: String) -> SoundOnlyOnDevice.Mute? { uid == Self.uid ? (muted ? .muted : .playing) : nil }
    func setMute(_ uid: String, _ on: Bool) -> Int32 { if uid == Self.uid { muted = on }; return 0 }
    func loadRecord() -> [SoundOnlyOnDevice.Held] { record }
    func saveRecord(_ record: [SoundOnlyOnDevice.Held]) -> String? { self.record = record; return nil }
    func watch(_ uid: String?) {}
}

/// Sill.app's: Core Audio's default output device (kAudioHardwarePropertyDefaultOutputDevice) and its own output mute
/// (kAudioDevicePropertyMute, output scope, main element), as macOS's Screen Sharing sets it. A device whose mute is
/// missing or not settable is `.unsettable`; its volume is never touched. Listeners on the default output device and on
/// the watched device's mute call `onChange` on the main actor. The record is ~/Library/Application Support/Sill/
/// sound-mute.json, written atomically and synced before a mute; `restoreFromRecord` reads it at exit (atexit) and at the
/// hang watchdog's end, from any thread. NEVER run by an agent or a test: only Sill.app itself makes one
/// (DarkenPolicy.darkensForReal).
final class CoreAudioOutputMute: OutputMuteSeam {
    let dry = false
    var onChange: (@MainActor () -> Void)?
    private var watched: (id: AudioObjectID, uid: String, block: AudioObjectPropertyListenerBlock)?
    private var defaultBlock: AudioObjectPropertyListenerBlock?

    private static var defaultAddress: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal,
                                   mElement: kAudioObjectPropertyElementMain)
    }
    /// The device's own output mute, on its main element (not each channel's).
    private static var muteAddress: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    init() {
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor in self?.onChange?() }
        }
        defaultBlock = block
        var address = Self.defaultAddress
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, block)
        // A Sill that leaves by exit() (Quit's and the signals' timeouts) lets go of what the record names.
        atexit { CoreAudioOutputMute.restoreFromRecord() }
    }

    func defaultDevice() -> SoundOnlyOnDevice.Device? {
        var address = Self.defaultAddress
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr,
              id != kAudioObjectUnknown, let uid = Self.string(id, kAudioDevicePropertyDeviceUID) else { return nil }
        let name = SafeText.label(Self.string(id, kAudioObjectPropertyName) ?? uid)
        return SoundOnlyOnDevice.Device(uid: uid, name: name, mute: Self.mute(id))
    }

    func mute(of uid: String) -> SoundOnlyOnDevice.Mute? {
        Self.device(uid).map(Self.mute)
    }

    func setMute(_ uid: String, _ on: Bool) -> Int32 { Self.set(uid, on) }

    func loadRecord() -> [SoundOnlyOnDevice.Held] { Self.readRecord() }

    func saveRecord(_ record: [SoundOnlyOnDevice.Held]) -> String? {
        guard let url = Self.recordURL else { return "no Application Support folder" }
        do {
            if record.isEmpty {
                if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
                return nil
            }
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(record).write(to: url, options: .atomic)
            if let handle = FileHandle(forWritingAtPath: url.path) {
                try? handle.synchronize()
                try? handle.close()
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func watch(_ uid: String?) {
        var address = Self.muteAddress
        if let w = watched, w.uid != uid {
            AudioObjectRemovePropertyListenerBlock(w.id, &address, .main, w.block)
            watched = nil
        }
        guard watched == nil, let uid, let id = Self.device(uid) else { return }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor in self?.onChange?() }
        }
        if AudioObjectAddPropertyListenerBlock(id, &address, .main, block) == noErr {
            watched = (id, uid, block)
        }
    }

    // MARK: Core Audio, from any thread

    private static func device(_ uid: String) -> AudioObjectID? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyTranslateUIDToDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var cf = uid as CFString
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = withUnsafeMutablePointer(to: &cf) { qualifier in
            AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address,
                                       UInt32(MemoryLayout<CFString>.size), qualifier, &size, &id)
        }
        return status == noErr && id != kAudioObjectUnknown ? id : nil
    }

    private static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    private static func mute(_ id: AudioObjectID) -> SoundOnlyOnDevice.Mute {
        var address = muteAddress
        guard AudioObjectHasProperty(id, &address) else { return .unsettable }
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(id, &address, &settable) == noErr, settable.boolValue else { return .unsettable }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return .unsettable }
        return value != 0 ? .muted : .playing
    }

    private static func set(_ uid: String, _ on: Bool) -> Int32 {
        guard let id = device(uid) else { return Int32(kAudioHardwareBadDeviceError) }
        var address = muteAddress
        var value: UInt32 = on ? 1 : 0
        return AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }

    private static var recordURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Sill", isDirectory: true).appendingPathComponent("sound-mute.json")
    }

    private static func readRecord() -> [SoundOnlyOnDevice.Held] {
        guard let url = recordURL, let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([SoundOnlyOnDevice.Held].self, from: data)) ?? []
    }

    /// The last word at an exit or the hang watchdog's end, from any thread: each device the record names that is still
    /// muted plays again, then the record goes (the devices not connected stay in it for the next launch). Prints nothing
    /// (the log may be what is stuck). Sill.app only: nothing else writes the record.
    static func restoreFromRecord() {
        let record = readRecord()
        guard !record.isEmpty else { return }
        var kept: [SoundOnlyOnDevice.Held] = []
        for h in record where h.sillMuted {
            guard let id = device(h.uid) else { kept.append(h); continue }
            if mute(id) == .muted { _ = set(h.uid, false) }
        }
        guard let url = recordURL else { return }
        if kept.isEmpty { try? FileManager.default.removeItem(at: url) }
        else { try? JSONEncoder().encode(kept).write(to: url, options: .atomic) }
    }
}

/// Play sound only on the device, carried out: the state (SoundOnlyOnDevice.State), the seam, the hold's timer and the
/// lines. The coordinator calls `look` whenever what it decides from may have changed (the sound's status, the devices
/// that play it, Settings, Quit); the seam's own changes (the default output device, the held device's mute) look again.
@MainActor
final class OutputMute {
    private let seam: OutputMuteSeam
    private var state: SoundOnlyOnDevice.State
    private var last = (wanted: false, immediate: true, why: "")
    private var timer: Task<Void, Never>?
    private let origin = ContinuousClock.now

    /// `real`: Sill.app itself (DarkenPolicy.darkensForReal): Core Audio's devices and the record on disk; at once, the
    /// record a Sill that ended without letting go left is acted on. Anything else: the dry run.
    init(real: Bool) {
        seam = real ? CoreAudioOutputMute() : DryOutputMute()
        let record = seam.loadRecord()
        var devices: [String: SoundOnlyOnDevice.Mute] = [:]
        for h in record { devices[h.uid] = seam.mute(of: h.uid) }
        let launch = SoundOnlyOnDevice.atLaunch(record: record, devices: devices)
        state = SoundOnlyOnDevice.State(leftovers: launch.leftovers)
        if !record.isEmpty {
            run(launch.actions)
            for h in launch.leftovers { print(SoundOnlyOnDevice.Words.kept(h.name)) }
        }
        seam.onChange = { [weak self] in self?.again() }
    }

    /// What the coordinator knows now.
    func look(on: Bool, sendAudio: Bool, listeners: Int, locked: Bool, lockComing: Bool = false, quitting: Bool) {
        last = (SoundOnlyOnDevice.wanted(on: on, sendAudio: sendAudio, listeners: listeners, quitting: quitting,
                                         locked: locked, holding: state.held?.sillMuted == true, lockComing: lockComing),
                SoundOnlyOnDevice.immediate(on: on, sendAudio: sendAudio, listeners: listeners, quitting: quitting),
                SoundOnlyOnDevice.why(on: on, sendAudio: sendAudio, listeners: listeners, quitting: quitting))
        again()
    }

    private func again() {
        // No device is read while nothing is held, nothing is wanted and no device a crash left muted waits to be seen:
        // an idle Sill touches no Core Audio device. The devices said to have no settable mute (or whose mute failed)
        // are forgotten, so the next sound tries each again.
        guard last.wanted || state.held != nil || !state.leftovers.isEmpty else { state.idle(); return }
        let now = (ContinuousClock.now - origin) / .seconds(1)
        run(state.step(wanted: last.wanted, immediate: last.immediate, why: last.why, device: seam.defaultDevice(), now: now))
        seam.watch(state.held?.uid)
    }

    private func run(_ actions: [SoundOnlyOnDevice.Action]) {
        typealias W = SoundOnlyOnDevice.Words
        let dry = seam.dry
        var recordFailed = false
        for action in actions {
            switch action {
            case .record(let r):
                if let why = seam.saveRecord(r) {
                    recordFailed = true
                    print(W.couldNotRecord(why))
                } else {
                    recordFailed = false
                }
            case .mute(let h):
                if recordFailed {
                    // Never a mute the record does not name: a crash could not undo it.
                    _ = state.muteFailed(uid: h.uid)
                    continue
                }
                let status = seam.setMute(h.uid, true)
                if status == 0 {
                    print(W.muted(h.name, dry: dry))
                } else {
                    print(W.couldNotMute(h.name, status: status))
                    run(state.muteFailed(uid: h.uid))
                }
            case .unmute(let h, let why):
                let status = seam.setMute(h.uid, false)
                print(status == 0 ? W.unmuted(h.name, why: why, dry: dry) : W.couldNotUnmute(h.name, status: status))
            case .leaveMuted(let h):
                print(W.leftMuted(h.name, dry: dry))
            case .letGo(let h, let why):
                print(W.letGo(h.name, why: why, dry: dry))
            case .tookOver(let h):
                print(W.tookOver(h.name, dry: dry))
            case .cannot(_, let name):
                print(W.cannot(name, dry: dry))
            case .lookAgain(let after):
                timer?.cancel()
                timer = Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .seconds(after + 0.05))
                    guard !Task.isCancelled else { return }
                    self?.again()
                }
            }
        }
    }
}
