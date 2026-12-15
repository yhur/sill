// BlankMacScreen (Sources/SillHost/BlankMacScreen.swift; docs/steps/2026-12-13-desktop-only.md, "Blank Mac screen"): this
// fork's Mac screen while a device streams (Yoonseok, 2026-12-13: "I would like the mac screen go blank, and the
// resolution change & match to what iphone has or the external display has if attached"), compiled as one module
// (module.txt) with StreamProtocol's sources, HostConfig, the window ledger, VirtualDesktopApps and VirtualDesktopLife.
//
//   Tests/checks/blank-screen/run.sh             compile and run the check
//   Tests/checks/blank-screen/run.sh --mutants   one-line mutants; each must fail it
//
// What it checks: `on` (the Virtual Desktop and darkening together); `firstStop` (the Virtual Desktop's stop only with no
// stop chosen, its stop listed, and on); `step` against its sentences for every combination; `origins` (a desk of a
// MacBook and a monitor, the Virtual Desktop to the right: it at 0,0, the arrangement kept, a mirror never moved by
// itself, nothing to do when it is there, none for a display not listed or a mirror; and back; 5,000 random desks: the
// main at 0,0, every difference kept, there and back the same); `mainBack`; `brings` (layer, alpha, Sill's own, no size,
// on the Virtual Desktop, more of it there, touching no screen); a round trip of a desk's windows (onto the Virtual
// Desktop, the shift, a window opened meanwhile, the shift back, out: each brought window at its home exactly, the new one
// on a real screen) and 2,000 random ones; VirtualDesktopLife's never-main rule set aside only while Sill made it main;
// the lines; this fork's defaults (HostConfig.app, `standard` unchanged); and the coordinator's wiring read as text (the
// main display back before the windows go out, at a removal and at Quit; `.forSession` (macOS refuses `.forAppOnly`); the first stop at a pick of the
// Desktop; the arrangement's look after a make; the sound on a real screen).
import CoreGraphics
import Foundation

var failures = 0, passes = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    if ok { passes += 1 } else { failures += 1; print("FAIL \(what())") }
}
func eq<T: Equatable>(_ a: T, _ b: T, _ what: String) { check(a == b, "\(what): \(a) ≠ \(b)") }

typealias B = BlankMacScreen
let vdChoice = DesktopDisplays.virtualDesktopChoice

// MARK: on

check(B.on(virtualDesktop: true, darkenOn: true), "the Virtual Desktop and darkening on: on")
check(!B.on(virtualDesktop: true, darkenOn: false), "darkening off: off")
check(!B.on(virtualDesktop: false, darkenOn: true), "the Virtual Desktop off: off")
check(!B.on(virtualDesktop: false, darkenOn: false), "both off: off")

// MARK: firstStop

eq(B.firstStop(on: true, chosen: nil, virtualDesktopStop: true), vdChoice, "on, nothing chosen, the stop listed: the Virtual Desktop")
eq(B.firstStop(on: true, chosen: "UUID-OF-THE-DELL", virtualDesktopStop: true), nil, "a stop a device stepped to is kept")
eq(B.firstStop(on: true, chosen: vdChoice, virtualDesktopStop: true), nil, "the Virtual Desktop chosen already: nothing to do")
eq(B.firstStop(on: true, chosen: nil, virtualDesktopStop: false), nil, "its stop not listed (this Mac cannot make it): the main display")
eq(B.firstStop(on: false, chosen: nil, virtualDesktopStop: true), nil, "off: upstream's main display")

// MARK: step

for on in [false, true] { for vd in [false, true] { for arranged in [false, true] { for locked in [false, true] { for off in [false, true] {
    let got = B.step(on: on, virtualDesktop: vd, arranged: arranged, locked: locked, offConsole: off)
    let want: B.Step
    if arranged { want = (!on || off) ? .end : .none }                 // ended when turned off or off console, else kept
    else { want = (on && vd && !locked && !off) ? .begin : .none }    // begun only unlocked, on the console, on a made one
    eq(got, want, "step(on: \(on), vd: \(vd), arranged: \(arranged), locked: \(locked), off console: \(off))")
}}}}}
eq(B.step(on: true, virtualDesktop: true, arranged: true, locked: true, offConsole: false), .none, "locked: the arrangement stays")
eq(B.step(on: true, virtualDesktop: false, arranged: true, locked: false, offConsole: false), .none,
   "the lid closed while arranged (headless role): kept; the removal ends it")
