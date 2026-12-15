import Foundation
import AppKit
import IOKit
import ScreenCaptureKit
import StreamProtocol

/// Knows what is on the Mac: the on-screen windows and the displays. Everything here runs on the main
/// actor; callbacks fire there too. This fork sends no thumbnails, app icons or installed apps (kinds 3,
/// 4 and 5) and lists no window to a device (docs/steps/2026-12-13-desktop-only.md, "Stage 5"): the
/// window list is read for the Desktop's displays, the Virtual Desktop and the stage.
///
/// Idle means idle: with no client connected nothing here runs on a timer. The window list is
/// read once at startup (the coordinator's `refreshWindows()`, so the CLI can print a count) and
/// then only while at least one client is connected, every `pollInterval`. So after a spell with no
/// client the last look can be hours old and its display gone: the coordinator looks again before it
/// builds a capture from it (CatalogLook, `lookAge`).
@MainActor
final class WindowCatalog {
    private(set) var windows: [SCWindow] = []
    private(set) var infos: [WindowInfo] = []
    private(set) var display: SCDisplay?
    /// Sill's fallback display exists and is not being released: the Desktop's display is it, before a real one, so
    /// the Desktop stays on it through a real screen's two seconds (HeadlessDesktopPolicy.Watch) and moves once, when
    /// it goes (the coordinator's).
    var keepsSills = false
    /// This process as ScreenCaptureKit lists it, from the last look: the Desktop stream leaves it
    /// out, so Sill's own windows (the pairing code above all) never reach a device. Nil when it
    /// is not listed (the CLI has no windows; see `resolveOwnApplication`).
    private(set) var ownApplication: SCRunningApplication?
    /// This fork (docs/steps/2026-12-15-desktop-iphone.md, "Sill's own menu in the picture"): Sill's windows that
    /// never go out in a Desktop stream, as the last look listed them: its black curtain over a screen
    /// (PrivacyCurtain, at DarkenPolicy.windowLevel; left in, it streamed a black picture). Every other window of
    /// Sill's (its menu, Settings, the log, the pairing window) streams as any app's.
    private(set) var ownPrivateWindows: [SCWindow] = []
    /// One opened or closed: the Desktop's capture is built again without it (a running capture's filter is fixed).
    var onOwnPrivateWindowsChanged: (() -> Void)?
    /// When the last look (`refreshWindows`) landed, on the clock that keeps counting while the Mac
    /// sleeps. Nil before the first. A capture is built from the look only while it will do
    /// (CatalogLook, the coordinator's `lookAgainIfStale`): after a spell with no device it can be a
    /// day old, its display gone (the black screen of 2026-10-28).
    private(set) var lookedAt: ContinuousClock.Instant?
    /// Seconds since the last look, nil before the first.
    var lookAge: TimeInterval? { lookedAt.map { CatalogLook.seconds(ContinuousClock.now - $0) } }

    /// Fires when the window list changes (new, closed, retitled, resized, reordered).
    var onWindowsChanged: (([WindowInfo]) -> Void)?
    /// Fires after every poll's window-list read (each `pollInterval` while a client is connected),
    /// changed or not (StreamCoordinator's `catalogPolled`).
    var onPolled: (@MainActor () -> Void)?
    /// Connected clients, from the server. 0→N starts polling (with an immediate pass); N→0 stops
    /// it, so an idle host makes no ScreenCaptureKit calls at all.
    ///
    /// Ordering on connect: the server reports the new count when it admits the connection (at
    /// ready, once its origin passed), just before the coordinator's `sendCatalog` runs. The pass
    /// started here awaits `SCShareableContent` (tens of ms), so it usually finishes after
    /// `sendCatalog` has already sent the list as of the last look. That is fine: when the fresh
    /// list differs, `onWindowsChanged` fires and the coordinator broadcasts it, so the client is
    /// at most one round trip stale, never a poll interval. If the refresh lands before ready,
    /// `sendCatalog` simply sends the fresh list.
    var clientCount = 0 {
        didSet {
            guard clientCount != oldValue else { return }
            Stats.shared.activeClients = clientCount
            if oldValue == 0 && clientCount > 0 {
                devicesArrived()
                startPolling()
            } else if oldValue > 0 && clientCount == 0 {
                devicesLeftAt = .now
                stopPolling()
            }
        }
    }

