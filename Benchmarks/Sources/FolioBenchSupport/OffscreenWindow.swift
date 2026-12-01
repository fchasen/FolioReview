import AppKit
import SwiftUI

@MainActor
public final class OffscreenWindow<Content: View> {
    public let window: NSWindow
    public let host: NSHostingView<Content>

    public init(rootView: Content, size: NSSize) {
        host = NSHostingView(rootView: rootView)
        host.frame = NSRect(origin: .zero, size: size)
        window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
    }

    public func show() {
        window.orderFrontRegardless()
    }

    public func movePointerToCenter() {
        guard let primary = NSScreen.screens.first else { return }
        let frame = window.frame
        CGWarpMouseCursorPosition(CGPoint(x: frame.midX, y: primary.frame.maxY - frame.midY))
    }

    public func scrollView() -> NSScrollView? {
        Self.findScrollView(in: host)
    }

    public func pngData() -> Data? {
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep.representation(using: .png, properties: [:])
    }

    private static func findScrollView(in view: NSView) -> NSScrollView? {
        if let scroll = view as? NSScrollView { return scroll }
        for subview in view.subviews {
            if let scroll = findScrollView(in: subview) { return scroll }
        }
        return nil
    }
}

@MainActor
public func startAccessoryApplication() -> NSApplication {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    return app
}
