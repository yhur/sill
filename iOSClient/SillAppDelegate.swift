import UIKit

/// The app delegate SwiftUI gives `SillApp` (`@UIApplicationDelegateAdaptor`): it watches for an external
/// display's scene and gives one that would only mirror Sill's own (ExternalPicture). SwiftUI keeps its own
/// handling of scenes and of `sill://` links (ContentView's `onOpenURL`). It put the Mac's menus in the iPad's
/// menu bar too (`buildMenu(with:)`), which is cut (docs/steps/2026-12-13-desktop-only.md, "Stage 4").
final class SillAppDelegate: UIResponder, UIApplicationDelegate {
    /// From iOS 27 an external display's scene comes only to an app that registered a scene accessory for it
    /// (ExternalPicture.watchScenes); before, it came by itself.
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        RawMouse.shared.start()   // the mouse as it is, to the Mac (RawMouse)
        ExternalPicture.shared.watchScenes()
        return true
    }

    /// An external display that the device would only mirror gets a scene of Sill's own, which shows the picture full
    /// screen at the display's shape (ExternalPicture). Every other scene, Sill's windows among them, gets a plain
    /// configuration, which SwiftUI fills in for its WindowGroup.
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if connectingSceneSession.role == .windowExternalDisplayNonInteractive, ExternalPicture.enabled {
            let configuration = UISceneConfiguration(name: "External Display", sessionRole: connectingSceneSession.role)
            configuration.delegateClass = ExternalDisplaySceneDelegate.self
            return configuration
        }
        // A fresh configuration with no delegate class, as SwiftUI expects from an adaptor: SwiftUI puts its own
        // scene delegate in. Handing back `connectingSceneSession.configuration`, which already names SwiftUI's
        // delegate, made that delegate wrap itself, and `responds(to:)` recursed until the stack ran out at launch.
        return UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
    }
}