    /// The window being streamed, if the coordinator tells us (CatalogWindows' tab switches). Nil is fine:
    /// it is then treated like any other.
    var activeWindowID: UInt32?

    /// The Desktop's stop a device stepped to (kind 47, DesktopDisplays), by its UUID: kept across sleeps,
    /// where a display's ID can change, while a device is connected and for DesktopDisplays.choiceGrace
    /// after the last one left (`clientCount`), so a reconnect or a move to the cable comes back to it and a
    /// later session begins on the main display. Nil until a device steps; while its display is unplugged
    /// the Desktop is on the main display, and back on it when it returns.
    private(set) var desktopDisplayUUID: String?
    /// When the last device left, on the clock that keeps counting while the Mac sleeps: the choice's span.
    private var devicesLeftAt: ContinuousClock.Instant?
    /// The Desktop's stops from the last look, in the cycle's order (DesktopDisplays.candidates: the main
    /// display first, never Sill's own display or macOS's stand-in, one per mirror set): the window list's
    /// `desktopDisplays`, `desktopDisplay` and `desktopDisplayNames`.
    private(set) var desktopCandidates: [DesktopDisplays.Display] = []
    /// The stop the Desktop shows, or comes back to while a window streams: `display`'s ID, or a test
    /// host's stop's (`testDisplays`). Nil with no display at all.
    private(set) var desktopDisplayID: UInt32?
    /// The displays the last look listed, which the stops are chosen among (where PR #200 puts its pool:
    /// a real display, else Sill's, else macOS's stand-in; never the stage's display, nor one gone, by role:
    /// HeadlessDesktopPolicy.pool and `headlessKind`).
    private var lookedDisplays: [SCDisplay] = []
    /// The Desktop on the main display alone (DesktopDisplays.resolve's `mainOnly`): this Mac locked, or
    /// another user on its screen (the coordinator's lock reading). The choice is kept, and the Desktop
    /// goes back to it when this is cleared.
    var mainOnly = false {
        didSet { if mainOnly != oldValue { resolveDesktopDisplay() } }
    }
    /// The displays the stage made this run (VirtualStage: a picked window's own display), by ID: never one of the
    /// Desktop's stops, also once one has gone and reads no monitor (vendor 0xFFFFFFFF) while an old look still lists it
    /// (DesktopDisplays.role). Kept for the run; an ID that now reads another display's identity is that display.
    var stageDisplayIDs: Set<CGDirectDisplayID> = []
    /// TEST ONLY (SILL_TEST_DISPLAYS on a --synthetic host, DesktopDisplaysHook): the stops a test host
    /// lists in place of this Mac's displays, the first its main display. Nil on every other host.
    var testDisplays: [DesktopDisplays.Display]? {
        didSet { resolveDesktopDisplay() }
    }
    /// The Virtual Desktop's stop (phase 2b, the coordinator's: its switch on and this Mac able to make it): the stops end
    /// with it (DesktopDisplays.candidates' `virtualDesktop`), listed before its display exists; a step onto it makes it.
    var virtualDesktopStop = false {
        didSet { if virtualDesktopStop != oldValue { resolveDesktopDisplay() } }
    }
    /// Sill's display is the Virtual Desktop (VirtualDesktopLife's role, the coordinator's): a look keeps it beside the real
    /// screens among the displays the Desktop may stream (HeadlessDesktopPolicy.pool's `virtualDesktop`), so its stop has
    /// its display from the next look on.
    var sillsAsVirtualDesktop = false
    /// The Desktop's stops, which one it shows, or their names changed: the list goes out again, and a
    /// Desktop streaming another display restarts on the one it shows now.
    var onDesktopDisplaysChanged: (() -> Void)?

    /// `--virtual-display`: the window the coordinator has moved onto the virtual display. Set right
    /// after a successful placement, cleared on release. If ScreenCaptureKit stops treating it as
    /// on-screen there (unverified), it is fetched from the full window list so its tile stays in
    /// the client's bar and the coordinator can still find it.
    var stagedWindowID: CGWindowID?

    /// A window in the plain values CatalogWindows judges it by.
    static func plain(_ w: SCWindow) -> CatalogWindows.Window {
        CatalogWindows.Window(title: w.title, appName: w.owningApplication?.applicationName,
                              bundleID: w.owningApplication?.bundleIdentifier,
                              pid: w.owningApplication?.processID ?? -1, layer: w.windowLayer,
                              width: Double(w.frame.width), height: Double(w.frame.height))
    }