eq(B.step(on: false, virtualDesktop: true, arranged: true, locked: false, offConsole: false), .end, "darkening turned off: ended")

// MARK: origins

// A 14-inch MacBook Pro (1512×982 at 0,0, main), a Dell to its left, Sill's Virtual Desktop to the right at an iPhone's size.
let book = B.Display(id: 1, origin: .zero)
let dell = B.Display(id: 2, origin: CGPoint(x: -1920, y: -98))
let vd = B.Display(id: 9, origin: CGPoint(x: 1512, y: 0))
let made = B.origins([book, dell, vd], mainAt: 9)
eq(made, [9: CGPoint.zero, 1: CGPoint(x: -1512, y: 0), 2: CGPoint(x: -3432, y: -98)], "the Virtual Desktop at 0,0, every display shifted alike")
eq(B.origins([book, dell, vd], mainAt: 1), [:], "the main display at 0,0 already: nothing to configure")
eq(B.origins([book, dell, vd], mainAt: 77), nil, "a display not listed: none")
let mirror = B.Display(id: 3, origin: CGPoint(x: 1512, y: 0), mirrors: true)
let withMirror = B.origins([book, dell, vd, mirror], mainAt: 9)
check(withMirror?[3] == nil && withMirror?.count == 3, "a mirror is never moved by itself: \(String(describing: withMirror))")
eq(B.origins([book, mirror], mainAt: 3), nil, "a mirror is never made main")
// And back: the shifted desk, the MacBook main again, every display where it was.
let shifted = [book, dell, vd].map { d in B.Display(id: d.id, origin: made?[d.id] ?? d.origin) }
eq(B.origins(shifted, mainAt: 1), [1: CGPoint.zero, 2: dell.origin, 9: vd.origin], "back: the arrangement as it was")

var rng = SystemRandomNumberGenerator()
for trial in 0..<5_000 {
    let n = Int.random(in: 1...5, using: &rng)
    var ds: [B.Display] = []
    for i in 0..<n {
        let o = i == 0 ? CGPoint.zero : CGPoint(x: Double(Int.random(in: -6000...6000, using: &rng)), y: Double(Int.random(in: -3000...3000, using: &rng)))
        ds.append(B.Display(id: UInt32(i + 1), origin: o, mirrors: i > 0 && Int.random(in: 0..<6, using: &rng) == 0))
    }
    let candidates = ds.filter { !$0.mirrors }
    guard let pick = candidates.randomElement(using: &rng), let o = B.origins(ds, mainAt: pick.id) else {
        check(false, "trial \(trial): no origins for a display that mirrors none"); continue
    }
    if pick.origin == .zero { check(o.isEmpty, "trial \(trial): already main, something configured"); continue }
    check(o[pick.id] == .zero, "trial \(trial): the new main at 0,0")
    check(Set(o.keys) == Set(candidates.map(\.id)), "trial \(trial): every display that mirrors none, and no mirror")
    for a in candidates { for b in candidates {
        guard let pa = o[a.id], let pb = o[b.id] else { continue }
        if pa.x - pb.x != a.origin.x - b.origin.x || pa.y - pb.y != a.origin.y - b.origin.y {
            check(false, "trial \(trial): \(a.id) and \(b.id) moved apart"); break
        }
    }}
    let after = ds.map { d in B.Display(id: d.id, origin: o[d.id] ?? d.origin, mirrors: d.mirrors) }
    let back = B.origins(after, mainAt: 1)
    let restored = after.map { d in back.flatMap { $0[d.id] } ?? d.origin }
    check(zip(restored, ds).allSatisfy { $0 == $1.origin || $1.mirrors }, "trial \(trial): there and back, each display where it was")
}

