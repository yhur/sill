#!/bin/bash
# BlankMacScreen (Sources/SillHost/BlankMacScreen.swift; docs/steps/2026-12-13-desktop-only.md, "Blank Mac screen"): this
# fork's Mac screen while a device streams. When it is on, the Desktop's first stop, when the arrangement begins and ends,
# the origins that make a display main with the arrangement kept (and back), which display is main again, which windows
# go onto the Virtual Desktop, a round trip of a desk's windows through the arrangement, the lines, this fork's defaults
# (HostConfig.app) and the coordinator's wiring read as text. Compiled with StreamProtocol's sources, HostConfig.swift,
# VirtualDesktopSize.swift, DesktopWindowLedger.swift, WindowRestore.swift, VirtualDesktopApps.swift and
# VirtualDesktopLife.swift as one module (module.txt; ../module.py drops their `import StreamProtocol`).
#   Tests/checks/blank-screen/run.sh             compile and run the check
#   Tests/checks/blank-screen/run.sh --mutants   one-line mutants of BlankMacScreen.swift and its wiring; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