    /// A window's identity and frame for spotting a macOS native tab switch (#366).
    static func tab(_ w: SCWindow) -> CatalogWindows.Tab {
        CatalogWindows.Tab(id: w.windowID, pid: w.owningApplication?.processID ?? -1,
                           x: Double(w.frame.origin.x), y: Double(w.frame.origin.y),
                           width: Double(w.frame.width), height: Double(w.frame.height))
    }

    /// The last look's windows, and the native tab switches still to follow (`oldID -> newID`, #366):
    /// each while its new tab is on the screen and its old window off it, or streams (CatalogWindows.
    /// mergedSwaps). The coordinator takes the streamed window's (`followTabSwap`).
    private var lastTabs: [CatalogWindows.Tab] = []
    var tabSwaps: [CGWindowID: CGWindowID] = [:]

    /// The MacBook's own screen in points, as the last look that saw it had it, kept in the preferences so a relaunch
    /// with the lid already closed still knows it (#200's). Sill's display for a Mac with no working screen is the
    /// device's size since 2026-11-18 (VirtualDesktopSize); this is kept for phase 3's choice "Same as this Mac's
    /// screen", and written only by Sill.app (`remembersBuiltIn`), never into the CLI's defaults (the assessment's
    /// defect 10).
    static var lastBuiltIn: (widthPt: Int, heightPt: Int)? {
        guard let a = UserDefaults.standard.array(forKey: builtInKey) as? [Int], a.count == 2 else { return nil }
        return (a[0], a[1])
    }
    private static let builtInKey = "lastBuiltInDisplayPoints"
    private static func rememberBuiltIn(widthPt: Int, heightPt: Int) {
        guard widthPt > 0, heightPt > 0, lastBuiltIn.map({ $0 == (widthPt, heightPt) }) != true else { return }
        UserDefaults.standard.set([widthPt, heightPt], forKey: builtInKey)
    }
    /// Whether a look writes `lastBuiltIn` (Sill.app's coordinator sets it; the CLI never does).
    var remembersBuiltIn = false
    /// The owners whose left-out windows Sill.log has named (CatalogWindows.leftOutLines): once each.
    private var leftOutNamed: Set<String> = []

    /// The window list, while a client is connected.
    static let pollInterval: Duration = .seconds(2)

    private var seenOrder: [UInt32] = []
    private var started = false

    private var pollTask: Task<Void, Never>?
    /// The poll loop's current sleep, separate so a kick can end it early without cancelling the loop.
    private var sleeper: Task<Void, Never>?
    /// Set by a kick that arrives mid-pass: run another pass instead of sleeping.
    private var passOwed = false
    /// Refreshes can overlap (startup call plus the first poll); only the newest result applies.
    private var refreshSeq = 0
    private var appliedSeq = 0
    /// A look at the windows is waited for at most `lookAnswer` (AnswerWithin; CaptureRestart): a capture service that
    /// stopped answering left every look, and the switch that awaited one, waiting for good. While one is unanswered past
    /// its wait, no other is asked for `lookQuiet` (its late answer, if it comes, ends that sooner), so unanswered calls
    /// do not pile up two seconds apart. `lookAnswered`: the last look answered (false while one is unanswered).
    static let lookAnswer: TimeInterval = 5
    static let lookQuiet: TimeInterval = 30
    private var lookUnansweredSince: ContinuousClock.Instant?
    private(set) var lookAnswered = true

    static let ownPID = ProcessInfo.processInfo.processIdentifier

    /// TEST ONLY (SILL_TEST_NO_SCREEN=1 on a --synthetic host, set by the coordinator): the catalog
    /// never touches ScreenCaptureKit: no window list (it stays empty), no display
    /// lookup, so a test host that an agent runs with a client connected asks macOS for no screen
    /// recording (every ScreenCaptureKit call is checked against the responsible app's grant, and
    /// macOS reminds the person about it once a month and after every rebuilt binary). The Desktop
    /// is the test pattern anyway. Read off the main actor by the bounded lookup below.
    nonisolated(unsafe) static var screenless = false

    /// Starts polling if a client is already connected. Does not read the window list itself: the
    /// coordinator awaits `refreshWindows()` right after.
    func start() {
        guard !started else { return }
        started = true
        if clientCount > 0 { startPolling() }
    }

