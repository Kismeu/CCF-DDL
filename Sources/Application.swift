import AppKit
import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    private(set) var window: NSWindow!
    private(set) var directoryWindow: NSWindow?
    private(set) var model: CountdownModel!
    private(set) var desktop: DesktopCardController!
    private let makeModel: @MainActor () -> CountdownModel
    private let rememberWindow: Bool
    private let frameDefaults: UserDefaults
    private let appName = "会议投稿倒计时"
    private var closing = false
    private let updates = SoftwareUpdates.shared

    init(rememberWindow: Bool = true, frameDefaults: UserDefaults = .standard,
         makeModel: @escaping @MainActor () -> CountdownModel = { CountdownModel() }) {
        self.rememberWindow = rememberWindow
        self.frameDefaults = frameDefaults
        self.makeModel = makeModel
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .aqua)
        model = makeModel()
        desktop = DesktopCardController(model: model, preferences: frameDefaults)
        configureMenus()
        model.onDirectoryChange = { [weak self] session in self?.showDirectory(session) }
        window = makeWindow(role: .main, title: appName, content: CountdownView(model: model, desktop: desktop))
        desktop.main = window
        desktop.showMain = { [weak self] entry in self?.revealDashboard(entry) }
        desktop.minimizeMain = { [weak self] in self?.minimizeStandardWindows() }
        desktop.present()
        updates.editing = { [weak self] in
            guard let model = self?.model else { return false }
            if model.editor != nil || model.goalEditor != nil || model.pendingDelete != nil { return true }
            guard let draft = model.adding?.draft else { return false }
            return !draft.title.isEmpty || !draft.note.isEmpty || !draft.link.isEmpty
        }
        updates.preserveDesktopMode = { [weak self] in
            guard let self, let win = self.window else { return false }
            return self.desktop.enabled && (!win.isVisible || win.isMiniaturized)
        }
        #if !CHECKS
        try? DesktopShortcut.repair(afterUpdate: true)
        #endif
        updates.start()
        let resumeCard = updates.resumeDesktopOnly()
        // An update can relaunch just the existing desktop card without
        // reopening a minimized dashboard. A normal Dock click still restores it.
        if desktop.enabled && (resumeCard || CommandLine.arguments.contains("--desktop-only")) { return }
        if NSApp.isActive { window.makeKeyAndOrderFront(nil) }
        else { window.orderBack(nil) }
    }

    private func makeWindow<V: View>(role: WindowRole, title: String, content: V) -> NSWindow {
        let size = role.originalSize
        let win = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable],
                           backing: .buffered, defer: false)
        win.title = title
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.titlebarSeparatorStyle = .none
        win.isReleasedWhenClosed = false
        win.isRestorable = false
        win.isMovable = true
        win.isMovableByWindowBackground = true
        win.appearance = NSAppearance(named: .aqua)
        win.backgroundColor = .white
        win.tabbingMode = .disallowed
        win.level = .normal
        win.collectionBehavior = [.managed, .fullScreenPrimary]
        if role == .main {
            let accessory = NSTitlebarAccessoryViewController()
            accessory.layoutAttribute = .right
            let controls = NSHostingView(rootView: DesktopControl(desktop: desktop))
            controls.frame = NSRect(x: 0, y: 0, width: 110, height: 26)
            accessory.view = controls
            win.addTitlebarAccessoryViewController(accessory)
        }
        let view = NSHostingView(rootView: WindowSurface { content })
        view.sizingOptions = []
        win.contentView = view
        win.contentMinSize = role.minimumSize
        win.setContentSize(size)
        let saved = rememberWindow ? frameDefaults.string(forKey: "frame31." + role.frameKey) : nil
        let restored = saved.map(NSRectFromString) ?? .zero
        if restored.width > 0 && restored.height > 0 {
            var frame = restored
            let minFrame = win.frameRect(forContentRect: NSRect(origin: .zero, size: win.contentMinSize))
            frame.size.width = max(minFrame.width, frame.width)
            frame.size.height = max(minFrame.height, frame.height)
            win.setFrame(frame, display: false)
        } else if rememberWindow && role == .main && frameDefaults === UserDefaults.standard && win.setFrameUsingName(role.frameKey) {
            // Preserve the last position from 3.0 when upgrading.
        } else if let bounds = (window?.screen ?? NSScreen.main)?.visibleFrame {
            let frame = win.frame
            var point = NSPoint(x: bounds.maxX - frame.width - 28, y: bounds.maxY - frame.height - 40)
            if role == .directory, let parent = window {
                let left = parent.frame.minX - frame.width - 14
                let right = parent.frame.maxX + 14
                if left >= bounds.minX { point.x = left }
                else if right + frame.width <= bounds.maxX { point.x = right }
                else { point.x = parent.frame.midX - frame.width / 2 }
                point.y = parent.frame.maxY - frame.height
            } else if rememberWindow, let old = frameDefaults.string(forKey: "NSWindow Frame CountdownPanel") {
                let coords = old.split(separator: " ").compactMap { Double($0) }
                if coords.count >= 2 { point = NSPoint(x: coords[0], y: coords[1]) }
            }
            win.setFrameOrigin(point)
        }
        if let screen = win.screen ?? window?.screen ?? NSScreen.main {
            win.setFrame(WindowRole.fitted(win.frame, to: screen.visibleFrame), display: false)
        }
        win.delegate = self
        return win
    }

    private func showDirectory(_ session: AddSession?) {
        guard let session else {
            if let panel = directoryWindow {
                saveGeometry(panel, .directory)
                directoryWindow = nil
                panel.delegate = nil
                panel.close()
            }
            if !closing && window.isVisible && !window.isMiniaturized { window.makeKeyAndOrderFront(nil) }
            return
        }
        if directoryWindow == nil {
            directoryWindow = makeWindow(role: .directory, title: "添加到主页",
                                         content: AddView(model: model, session: session))
        }
        if let panel = directoryWindow {
            if panel.isMiniaturized { panel.deminiaturize(nil) }
            panel.makeKeyAndOrderFront(nil)
        }
    }

    private func saveGeometry(_ win: NSWindow, _ role: WindowRole) {
        guard rememberWindow, !win.styleMask.contains(.fullScreen), !win.isMiniaturized else { return }
        frameDefaults.set(NSStringFromRect(win.frame), forKey: "frame31." + role.frameKey)
    }

    private func resize(_ win: NSWindow, role: WindowRole, content: NSSize) {
        win.contentMinSize = role.minimumSize
        guard !win.styleMask.contains(.fullScreen) else { return }
        var frame = win.frameRect(forContentRect: NSRect(origin: .zero, size: content))
        frame.origin = NSPoint(x: win.frame.minX, y: win.frame.maxY - frame.height)
        if let visible = (win.screen ?? NSScreen.main)?.visibleFrame {
            frame = WindowRole.fitted(frame, to: visible)
        }
        win.setFrame(frame, display: true)
        saveGeometry(win, role)
    }

    private var currentWindow: NSWindow {
        guard let directoryWindow else { return window }
        // A menu command can arrive while AppKit is between key windows.
        // Follow the frontmost countdown window during this transition.
        for candidate in [NSApp.keyWindow, NSApp.mainWindow].compactMap({ $0 }) {
            if candidate === directoryWindow || candidate === window { return candidate }
        }
        return NSApp.orderedWindows.first {
            ($0 === directoryWindow || $0 === window) && $0.isVisible && !$0.isMiniaturized
        } ?? window
    }

    private func stepSize(_ direction: Int) {
        let chosen = currentWindow
        let role: WindowRole = chosen === window ? .main : .directory
        let current = chosen.contentRect(forFrameRect: chosen.frame).size
        let width = max(role.minimumSize.width, current.width + CGFloat(direction) * 48)
        let height = max(role.minimumSize.height, current.height + CGFloat(direction) * 56)
        let requested = direction == 0 ? role.originalSize : NSSize(width: width, height: height)
        resize(chosen, role: role, content: requested)
    }

    @objc func zoomIn(_ sender: Any?) { stepSize(1) }
    @objc func zoomOut(_ sender: Any?) { stepSize(-1) }
    @objc func defaultSize(_ sender: Any?) { stepSize(0) }
    @objc func toggleDesktop(_ sender: Any?) { desktop.toggle() }
    @objc func desktopOnly(_ sender: Any?) { desktop.desktopOnly() }
    @objc func showDashboard(_ sender: Any?) { revealDashboard(nil) }

    private func revealDashboard(_ entry: String?) {
        guard !closing, let window else { return }
        if NSApp.isHidden { NSApp.unhide(nil) }
        NSApp.activate(ignoringOtherApps: true)
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        if let entry {
            model.managing = false
            model.revealEntryID = entry
        }
    }

    private func minimizeStandardWindows() {
        for win in [directoryWindow, window].compactMap({ $0 }) where win.isVisible && !win.isMiniaturized {
            if win.styleMask.contains(.fullScreen) {
                win.toggleFullScreen(nil)
                minimizeAfterFullScreen.insert(ObjectIdentifier(win))
            } else { win.miniaturize(nil) }
        }
    }
    private var minimizeAfterFullScreen = Set<ObjectIdentifier>()

    func windowDidExitFullScreen(_ notification: Notification) {
        guard let win = notification.object as? NSWindow else { return }
        if minimizeAfterFullScreen.remove(ObjectIdentifier(win)) != nil { win.miniaturize(nil) }
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        desktop?.place()
        for win in [window, directoryWindow].compactMap({ $0 }) where win.screen == nil {
            if let screen = NSScreen.main {
                win.setFrame(WindowRole.fitted(win.frame, to: screen.visibleFrame), display: true)
            }
        }
    }

    func windowDidMove(_ notification: Notification) {
        guard let win = notification.object as? NSWindow, win === window || win === directoryWindow else { return }
        saveGeometry(win, win === window ? .main : .directory)
    }
    func windowDidEndLiveResize(_ notification: Notification) { windowDidMove(notification) }

    func windowWillClose(_ notification: Notification) {
        guard let win = notification.object as? NSWindow else { return }
        if win === directoryWindow {
            saveGeometry(win, .directory)
            directoryWindow = nil
            if model.adding != nil { model.finishAdding() }
        } else if win === window {
            closing = true
            desktop?.close()
            saveGeometry(win, .main)
            if model.adding != nil { model.finishAdding() }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) {
        closing = true
        desktop?.close()
        model?.stop()
        if let window { saveGeometry(window, .main) }
        if let directoryWindow { saveGeometry(directoryWindow, .directory) }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard let window, !closing else { return }
        model?.tick()
        if NSApp.keyWindow == nil && window.isVisible && !window.isMiniaturized && window.attachedSheet == nil {
            window.makeKeyAndOrderFront(nil)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard let window else { return true }
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        return false
    }

    @objc func checkSoftware(_ sender: Any?) { updates.checkNow() }
    @objc func toggleSoftwareChecks(_ sender: Any?) { updates.setAutomatic(!updates.automatic) }

    @objc func repairDesktopIcon(_ sender: Any?) {
        updates.repairShortcut()
        let alert = NSAlert()
        alert.messageText = updates.shortcutResult ?? "请检查桌面入口。"
        alert.addButton(withTitle: "好")
        if let window, window.isVisible && !window.isMiniaturized && window.attachedSheet == nil {
            alert.beginSheetModal(for: window)
        } else { alert.runModal() }
    }

    @objc func addItem(_ sender: Any?) { model.openAdd() }
    @objc func findVenue(_ sender: Any?) { model.findVenue() }
    @objc func manualItem(_ sender: Any?) { model.openAdd(.manual) }
    @objc func journalItem(_ sender: Any?) { model.openAdd(.journal) }
    @objc func manage(_ sender: Any?) { model.toggleManagement() }
    @objc func refresh(_ sender: Any?) { model.refresh() }
    @objc func closeItem(_ sender: Any?) {
        if let key = NSApp.keyWindow, key !== window, key !== directoryWindow, key.sheetParent == nil {
            // Let the updater (or the About panel) handle its own close button.
            key.performClose(sender)
            return
        }
        if model.adding != nil && currentWindow === directoryWindow { model.finishAdding() }
        else if model.goalEditor != nil { model.goalEditor = nil }
        else if model.editor != nil { model.editor = nil }
        else if model.pendingDelete != nil { model.pendingDelete = nil }
        else { window.performClose(sender) }
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard let model else { return false }
        switch menuItem.action {
        case #selector(checkSoftware(_:)):
            menuItem.title = updates.versionAvailable.map { "查看更新 " + $0 + "…" } ?? "检查应用更新…"
            return updates.canCheck
        case #selector(toggleSoftwareChecks(_:)):
            menuItem.state = updates.automatic ? .on : .off
            return true
        case #selector(addItem(_:)), #selector(manualItem(_:)), #selector(journalItem(_:)), #selector(manage(_:)): return model.canOpenEditor || model.adding != nil
        case #selector(zoomIn(_:)), #selector(zoomOut(_:)), #selector(defaultSize(_:)):
            if let key = NSApp.keyWindow, key !== window, key !== directoryWindow { return false }
            return window != nil && !currentWindow.styleMask.contains(.fullScreen) && currentWindow.attachedSheet == nil
        case #selector(toggleDesktop(_:)):
            menuItem.state = desktop.enabled ? .on : .off
            return true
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
        add(app, "检查应用更新…", #selector(checkSoftware(_:)), "", self)
        add(app, "自动检查新版本", #selector(toggleSoftwareChecks(_:)), "", self)
        app.addItem(.separator())
        add(app, "创建或修复桌面图标…", #selector(repairDesktopIcon(_:)), "", self)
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

        let viewMenu = group("显示")
        add(viewMenu, "放大窗口", #selector(zoomIn(_:)), "+", self)
        add(viewMenu, "放大窗口", #selector(zoomIn(_:)), "=", self)
        viewMenu.items.last?.isHidden = true
        viewMenu.items.last?.allowsKeyEquivalentWhenHidden = true
        add(viewMenu, "缩小窗口", #selector(zoomOut(_:)), "-", self)
        add(viewMenu, "恢复默认窗口大小", #selector(defaultSize(_:)), "0", self)
        viewMenu.addItem(.separator())
        add(viewMenu, "显示桌面卡片", #selector(toggleDesktop(_:)), "d", self, modifiers: [.command, .shift])
        add(viewMenu, "仅显示桌面卡片", #selector(desktopOnly(_:)), "", self)
        add(viewMenu, "打开主窗口", #selector(showDashboard(_:)), "", self)

        let windowMenu = group("窗口")
        add(windowMenu, "最小化", #selector(NSWindow.performMiniaturize(_:)), "m")
        add(windowMenu, "缩放", #selector(NSWindow.performZoom(_:)))
        windowMenu.addItem(.separator())
        add(windowMenu, "前置全部窗口", #selector(NSApplication.arrangeInFront(_:)), "", NSApp)
        NSApp.mainMenu = main
        NSApp.windowsMenu = windowMenu
    }
}
