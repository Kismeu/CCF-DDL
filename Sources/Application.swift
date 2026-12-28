import AppKit
import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private(set) var window: NSWindow!
    private(set) var model: CountdownModel!
    private let makeModel: @MainActor () -> CountdownModel
    private let rememberWindow: Bool
    private let appName = "会议投稿倒计时"
    private let frameName = "CountdownWindowV2"

    init(rememberWindow: Bool = true, makeModel: @escaping @MainActor () -> CountdownModel = { CountdownModel() }) {
        self.rememberWindow = rememberWindow
        self.makeModel = makeModel
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .aqua)
        model = makeModel()
        configureMenus()
        let size = NSSize(width: 448, height: 551)
        let win = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable],
                           backing: .buffered, defer: false)
        window = win
        win.title = appName
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.titlebarSeparatorStyle = .none
        win.isReleasedWhenClosed = false
        win.isRestorable = false
        win.appearance = NSAppearance(named: .aqua)
        win.backgroundColor = .white
        win.tabbingMode = .disallowed
        // This is a normal, single-Space Mac window. It can enter its own full
        // screen Space but never opts in to joining another app's Space.
        win.level = .normal
        win.collectionBehavior = [.managed, .fullScreenPrimary]
        let view = NSHostingView(rootView: CountdownView(model: model))
        view.sizingOptions = [.minSize]
        win.contentView = view
        win.contentMinSize = NSSize(width: 392, height: 360)
        win.setContentSize(size)
        let restored = rememberWindow && win.setFrameUsingName(frameName)
        if !restored, let visible = NSScreen.main?.visibleFrame {
            var origin = NSPoint(x: visible.maxX - win.frame.width - 28,
                                 y: visible.maxY - win.frame.height - 40)
            if rememberWindow, let saved = UserDefaults.standard.string(forKey: "NSWindow Frame CountdownPanel") {
                let coords = saved.split(separator: " ").compactMap { Double($0) }
                if coords.count >= 2 {
                    origin.x = max(visible.minX + 16, min(coords[0], visible.maxX - win.frame.width - 16))
                    origin.y = max(visible.minY + 16, min(coords[1], visible.maxY - win.frame.height - 16))
                }
            }
            win.setFrameOrigin(origin)
        }
        if let screen = win.screen ?? NSScreen.main {
            let bounds = screen.visibleFrame
            var frame = win.frame
            frame.size.width = min(bounds.width, frame.width)
            frame.size.height = min(bounds.height, frame.height)
            frame.origin.x = max(bounds.minX, min(frame.minX, bounds.maxX - frame.width))
            frame.origin.y = max(bounds.minY, min(frame.minY, bounds.maxY - frame.height))
            win.setFrame(frame, display: false)
        }
        if rememberWindow { win.setFrameAutosaveName(frameName) }
        if NSApp.isActive { win.makeKeyAndOrderFront(nil) }
        else { win.orderBack(nil) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) {
        model?.stop()
        if rememberWindow, let window, !window.styleMask.contains(.fullScreen) { window.saveFrame(usingName: frameName) }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard let window else { return }
        model?.tick()
        if window.isVisible && !window.isMiniaturized && !window.isKeyWindow && window.attachedSheet == nil {
            window.makeKeyAndOrderFront(nil)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard let window else { return true }
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        return false
    }

    @objc func addItem(_ sender: Any?) { model.openAdd() }
    @objc func findVenue(_ sender: Any?) { model.findVenue() }
    @objc func manualItem(_ sender: Any?) { model.openAdd(.manual) }
    @objc func journalItem(_ sender: Any?) { model.openAdd(.journal) }
    @objc func manage(_ sender: Any?) { model.toggleManagement() }
    @objc func refresh(_ sender: Any?) { model.refresh() }
    @objc func closeItem(_ sender: Any?) {
        if model.adding != nil { model.finishAdding() }
        else if model.goalEditor != nil { model.goalEditor = nil }
        else if model.editor != nil { model.editor = nil }
        else if model.pendingDelete != nil { model.pendingDelete = nil }
        else { window.performClose(sender) }
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard let model else { return false }
        switch menuItem.action {
        case #selector(addItem(_:)), #selector(manualItem(_:)), #selector(journalItem(_:)), #selector(manage(_:)): return model.canOpenEditor
        case #selector(refresh(_:)): return !model.loading
        case #selector(findVenue(_:)): return model.canOpenEditor || model.adding != nil
        default: return true
        }
    }

    private func configureMenus() {
        let main = NSMenu()
        func group(_ name: String) -> NSMenu {
            let top = NSMenuItem(title: name, action: nil, keyEquivalent: "")
            let menu = NSMenu(title: name)
            main.addItem(top)
            main.setSubmenu(menu, for: top)
            return menu
        }
        func add(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String = "",
                 _ target: AnyObject? = nil, modifiers: NSEvent.ModifierFlags = [.command]) {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.target = target
            item.keyEquivalentModifierMask = modifiers
        }
        let app = group(appName)
        add(app, "关于" + appName, #selector(NSApplication.orderFrontStandardAboutPanel(_:)), "", NSApp)
        app.addItem(.separator())
        add(app, "管理内容…", #selector(manage(_:)), ",", self)
        app.addItem(.separator())
        add(app, "隐藏" + appName, #selector(NSApplication.hide(_:)), "h", NSApp)
        add(app, "隐藏其他", #selector(NSApplication.hideOtherApplications(_:)), "h", NSApp, modifiers: [.command, .option])
        add(app, "显示全部", #selector(NSApplication.unhideAllApplications(_:)), "", NSApp)
        app.addItem(.separator())
        add(app, "退出" + appName, #selector(NSApplication.terminate(_:)), "q", NSApp)

        let file = group("文件")
        add(file, "检索会议…", #selector(addItem(_:)), "n", self)
        add(file, "检索期刊…", #selector(journalItem(_:)), "j", self)
        add(file, "自定义内容…", #selector(manualItem(_:)), "n", self, modifiers: [.command, .shift])
        add(file, "更新会议日期", #selector(refresh(_:)), "r", self)
        file.addItem(.separator())
        add(file, "关闭窗口", #selector(closeItem(_:)), "w", self)

        let edit = group("编辑")
        add(edit, "撤销", NSSelectorFromString("undo:"), "z")
        add(edit, "重做", NSSelectorFromString("redo:"), "z", nil, modifiers: [.command, .shift])
        edit.addItem(.separator())
        add(edit, "剪切", #selector(NSText.cut(_:)), "x")
        add(edit, "拷贝", #selector(NSText.copy(_:)), "c")
        add(edit, "粘贴", #selector(NSText.paste(_:)), "v")
        add(edit, "删除", #selector(NSText.delete(_:)))
        add(edit, "全选", #selector(NSText.selectAll(_:)), "a")
        edit.addItem(.separator())
        add(edit, "查找会议或期刊…", #selector(findVenue(_:)), "f", self)

        let windowMenu = group("窗口")
        add(windowMenu, "最小化", #selector(NSWindow.performMiniaturize(_:)), "m")
        add(windowMenu, "缩放", #selector(NSWindow.performZoom(_:)))
        windowMenu.addItem(.separator())
        add(windowMenu, "前置全部窗口", #selector(NSApplication.arrangeInFront(_:)), "", NSApp)
        NSApp.mainMenu = main
        NSApp.windowsMenu = windowMenu
    }
}