    func window(id: UInt32) -> SCWindow? { windows.first { $0.windowID == id } }

    /// `window(id:)`, else one look at every window the system knows (on-screen or not). The
    /// coordinator uses it for the staged window, whose SCWindow must be fresh after the move: the
    /// probe refetched too before capturing on the virtual display. Never one of Sill's own
    /// windows, as in the catalog: a device may name any window ID in a pick, and one just above
    /// the newest it knows could be the pairing window with its code.
    func resolveWindow(id: UInt32) async -> SCWindow? {
        if let w = window(id: id) { return w }
        guard let all = await Self.shareableContent(excludingDesktopWindows: false, onScreenWindowsOnly: false, timeout: 3) else { return nil }
        return all.windows.first { $0.windowID == id && !Self.isOwn($0) }
    }

    /// `ownApplication`, else one look at every window (on screen or not) for this process. The
    /// on-screen look can miss Sill while it shows nothing on screen: its status item's window
    /// leaves the list while a full-screen app hides the menu bar, and a Desktop stream started
    /// then would leave nothing out, so a pairing window opened later would reach the devices. Nil
    /// when this process has no window at all (the CLI).
    func resolveOwnApplication() async -> SCRunningApplication? {
        if let own = ownApplication { return own }
        guard let all = await Self.shareableContent(excludingDesktopWindows: false, onScreenWindowsOnly: false, timeout: 3) else { return nil }
        return all.applications.first { $0.processID == Self.ownPID }
            ?? all.windows.first { Self.isOwn($0) }?.owningApplication
    }

    /// One of this process's own windows (Settings, the log, the pairing window with its code).
    static func isOwn(_ w: SCWindow) -> Bool { w.owningApplication?.processID == ownPID }

