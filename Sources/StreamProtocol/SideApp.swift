import Foundation

/// An app beside the monitor (this fork; docs/steps/2026-12-15-desktop-iphone.md, "An app on the iPhone beside the monitor"): while an iPhone
/// shows the Mac's desktop on an external display, one running app's window moves onto a second virtual display of the
/// Mac's and its picture comes to the iPhone's own screen, a second small stream next to the desktop's (kinds 200–204).
/// The Mac's pointer reaches it off the desktop's bottom edge.
public enum SideApp {
    /// What `Hello.side` and `WindowList.side` say from a peer that takes kinds 200–204.
    public static let generation = 1

    public static func takes(_ said: Int?) -> Bool { (said ?? 0) >= generation }

    /// A running app with a window.
    public struct App: Codable, Sendable, Equatable, Identifiable {
        public var bundleID: String
        public var name: String
        /// A small PNG of its icon, or nil.
        public var icon: Data?
        public var id: String { bundleID }
        public init(bundleID: String, name: String, icon: Data? = nil) {
            self.bundleID = bundleID; self.name = name; self.icon = icon
        }
    }

    /// Kind 200.
    public struct List: Codable, Sendable, Equatable {
        public var apps: [App]
        /// The app whose window is on the device now, or nil.
        public var shown: String?
        /// Why the last pick showed nothing, for the device to say; nil otherwise.
        public var note: String?
        public init(apps: [App], shown: String? = nil, note: String? = nil) {
            self.apps = apps; self.shown = shown; self.note = note
        }
    }

    /// Kind 201. `bundleID` nil sends the shown app home. `width` × `height`: the room on the device, in points.
    public struct Pick: Codable, Sendable, Equatable {
        public var bundleID: String?
        public var width: Double
        public var height: Double
        /// True from a device that shows the app alone, in the desktop's place (no external display): its touches,
        /// trackpad and mouse land on the app's window, never on the desktop, until it picks none. Nil or false: the
        /// app beside the desktop, reached by the mouse off the desktop's bottom edge.
        public var only: Bool?
        public init(bundleID: String?, width: Double, height: Double, only: Bool? = nil) {
            self.bundleID = bundleID; self.width = width; self.height = height; self.only = only
        }
    }

    /// The room a host takes from a pick, in points: Sill's display is no smaller than 320 × 240.
    public static func room(_ pick: Pick) -> (width: Double, height: Double)? {
        guard pick.width.isFinite, pick.height.isFinite, pick.width > 0, pick.height > 0 else { return nil }
        return (min(max(pick.width, 320), 2000), min(max(pick.height, 240), 1400))
    }

    /// The Mac's pointer between the desktop and the app's window, for a mouse's travel (`InputEvent.mouseMove`): the
    /// middle of the desktop's bottom edge, as wide as the window, is the way in, and the window's top edge the way
    /// back; everywhere else the pointer is held to the rectangle it is in. `now`: where the pointer is; `to`: where
    /// the travel takes it; all in the Mac's global points.
    public static func through(now: CGPoint, to: CGPoint, desktop: CGRect, window: CGRect) -> CGPoint {
        func held(_ p: CGPoint, _ r: CGRect) -> CGPoint {
            CGPoint(x: min(max(p.x, r.minX), r.maxX - 1), y: min(max(p.y, r.minY), r.maxY - 1))
        }
        let door = min(window.width, desktop.width)
        let doorMinX = desktop.midX - door / 2
        let across = window.width / max(door, 1)
        if window.insetBy(dx: -2, dy: -2).contains(now) {
            if to.y < window.minY {
                return held(CGPoint(x: doorMinX + (to.x - window.minX) / across, y: desktop.maxY - 3), desktop)
            }
            return held(to, window)
        }
        if to.y >= desktop.maxY - 1, to.y > now.y, to.x >= doorMinX, to.x < doorMinX + door {
            return held(CGPoint(x: window.minX + (to.x - doorMinX) * across, y: window.minY + 2), window)
        }
        return held(to, desktop)
    }
}
