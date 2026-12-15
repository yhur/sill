import CoreGraphics
import Foundation

/// A change of the displays' arrangement (this fork, docs/steps/2026-12-13-desktop-only.md, "Mirror trial"): displays'
/// origins, real screens made mirrors of a display, or mirrors undone. macOS answered every such change Sill asked for
/// with error 1006 (not implemented) from 2026-12-13 until the cause was found on 2026-12-14: CGConfigureDisplayFadeEffect
/// in the change (`ask`). A change is asked here first, and should macOS still refuse it, through a helper: Sill's own
/// executable run with `--display-change ‹spec›` (SillMenuBar's main.swift, before anything else), which asks and exits
/// (kept as a second try; it was built while the owner of the virtual display was the suspect). For the login session
/// (`.forSession`), so it outlasts the helper; the Virtual Desktop's removal and Sill's end put the screens back.
package enum DisplayArrange {
    package enum Change: Equatable {
        case origins([UInt32: CGPoint])
        case mirror([UInt32], of: UInt32)
        case unmirror([UInt32])

        /// As the helper's argument: `origins:1=1920:0,119=0:0`, `mirror:119:1,2`, `unmirror:1,2`.
        package var spec: String {
            switch self {
            case .origins(let o):
                return "origins:" + o.sorted { $0.key < $1.key }.map { "\($0.key)=\(Int($0.value.x.rounded())):\(Int($0.value.y.rounded()))" }.joined(separator: ",")
            case .mirror(let screens, let of):
                return "mirror:\(of):" + screens.map(String.init).joined(separator: ",")
            case .unmirror(let screens):
                return "unmirror:" + screens.map(String.init).joined(separator: ",")
            }
        }

        package init?(spec: String) {
            let parts = spec.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { return nil }
            switch parts[0] {
            case "origins":
                var out: [UInt32: CGPoint] = [:]
                for item in parts[1].split(separator: ",") {
                    let kv = item.split(separator: "=")
                    guard kv.count == 2, let id = UInt32(kv[0]) else { return nil }
                    let xy = kv[1].split(separator: ":", omittingEmptySubsequences: false)
                    guard xy.count == 2, let x = Int(xy[0]), let y = Int(xy[1]) else { return nil }
                    out[id] = CGPoint(x: x, y: y)
                }
                guard !out.isEmpty else { return nil }
                self = .origins(out)
            case "mirror":
                let rest = parts[1].split(separator: ":", maxSplits: 1)
                guard rest.count == 2, let of = UInt32(rest[0]) else { return nil }
                let screens = rest[1].split(separator: ",").compactMap { UInt32($0) }
                guard !screens.isEmpty, screens.count == rest[1].split(separator: ",").count else { return nil }
                self = .mirror(screens, of: of)
            case "unmirror":
                let screens = parts[1].split(separator: ",").compactMap { UInt32($0) }
                guard !screens.isEmpty, screens.count == parts[1].split(separator: ",").count else { return nil }
                self = .unmirror(screens)
            default:
                return nil
            }
        }
    }

    /// The change asked of macOS by this process, without the fade, for the login session. The error, `.success` when done.
    package static func ask(_ change: Change) -> CGError {
        var config: CGDisplayConfigRef?
        var err = CGBeginDisplayConfiguration(&config)
        guard err == .success, let config else { return err }
        // No CGConfigureDisplayFadeEffect: with it set (even to no fade), this macOS answers the whole change with error
        // 1006, not implemented (measured 2026-12-14: the same no-op change, 0 without it, 1006 with it). That one call was
        // why every arrangement Sill asked for since 2026-12-13 was refused.
        switch change {
        case .origins(let origins):
            for (id, p) in origins.sorted(by: { $0.key < $1.key }) {
                err = CGConfigureDisplayOrigin(config, id, Int32(p.x.rounded()), Int32(p.y.rounded()))
                if err != .success { _ = CGCancelDisplayConfiguration(config); return err }
            }
        case .mirror(let screens, let of):
            for id in screens {
                err = CGConfigureDisplayMirrorOfDisplay(config, id, of)
                if err != .success { _ = CGCancelDisplayConfiguration(config); return err }
            }
        case .unmirror(let screens):
            for id in screens { _ = CGConfigureDisplayMirrorOfDisplay(config, id, kCGNullDirectDisplay) }
        }
        return CGCompleteDisplayConfiguration(config, .forSession)
    }

    /// How a change went: by this process, by the helper after this process was refused (`first`), or refused by both.
    package struct Outcome {
        package let error: CGError
        package let byHelper: Bool
        /// What this process was told, when the helper was asked after it.
        package let first: CGError?
        package var words: String {
            if error == .success { return byHelper ? "through a helper process (asked by Sill itself: error \(first?.rawValue ?? 0))" : "by Sill itself" }
            return byHelper ? "refused to Sill itself (error \(first?.rawValue ?? 0)) and to a helper process (error \(error.rawValue))" : "refused (error \(error.rawValue))"
        }
    }

    /// The change: asked here, and when refused, by the helper (this executable with `--display-change`). `helper` nil
    /// (a test host, a binary with no path): asked here only.
    package static func apply(_ change: Change, helper: String? = Bundle.main.executablePath) -> Outcome {
        let first = ask(change)
        guard first != .success, let helper else { return Outcome(error: first, byHelper: false, first: nil) }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: helper)
        p.arguments = [argument, change.spec]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return Outcome(error: first, byHelper: false, first: nil) }
        // Never held up by a helper that hangs: 5 s, then it is ended and counted as a failure.
        let deadline = Date().addingTimeInterval(5)
        while p.isRunning, Date() < deadline { usleep(20_000) }
        if p.isRunning { p.terminate(); return Outcome(error: .cannotComplete, byHelper: true, first: first) }
        let said = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let code = said.split(separator: "\n").last.flatMap { Int32($0.trimmingCharacters(in: .whitespaces)) }
        return Outcome(error: code.flatMap { CGError(rawValue: $0) } ?? .failure, byHelper: true, first: first)
    }

    package static let argument = "--display-change"

    /// The helper's whole run (main.swift calls it first, before the app begins): the change named after `argument`
    /// asked, its error printed as a number on a line of its own, and the process ended. Nothing when not asked for.
    package static func runIfHelper(_ arguments: [String] = CommandLine.arguments) {
        guard let i = arguments.firstIndex(of: argument) else { return }
        guard i + 1 < arguments.count, let change = Change(spec: arguments[i + 1]) else { print(CGError.illegalArgument.rawValue); exit(2) }
        _ = CGMainDisplayID()
        let err = ask(change)
        print(err.rawValue)
        exit(err == .success ? 0 : 1)
    }
}
