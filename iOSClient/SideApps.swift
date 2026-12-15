import SwiftUI
import UIKit
import StreamProtocol

// An app beside the monitor (docs/steps/2026-12-15-desktop-iphone.md, "An app on the iPhone beside the monitor"): with the Mac's desktop on an
// external display, the top bar lists the Mac's running apps; a tap puts one app's window on the iPhone's own screen,
// a second picture from the Mac (StreamClient's `sideView`), which the mouse reaches off the desktop's bottom edge.

/// The app's picture, as the Mac sends it, fitted to its room.
struct SidePicture: UIViewRepresentable {
    let client: StreamClient

    func makeUIView(context: Context) -> UIView {
        let holder = UIView()
        holder.backgroundColor = .black
        holder.isUserInteractionEnabled = false
        let view = client.sideView
        view.removeFromSuperview()
        view.frame = holder.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        holder.addSubview(view)
        return holder
    }

    func updateUIView(_ holder: UIView, context: Context) {
        let view = client.sideView
        if view.superview !== holder {
            view.removeFromSuperview()
            view.frame = holder.bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            holder.addSubview(view)
        }
    }
}

/// The Mac's running apps in the top bar: a tap shows one on this device, a tap on the shown one sends it home.
struct SideAppRow: View {
    @ObservedObject var client: StreamClient
    let height: CGFloat
    /// A Desktop item first, lit while no app is shown: the way back where the touch-mode button keeps its own work.
    var desktop = false
    /// That item as the desktop, or as an empty dashed square (the desktop is on an external display, and this screen
    /// goes back to being its trackpad).
    var homeIsDesktop = true
    let pick: (String?) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                if desktop {
                    let shown = client.sideShown == nil
                    Button { pick(nil) } label: {
                        VStack(spacing: 3) {
                            Image(systemName: homeIsDesktop ? "desktopcomputer" : "square.dashed").font(.system(size: 24))
                                .foregroundStyle(shown ? Palette.accent : Palette.text)
                                .frame(width: 34, height: 34)
                            Text(homeIsDesktop ? "Desktop" : "None").font(.system(size: 10, weight: .medium))
                                .foregroundStyle(shown ? Palette.accent : Palette.barLabel)
                        }
                        .padding(.horizontal, 5)
                        .frame(height: height)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(shown ? 0.14 : 0)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(homeIsDesktop ? (shown ? "The desktop, shown" : "Show the desktop")
                                                      : (shown ? "No app on this iPhone" : "Send the app back to the desktop"))
                }
                ForEach(client.sideApps) { app in
                    let shown = client.sideShown == app.bundleID
                    Button { pick(shown ? nil : app.bundleID) } label: {
                        VStack(spacing: 3) {
                            icon(app)
                                .frame(width: 34, height: 34)
                            Text(app.name)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(shown ? Palette.accent : Palette.barLabel)
                                .lineLimit(1)
                                .frame(maxWidth: 62)
                        }
                        .padding(.horizontal, 5)
                        .frame(height: height)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white.opacity(shown ? 0.14 : 0)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(shown ? "\(app.name), on this iPhone. Tap to send it back." : "Show \(app.name) on this iPhone")
                }
            }
            .padding(.horizontal, 4)
        }
    }

    @ViewBuilder
    private func icon(_ app: SideApp.App) -> some View {
        if let data = app.icon, let image = UIImage(data: data) {
            Image(uiImage: image).resizable().interpolation(.high)
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.15))
                .overlay(Text(String(app.name.prefix(1))).font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.text))
        }
    }
}

/// Over the app's picture: a swipe to the right, a swipe to the left and a tap, by UIKit's recognizers.
struct SideSwipeCatcher: UIViewRepresentable {
    let right: () -> Void
    let left: () -> Void
    let tap: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        for direction in [UISwipeGestureRecognizer.Direction.right, .left] {
            let swipe = UISwipeGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.swiped(_:)))
            swipe.direction = direction
            view.addGestureRecognizer(swipe)
        }
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped)))
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { context.coordinator.parent = self }

    final class Coordinator: NSObject {
        var parent: SideSwipeCatcher
        init(_ parent: SideSwipeCatcher) { self.parent = parent }
        @objc func swiped(_ swipe: UISwipeGestureRecognizer) {
            if swipe.direction == .right { parent.right() } else { parent.left() }
        }
        @objc func tapped() { parent.tap() }
    }
}
