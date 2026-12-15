"""SoundOnlyOnDevice mutants (Sources/SillHost/SoundOnlyOnDevice.swift; docs/steps/2026-12-13-desktop-only.md, "Sound only
on the device") and of this fork's default (HostConfig.app): each changes the rule in one place, must compile and make
sound-only-on-device/main.swift fail. usage: mutants.py ROOT

The wiring (OutputMute.swift, the coordinator, the watchdog, Sill.app's settings) is read as text from the repository by
the check, so it has no mutants here (a mutant compiles a copy, and the check reads the original)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module

F = "Sources/SillHost/SoundOnlyOnDevice.swift"
H = "Sources/SillHost/HostConfig.swift"
M = [
    ("wanted without Send Audio", F, "on && !quitting && (sendAudio && listeners > 0 || locked && holding)", "on && !quitting && (listeners > 0 || locked && holding)"),
    ("wanted with no device", F, "on && !quitting && (sendAudio && listeners > 0 || locked && holding)", "on && !quitting && (sendAudio || locked && holding)"),
    ("wanted while quitting", F, "on && !quitting && (sendAudio && listeners > 0 || locked && holding)", "on && (sendAudio && listeners > 0 || locked && holding)"),
    ("wanted with the switch off", F, "on && !quitting && (sendAudio && listeners > 0 || locked && holding)", "!quitting && (sendAudio && listeners > 0 || locked && holding)"),
    ("unmuted at a lock with no device", F, "on && !quitting && (sendAudio && listeners > 0 || locked && holding)", "on && !quitting && (sendAudio && listeners > 0)"),
    ("muted at any lock", F, "on && !quitting && (sendAudio && listeners > 0 || locked && holding)", "on && !quitting && (sendAudio && listeners > 0 || locked)"),
    ("a quit waits out the hold", F, "!on || !sendAudio || listeners <= 0 || quitting", "!on || !sendAudio || listeners <= 0"),
    ("the last device leaving waits", F, "!on || !sendAudio || listeners <= 0 || quitting", "!on || !sendAudio || quitting"),
    ("every release at once", F, "!on || !sendAudio || listeners <= 0 || quitting", "true"),
    ("the mute before the record", F, "return [.record(record), .mute(h)]", "return [.mute(h), .record(record)]"),
    ("no record before the mute", F, "return [.record(record), .mute(h)]", "return [.mute(h)]"),
    ("a muted device taken as Sill's", F, "let h = Held(uid: device.uid, name: device.name, sillMuted: false)\n                held = h\n                return [.leaveMuted(h)]",
     "let h = Held(uid: device.uid, name: device.name, sillMuted: true)\n                held = h\n                return [.leaveMuted(h)]"),
    ("the person's device unmuted at the end", F, "let first: Action = h.sillMuted ? .unmute(h, why: why) : .letGo(h, why: why)", "let first: Action = .unmute(h, why: why)"),
    ("Sill's device never unmuted", F, "let first: Action = h.sillMuted ? .unmute(h, why: why) : .letGo(h, why: why)", "let first: Action = .letGo(h, why: why)"),
    ("the record left after a release", F, "        return [first, .record(record)]\n", "        return [first]\n"),
    ("the person's unmute ignored", F, "if let h = held, h.sillMuted, let device, device.uid == h.uid, device.mute == .playing {", "if false, let h = held, h.sillMuted, let device, device.uid == h.uid, device.mute == .playing {"),
    ("the hold forgotten at the person's unmute", F, "                if !wanted { actions += release(immediate: immediate, why: why, now: now) }\n", ""),
    ("the default output change ignored", F, "guard let device, device.uid == h.uid else {", "guard let device else {"),
    ("the new default not taken", F, "                    if let device { actions += take(device) }\n", ""),
    ("unsettable said every look", F, "                guard !saidCannot.contains(device.uid) else { return [] }\n                saidCannot.insert(device.uid)\n                return [.cannot",
     "                saidCannot.insert(device.uid)\n                return [.cannot"),
    ("a failed mute tried again", F, "                guard !saidCannot.contains(device.uid) else { return [] }    // a mute that failed this sound\n", ""),
    ("no hold", F, "            if !immediate {\n", "            if false {\n"),
    ("the hold never ends", F, "if let at = releaseAt, now < at { return [.lookAgain(after: at - now)] }", "if let at = releaseAt { return [.lookAgain(after: at - now)] }"),
    ("the hold restarted every look", F, "if releaseAt == nil { releaseAt = now + SoundOnlyOnDevice.hold }", "releaseAt = now + SoundOnlyOnDevice.hold"),
    ("the hold kept when the sound is back", F, "            guard wanted else { return release(immediate: immediate, why: why, now: now) }\n            releaseAt = nil\n",
     "            guard wanted else { return release(immediate: immediate, why: why, now: now) }\n"),
    ("cannot never said again", F, "            releaseAt = nil\n            saidCannot = []\n            return letGo(h, why: why)", "            releaseAt = nil\n            return letGo(h, why: why)"),
    ("cannot never said again with nothing held", F, "                releaseAt = nil\n                saidCannot = []\n                return []", "                releaseAt = nil\n                return []"),
    ("leftovers dropped from the record", F, "var r = leftovers.filter { $0.uid != held?.uid }", "var r: [Held] = []"),
    ("the person's device in the record", F, "if let held, held.sillMuted { r.append(held) }", "if let held { r.append(held) }"),
    ("launch unmutes a playing device", F, "case .playing?, .unsettable?: break", "case .playing?, .unsettable?: actions.append(.unmute(h, why: \"Sill ended last time while it held it muted\"))"),
    ("launch forgets a device not connected", F, "case nil: kept.append(h)", "case nil: break"),
    ("launch unmutes the person's", F, "for h in record where h.sillMuted {", "for h in record {"),
    ("launch leaves the record", F, "        actions.append(.record(kept))\n", ""),
    ("muteFailed keeps it held", F, "            held = nil\n            saidCannot.insert(uid)\n", "            saidCannot.insert(uid)\n"),
    ("the dry line mutes", F, "mute \\(name) while a device plays this Mac’s sound; nothing is muted.", "mute \\(name) while a device plays this Mac’s sound."),
    ("Sill.app's default off", H, "        c.soundOnlyOnDevice = true\n", "        c.soundOnlyOnDevice = false\n"),
]
sys.exit(0 if module.mutate("sound-only-on-device", M, sys.argv[1]) else 1)
