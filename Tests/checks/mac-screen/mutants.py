"""MacScreen and MacScreenChoice mutants (Sources/StreamProtocol/MacScreen.swift, Sources/SillHost/MacScreenChoice.swift;
docs/steps/2026-12-13-desktop-only.md, "The Mac's own screen in landscape"), with VirtualDesktopLife's `wanted` and
DarkenPolicy's `plain` sessions: each changes the rule in one place, must compile and make mac-screen/main.swift fail.
usage: mutants.py ROOT

The wiring (the coordinator, the server, the iPhone's hello and viewports) is read as text from the repository by the
check, so it has no mutants here (a mutant compiles a copy, and the check reads the original)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module

P = "Sources/StreamProtocol/MacScreen.swift"
C = "Sources/SillHost/MacScreenChoice.swift"
L = "Sources/SillHost/VirtualDesktopLife.swift"
D = "Sources/SillHost/DarkenPolicy.swift"
V = "Sources/StreamProtocol/Viewport.swift"
H = "Sources/StreamProtocol/Compatibility.swift"
M = [
    ("an iPad asks", P, "        phone && !onExternalDisplay && width > 0 && height > 0\n", "        !onExternalDisplay && width > 0 && height > 0\n"),
    ("an external display ignored", P, "        phone && !onExternalDisplay && width > 0 && height > 0\n", "        phone && width > 0 && height > 0\n"),
    ("upright does not ask", P, "        phone && !onExternalDisplay && width > 0 && height > 0\n", "        phone && !onExternalDisplay && width > height\n"),
    ("an unmeasured space asks", P, "        phone && !onExternalDisplay && width > 0 && height > 0\n", "        phone && !onExternalDisplay\n"),
    ("the viewport's word not kept", V, "        self.macScreen = macScreen\n", ""),
    ("the hello's word not kept", H, "        self.macScreen = macScreen\n", ""),
    ("nil taken as asking", C, "    static func asks(_ said: Bool?) -> Bool { said == true }", "    static func asks(_ said: Bool?) -> Bool { said != false }"),
    ("wanted with Blank Mac screen off ignored", C, "        !on || asks.isEmpty || asks.contains(false)\n", "        asks.isEmpty || asks.contains(false)\n"),
    ("no device: not wanted", C, "        !on || asks.isEmpty || asks.contains(false)\n", "        !on || asks.contains(false)\n"),
    ("one asking device wins", C, "        !on || asks.isEmpty || asks.contains(false)\n", "        !on || asks.isEmpty || !asks.contains(true)\n"),
    ("the stop while off", C, "        guard on else { return .keep }\n", ""),
    ("the main display for a chosen screen", C, "        return chosen == DesktopDisplays.virtualDesktopChoice ? .mainDisplay : .keep\n", "        return chosen != nil ? .mainDisplay : .keep\n"),
    ("never back to the main display", C, "        return chosen == DesktopDisplays.virtualDesktopChoice ? .mainDisplay : .keep\n", "        return .keep\n"),
    ("the Virtual Desktop over a chosen stop", C, "BlankMacScreen.firstStop(on: true, chosen: chosen, virtualDesktopStop: virtualDesktopStop) != nil ? .virtualDesktop : .keep",
     "BlankMacScreen.firstStop(on: true, chosen: nil, virtualDesktopStop: virtualDesktopStop) != nil ? .virtualDesktop : .keep"),
    ("darkens no more", C, "    static func darkens(on: Bool, asks: Bool) -> Bool { true }", "    static func darkens(on: Bool, asks: Bool) -> Bool { !(on && asks) }"),
    ("routes swapped", C, "} else if s.away { out.away += 1 } else { out.home += 1 }", "} else if s.away { out.home += 1 } else { out.away += 1 }"),
    ("the first line without first", C, "\\(first ? \" first\" : \"\") (Blank Mac screen)", " (Blank Mac screen)"),
    ("unwanted kept for its grace", L, "        if !s.wanted { return spaced(.remove(.macScreen), now: now) }\n", ""),
    ("unwanted removed unspaced", L, "        if !s.wanted { return spaced(.remove(.macScreen), now: now) }\n", "        if !s.wanted { return .remove(.macScreen) }\n"),
    ("unwanted removed while shown", L, "        if s.shown { return .keep(until: nil) }\n        if !s.wanted", "        if !s.wanted { return spaced(.remove(.macScreen), now: now) }\n        if s.shown { return .keep(until: nil) }\n        if false"),
    ("the removal's words", L, "        case .macScreen: return \"every device asks for this Mac's own screen\"", "        case .macScreen: return \"turned off\""),
    ("plain sessions not sessions", D, "        var sessions: Int { away + home + plain }", "        var sessions: Int { away + home }"),
    ("plain not kept", D, "            self.plain = max(0, plain)\n", ""),
    ("the wait kept for a plain session", D, "            if counting == 0, self.plain > 0, countingBefore > 0 || pending {", "            if false {"),
    ("lit at a departure of all", D, "            if counting == 0, self.plain > 0, countingBefore > 0 || pending {", "            if counting == 0, countingBefore > 0 || pending {"),
    ("not lit during the wait", D, "            if counting == 0, self.plain > 0, countingBefore > 0 || pending {", "            if counting == 0, self.plain > 0, countingBefore > 0 {"),
    ("the darkening's line unsaid", D, "                if up { out.append(.line(Words.macScreen)) }\n", ""),
]
sys.exit(0 if module.mutate("mac-screen", M, sys.argv[1]) else 1)