// MARK: mainBack

eq(B.mainBack(was: 1, screens: [2, 1]), 1, "the display that was main, still there")
eq(B.mainBack(was: 1, screens: [2, 3]), 2, "unplugged meanwhile: the first real screen")
eq(B.mainBack(was: 9, screens: [1, 2]), 1, "the Virtual Desktop was main already (macOS's choice): the first real screen")
eq(B.mainBack(was: nil, screens: [4]), 4, "none known: the first real screen")
eq(B.mainBack(was: 1, screens: []), nil, "no real screen (the lid closed): none; macOS picks one")

// MARK: brings

let bookR = CGRect(x: 0, y: 0, width: 1512, height: 982)
let dellR = CGRect(x: -1920, y: -98, width: 1920, height: 1080)
let vdR = CGRect(x: 1512, y: 0, width: 1180, height: 800)
let screens = [bookR, dellR, vdR]
func brings(_ f: CGRect, layer: Int = 0, alpha: Double = 1, pid: Int32 = 500) -> Bool {
    B.brings(layer: layer, alpha: alpha, pid: pid, ownPID: 42, frame: f, virtualDesktop: vdR, screens: screens)
}
let safari = CGRect(x: 100, y: 40, width: 1200, height: 800)
check(brings(safari), "an app's window on the MacBook: brought")
check(brings(CGRect(x: -1800, y: 0, width: 1000, height: 700)), "on the Dell: brought")
check(!brings(safari, layer: 25), "a status item or panel above layer 0: left")
check(!brings(safari, alpha: 0), "a transparent window: left")
check(!brings(safari, pid: 42), "Sill's own (its black windows, Settings): left")
check(!brings(CGRect(x: 100, y: 40, width: 0, height: 800)), "no size: left")
check(!brings(CGRect(x: 1600, y: 40, width: 900, height: 600)), "on the Virtual Desktop already: left")
check(!brings(CGRect(x: 1300, y: 40, width: 1000, height: 600)), "more of it on the Virtual Desktop than the MacBook: left")
check(brings(CGRect(x: 900, y: 40, width: 1000, height: 600)), "more of it on the MacBook: brought")
check(!brings(CGRect(x: 9000, y: 9000, width: 400, height: 300)), "on no screen at all: left")

// MARK: The round trip (VirtualDesktopApps.bring, the shift, the shift back, VirtualDesktopApps.moveAllOut)

/// The Mac's desk as the window server has it: displays by ID and the windows; a shift of the arrangement moves each window
/// with the display it is on (the window server keeps a window's place on its display).
struct Desk {
    var displays: [UInt32: CGRect]
    var mac = VirtualDesktopApps.Said()
    func on(_ f: CGRect) -> UInt32? {
        func share(_ d: CGRect) -> CGFloat { let i = d.intersection(f); return i.isNull ? 0 : i.width * i.height }
        return displays.max { share($0.value) < share($1.value) }.flatMap { share($0.value) > 0 ? $0.key : nil }
    }
    mutating func shift(_ origins: [UInt32: CGPoint]) {
        var moved: [UInt32: CGVector] = [:]
        for (id, o) in origins { if let r = displays[id] { moved[id] = CGVector(dx: o.x - r.minX, dy: o.y - r.minY) } }
        let hosts = mac.frames.mapValues { on($0) }      // each window's display before any moves
        for (id, o) in origins where displays[id] != nil { displays[id]!.origin = o }
        for (w, f) in mac.frames { if let d = hosts[w].flatMap({ $0 }).flatMap({ moved[$0] }) { mac.frames[w] = f.offsetBy(dx: d.dx, dy: d.dy) } }
        mac.screens = Array(displays.values)
    }
    var list: [B.Display] { displays.map { B.Display(id: $0.key, origin: $0.value.origin) } }
}

