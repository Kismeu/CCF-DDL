import AppKit
import SwiftUI

// Only the window frame and whitespace change. Labels, controls, and date
// numbers keep the same system point sizes at every window size.
struct WindowSurface<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        GeometryReader { geometry in
            content()
                .frame(width: geometry.size.width, height: geometry.size.height)
                .environment(\.compactWindow, geometry.size.width < 385)
                .environment(\.shortWindow, geometry.size.height < 610)
                .environment(\.rowSpacing, min(24, max(8, 14 + (geometry.size.height - 551) / 42)))
                .environment(\.windowInset, min(42, max(13, 22 + (geometry.size.width - 448) * 0.07)))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white)
        .preferredColorScheme(.light)
    }
}

private struct RowSpacingKey: EnvironmentKey {
    static let defaultValue: CGFloat = 14
}
private struct WindowInsetKey: EnvironmentKey {
    static let defaultValue: CGFloat = 22
}

private struct ShortWindowKey: EnvironmentKey {
    static let defaultValue = false
}
private struct CompactWindowKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var rowSpacing: CGFloat {
        get { self[RowSpacingKey.self] }
        set { self[RowSpacingKey.self] = newValue }
    }
    var windowInset: CGFloat {
        get { self[WindowInsetKey.self] }
        set { self[WindowInsetKey.self] = newValue }
    }

    var shortWindow: Bool {
        get { self[ShortWindowKey.self] }
        set { self[ShortWindowKey.self] = newValue }
    }
    var compactWindow: Bool {
        get { self[CompactWindowKey.self] }
        set { self[CompactWindowKey.self] = newValue }
    }
}

enum WindowRole {
    case main, directory

    var originalSize: NSSize {
        switch self {
        case .main: return NSSize(width: 448, height: 551)
        case .directory: return NSSize(width: 554, height: 674)
        }
    }
    var minimumSize: NSSize {
        switch self {
        case .main: return NSSize(width: 320, height: 265)
        case .directory: return NSSize(width: 444, height: 395)
        }
    }
    var frameKey: String {
        self == .main ? "CountdownWindowV2" : "CountdownDirectory"
    }
    static func fitted(_ rect: NSRect, to screen: NSRect) -> NSRect {
        var frame = rect
        frame.size.width = min(screen.width, frame.width)
        frame.size.height = min(screen.height, frame.height)
        frame.origin.x = max(screen.minX, min(frame.minX, screen.maxX - frame.width))
        frame.origin.y = max(screen.minY, min(frame.minY, screen.maxY - frame.height))
        return frame
    }
}

// Only the title and its empty trailing space are draggable. Keep the buttons,
// menus, scroll views and editable text outside the drag target.
final class WindowDragView: NSView {
    private var mouseAnchor: NSPoint?
    private var initialOrigin: NSPoint?

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func mouseDown(with event: NSEvent) {
        guard let window, window.isMovable, !window.styleMask.contains(.fullScreen), window.attachedSheet == nil else { return }
        if event.clickCount == 2 && window.styleMask.contains(.resizable) {
            window.performZoom(nil)
            return
        }
        mouseAnchor = window.convertPoint(toScreen: event.locationInWindow)
        initialOrigin = window.frame.origin
        NSCursor.closedHand.set()
    }
    override func mouseDragged(with event: NSEvent) {
        guard let window, let anchor = mouseAnchor, let initial = initialOrigin else { return }
        let current = window.convertPoint(toScreen: event.locationInWindow)
        var frame = window.frame
        frame.origin = NSPoint(x: initial.x + current.x - anchor.x, y: initial.y + current.y - anchor.y)
        // Prefer the display under the pointer so the title can cross a display edge.
        let screen = NSScreen.screens.first { $0.frame.contains(current) } ?? window.screen
        let adjusted = window.constrainFrameRect(frame, to: screen)
        window.setFrameOrigin(adjusted.origin)
    }
    override func mouseUp(with event: NSEvent) {
        mouseAnchor = nil
        initialOrigin = nil
        NSCursor.openHand.set()
        window?.invalidateCursorRects(for: self)
    }
}

struct DragRegion: NSViewRepresentable {
    var card = false
    func makeNSView(context: Context) -> WindowDragView {
        let area = WindowDragView()
        area.toolTip = card ? "拖动标题移动卡片，在右侧菜单中锁定位置" : "拖动以移动窗口，双击以缩放窗口"
        area.setAccessibilityElement(false)
        return area
    }
    func updateNSView(_ nsView: WindowDragView, context: Context) {}
}

struct WindowHeading: View {
    var title: String
    var size: CGFloat
    var body: some View {
        Text(title)
            .font(.system(size: size, weight: .bold)).foregroundStyle(Paint.ink)
            .lineLimit(1).minimumScaleFactor(0.84)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, minHeight: 31, alignment: .leading)
            .overlay { DragRegion().accessibilityHidden(true) }
    }
}
