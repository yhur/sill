// MacScreen and MacScreenChoice (Sources/StreamProtocol/MacScreen.swift, Sources/SillHost/MacScreenChoice.swift;
// docs/steps/2026-12-13-desktop-only.md, "The Mac's own screen in landscape"; Yoonseok, 2026-12-13: "when no monitor is
// connected, for the landscape mode, don't use the virtual desktop"), compiled as one module (module.txt) with
// StreamProtocol's sources, BlankMacScreen, VirtualDesktopLife and DarkenPolicy.
//
//   Tests/checks/mac-screen/run.sh             compile and run the check
//   Tests/checks/mac-screen/run.sh --mutants   one-line mutants; each must fail it
//
// What it checks: the device's rule (`MacScreen.asks`: an iPhone held sideways with no external display, nothing else);
// the wire (`Viewport.macScreen` and `Hello.macScreen` optional, left out when nil, skipped by an older decoder, kept by
// ViewportBounds.held, never a refusal); the Mac's rule (`asks`, `virtualDesktopWanted`, `stop` for every combination,
// `darkens`, `counts`); a session walked through (landscape, a turn upright and back, an external display attached and
// gone, a second device); VirtualDesktopLife's `wanted` (removed now and spaced when no device wants it, never while shown
// or locked, its words); DarkenPolicy's `plain` sessions (never darkening, counted as sessions; lit at once while only
// they are connected: a turn sideways, a darkening one leaving one behind, one connecting during the wait; dark again at
// once at a turn upright; the last device leaving still waits); the
// lines; and the wiring read as text (the coordinator, the server's hello before the registration, the iPhone's hello and
// viewports).
import CoreGraphics
import Foundation

var failures = 0, passes = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    if ok { passes += 1 } else { failures += 1; print("FAIL \(what())") }
}
func eq<T: Equatable>(_ a: T, _ b: T, _ what: String) { check(a == b, "\(what): \(a) ≠ \(b)") }

typealias C = MacScreenChoice
let vdChoice = DesktopDisplays.virtualDesktopChoice

// MARK: The device's rule

check(MacScreen.asks(phone: true, onExternalDisplay: false, width: 852, height: 393), "an iPhone held sideways, no external display: asks")
check(MacScreen.asks(phone: true, onExternalDisplay: false, width: 393, height: 852), "an iPhone upright, no external display: asks too (2026-12-15)")
check(!MacScreen.asks(phone: true, onExternalDisplay: true, width: 852, height: 393), "sideways with an external display: the Virtual Desktop")
check(!MacScreen.asks(phone: true, onExternalDisplay: true, width: 393, height: 852), "upright with an external display: the Virtual Desktop")
check(!MacScreen.asks(phone: false, onExternalDisplay: false, width: 1376, height: 1032), "an iPad held sideways: the Virtual Desktop, as before")
check(MacScreen.asks(phone: true, onExternalDisplay: false, width: 500, height: 500), "a square space asks as any measured one")
check(!MacScreen.asks(phone: true, onExternalDisplay: false, width: 0, height: 0), "an unmeasured space does not ask")
check(!MacScreen.asks(phone: true, onExternalDisplay: false, width: 393, height: 0) && !MacScreen.asks(phone: true, onExternalDisplay: false, width: 0, height: 852), "nor one with a side unmeasured")
eq(MacScreen.line(asks: true, onExternalDisplay: false), "mac screen: asking for the Mac's own screen (an iPhone held sideways, no external display).", "the device's line, asking")
eq(MacScreen.line(asks: false, onExternalDisplay: true), "mac screen: asking for the Virtual Desktop (an external display shows the picture).", "the device's line, a display")
eq(MacScreen.line(asks: false, onExternalDisplay: false), "mac screen: asking for the Virtual Desktop (upright, or not an iPhone).", "the device's line, upright")

// MARK: The wire