func roundTrip(_ desk0: Desk, vdID: UInt32, mainID: UInt32, newWindow: CGRect?, label: String) {
    var desk = desk0
    desk.mac.screens = Array(desk.displays.values)
    let homes0 = desk.mac.frames
    var homes = VirtualDesktopApps.Homes()
    var bookOut = DesktopWindowLedger.Book<CGWindowID>()
    // Begin: the windows onto the Virtual Desktop, in today's coordinates, then the shift.
    let vdRect = desk.displays[vdID]!
    let area = desk.mac.visibleArea(around: vdRect) ?? vdRect
    for (id, f) in homes0.sorted(by: { $0.key < $1.key }) where B.brings(layer: 0, alpha: 1, pid: 1, ownPID: 0, frame: f,
                                                                           virtualDesktop: vdRect, screens: desk.mac.screens) {
        if case .moved = VirtualDesktopApps.bring(id, id, virtualDesktop: vdRect, area: area, screens: desk.mac.screens, on: &desk.mac, homes: &homes) {
        } else { check(false, "\(label): window \(id) not brought") }
    }
    guard let there = B.origins(desk.list, mainAt: vdID) else { check(false, "\(label): no origins"); return }
    desk.shift(there)
    check(desk.displays[vdID]!.origin == .zero, "\(label): the Virtual Desktop main")
    for id in homes0.keys { check(desk.on(desk.mac.frames[id]!) == vdID, "\(label): window \(id) on the Virtual Desktop after the shift") }
    // A window opened during the session, on the main display (the Virtual Desktop).
    if let nw = newWindow { desk.mac.frames[999] = nw.offsetBy(dx: desk.displays[vdID]!.minX, dy: desk.displays[vdID]!.minY) }
    // End: the main display back first, then every window on the Virtual Desktop out.
    guard let back = B.origins(desk.list, mainAt: B.mainBack(was: mainID, screens: desk.displays.keys.filter { $0 != vdID }.sorted())!) else {
        check(false, "\(label): no way back"); return
    }
    desk.shift(back)
    check(desk.displays.allSatisfy { $0.value == desk0.displays[$0.key] }, "\(label): every display where it was")
    let vdNow = desk.displays[vdID]!
    let onVD = desk.mac.frames.keys.sorted().filter { desk.on(desk.mac.frames[$0]!) == vdID }.map { (id: $0, w: $0) }
    let mainRect = desk.displays[mainID]!
    _ = VirtualDesktopApps.moveAllOut(onVD, homes: &homes, area: desk.mac.visibleArea(around: vdNow) ?? vdNow,
                                      mainArea: desk.mac.visibleArea(around: mainRect) ?? mainRect, on: &desk.mac, into: &bookOut)
    for (id, f) in homes0 { eq(desk.mac.frames[id]!, f, "\(label): window \(id) back at its home exactly") }
    if newWindow != nil, let f = desk.mac.frames[999] { check(desk.on(f) == mainID, "\(label): the session's new window on the main display") }
}

var desk = Desk(displays: [1: bookR, 2: dellR, 9: vdR])
desk.mac.frames = [10: safari, 11: CGRect(x: -1800, y: 0, width: 1000, height: 700), 12: CGRect(x: 1000, y: 500, width: 400, height: 300),
                   13: CGRect(x: 20, y: 33, width: 1480, height: 940)]       // larger than the Virtual Desktop: held to it, then its own size back
roundTrip(desk, vdID: 9, mainID: 1, newWindow: CGRect(x: 100, y: 100, width: 600, height: 400), label: "the desk")