    /// The displays macOS has active now (connected, awake, drawable; Sill's own virtual display too
    /// while it exists), by ID: what the last look's display is judged against before a capture is
    /// built from it (CatalogLook). No ScreenCaptureKit call. Empty when the call fails.
    nonisolated static func activeDisplayIDs() -> [UInt32] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    /// The displays macOS has online now: the active ones and those asleep (a display asleep is online, not
    /// active), by ID. No ScreenCaptureKit call. Empty when the call fails.
    nonisolated static func onlineDisplayIDs() -> [UInt32] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    /// Whether a MacBook's lid is closed, by the lid's own sensor (IOPMrootDomain's AppleClamshellState): false with
    /// it open, and on a Mac with no lid, which has no such property. About 10 µs a read.
    nonisolated static func lidClosed() -> Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return false }
        defer { IOObjectRelease(root) }
        return (IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? Bool) ?? false
    }

    /// The displays as `LockPolicy.displaysLine` counts them, read now ("Sill's": the stage's and the Desktop's, by their
    /// identities; off the main actor, so not by the IDs the stage made, which only a gone display needs).
    nonisolated static func displaysLine() -> String {
        let online = onlineDisplayIDs()
        let kinds = online.map { HeadlessDesktopPolicy.kind(role(of: $0, madeByStage: false), online: true) }
        return LockPolicy.displaysLine(online: online.count, active: activeDisplayIDs().count,
                                       asleep: online.filter { CGDisplayIsAsleep($0) != 0 }.count,
                                       sills: kinds.filter { $0 == .sills || $0 == .stage }.count,
                                       standIn: kinds.filter { $0 == .standIn }.count)
    }

    /// A display's role (DesktopDisplays.role) by what CoreGraphics reads of its ID now: its vendor and product, and
    /// `madeByStage`, whether the stage made this ID this run (a display it removed reads no monitor, 0xFFFFFFFF).
    nonisolated static func role(of id: CGDirectDisplayID, madeByStage: Bool) -> DesktopDisplays.Role {
        DesktopDisplays.role(vendor: CGDisplayVendorNumber(id), product: CGDisplayModelNumber(id), madeByStage: madeByStage)
    }

    /// A display's role, with the IDs the stage made this run (`stageDisplayIDs`).
    func role(of id: CGDirectDisplayID) -> DesktopDisplays.Role {
        Self.role(of: id, madeByStage: stageDisplayIDs.contains(id))
    }

    /// What Sill's Desktop display rules make of a display (HeadlessDesktopPolicy.kind): by its role, and nothing of
    /// one that has gone (a gone display's ID reads online -1).
    func headlessKind(of id: CGDirectDisplayID) -> HeadlessDesktopPolicy.Kind {
        HeadlessDesktopPolicy.kind(role(of: id), online: CGDisplayIsOnline(id) > 0)
    }

    /// `SCShareableContent`, but never for longer than `timeout`. Measured 2026-09-22: in a process
    /// without Screen Recording the call never returned once a virtual display existed (it returns
    /// promptly, with no windows, without one). The virtual-display paths use this so a hang there
    /// costs seconds and a fallback, not the coordinator's `switching` flag for good. The default
    /// path's `refreshWindows` keeps the plain call it always had.
    nonisolated static func shareableContent(excludingDesktopWindows: Bool, onScreenWindowsOnly: Bool, timeout: TimeInterval) async -> SCShareableContent? {
        if screenless { return nil }                 // TEST ONLY: ScreenCaptureKit never asked
        final class Once: @unchecked Sendable {
            private let lock = NSLock(); private var done = false
            func first() -> Bool { lock.lock(); defer { lock.unlock() }; if done { return false }; done = true; return true }
        }
        let once = Once()
        return await withCheckedContinuation { (c: CheckedContinuation<SCShareableContent?, Never>) in
            SCShareableContent.getExcludingDesktopWindows(excludingDesktopWindows, onScreenWindowsOnly: onScreenWindowsOnly) { content, _ in
                if once.first() { c.resume(returning: content) }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                if once.first() { c.resume(returning: nil) }   // the late answer, if any, is dropped
            }
        }
    }

    // MARK: Polling (only while a client is connected)

    private func startPolling() {
        guard started, pollTask == nil else { return }
        // A look from before a spell with no device is none to judge a tab switch by: anything happened
        // meanwhile (a tab moved out and another shown where it was read as a switch, #368's review), so
        // the first look after it sees none. The switches held from before are judged by that look
        // (CatalogWindows.mergedSwaps), as at every look.
        lastTabs = []
        pollTask = Task { @MainActor [weak self] in await self?.pollLoop() }
    }

    private func stopPolling() {
        pollTask?.cancel()
        sleeper?.cancel()
        pollTask = nil
    }

    /// One pass right away, then one every `pollInterval`, until cancelled. A pass is a window
    /// list refresh.
    private func pollLoop() async {
        while !Task.isCancelled {
            passOwed = false
            await refreshWindows()
            if Task.isCancelled { break }
            onPolled?()
            if passOwed { continue }
            let nap = Task { _ = try? await Task.sleep(for: Self.pollInterval) }
            sleeper = nap
            await nap.value
            if sleeper == nap { sleeper = nil }
        }
    }

    // MARK: Windows

    /// `evenUnanswered`: ask even while a look is unanswered (`lookQuiet`): CaptureRestart's tries, a few and spaced,
    /// each look afresh, so a capture service that answers again is found at the next try.
    func refreshWindows(evenUnanswered: Bool = false) async {
        refreshSeq += 1
        let seq = refreshSeq
        guard !Self.screenless else { return }      // TEST ONLY: ScreenCaptureKit never asked
        guard let content = await lookAtWindows(evenUnanswered: evenUnanswered) else { return }
        // An app's own windows only (CatalogWindows): no widgets, wallpaper or backstop, nothing of
        // Sill's, and no helper's window (LayerProbeParent, macOS's own interface, a tool's overlay).
        let plain = content.windows.map(Self.plain)
        var visible = zip(content.windows, plain).filter { CatalogWindows.lists($1, ownPID: Self.ownPID) }.map(\.0)
        let currentTabs = visible.map(Self.tab)
        let onScreen = Set(currentTabs.map(\.id))
        let swaps = CatalogWindows.tabSwaps(from: lastTabs, to: currentTabs)
        // The staged window, if the on-screen list dropped it without another tab of its window taking its
        // place, in this look or one the coordinator has not followed yet (#366): one extra
        // SCShareableContent call per poll, and only then. Fetched before the sequence check so its await
        // cannot let an older refresh overwrite a newer one.
        var pinned: SCWindow? = nil
        if let id = stagedWindowID,
           CatalogWindows.mergedSwaps(existing: tabSwaps, next: swaps, onScreen: onScreen, streaming: activeWindowID)[id] == nil,
           !content.windows.contains(where: { $0.windowID == id }),
           let all = await Self.shareableContent(excludingDesktopWindows: false, onScreenWindowsOnly: false, timeout: 3) {
            pinned = all.windows.first { $0.windowID == id && !Self.isOwn($0) }
            if pinned != nil { print("Catalog: the staged window \(id) is not in the on-screen list; pinned it from the full list.") }
        }
        guard seq > appliedSeq else { return }      // a newer refresh already landed; don't go backwards
        appliedSeq = seq
        lookedAt = .now
        ownApplication = content.applications.first { $0.processID == Self.ownPID }
        let secret = content.windows.filter { Self.isOwn($0) && $0.windowLayer >= DarkenPolicy.windowLevel }
        let changed = Set(secret.map(\.windowID)) != Set(ownPrivateWindows.map(\.windowID))
        ownPrivateWindows = secret
        if changed { onOwnPrivateWindowsChanged?() }
        if remembersBuiltIn, let b = content.displays.first(where: { CGDisplayIsBuiltin($0.displayID) != 0 }) {
            Self.rememberBuiltIn(widthPt: b.width, heightPt: b.height)
        }
        lookedDisplays = HeadlessDesktopPolicy.pool(content.displays, kind: { self.headlessKind(of: $0.displayID) }, sillsFirst: keepsSills,
                                                    virtualDesktop: sillsAsVirtualDesktop)
        resolveDesktopDisplay()
        // Merged again after the await above: the coordinator may have followed one meanwhile.
        tabSwaps = CatalogWindows.mergedSwaps(existing: tabSwaps, next: swaps, onScreen: onScreen, streaming: activeWindowID)
        for line in CatalogWindows.leftOutLines(plain, ownPID: Self.ownPID, named: &leftOutNamed) { print(line) }
        if let pinned, !visible.contains(where: { $0.windowID == pinned.windowID }) { visible.append(pinned) }
        lastTabs = visible.map(Self.tab)
        // The system's order is not front-to-back and shuffles between polls. The brief wants a
        // fixed order in the bar, so keep first-seen order (a native tab taking its previous tab's
        // slot, #366) and append newcomers.
        let byID = Dictionary(uniqueKeysWithValues: visible.map { ($0.windowID, $0) })
        seenOrder = CatalogWindows.orderedIDs(seenOrder: seenOrder, currentIDs: visible.map(\.windowID), swaps: swaps)
        let ordered = seenOrder.compactMap { byID[$0] }
        let newInfos = ordered.map { w in
            WindowInfo(id: w.windowID,
                       title: w.title ?? "",
                       appName: w.owningApplication?.applicationName ?? "",
                       bundleID: w.owningApplication?.bundleIdentifier ?? "",
                       width: Int(w.frame.width), height: Int(w.frame.height))
        }
        windows = ordered
        Stats.shared.windowCount = ordered.count
        if newInfos != infos {
            infos = newInfos
            onWindowsChanged?(newInfos)
        }
    }

    /// `refreshWindows`' one ScreenCaptureKit call, waited for at most `lookAnswer`, and not made while an unanswered
    /// one is younger than `lookQuiet` (but `evenUnanswered`); nil when it failed, did not answer, or was not made
    /// (`lookAnswered` says which).
    private func lookAtWindows(evenUnanswered: Bool) async -> SCShareableContent? {
        if !evenUnanswered, let since = lookUnansweredSince, CatalogLook.seconds(ContinuousClock.now - since) < Self.lookQuiet {
            lookAnswered = false
            return nil
        }
        lookUnansweredSince = nil
        do {
            let content: SCShareableContent = try await AnswerWithin.wait(seconds: Self.lookAnswer, what: "a look at the windows") { answer in
                SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { content, error in
                    if let content { answer(.success(content)) } else { answer(.failure(error ?? (CancellationError() as Error))) }
                }
            } late: { [weak self] _, behind in
                Task { @MainActor in
                    print("Catalog: ScreenCaptureKit answered a look at the windows \(AnswerWithin.words(CaptureRestart.tenths(behind))) late.")
                    self?.lookUnansweredSince = nil
                }
            }
            lookAnswered = true
            return content
        } catch let noAnswer as AnswerWithin.NoAnswer {
            lookAnswered = false
            lookUnansweredSince = .now
            print("Catalog: \(noAnswer.description); no other look for \(AnswerWithin.words(Self.lookQuiet)) unless it answers.")
            return nil
        } catch {
            lookAnswered = true      // it answered, with an error (as the plain call's `try?` took it)
            return nil
        }
    }

    /// The Desktop's stop by UUID (nil: none chosen, the main display), and `display` from the last look
    /// at once.
    func chooseDesktopDisplay(_ uuid: String?) {
        desktopDisplayUUID = uuid
        resolveDesktopDisplay()
    }

    /// The stop the Desktop shows now, if it is one.
    var desktopStop: DesktopDisplays.Display? { desktopCandidates.first { $0.id == desktopDisplayID } }

    /// The main display as the last look has it, whatever the Desktop shows: the Desktop's sound is built
    /// on it (the coordinator's `makeAudioSource`), so a step never restarts the sound. Else macOS's first.
    var mainDisplay: SCDisplay? { lookedDisplays.first { $0.displayID == CGMainDisplayID() } ?? lookedDisplays.first }

    /// The display the Desktop's sound is built on: the main display while it is a real screen, else (the Virtual Desktop
    /// made main by this fork's Blank Mac screen, BlankMacScreen) the first real screen, so the sound never rides on a
    /// display that goes before the session ends; else `mainDisplay`.
    var audioDisplay: SCDisplay? {
        let real = lookedDisplays.filter { role(of: $0.displayID) == .screen }
        return real.first { $0.displayID == CGMainDisplayID() } ?? real.first ?? mainDisplay
    }

    /// A device is connected again after none was: a choice older than its span is forgotten, so the
    /// session begins on the main display (DesktopDisplays.keepsChoice).
    private func devicesArrived() {
        defer { devicesLeftAt = nil }
        guard desktopDisplayUUID != nil, let left = devicesLeftAt else { return }
        let gone = CatalogLook.seconds(ContinuousClock.now - left)
        if !DesktopDisplays.keepsChoice(devices: 0, leftAt: 0, now: gone) { chooseDesktopDisplay(nil) }
    }

    /// `display` from the last look (DesktopDisplays.resolve): the main display while `mainOnly`; else the
    /// stop a device stepped to while it is connected; else the main display, with Virtual Display on or
    /// off (issue #345). With no stop at all (every display Sill's own or macOS's stand-in): the main
    /// display, else macOS's first, as before. The Virtual Desktop's stop before its display exists: the main
    /// display meanwhile (DesktopDisplays.streamed).
    private func resolveDesktopDisplay() {
        let before = (desktopCandidates.map(\.id), desktopCandidates.map(\.name), desktopDisplayID)
        let stops = testDisplays ?? lookedDisplays.map(described)
        desktopCandidates = DesktopDisplays.candidates(stops, main: testDisplays?.first?.id ?? CGMainDisplayID(),
                                                       virtualDesktop: virtualDesktopStop)
        let id = DesktopDisplays.streamed(chosen: desktopDisplayUUID, among: desktopCandidates, mainOnly: mainOnly)?.id
        display = lookedDisplays.first { $0.displayID == id } ?? mainDisplay
        desktopDisplayID = testDisplays != nil ? id : display?.displayID
        if before != (desktopCandidates.map(\.id), desktopCandidates.map(\.name), desktopDisplayID) {
            onDesktopDisplaysChanged?()
        }
    }

    /// A display as DesktopDisplays judges it: its UUID, frame, what it is (the stage's by the IDs the stage made, or
    /// by its identity read now: DesktopDisplays.role), whether it is there now, the display it mirrors, its refresh
    /// rate and its name.
    private func described(_ d: SCDisplay) -> DesktopDisplays.Display {
        let id = d.displayID
        let uuid = CGDisplayCreateUUIDFromDisplayID(id).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String }
        let mirrors = CGDisplayMirrorsDisplay(id)
        let refresh = CGDisplayCopyDisplayMode(id).map { $0.refreshRate }
        return DesktopDisplays.Display(id: id, uuid: uuid ?? "display \(id)", frame: d.frame,
                                       role: role(of: id), online: CGDisplayIsOnline(id) > 0,   // a gone display's ID reads -1
                                       mirrors: mirrors == kCGNullDirectDisplay ? nil : mirrors,
                                       refreshHz: refresh.flatMap { $0 > 0 ? $0 : nil },
                                       name: VirtualStage.screen(for: id)?.localizedName)
    }
}