func json<T: Encodable>(_ v: T) -> String {
    let e = JSONEncoder(); e.outputFormatting = .sortedKeys
    return String(data: try! e.encode(v), encoding: .utf8)!
}
let plain = Viewport(width: 852, height: 393, scale: nil)
check(!json(plain).contains("macScreen"), "a viewport without the word leaves the key out (what every device before sent)")
var asking = plain; asking.macScreen = true
check(json(asking).contains(#""macScreen":true"#), "a viewport asking carries macScreen true")
eq(Wire.decode(Viewport.self, from: Wire.encode(asking))?.macScreen, true, "and decodes")
eq(Wire.decode(Viewport.self, from: Data(#"{"width":852,"height":393}"#.utf8))?.macScreen, nil, "an older device's viewport decodes with none")
struct OldViewport: Codable, Equatable { var width: Double; var height: Double; var scale: Double? }
eq(Wire.decode(OldViewport.self, from: Wire.encode(asking)), OldViewport(width: 852, height: 393, scale: nil), "an older host skips the key unharmed")
eq(ViewportBounds.held(asking)?.macScreen, true, "held keeps the word")
eq(ViewportBounds.refusal(asking), nil, "a host never refuses a viewport for it")
check(Viewport(width: 1, height: 1, scale: nil, macScreen: false).macScreen == false, "the initializer's word")
check(!json(Hello(appVersion: "0.7.1")).contains("macScreen"), "a hello without the word leaves the key out")
eq(Wire.decode(Hello.self, from: Wire.encode(Hello(appVersion: "0.7.1", macScreen: true)))?.macScreen, true, "the hello's word decodes")
struct OldHello: Codable, Equatable { var appVersion: String? }
eq(Wire.decode(OldHello.self, from: Wire.encode(Hello(appVersion: "0.7.1", macScreen: true))), OldHello(appVersion: "0.7.1"), "an older host skips the hello's key")

// MARK: The Mac's rule

check(C.asks(true) && !C.asks(false) && !C.asks(nil), "asked: true only (nil, a device from before, is not asking)")
check(C.virtualDesktopWanted(on: true, asks: []), "no device: wanted (the grace counts as always)")
check(!C.virtualDesktopWanted(on: true, asks: [true]), "the one device asks for the Mac's own screen: not wanted")
check(C.virtualDesktopWanted(on: true, asks: [false]), "the one device does not: wanted")
check(C.virtualDesktopWanted(on: true, asks: [true, false]), "one of two does not: wanted")
check(!C.virtualDesktopWanted(on: true, asks: [true, true]), "both ask: not wanted")
check(C.virtualDesktopWanted(on: false, asks: [true]), "Blank Mac screen off: wanted (upstream's rules alone)")
check(C.virtualDesktopWanted(on: false, asks: []), "off, no device: wanted")

// `stop` against its sentences, every combination.
for on in [false, true] {
    for wanted in [false, true] {
        for chosen in [nil, vdChoice, "UUID-OF-THE-DELL"] as [String?] {
            for listed in [false, true] {
                let got = C.stop(on: on, wanted: wanted, chosen: chosen, virtualDesktopStop: listed)
                let want: C.Stop
                if !on { want = .keep }
                else if wanted { want = chosen == nil && listed ? .virtualDesktop : .keep }
                else { want = chosen == vdChoice ? .mainDisplay : .keep }
                eq(got, want, "stop(on: \(on), wanted: \(wanted), chosen: \(chosen ?? "nil"), listed: \(listed))")
                // With the Virtual Desktop wanted it is BlankMacScreen.firstStop's choice exactly.
                if on && wanted {
                    eq(got == .virtualDesktop, BlankMacScreen.firstStop(on: true, chosen: chosen, virtualDesktopStop: listed) != nil,
                       "wanted: firstStop's choice (chosen \(chosen ?? "nil"), listed \(listed))")
                }
            }
        }
    }
}

check(C.darkens(on: true, asks: true), "a device asking for the Mac's own screen darkens it too (not at the Mac)")
check(C.darkens(on: true, asks: false), "one not asking darkens")
check(C.darkens(on: false, asks: true), "Blank Mac screen off: it darkens as darkening says (its scope)")
check(C.darkens(on: false, asks: false), "off, not asking: darkens")
let n = C.counts(on: true, sessions: [(away: true, asks: true), (away: false, asks: true), (away: true, asks: false), (away: false, asks: false), (away: false, asks: false)])
check(n.away == 2 && n.home == 3 && n.plain == 0, "the counts: every session by its route, none plain: \(n)")
let off = C.counts(on: false, sessions: [(away: true, asks: true), (away: false, asks: true)])
check(off.away == 1 && off.home == 1 && off.plain == 0, "off: every session by its route: \(off)")
let none = C.counts(on: true, sessions: [])
check(none.away == 0 && none.home == 0 && none.plain == 0, "no session: none")

// MARK: A session walked through (one choice kept as the catalog keeps it)

do {
    var chosen: String? = nil
    var asks: [Bool] = []
    func follow(_ what: String, _ expect: C.Stop, listed: Bool = true) {
        let s = C.stop(on: true, wanted: C.virtualDesktopWanted(on: true, asks: asks), chosen: chosen, virtualDesktopStop: listed)
        eq(s, expect, what)
        switch s {
        case .keep: break
        case .virtualDesktop: chosen = vdChoice
        case .mainDisplay: chosen = nil
        }
    }
    asks = [true]
    follow("an iPhone connects held sideways: the main display already (nothing to choose)", .keep)
    check(chosen == nil, "…the Desktop on the main display")
    asks = [false]
    follow("turned upright: the Virtual Desktop", .virtualDesktop)
    follow("the next viewport upright: nothing more", .keep)
    asks = [true]
    follow("sideways again: the main display", .mainDisplay)
    asks = [false]
    follow("an external display attached (sideways): the Virtual Desktop", .virtualDesktop)
    asks = [true]
    follow("the display gone, still sideways: the main display", .mainDisplay)
    asks = [true, false]
    follow("an iPad joins: the Virtual Desktop for both", .virtualDesktop)
    asks = [true]
    follow("the iPad leaves: the main display", .mainDisplay)
    asks = [false]
    follow("upright on a Mac that cannot make the Virtual Desktop: the main display stays", .keep, listed: false)
    check(chosen == nil, "…still the main display")
    chosen = vdChoice
    asks = [true]
    follow("a reconnect within the choice's span, held sideways: off the Virtual Desktop it came back to", .mainDisplay)
}

// MARK: VirtualDesktopLife's `wanted`

typealias Life = VirtualDesktopLife
do {
    var s = Life.Seen()
    s.switchOn = true; s.shown = true; s.available = true; s.realScreens = 1
    var life = Life(grace: 5)
    eq(life.look(s, at: 0), .make, "shown: made")
    life.made(.virtualDesktop, at: 0)
    s.exists = true
    eq(life.look(s, at: 1), .keep(until: nil), "shown: kept")
    s.shown = false; s.wanted = false
    eq(life.look(s, at: 2), .spaced(.remove(.macScreen), until: 3), "no device wants it 2 s after its make: removed at the spacing's end, not the grace's")
    eq(life.look(s, at: 3), .remove(.macScreen), "…removed then")
    var shownStill = s; shownStill.shown = true
    eq(life.look(shownStill, at: 4), .keep(until: nil), "shown (a device still shows it): kept whatever `wanted` says")
    var locked = s; locked.locked = true
    eq(life.look(locked, at: 5), .keep(until: nil), "locked: kept until the unlock")
    eq(life.look(s, at: 6), .remove(.macScreen), "unlocked: removed")
    var wanted = s; wanted.wanted = true
    eq(life.look(wanted, at: 7), .keep(until: 11), "wanted again but not shown (between a choice and its make): its grace from the last show")
    var gone = Life(grace: 5)
    var g = Life.Seen(); g.switchOn = true; g.available = true; g.realScreens = 1; g.wanted = false
    eq(gone.look(g, at: 0), .idle, "not shown and not wanted, none made: nothing made")
    var offWanted = s; offWanted.switchOn = false
    eq(life.look(offWanted, at: 8), .remove(.switchedOff), "switched off says so first")
    eq(Life.words(.macScreen, grace: 5), "every device asks for this Mac's own screen", "the removal's words")
    eq(Life.removedLine(.macScreen, moved: 2, of: 2, to: "Built-in Retina Display", grace: 5),
       "Virtual Desktop: every device asks for this Mac's own screen; moved 2 windows to Built-in Retina Display and removed it.", "the removal's line")
}

// MARK: DarkenPolicy's plain sessions and `chose`

typealias D = DarkenPolicy
func darkening(_ scope: HostConfig.Darken = .any) -> D.State {
    var s = D.State(scope: scope, keysLock: false, lockAfterSession: false, wait: 5)
    _ = s.screens(1, at: 0)
    _ = s.reading(.unlocked, at: 0)
    return s
}
do {
    var s = darkening()
    eq(s.sessions(away: 0, home: 0, plain: 1, at: 1), [], "a device that asks for the Mac's own screen connects: nothing goes up")
    check(!s.up && s.sessions == 1 && s.counting == 0, "…a session, darkening none")
    let up = s.sessions(away: 0, home: 1, plain: 0, at: 2)
    eq(up.first, .raise, "turned upright: up at once")
    check(s.up, "…dark")
    let down = s.sessions(away: 0, home: 0, plain: 1, at: 3)
    check(down.contains(.line(D.Words.macScreen)) && down.last == .lift, "sideways again: its line, lit at once (no wait): \(down)")
    check(!s.up && !s.pending, "…lit, nothing waits")
    _ = s.sessions(away: 0, home: 1, plain: 0, at: 4)
    let left = s.sessions(away: 0, home: 0, plain: 0, at: 5)
    check(!left.contains(.lift) && s.up && s.pending, "the last device leaves: its wait as before: \(left)")
    _ = s.tick(at: 10, lockHolds: false)
    check(!s.up, "…lit after its wait")
}
do {
    var s = darkening()
    _ = s.sessions(away: 0, home: 1, plain: 1, at: 1)
    check(s.up, "an upright device and one asking: dark")
    let left = s.sessions(away: 0, home: 0, plain: 1, at: 2)
    check(!s.up && !s.pending && left.last == .lift, "the upright one leaves the asking one behind: lit at once, no wait: \(left)")
}
do {
    var s = darkening()
    _ = s.sessions(away: 0, home: 1, plain: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, plain: 0, at: 2)
    check(s.up && s.pending, "the last device left: the wait runs")
    let back = s.sessions(away: 0, home: 0, plain: 1, at: 3)
    check(!s.up && !s.pending && back.last == .lift, "a device asking for the Mac's own screen during the wait: lit at once, the wait ended: \(back)")
}
do {
    var s = darkening()
    _ = s.sessions(away: 0, home: 2, plain: 0, at: 1)
    eq(s.sessions(away: 0, home: 1, plain: 1, at: 2), [], "one of two devices asks: still dark, nothing said")
    check(s.up, "…dark")
}
do {
    var s = darkening(.off)
    eq(s.sessions(away: 0, home: 1, plain: 0, at: 1), [], "darkening off: nothing whatever comes")
    eq(s.sessions(away: 0, home: 0, plain: 1, at: 2), [], "…nothing")
}
eq(D.Words.macScreen, "Privacy: every device connected asks for this Mac’s own screen; this Mac’s screen is lit again.", "the darkening's line")

// MARK: The lines

eq(C.askedLine(device: "iPhone (iPhone16,1)", asks: true), "Mac screen: iPhone (iPhone16,1) asks for this Mac's own screen (held sideways, no external display).", "asked")
eq(C.askedLine(device: "iPhone (iPhone16,1)", asks: false), "Mac screen: iPhone (iPhone16,1) asks for the Virtual Desktop.", "not asked")
eq(C.stopLine(.keep, device: "iPhone", first: true), nil, "keep: no line")
eq(C.stopLine(.virtualDesktop, device: "iPhone", first: true), "Desktop: Virtual Desktop first (Blank Mac screen), asked by iPhone.", "the first stop's line as before")
eq(C.stopLine(.virtualDesktop, device: "iPhone", first: false), "Desktop: Virtual Desktop (Blank Mac screen), asked by iPhone.", "a turn upright")
eq(C.stopLine(.mainDisplay, device: "iPhone", first: true), "Desktop: this Mac's own screen first as it is (no Virtual Desktop, darkened), asked by iPhone.", "the main display first")
eq(C.stopLine(.mainDisplay, device: "iPhone", first: false), "Desktop: this Mac's own screen as it is (no Virtual Desktop, darkened), asked by iPhone.", "a turn sideways")

// MARK: The wiring, read as text

// The repository is the working directory (common.sh).
func source(_ path: String) -> String { (try? String(contentsOfFile: path, encoding: .utf8)) ?? "" }
let coordinator = source("Sources/SillHost/StreamCoordinator.swift")
check(!coordinator.isEmpty, "StreamCoordinator.swift read")
check(coordinator.contains("server.onClientArriving = {") && coordinator.contains("self.macScreenAsks[id] = asks"), "the hello's word kept before the registration")
check(coordinator.contains("let stop = MacScreenChoice.stop(on: blankOn, wanted: wanted, chosen: catalog.desktopDisplayUUID,"), "the stop at a device's pick of the Desktop")
if let word = coordinator.range(of: "let asks = MacScreenChoice.asks(v.macScreen)"),
   let follow = coordinator.range(of: "virtualDesktopViewport(v, before: before, from: id)"),
   let chose = coordinator.range(of: "darkenSessions()   // its word"),
   let followed = coordinator.range(of: "followMacScreen(asker: id)") {
    check(word.lowerBound < chose.lowerBound && chose.lowerBound < followed.lowerBound && followed.lowerBound < follow.lowerBound,
          "a viewport's word: the darkening and the stop before the Virtual Desktop would follow the turn in place")
} else {
    check(false, "a viewport's word, the darkening, the stop and the follow all found")
}
check(coordinator.contains("MacScreenChoice.counts(on: blankOn, sessions:") && coordinator.contains("plain: n.plain, departure: departure)"), "the darkening's counts")
check(coordinator.contains("s.wanted = macScreenWantsVirtualDesktop"), "VirtualDesktopLife told whether it is wanted")
check(coordinator.contains("guard blankTried != id, macScreenWantsVirtualDesktop else { return }"), "a Virtual Desktop no device wants is never arranged")
check(coordinator.contains("if !self.connections.isEmpty { self.followMacScreen(asker: nil) }"), "a device gone: the stop for the devices left")
check(coordinator.contains("self.macScreenAsks[id] = nil"), "a device gone: its word forgotten")
let server = source("Sources/SillHost/StreamServer.swift")
check(server.components(separatedBy: "onClientArriving?(connection, hello) }\n").count == 3, "both doors hand the hello on")
for door in ["        if let hello { onClientArriving?(connection, hello) }\n        onClientConnected?(connection, route, client.link)",
             "if let hello { self.onClientArriving?(connection, hello) }\n                    self.onClientConnected?(connection, client.route, client.link)"] {
    check(server.contains(door), "the hello before the registration: \(door.prefix(60))")
}
let viewport = source("iOSClient/StreamClient+Viewport.swift")
// Between the two, since 2026-12-15, the Virtual Desktop's own size with no monitor (SoloDesktop).
check(viewport.contains("v = ExternalPicture.shared.viewport(v, for: self)\n        if !external { v = SoloDesktop.viewport(v) }\n        v.macScreen = asks"), "every viewport carries the word")
check(viewport.contains("let external = ExternalPicture.shared.takesPicture"), "an external display taking the picture says no")
let client = source("iOSClient/StreamClient.swift")
check(client.contains("Self.helloPayload(macScreen: Self.macScreenNow())") && client.contains("offConsoleView: LockedMac.viewGeneration, macScreen: macScreen,"), "the hello carries the word")

print("mac-screen: \(passes) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