for trial in 0..<2_000 {
    let w = Double(Int.random(in: 1024...3000, using: &rng)), h = Double(Int.random(in: 700...1800, using: &rng))
    let main = CGRect(x: 0, y: 0, width: w, height: h)
    let vw = Double(Int.random(in: 800...2400, using: &rng)), vh = Double(Int.random(in: 600...1600, using: &rng))
    let vdr = CGRect(x: w, y: Double(Int.random(in: -200...200, using: &rng)), width: vw, height: vh)
    var d = Desk(displays: [1: main, 9: vdr])
    if Bool.random(using: &rng) { d.displays[2] = CGRect(x: -1920, y: Double(Int.random(in: -300...300, using: &rng)), width: 1920, height: 1080) }
    for k in 0..<Int.random(in: 0...6, using: &rng) {
        let host = d.displays[[1, 2].filter { d.displays[$0] != nil }.randomElement(using: &rng)!]!
        let ww = Double(Int.random(in: 200...Int(min(host.width, vw)), using: &rng)), wh = Double(Int.random(in: 150...Int(min(host.height, vh) - 40), using: &rng))
        let x = host.minX + Double(Int.random(in: 0...Int(host.width - ww), using: &rng))
        let y = host.minY + 33 + Double(Int.random(in: 0...max(0, Int(host.height - wh - 33)), using: &rng))
        d.mac.frames[CGWindowID(100 + k)] = CGRect(x: x, y: y, width: ww, height: wh)
    }
    roundTrip(d, vdID: 9, mainID: 1, newWindow: Bool.random(using: &rng) ? CGRect(x: 10, y: 40, width: 300, height: 200) : nil, label: "random desk \(trial)")
    if failures > 50 { break }
}

// MARK: VirtualDesktopLife: the never-main rule, set aside only while Sill made it main

var life = VirtualDesktopLife(grace: 5)
var seen = VirtualDesktopLife.Seen()
seen.switchOn = true; seen.shown = true
_ = life.look(seen, at: 0)
life.made(.virtualDesktop, at: 0)
seen.exists = true
seen.isMain = true
seen.mainWanted = true
eq(life.look(seen, at: 10), .keep(until: nil), "main because Sill made it so, shown: kept")
seen.shown = false
eq(life.look(seen, at: 11), .keep(until: 16), "…and its grace once no device shows it, as any Virtual Desktop")
eq(life.look(seen, at: 16), .remove(.grace), "…then removed for the grace, never as main")
var life2 = VirtualDesktopLife(grace: 5)
var seen2 = seen
seen2.exists = false; seen2.shown = true; seen2.isMain = false; seen2.mainWanted = false
_ = life2.look(seen2, at: 0)
life2.made(.virtualDesktop, at: 0)
seen2.exists = true; seen2.isMain = true
check(life2.look(seen2, at: 3) == .remove(.main) || life2.look(seen2, at: 3) == .spaced(.remove(.main), until: 3),
      "main by accident beside a real screen: the rule as before")

// MARK: The lines

eq(B.beganLine(was: "Built-in Retina Display", moved: 4, of: 5, accessibility: true),
   "Blank Mac screen: the Virtual Desktop is the main display now (was Built-in Retina Display); 4 of 5 windows moved onto it.", "began")
eq(B.beganLine(was: "DELL U2723QE", moved: 1, of: 1, accessibility: true),
   "Blank Mac screen: the Virtual Desktop is the main display now (was DELL U2723QE); 1 of 1 window moved onto it.", "began, one")
eq(B.beganLine(was: "X", moved: 0, of: 0, accessibility: true),
   "Blank Mac screen: the Virtual Desktop is the main display now (was X); no window to move onto it.", "began, none")
eq(B.beganLine(was: "X", moved: 0, of: 3, accessibility: false),
   "Blank Mac screen: the Virtual Desktop is the main display now (was X); no window moved onto it (Sill has no Accessibility).", "began, no Accessibility")
eq(B.endedLine(main: "Built-in Retina Display", why: "Sill is quitting"),
   "Blank Mac screen: Built-in Retina Display is the main display again (Sill is quitting).", "ended")
check(B.refusedLine(error: 1001, back: false).contains("error 1001") && B.refusedLine(error: 1001, back: false).contains("stays beside the screens"), "refused")
check(B.refusedLine(error: 1001, back: true).contains("goes back when Sill quits"), "refused back")
check(B.dryLine.contains("dry run"), "a test host's line says dry run")

// MARK: This fork's defaults (HostConfig.app; `standard`, the CLI's, unchanged)

