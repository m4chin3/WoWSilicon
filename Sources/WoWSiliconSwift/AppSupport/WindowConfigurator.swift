import AppKit
import SwiftUI

struct WindowConfigurator: NSViewRepresentable {
    let title: String
    let width: CGFloat
    let height: CGFloat

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async {
            configureWindow(for: view)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            configureWindow(for: nsView)
        }
    }

    private func configureWindow(for view: NSView) {
        // The menu bar item has a window too, so skip any that cannot be the main one.
        guard let window = view.window ?? NSApp.windows.first(where: \.canBecomeMain) else { return }
        MainWindow.current = window
        window.isMovableByWindowBackground = true
        window.title = title
        window.setContentSize(NSSize(width: width, height: height))
        window.minSize = NSSize(width: width, height: height)
        window.maxSize = NSSize(width: width, height: height)
        window.styleMask.remove(.resizable)
        window.center()
        window.delegate = QuitOnCloseWindowDelegate.shared
    }
}

@MainActor
enum MainWindow {
    static weak var current: NSWindow?

    static func show() {
        NSApp.unhide(nil)
        NSApp.activate()
        current?.deminiaturize(nil)
        current?.makeKeyAndOrderFront(nil)
    }

    static func showIfHidden() {
        if let current, !current.isVisible { show() }
    }
}

@MainActor
final class QuitOnCloseWindowDelegate: NSObject, NSWindowDelegate {
    static let shared = QuitOnCloseWindowDelegate()

    // Hide the window instead, so alerts and game monitoring keep working.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard MenuBarItem.isEnabled else { return true }
        sender.orderOut(nil)
        return false
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.terminate(nil)
    }
}
