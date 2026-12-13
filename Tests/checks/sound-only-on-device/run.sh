#!/bin/bash
# SoundOnlyOnDevice (Sources/SillHost/SoundOnlyOnDevice.swift; docs/steps/2026-12-13-desktop-only.md, "Sound only on the
# device"): this fork's Play sound only on the device. When this Mac's default output is muted and let go, what is muted,
# left or said, the default output changing, the person's own mute, the hold, the record before every mute and the
# launch after a crash, 3,000 random sessions with crashes against a pretend Mac, the lines, this fork's defaults and the
# wiring read as text. Compiled with StreamProtocol's sources, HostConfig.swift and VirtualDesktopSize.swift as one module
# (module.txt; ../module.py drops their `import StreamProtocol`). Touches no Core Audio device.
#   Tests/checks/sound-only-on-device/run.sh             compile and run the check
#   Tests/checks/sound-only-on-device/run.sh --mutants   one-line mutants of SoundOnlyOnDevice.swift and the defaults; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
