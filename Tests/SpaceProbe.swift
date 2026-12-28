import AppKit
import SwiftUI

@main struct ProbeMain {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let delegate = Probe()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

// Only used by the optional live Space test, never linked into the application.
@MainActor final class Probe: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private let dest = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    func applicationDidFinishLaunching(_ notification: Notification) {
        let frame = NSRect(x: Double(CommandLine.arguments[2])!, y: Double(CommandLine.arguments[3])!, width: 455, height: 225)
        window = NSWindow(contentRect: frame, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = "全屏切换检查"
        window.collectionBehavior = [.managed, .fullScreenPrimary]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.backgroundColor = .windowBackgroundColor
        window.contentView = NSHostingView(rootView: VStack(spacing: 10) {
            Image(systemName: "rectangle.inset.filled").font(.system(size: 25)).foregroundStyle(.secondary)
            Text("正在检查全屏显示").font(.title3).fontWeight(.semibold)
            Text("片刻后自动返回原桌面").foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, maxHeight: .infinity))
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self.window.toggleFullScreen(nil) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 9) { NSApp.terminate(nil) }
    }
    func windowDidEnterFullScreen(_ notification: Notification) {
        let display = window.screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        try! String(display?.intValue ?? -1).write(to: dest.appendingPathComponent("entered"), atomically: true, encoding: .utf8)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.30) {
            if self.window.styleMask.contains(.fullScreen) { self.window.toggleFullScreen(nil) }
        }
    }
    func windowDidExitFullScreen(_ notification: Notification) {
        try! "exited".write(to: dest.appendingPathComponent("exited"), atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
