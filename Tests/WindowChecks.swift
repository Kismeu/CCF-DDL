import AppKit
import SwiftUI
import Foundation

@main struct WindowChecks {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let mode = CommandLine.arguments.dropFirst().first ?? "screens"
        let dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("build/QA/" + mode)
        let suite = "test.ccfcountdown.windows." + (mode.hasPrefix("frames-") ? "frames" : mode)
        let prefs = UserDefaults(suiteName: suite)!
        if mode != "frames-load" { prefs.removePersistentDomain(forName: suite) }
        prefs.set(ClockZone.beijing, forKey: "timezone")
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let store = LocalStore(directory: dir)
        try? FileManager.default.removeItem(at: store.contentURL)
        try! Data(contentsOf: URL(fileURLWithPath: "Resources/seed.json")).write(to: store.feedURL)
        let delegate = AppDelegate(rememberWindow: mode.hasPrefix("frames-"), frameDefaults: prefs) {
            CountdownModel(store: store, defaults: prefs, live: false, now: ISO8601DateFormatter().date(from: "2026-12-28T07:00:00Z")!)
        }
        app.delegate = delegate
        let _ = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: app, queue: .main) { _ in
            try! "normal termination".write(to: dir.appendingPathComponent("terminated.txt"), atomically: true, encoding: .utf8)
            if mode != "frames-save" { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        }
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("terminated.txt"))
        Task { @MainActor in
            func pause(_ seconds: Double = 0.35) async {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            }
            func say(_ message: String) { print(message); fflush(stdout) }
            func verify(_ value: Bool, _ description: String) {
                if !value { fputs("FAIL: " + description + "\n", stderr); exit(1) }
                say("PASS: " + description)
            }
            await pause(0.65)
            guard let w = delegate.window, let model = delegate.model else { fatalError("No main window") }
            @MainActor func snapshot(_ name: String, window: NSWindow? = nil) {
                let target = window ?? w
                guard let view = target.contentView?.superview ?? target.contentView else { fatalError("no view") }
                view.layoutSubtreeIfNeeded()
                target.displayIfNeeded()
                guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { fatalError("no bitmap") }
                view.cacheDisplay(in: view.bounds, to: bitmap)
                let data = bitmap.representation(using: .png, properties: [:])!
                try! data.write(to: dir.appendingPathComponent(name + ".png"))
                say("Saved \(name) \(bitmap.pixelsWide)x\(bitmap.pixelsHigh) frame=\(target.frame)")
            }
            @MainActor func shortcut(_ key: String) -> Bool {
                guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: (NSApp.keyWindow ?? w).windowNumber, context: nil,
                    characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: 0) else { return false }
                return NSApp.mainMenu?.performKeyEquivalent(with: event) ?? false
            }
            @MainActor func click(_ target: NSWindow, _ x: CGFloat, _ y: CGFloat) async {
                // A synthetic click on an inactive window can be consumed by activation.
                // Explicitly focus the test window before sending the actual click.
                if target.canBecomeKey && NSApp.keyWindow !== target {
                    target.makeKeyAndOrderFront(nil)
                    await pause(0.15)
                }
                let pos = NSPoint(x:x, y:(target === w ? target.frame.height : target.contentRect(forFrameRect: target.frame).height) - y)
                for kind in [NSEvent.EventType.leftMouseDown, NSEvent.EventType.leftMouseUp] {
                    let e = NSEvent.mouseEvent(with:kind,location:pos,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,
                        windowNumber:target.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:kind == .leftMouseDown ? 1 : 0)!
                    NSApp.postEvent(e,atStart:false)
                }
                await pause(0.38)
            }
            @MainActor func enterQuery(_ panel:NSWindow, _ text:String) async {
                await click(panel,140,130)
                guard let field = panel.firstResponder as? NSTextView else { fatalError("no active search control") }
                field.insertText(text, replacementRange: NSRange(location:0,length:(field.string as NSString).length))
                await pause(0.3)
            }
            verify(app.activationPolicy() == .regular, "regular application policy")
            verify(w.isVisible && w.level == .normal, "normal-level visible window")
            verify(!w.collectionBehavior.contains(.canJoinAllSpaces) && !w.collectionBehavior.contains(.fullScreenAuxiliary) && !w.collectionBehavior.contains(.moveToActiveSpace), "no cross-Space, auxiliary, or follow-active behavior")
            verify(w.collectionBehavior.contains(.fullScreenPrimary) && w.collectionBehavior.contains(.managed), "managed primary window")
            verify(w.styleMask.contains([.titled,.closable,.miniaturizable,.resizable]), "standard close/minimize/resize")
            verify(w.standardWindowButton(.closeButton)?.isEnabled == true && w.standardWindowButton(.miniaturizeButton)?.isEnabled == true, "native buttons enabled")
            verify(w.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .aqua && w.backgroundColor == .white, "light appearance and white background")
            if mode == "screens" {
                snapshot("01-main")
                model.toggleManagement()
                await pause()
                snapshot("02-management")
                model.toggleManagement()
                verify(shortcut("n"), "Command-N accepted by menu")
                await pause(0.6)
                verify(model.adding != nil && delegate.directoryWindow != nil, "Command-N shows the directory window")
                snapshot("03-editor", window: delegate.directoryWindow!)
                verify(shortcut("w"), "Command-W dismisses editor")
                await pause(0.5)
                verify(delegate.directoryWindow == nil && model.adding == nil && w.isVisible, "editor dismissed without closing main")
                var draft = ItemDraft(defaultZone: model.zoneID, now: model.now)
                draft.title = "论文初稿"
                draft.note = "将最新一轮实验结果整理到附录，并更新补充材料。"
                draft.date = model.now.addingTimeInterval(7800)
                draft.link = "https://example.com/"
                try! model.save(draft)
                var note = ItemDraft(defaultZone: model.zoneID, now: model.now)
                note.hasDeadline = false
                note.title = "本周备忘"
                note.note = "提交前检查匿名信息和参考文献。"
                try! model.save(note)
                await pause()
                snapshot("04-custom")
                model.toggleManagement()
                await pause()
                snapshot("05-manage-custom")
                model.openEditor(model.library.items[0])
                await pause(0.6)
                if let sheet = w.attachedSheet { snapshot("06-edit-note", window: sheet) }
                model.editor = nil
                await pause(0.5)
                model.toggleManagement()
                w.setContentSize(NSSize(width: 392, height: 390))
                await pause()
                snapshot("07-small")
                model.update { $0.items.removeAll(); $0.showFeed = false }
                await pause()
                snapshot("08-empty")
                w.setContentSize(NSSize(width: 448, height: 551))
                model.update { $0.showFeed = true }
                w.miniaturize(nil)
                await pause(0.8)
                verify(w.isMiniaturized, "native minimize")
                _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: false)
                await pause(0.8)
                verify(!w.isMiniaturized && w.isVisible, "reopen after minimize")
                w.standardWindowButton(.closeButton)?.performClick(nil)
            } else if mode == "catalog" {
                let previous = NSWorkspace.shared.frontmostApplication
                NSApp.activate(ignoringOtherApps: true)
                w.makeKeyAndOrderFront(nil)
                await pause(0.3)
                verify(model.catalog.venues.count == 732 && model.catalog.sourceCount == 391, "conference and journal directory loaded")
                verify(shortcut("n"), "open directory with Command-N")
                await pause(0.7)
                guard let panel = delegate.directoryWindow, let session = model.adding else { fatalError("No directory window") }
                snapshot("01-conferences", window: panel)
                verify(panel.firstResponder is NSTextView, "search focused")
                let input = panel.firstResponder as! NSTextView
                input.insertText("IJCAI", replacementRange: NSRange(location: NSNotFound, length: 0))
                await pause(0.35)
                verify(session.filter.query == "IJCAI", "native search field updates")
                let rows = session.filter.results(model.catalog, now: model.now, selected: model.selectedIDs)
                verify(rows.count == 1 && rows[0].dates.count == 2, "retrieve IJCAI abstract and paper")
                snapshot("02-ijcai", window: panel)
                let choice = CatalogSelection(venue: rows[0].venue, event: rows[0].dates[0])
                verify(model.add(choice), "add abstract")
                await pause(0.25)
                snapshot("03-added", window: panel)
                session.filter.query = "SIGMOD 2028"
                session.expanded.insert("DB/sigmod")
                await pause(0.3)
                snapshot("04-rounds", window: panel)
                session.filter = CatalogSearch(tab: .conference, query: "", ranks: ["B"], areas: ["AI"], scope: .scheduled)
                await pause(0.35)
                snapshot("05-filtered", window: panel)
                session.filter = CatalogSearch(tab: .conference, query: "CVPR")
                await pause(0.25)
                snapshot("06-pending", window: panel)
                let cvpr = model.catalog.byID["AI/cvpr"]!
                verify(model.add(CatalogSelection(venue: cvpr, event: nil)), "follow undated conference")
                session.setTab(.journal)
                await pause(0.35)
                snapshot("07-journals", window: panel)
                session.filter = CatalogSearch(tab: .journal, query: "", ranks: ["A"], areas: ["AI"])
                await pause(0.3)
                snapshot("08-journals-AI", window: panel)
                let journal = model.catalog.byID.values.first { $0.info.title == "TPAMI" }!
                verify(model.add(CatalogSelection(venue: journal, event: nil)), "add journal directly")
                await pause(0.2)
                snapshot("09-journal-added", window: panel)
                session.setTab(.manual)
                await pause(0.4)
                snapshot("10-manual", window: panel)
                session.setTab(.conference)
                session.filter.query = "xxyyzz123abc"
                await pause(0.3)
                snapshot("11-empty", window: panel)
                model.finishAdding()
                await pause(0.7)
                snapshot("12-home")
                let saved = model.library.selected.first { $0.info.journal }!
                model.goalEditor = saved
                await pause(0.5)
                if let goal = w.attachedSheet { snapshot("13-goal", window: goal) }
                try! model.setGoal(for: saved, date: model.now.addingTimeInterval(5*86400), zoneID: model.zoneID)
                await pause(0.5)
                snapshot("14-home-goal")
                model.toggleManagement()
                await pause(0.3)
                await click(w,170,97)
                snapshot("15-manager")
                let cleanup = model.picks
                for pick in cleanup { model.removePick(pick) }
                verify(model.library.selected.isEmpty && model.entries.count == 5, "all three removable without affecting existing feed")
                if let previous, !previous.isTerminated && previous.processIdentifier != ProcessInfo.processInfo.processIdentifier { previous.activate(options: []) }
                w.performClose(nil)
            } else if mode == "clicks" {
                let prev = NSWorkspace.shared.frontmostApplication
                NSApp.activate(ignoringOtherApps: true)
                w.makeKeyAndOrderFront(nil)
                await pause(0.4)
                await click(w,130,162)
                await pause(0.23)
                verify(model.adding?.filter.query == "ACL" && model.adding?.filter.areas == ["AI"], "main conference title opens a prefiltered in-app catalog")
                verify(shortcut("f"), "Command-F registered while directory is open")
                await pause(0.15)
                verify((model.adding?.focusRequest ?? 0) > 0, "Command-F focuses search within the directory")
                verify(shortcut("w"), "close prefiltered directory")
                await pause(0.55)
                verify(shortcut("f"), "Command-F opens directory from the dashboard")
                await pause(0.55)
                verify(delegate.directoryWindow != nil && model.adding?.filter.query == "", "launch fresh search from home")
                verify(shortcut("w"), "close search from keyboard")
                await pause(0.55)
                await click(w,390,54)
                await pause(0.2)
                verify(delegate.directoryWindow != nil && model.adding != nil, "click Add on home opens browser")
                guard let panel = delegate.directoryWindow, let session = model.adding else { exit(1) }
                await enterQuery(panel, "IJCAI")
                verify(session.filter.query == "IJCAI", "entered conference search query")
                await click(panel,493,466)
                verify(model.library.selected.count == 1 && model.entries.count == 6, "click Add on conference deadline adds to home")
                verify(model.library.selected.first?.original?.stage == .abstract, "clicked stage is the saved stage")
                await click(panel,493,466)
                verify(model.library.selected.isEmpty && model.entries.count == 5, "click selected button again to remove")
                await click(panel,493,501)
                verify(model.library.selected.first?.original?.stage == .paper, "pick just the full paper")
                await click(panel,273,82)
                verify(session.filter.tab == .journal, "click Journals tab")
                await enterQuery(panel,"TPAMI")
                verify(session.filter.query == "TPAMI", "entered journal search query")
                await click(panel,489,425)
                verify(model.library.selected.count == 2 && model.entries.contains(where:{ $0.title == "TPAMI" && $0.date == nil }), "click journal Add directly")
                await click(panel,505,35)
                await pause(0.3)
                verify(delegate.directoryWindow == nil && model.adding == nil, "Done closes catalog")
                verify(model.entries.count == 7, "both choices visible on home")
                let again = CountdownModel(store:store,defaults:prefs,live:false,now:model.now)
                verify(again.picks.count == 2 && again.entries.count == 7, "both choices preserved on disk")
                verify(shortcut("j"), "Command-J opens the journals tab")
                await pause(0.55)
                verify(model.adding?.filter.tab == .journal, "journal shortcut routed correctly")
                if let second = delegate.directoryWindow {
                    await enterQuery(second,"TPAMI")
                    await click(second,495,425)
                    verify(model.library.selected.count == 1 && model.picks[0].info.title == "IJCAI", "remove selected journal while preserving conference")
                }
                verify(shortcut("w"), "Command-W closes catalog")
                await pause(0.5)
                verify(w.isVisible && model.adding == nil, "close the directory without closing the application")
                if let prev, !prev.isTerminated && prev.processIdentifier != ProcessInfo.processInfo.processIdentifier { prev.activate(options: []) }
                w.performClose(nil)
            } else if mode == "multi" {
                let previous = NSWorkspace.shared.frontmostApplication
                NSApp.activate(ignoringOtherApps: true)
                w.makeKeyAndOrderFront(nil)
                await pause(0.25)
                model.openAdd()
                await pause(0.35)
                guard let panel = delegate.directoryWindow, let session = model.adding else { fatalError("Directory did not open") }
                snapshot("01-open",window:panel)
                await click(panel,42,233)
                verify(session.filter.areas == ["AI"], "first direction checkbox selected")
                await click(panel,42,256)
                verify(session.filter.areas == ["AI","DB"], "second check leaves first selected")
                await click(panel,296,233)
                verify(session.filter.areas == ["AI","DB","CG"], "third direction checked without a menu")
                await click(panel,97,171)
                await click(panel,140,171)
                verify(session.filter.ranks == ["A","B"], "multiple CCF ranks selected by checkbox")
                snapshot("02-selected",window:panel)
                await click(panel,42,256)
                verify(session.filter.areas == ["AI","CG"], "click selected area to deselect")
                await click(panel,274,82)
                verify(session.filter.tab == .journal && session.filter.areas.isEmpty, "switch to independent journal filters")
                await click(panel,42,233)
                await click(panel,42,256)
                verify(session.filter.areas == ["AI","DB"], "multi-select journal subjects")
                await click(panel,97,171)
                snapshot("03-journals",window:panel)
                await click(panel,91,81)
                verify(session.filter.areas == ["AI","CG"] && session.filter.ranks == ["A","B"], "restore conference choices on tab switch")
                await click(panel,470,208)
                verify(session.filter.areas.count == 10, "select all ten directions")
                await click(panel,506,208)
                verify(session.filter.areas.isEmpty, "clear all directions")
                await click(panel,42,233)
                await click(panel,42,256)
                await click(panel,190,365)
                verify(session.filter.scope == .scheduled, "select scheduled from segmented status control")
                snapshot("04-checked",window:panel)
                model.finishAdding()
                await pause(0.3)
                model.openAdd()
                await pause(0.3)
                verify(model.adding?.filter.areas == ["AI","DB"], "area choices restored after closing directory")
                model.finishAdding()
                await pause(0.3)
                model.toggleManagement()
                await pause(0.35)
                snapshot("05-manage")
                w.setContentSize(NSSize(width: 448, height: 810))
                await pause(0.3)
                snapshot("06-manage-tall")
                verify(model.followedConferences.count == 7 && model.library.activeAreas == ["AI"], "management starts with AI only")
                await click(w,41,252)
                verify(model.library.activeAreas == ["AI", "DB"], "opt in to an additional subject")
                await click(w,387,202)
                verify(model.library.activeAreas == ["AI"], "one click restores the AI subscription")
                await click(w,30,486)
                verify(model.library.stopped("AI/aaai") && model.followedConferences.count == 6, "unchecking a series removes it from weekly updates")
                verify(!model.entries.contains { $0.seriesID == "AI/aaai" }, "removed A conference absent from dashboard")
                await click(w,359,414)
                snapshot("07-removed")
                await click(w,30,486)
                verify(!model.library.stopped("AI/aaai") && model.followedConferences.count == 7, "recheck restores previously removed conference")
                await click(w,274,97)
                await pause(0.18)
                await click(w,350,146)
                verify(delegate.desktop.enabled && delegate.desktop.panel != nil, "checkbox in management opens desktop card")
                snapshot("08-desktop-management")
                await click(w,30,213)
                verify(delegate.desktop.locked, "lock via checkbox")
                snapshot("09-locked")
                await click(w,233,177)
                verify(delegate.desktop.size == .large, "segmented size control updates desktop card")
                await pause(0.2)
                snapshot("10-live-preview")
                await click(w,350,146)
                verify(!delegate.desktop.enabled && delegate.desktop.panel == nil, "checkbox in management removes card")
                if let previous, !previous.isTerminated && previous.processIdentifier != ProcessInfo.processInfo.processIdentifier { previous.activate(options: []) }
                w.performClose(nil)
            } else if mode == "updates" {
                let previous = NSWorkspace.shared.frontmostApplication
                let updates = SoftwareUpdates.shared
                let desktop = delegate.desktop!
                app.applicationIconImage = NSImage(contentsOfFile: "build/CCF会议倒计时.app/Contents/Resources/Countdown.icns")
                NSApp.activate(ignoringOtherApps: true)
                w.makeKeyAndOrderFront(nil)
                model.toggleManagement()
                w.setContentSize(NSSize(width:448, height:615))
                await pause(0.65)
                await click(w,274,97)
                await click(w,334,97)
                @MainActor func segments(_ view: NSView) -> NSSegmentedControl? {
                    if let s = view as? NSSegmentedControl, s.segmentCount == 4 { return s }
                    for child in view.subviews { if let s = segments(child) { return s } }
                    return nil
                }
                if let picker = segments(w.contentView!) {
                    verify(picker.selectedSegment == 3, "app preferences selected in management")
                }
                snapshot("01-preferences")
                verify(updates.automatic && updates.canCheck, "automatic checks enabled on first launch")
                let menu = NSApp.mainMenu!.items.first!.submenu!
                let auto = menu.items.first { $0.action == #selector(AppDelegate.toggleSoftwareChecks(_:)) }!
                let manual = menu.items.first { $0.action == #selector(AppDelegate.checkSoftware(_:)) }!
                verify(menu.items.contains { $0.action == #selector(AppDelegate.repairDesktopIcon(_:)) }, "repair action reachable from menu")
                await click(w,31,262)
                verify(delegate.validateMenuItem(auto) && auto.state == .off && !updates.automatic, "settings checkbox disables automatic checks and updates menu")
                verify(delegate.validateMenuItem(manual) && updates.canCheck, "manual check remains available")
                w.setContentSize(NSSize(width:320, height:575))
                await pause()
                snapshot("02-compact-preferences")
                delegate.toggleSoftwareChecks(auto)
                verify(delegate.validateMenuItem(auto) && auto.state == .on, "menu re-enables checks")
                model.toggleManagement()
                desktop.setEnabled(true)
                desktop.setSize(.small)
                updates.presentVersion("3.2.1")
                verify(delegate.validateMenuItem(manual) && manual.title.contains("3.2.1"), "new release reachable from menu")
                verify(NSApp.dockTile.badgeLabel == "新", "update badge appears in Dock")
                await pause()
                snapshot("03-available")
                snapshot("04-card", window:desktop.panel!)
                verify(!desktop.panel!.isKeyWindow && w.attachedSheet == nil, "no modal or card focus on a scheduled check")
                updates.presentVersion(nil)
                verify(NSApp.dockTile.badgeLabel == nil && updates.versionAvailable == nil, "indicators clear on dismissal")
                desktop.setEnabled(false)
                if let previous, !previous.isTerminated && previous.processIdentifier != ProcessInfo.processInfo.processIdentifier { previous.activate(options: []) }
                w.performClose(nil)
            } else if mode == "card" {
                guard let desktop = delegate.desktop else { fatalError("No desktop controller") }
                verify(!desktop.enabled && desktop.panel == nil, "desktop card is opt-in")
                w.makeKeyAndOrderFront(nil)
                await pause(0.35)
                snapshot("01-title")
                await click(w,w.frame.width - 60,16)
                verify(desktop.enabled && desktop.panel != nil, "title bar button presents desktop card")
                snapshot("01-pinned")
                guard let card = desktop.panel else { fatalError("No card") }
                verify(!card.isFloatingPanel && !card.canBecomeKey && !card.canBecomeMain && !card.hidesOnDeactivate, "desktop card never activates or floats")
                verify(card.level == DesktopPanel.desktopLevel && card.level.rawValue < NSWindow.Level.normal.rawValue, "card below normal windows and above desktop icons")
                verify(!card.collectionBehavior.contains(.canJoinAllSpaces) && !card.collectionBehavior.contains(.fullScreenAuxiliary) && card.collectionBehavior.contains(.stationary), "stationary desktop only")
                verify(card.isVisible && !card.isKeyWindow && !card.isMainWindow, "visible without taking focus")
                say("Desktop layer " + String(card.level.rawValue) + " normal layer " + String(w.level.rawValue))
                snapshot("02-medium",window:card)
                desktop.setSize(.small)
                await pause(0.25)
                verify(card.frame.size == DesktopCardSize.small.dimensions, "small card size")
                snapshot("03-small",window:card)
                model.setSubscriptionAreas(["AI","DB"])
                desktop.setSize(.large)
                await pause(0.3)
                verify(card.frame.size == DesktopCardSize.large.dimensions, "large card size")
                snapshot("04-large",window:card)
                let down = NSPoint(x: 78,y: card.frame.height-22)
                let start = card.frame.origin
                let root = card.contentView!.superview!
                let dragView = root.hitTest(down)
                say("Desktop drag target " + String(describing:dragView.map { type(of: $0) }))
                verify(dragView is WindowDragView,"desktop title is a drag target")
                for kind in [NSEvent.EventType.leftMouseDown,NSEvent.EventType.leftMouseDragged,NSEvent.EventType.leftMouseUp] {
                    let pos = kind == .leftMouseDragged ? NSPoint(x:down.x+47,y:down.y-58) : down
                    let event = NSEvent.mouseEvent(with:kind,location:pos,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,
                        windowNumber:card.windowNumber,context:nil,eventNumber:2,clickCount:1,pressure:kind == .leftMouseUp ? 0 : 1)!
                    card.sendEvent(event)
                }
                await pause(0.25)
                verify(abs(card.frame.minX - start.x - 47) < 1.1 && abs(card.frame.minY - start.y + 58) < 1.1, "user drag repositions desktop card")
                desktop.setLocked(true)
                await pause(0.2)
                verify(!card.isMovable && !(root.hitTest(down) is WindowDragView), "locked position disables drag region")
                snapshot("05-locked",window:card)
                desktop.desktopOnly()
                await pause(0.85)
                verify(w.isMiniaturized && card.isVisible, "minimize app while keeping desktop card")
                let current = card.frame
                desktop.close()
                await pause(0.15)
                verify(desktop.panel == nil && desktop.enabled, "quit path removes panel without losing preference")
                let other = DesktopCardController(model:model,preferences:prefs)
                other.present()
                await pause(0.25)
                verify(other.size == .large && other.locked && other.panel?.frame == current, "size, lock and absolute card position restored")
                other.close()
                desktop.present()
                await pause(0.25)
                if let reopenedCard = desktop.panel { await click(reopenedCard,90,62) }
                await pause(0.75)
                verify(w.isVisible && !w.isMiniaturized, "restore main window from the card")
                desktop.setEnabled(false)
                verify(!desktop.enabled && desktop.panel == nil && !prefs.bool(forKey: "desktopCard.enabled"), "remove desktop card")
                desktop.setEnabled(true)
                await pause(0.15)
                w.performClose(nil)
            } else if mode == "frames-save" || mode == "frames-load" {
                let previous = NSWorkspace.shared.frontmostApplication
                NSApp.activate(ignoringOtherApps: true)
                w.makeKeyAndOrderFront(nil)
                await pause(0.3)
                @MainActor func drag(_ target: NSWindow, dx: CGFloat, dy: CGFloat) async {
                    let pos = NSPoint(x: 92, y: target.contentRect(forFrameRect:target.frame).height - (target === w ? 22 : 33))
                    let from = target.frame.origin
                    let down = target.convertPoint(toScreen:pos)
                    let frameView = target.contentView!.superview!
                    let hit = frameView.hitTest(pos)
                    say("Drag target " + String(describing: hit.map { type(of: $0) }))
                    verify(hit is WindowDragView, "title hit testing reaches drag surface")
                    for kind in [NSEvent.EventType.leftMouseDown, NSEvent.EventType.leftMouseDragged, NSEvent.EventType.leftMouseUp] {
                        let point = kind == .leftMouseDown ? pos : target.convertPoint(fromScreen: NSPoint(x:down.x+dx,y:down.y+dy))
                        let event = NSEvent.mouseEvent(with:kind, location:point,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,
                            windowNumber:target.windowNumber,context:nil,eventNumber:2,clickCount:1,pressure:kind == .leftMouseUp ? 0 : 1)!
                        target.sendEvent(event)
                    }
                    await pause(0.2)
                    say("Origin changed from " + NSStringFromPoint(from) + " to " + NSStringFromPoint(target.frame.origin))
                    verify(abs(target.frame.minX - from.x - dx) <= 1 && abs(target.frame.minY - from.y - dy) <= 1, "drag moved the window by the requested distance")
                }
                if mode == "frames-save" {
                    w.setFrameOrigin(NSPoint(x: 810, y: 380))
                    await pause(0.15)
                    await drag(w,dx:-64,dy:-34)
                    let initialSize = w.contentRect(forFrameRect:w.frame).size
                    verify(shortcut("="), "enlarge window")
                    verify(w.contentRect(forFrameRect:w.frame).width > initialSize.width, "enlargement changes window dimensions")
                    verify(shortcut("0"), "restore default dimensions")
                    verify(w.contentRect(forFrameRect:w.frame).size == WindowRole.main.originalSize, "restored original size")
                    verify(shortcut("-"), "shrink window")
                    verify(w.contentRect(forFrameRect:w.frame).width < initialSize.width, "window contracted")
                    delegate.defaultSize(nil)
                    w.setContentSize(NSSize(width: 484, height: 521))
                    model.openAdd()
                    await pause()
                    guard let d = delegate.directoryWindow else { fatalError("no directory") }
                    d.setFrameOrigin(NSPoint(x: 154, y: 317))
                    await pause(0.15)
                    await drag(d,dx:60,dy:-41)
                    d.setContentSize(NSSize(width: 602,height:605))
                    delegate.zoomIn(nil)
                    await pause(0.25)
                    prefs.set(NSStringFromRect(w.frame),forKey:"expectMain")
                    prefs.set(NSStringFromRect(d.frame),forKey:"expectAdd")
                    say("Remember main " + NSStringFromRect(w.frame) + " directory " + NSStringFromRect(d.frame))
                    d.performClose(nil)
                    await pause(0.3)
                    verify(model.adding == nil && delegate.directoryWindow == nil && w.isVisible, "red directory button closes only directory")
                    prefs.synchronize()
                } else {
                    guard let expected = prefs.string(forKey:"expectMain"), let directory = prefs.string(forKey:"expectAdd") else { fatalError("missing saved frames") }
                    say("Restored main " + NSStringFromRect(w.frame) + " expected " + expected)
                    verify(w.frame == NSRectFromString(expected), "main frame survives process restart")
                    model.openAdd()
                    await pause()
                    verify(delegate.directoryWindow?.frame == NSRectFromString(directory), "directory frame survives process restart")
                }
                if let previous, !previous.isTerminated && previous.processIdentifier != ProcessInfo.processInfo.processIdentifier { previous.activate(options: []) }
                w.performClose(nil)
            } else if mode == "layout" {
                let previous = NSWorkspace.shared.frontmostApplication
                NSApp.activate(ignoringOtherApps: true)
                w.makeKeyAndOrderFront(nil)
                await pause(0.35)
                snapshot("01-main")
                w.setContentSize(NSSize(width: 320, height: 265))
                await pause()
                snapshot("02-compact")
                model.toggleManagement()
                w.setContentSize(NSSize(width: 320, height: 600))
                await pause()
                snapshot("03-compact-management")
                model.toggleManagement()
                w.setContentSize(NSSize(width:448, height:551))
                verify(shortcut("="), "Command-= increases window size")
                await pause(0.25)
                verify(w.frame.width == 496, "window size increased")
                snapshot("04-wider")
                verify(shortcut("+"), "Command-plus increases zoom")
                await pause(0.25)
                verify(w.frame.width == 544, "second resize step")
                verify(shortcut("-"), "Command-minus decreases zoom")
                verify(shortcut("0"), "Command-zero resets zoom")
                await pause(0.25)
                verify(w.frame.width == 448, "size reset")
                delegate.defaultSize(nil)
                model.openAdd()
                await pause(0.55)
                guard let panel = delegate.directoryWindow, let session = model.adding else { fatalError("Missing directory") }
                verify(panel.isMovable && panel.styleMask.contains(.resizable), "directory movable and resizable")
                snapshot("05-directory",window:panel)
                session.chooseAreas(["AI","DB","CG"])
                await pause()
                snapshot("06-selected",window:panel)
                panel.setContentSize(NSSize(width:444,height:506))
                await pause()
                snapshot("07-small-directory",window:panel)
                let beforeHeight = w.frame.height
                delegate.zoomIn(nil)
                verify(w.frame.height == beforeHeight, "directory shortcut never resizes the main window")
                verify(panel.frame.width == 492, "resizes the active directory independently")
                delegate.zoomIn(nil)
                delegate.zoomIn(nil)
                await pause()
                snapshot("08-large",window:panel)
                delegate.defaultSize(nil)
                model.finishAdding()
                await pause(0.25)
                verify(model.entries.count == 5 && model.months == 3, "dashboard is compact on first launch")
                model.months = 0
                await pause(0.15)
                await click(w,268,55)
                await pause(0.2)
                if let field = w.firstResponder as? NSTextView {
                    field.insertText("CVPR", replacementRange: NSRange(location:0,length:(field.string as NSString).length))
                    await pause(0.25)
                    snapshot("09-pending")
                    verify(model.entries.contains(where: { $0.seriesID == "AI/cvpr" && $0.badge == "待公布" }), "pending A venues accessible from dashboard")
                } else { verify(false, "dashboard search receives focus") }
                if let previous, !previous.isTerminated && previous.processIdentifier != ProcessInfo.processInfo.processIdentifier { previous.activate(options: []) }
                w.performClose(nil)
            } else if mode == "input" {
                let previous = NSWorkspace.shared.frontmostApplication
                NSApp.activate(ignoringOtherApps: true)
                w.makeKeyAndOrderFront(nil)
                await pause(0.45)
                snapshot("active")
                model.openAdd(.manual)
                await pause(0.6)
                guard let sheet = delegate.directoryWindow else { fatalError("Missing sheet") }
                say("Input responder: " + String(describing: sheet.firstResponder))
                guard let title = sheet.firstResponder as? NSTextView else { fatalError("Title did not receive focus") }
                title.insertText("稿件归档测试", replacementRange: NSRange(location: NSNotFound, length: 0))
                await pause()
                verify(title.string == "稿件归档测试", "Chinese title inserted in native input control")
                snapshot("filled", window: sheet)
                let enter = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: sheet.windowNumber, context: nil,
                    characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
                NSApp.sendEvent(enter)
                await pause(0.7)
                verify(delegate.directoryWindow == nil && model.library.items.first?.title == "稿件归档测试", "Return in title creates the entry")
                let reopened = CountdownModel(store: store, defaults: prefs, live: false, now: model.now)
                verify(reopened.library.items.count == 1 && reopened.entries.contains(where: { $0.title == "稿件归档测试" }), "saved entry survives reopening")
                verify(reopened.library.items[0].date == ISO8601DateFormatter().date(from: "2027-01-04T15:59:00Z"), "saved date matches displayed Beijing time")
                model.openEditor(reopened.library.items[0])
                await pause(0.6)
                guard let editing = w.attachedSheet, let field = editing.firstResponder as? NSTextView else { fatalError("Edit did not focus title") }
                field.insertText("修改后的标题", replacementRange: NSRange(location: 0, length: (field.string as NSString).length))
                await pause(0.2)
                let confirm = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: editing.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
                NSApp.sendEvent(confirm)
                await pause(0.55)
                verify(model.library.items.count == 1 && model.library.items[0].title == "修改后的标题", "editing updates the existing record")
                verify(shortcut(","), "management shortcut accepted")
                await pause(0.25)
                verify(model.managing, "management opened")
                model.toggleManagement()
                verify(shortcut("h"), "Command-H accepted")
                await pause(0.55)
                verify(NSApp.isHidden, "hide without terminating")
                NSApp.unhide(nil)
                NSApp.activate(ignoringOtherApps: true)
                await pause(0.45)
                verify(!NSApp.isHidden && w.isVisible, "restore hidden window")
                if let previous, !previous.isTerminated && previous.processIdentifier != ProcessInfo.processInfo.processIdentifier { previous.activate(options: []) }
                w.performClose(nil)
            } else if mode == "space" {
                let previous = NSWorkspace.shared.frontmostApplication
                NSApp.activate(ignoringOtherApps: true)
                w.makeKeyAndOrderFront(nil)
                for _ in 0..<30 {
                    if w.isOnActiveSpace && w.isVisible && w.isKeyWindow { break }
                    await pause(0.1)
                }
                delegate.desktop.setEnabled(true)
                await pause(0.3)
                let entered = dir.appendingPathComponent("entered")
                let exited = dir.appendingPathComponent("exited")
                try? FileManager.default.removeItem(at: entered)
                try? FileManager.default.removeItem(at: exited)
                let current = w.screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
                verify(w.isOnActiveSpace && delegate.desktop.panel?.isOnActiveSpace == true, "countdown and its card start on the current desktop")
                let child = Process()
                child.executableURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("build/SpaceProbe")
                child.arguments = [dir.path, String(Double(w.frame.midX - 230)), String(Double(w.frame.midY - 120))]
                try! child.run()
                for _ in 0..<70 {
                    if FileManager.default.fileExists(atPath: entered.path) { break }
                    await pause(0.08)
                }
                await pause(0.4)
                let screen = try? String(contentsOf: entered, encoding: .utf8)
                let sameScreen = screen == current?.stringValue
                let onActive = w.isOnActiveSpace
                let cardOnActive = delegate.desktop.panel?.isOnActiveSpace ?? true
                let cardVisible = delegate.desktop.panel?.occlusionState.contains(.visible) ?? true
                let visible = w.occlusionState.contains(.visible)
                say("Probe display=\(screen ?? "?") countdown display=\(current?.stringValue ?? "?") onActiveSpace=\(onActive) visible=\(visible)")
                for _ in 0..<120 {
                    if !child.isRunning { break }
                    await pause(0.1)
                }
                await pause(0.5)
                let restored = w.isOnActiveSpace && w.isVisible && delegate.desktop.panel?.isOnActiveSpace == true
                say("Card on active full screen: \(cardOnActive), visible: \(cardVisible), returned to desktop: \(restored)")
                if let previous, !previous.isTerminated && previous.processIdentifier != ProcessInfo.processInfo.processIdentifier { previous.activate(options: []) }
                verify(FileManager.default.fileExists(atPath: exited.path) && sameScreen, "another process really entered and exited full screen on same display")
                verify(!onActive && !visible, "countdown absent from the other application's full-screen Space")
                verify(!cardOnActive && !cardVisible, "desktop card absent in the other process's full-screen Space")
                verify(restored, "countdown and desktop card return with original desktop")
                w.performClose(nil)
            } else if mode == "quit" {
                _ = shortcut("q")
            } else if mode == "close" {
                _ = shortcut("w")
            } else {
                w.standardWindowButton(.closeButton)?.performClick(nil)
            }
            await pause(2)
            fputs("FAIL: window operation did not terminate process\n", stderr)
            exit(1)
        }
        withExtendedLifetime(delegate) { app.run() }
    }
}