let app = HostConfig.app, standard = HostConfig.standard
check(app.virtualDesktop && app.darkenScreen == .any, "Sill.app: the Virtual Desktop on, dark while any device is connected")
check(B.on(virtualDesktop: app.virtualDesktop, darkenOn: app.darkenScreen != .off), "Sill.app: Blank Mac screen on by default")
check(!app.darkenKeysLock, "Sill.app: a key on the blank Mac passes (blank, not a lock)")
check(!app.darkenHidesPointer, "Sill.app: the pointer stays shown (macOS hides it on the Virtual Desktop too)")
eq(app.virtualDesktopSize, VirtualDesktopSize.deviceChoice, "Sill.app: the Virtual Desktop at the device's size")
check(!standard.virtualDesktop && standard.darkenScreen == .off && standard.darkenKeysLock && standard.darkenHidesPointer,
      "the CLI's `standard` as upstream's")

// MARK: The wiring, read as text (the repository is the working directory: common.sh)

func source(_ path: String) -> String { (try? String(contentsOfFile: path, encoding: .utf8)) ?? "" }
let coordinator = source("Sources/SillHost/StreamCoordinator.swift")
check(!coordinator.isEmpty, "StreamCoordinator.swift read")
func before(_ a: String, _ b: String, in text: String, after anchor: String) -> Bool {
    guard let start = text.range(of: anchor), let ra = text.range(of: a, range: start.upperBound..<text.endIndex),
          let rb = text.range(of: b, range: start.upperBound..<text.endIndex) else { return false }
    return ra.lowerBound < rb.lowerBound
}
check(before("endBlank(", "moveVirtualDesktopWindowsOut(", in: coordinator, after: "private func takeVirtualDesktopAway("),
      "a removal: the main display back before the windows go out")
check(before("endBlank(", "moveVirtualDesktopWindowsOut(", in: coordinator, after: "darken.quit()        // and its screen is lit at once\n        injector"),
      "Quit: the main display back before the windows go out")
check(before("endBlank(", "displays.remove(.desktop)", in: coordinator, after: "private func removeHeadlessDisplay("),
      "the headless display's removal: the main display back first")
// Since 2026-12-14 the change is DisplayArrange's (asked by Sill, then by a helper process when macOS refuses Sill).
check(source("Sources/SillHost/DisplayArrange.swift").contains("return CGCompleteDisplayConfiguration(config, .forSession)")
      && coordinator.contains("DisplayArrange.apply(.origins(origins))"),
      "the arrangement lasts the login session at most (.forSession: .forAppOnly answered 1006)")
check(!coordinator.contains(".permanently)"), "never a permanent display configuration")
check(coordinator.contains("let stop = MacScreenChoice.stop(on: blankOn, wanted: wanted, chosen: catalog.desktopDisplayUUID,"), "the first stop at a device's pick of the Desktop (BlankMacScreen.firstStop through MacScreenChoice.stop)")
check(before("bringVirtualDesktopWindowsBack(to: b)", "lookAtBlankScreen()", in: coordinator, after: "private func makeVirtualDesktop("),
      "after a make: the arrangement's look")
check(before("bringRealScreenWindows(onto: vd)", "Self.configureOrigins(origins)", in: coordinator, after: "private func beginBlank()"),
      "the windows moved before the shift, so their homes are in the coordinates that come back")
check(before("blankArranged = (wasMain, vd)", "Self.configureOrigins(origins)", in: coordinator, after: "private func beginBlank()"),
      "arranged noted before the change, which VirtualDesktopLife's look reads")
check(coordinator.contains("s.mainWanted = blankArranged != nil"), "VirtualDesktopLife told when Sill made it main")
check(coordinator.contains("guard let display = catalog.audioDisplay"), "the Desktop's sound on a real screen")
let catalogText = source("Sources/SillHost/WindowCatalog.swift")
check(catalogText.contains("var audioDisplay: SCDisplay?"), "WindowCatalog's audioDisplay")

print("blank-screen: \(passes) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
