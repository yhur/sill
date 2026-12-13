#!/bin/bash
# MacScreen and MacScreenChoice (Sources/StreamProtocol/MacScreen.swift, Sources/SillHost/MacScreenChoice.swift;
# docs/steps/2026-12-13-desktop-only.md, "The Mac's own screen in landscape"): when a device asks for the Mac's own screen,
# which stop the Desktop takes, whether the Virtual Desktop is wanted and whether a session darkens; VirtualDesktopLife's
# `wanted` and DarkenPolicy's `plain` sessions and `chose`; the two wire fields; the wiring read as text. Compiled with
# StreamProtocol's sources and the host files module.txt names as one module (../module.py drops `import StreamProtocol`).
#   Tests/checks/mac-screen/run.sh             compile and run the check
#   Tests/checks/mac-screen/run.sh --mutants   one-line mutants of the rule and its wiring's pure parts; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
