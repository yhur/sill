"""BlankMacScreen mutants (Sources/SillHost/BlankMacScreen.swift; docs/steps/2026-12-13-desktop-only.md, "Blank Mac
screen"), of this fork's defaults (HostConfig.app) and of VirtualDesktopLife's never-main rule as the arrangement sets it
aside: each changes the rule in one place, must compile and make blank-screen/main.swift fail. usage: mutants.py ROOT

The coordinator's wiring is read as text from the repository by the check, so it has no mutants here (a mutant compiles
a copy, and the check reads the original)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module

F = "Sources/SillHost/BlankMacScreen.swift"
H = "Sources/SillHost/HostConfig.swift"
L = "Sources/SillHost/VirtualDesktopLife.swift"
M = [
    ("on with darkening off", F, "{ virtualDesktop && darkenOn }", "{ virtualDesktop }"),
    ("on with the Virtual Desktop off", F, "{ virtualDesktop && darkenOn }", "{ darkenOn }"),
    ("a chosen stop overridden", F, "guard on, chosen == nil, virtualDesktopStop else", "guard on, virtualDesktopStop else"),
    ("the first stop unlisted", F, "guard on, chosen == nil, virtualDesktopStop else", "guard on, chosen == nil else"),
    ("the first stop while off", F, "guard on, chosen == nil, virtualDesktopStop else", "guard chosen == nil, virtualDesktopStop else"),
    ("never ended off console", F, "return !on || offConsole ? .end : .none", "return !on ? .end : .none"),
    ("never ended when turned off", F, "return !on || offConsole ? .end : .none", "return offConsole ? .end : .none"),
    ("begun while locked", F, "on && virtualDesktop && !locked && !offConsole ? .begin", "on && virtualDesktop && !offConsole ? .begin"),
    ("begun on the headless display", F, "on && virtualDesktop && !locked && !offConsole ? .begin", "on && !locked && !offConsole ? .begin"),
    ("a mirror moved by itself", F, "        for d in displays where !d.mirrors {\n", "        for d in displays {\n"),
    ("a mirror made main", F, "guard let m = displays.first(where: { $0.id == main }), !m.mirrors else", "guard let m = displays.first(where: { $0.id == main }) else"),
    ("only the main display moved", F, "        for d in displays where !d.mirrors {\n", "        for d in displays where !d.mirrors && d.id == main {\n"),
    ("the shift one way only", F, "CGPoint(x: d.origin.x - m.origin.x, y: d.origin.y - m.origin.y)", "CGPoint(x: d.origin.x - m.origin.x, y: d.origin.y)"),
    ("configured when there already", F, "        if m.origin == .zero { return [:] }\n", ""),
    ("the main back always the first screen", F, "        if let was, screens.contains(was) { return was }\n", ""),
    ("the main back a gone display", F, "        if let was, screens.contains(was) { return was }\n", "        if let was { return was }\n"),
    ("Sill's own windows brought", F, "guard layer == 0, alpha > 0, pid != ownPID,", "guard layer == 0, alpha > 0,"),
    ("panels brought", F, "guard layer == 0, alpha > 0, pid != ownPID,", "guard alpha > 0, pid != ownPID,"),
    ("windows on the Virtual Desktop brought again", F, "        return !DesktopWindowLedger.isOn(frame, virtualDesktop, among: screens)\n", "        return true\n"),
    ("windows on no screen brought", F, "        guard others.contains(where: { $0.intersects(frame) }) else { return false }\n", ""),
    ("the began line's count", F, "\\(moved) of \\(of) window", "\\(of) of \\(of) window"),
    ("Sill.app's Virtual Desktop off", H, "        c.virtualDesktop = true\n", "        c.virtualDesktop = false\n"),
    ("Sill.app's darkening only away", H, "        c.darkenScreen = .any\n", "        c.darkenScreen = .away\n"),
    ("Sill.app's keys lock", H, "        c.darkenKeysLock = false\n", "        c.darkenKeysLock = true\n"),
    ("Sill.app's pointer hidden", H, "        c.darkenHidesPointer = false\n", "        c.darkenHidesPointer = true\n"),
    ("main Sill made removed", L, "        if s.isMain, !s.mainWanted {\n", "        if s.isMain {\n"),
    ("main by accident kept", L, "        if s.isMain, !s.mainWanted {\n", "        if s.isMain, s.mainWanted {\n"),
]
sys.exit(0 if module.mutate("blank-screen", M, sys.argv[1]) else 1)
