import AppKit
import SwiftUI
import Foundation

@main struct WindowChecks {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let mode = CommandLine.arguments.dropFirst().first ?? "screens"
        let dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("build/QA/" + mode)
        let suite = "test.ccfcountdown.windows." + mode
        let prefs = UserDefaults(suiteName: suite)!
        prefs.removePersistentDomain(forName: suite)
        prefs.set(ClockZone.beijing, forKey: "timezone")
        prefs.set(3, forKey: "months")
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let store = LocalStore(directory: dir)
        try? FileManager.default.removeItem(at: store.contentURL)
        try! Data(contentsOf: URL(fileURLWithPath: "Resources/seed.json")).write(to: store.feedURL)
        let delegate = AppDelegate(rememberWindow: false) {
            CountdownModel(store: store, defaults: prefs, live: false, now: ISO8601DateFormatter().date(from: "2026-12-28T07:00:00Z")!)
        }
        app.delegate = delegate
        let _ = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: app, queue: .main) { _ in
            try! "normal termination".write(to: dir.appendingPathComponent("terminated.txt"), atomically: true, encoding: .utf8)
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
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
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil,
                    characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: 0) else { return false }
                return NSApp.mainMenu?.performKeyEquivalent(with: event) ?? false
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
                verify(model.adding != nil && w.attachedSheet != nil, "Command-N shows the directory sheet")
                snapshot("03-editor", window: w.attachedSheet!)
                verify(shortcut("w"), "Command-W dismisses editor")
                await pause(0.5)
                verify(w.attachedSheet == nil && model.adding == nil && w.isVisible, "editor dismissed without closing main")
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
                guard let panel = w.attachedSheet, let session = model.adding else { fatalError("No directory sheet") }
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
                session.filter = CatalogSearch(tab: .conference, query: "", rank: "B", area: "AI", scope: .scheduled)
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
                session.filter = CatalogSearch(tab: .journal, query: "", rank: "A", area: "AI")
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
                @MainActor func click(_ target: NSWindow, _ x: CGFloat, _ y: CGFloat) async {
                    let pos = NSPoint(x:x, y:target.frame.height - y)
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
                await click(w,130,162)
                await pause(0.23)
                verify(model.adding?.filter.query == "ACL" && model.adding?.filter.area == "AI", "main conference title opens a prefiltered in-app catalog")
                verify(shortcut("f"), "Command-F registered while directory is open")
                await pause(0.15)
                verify((model.adding?.focusRequest ?? 0) > 0, "Command-F focuses search within the sheet")
                verify(shortcut("w"), "close prefiltered directory")
                await pause(0.55)
                verify(shortcut("f"), "Command-F opens directory from the dashboard")
                await pause(0.55)
                verify(w.attachedSheet != nil && model.adding?.filter.query == "", "launch fresh search from home")
                verify(shortcut("w"), "close search from keyboard")
                await pause(0.55)
                await click(w,390,54)
                await pause(0.2)
                verify(w.attachedSheet != nil && model.adding != nil, "click Add on home opens browser")
                guard let panel = w.attachedSheet, let session = model.adding else { exit(1) }
                await enterQuery(panel, "IJCAI")
                verify(session.filter.query == "IJCAI", "entered conference search query")
                await click(panel,493,274)
                verify(model.library.selected.count == 1 && model.entries.count == 6, "click Add on conference deadline adds to home")
                verify(model.library.selected.first?.original?.stage == .abstract, "clicked stage is the saved stage")
                await click(panel,493,274)
                verify(model.library.selected.isEmpty && model.entries.count == 5, "click selected button again to remove")
                await click(panel,493,309)
                verify(model.library.selected.first?.original?.stage == .paper, "pick just the full paper")
                await click(panel,273,82)
                verify(session.filter.tab == .journal, "click Journals tab")
                await enterQuery(panel,"TPAMI")
                verify(session.filter.query == "TPAMI", "entered journal search query")
                await click(panel,489,232)
                verify(model.library.selected.count == 2 && model.entries.contains(where:{ $0.title == "TPAMI" && $0.date == nil }), "click journal Add directly")
                await click(panel,505,35)
                await pause(0.3)
                verify(w.attachedSheet == nil && model.adding == nil, "Done closes catalog")
                verify(model.entries.count == 7, "both choices visible on home")
                let again = CountdownModel(store:store,defaults:prefs,live:false,now:model.now)
                verify(again.picks.count == 2 && again.entries.count == 7, "both choices preserved on disk")
                verify(shortcut("j"), "Command-J opens the journals tab")
                await pause(0.55)
                verify(model.adding?.filter.tab == .journal, "journal shortcut routed correctly")
                if let second = w.attachedSheet {
                    await enterQuery(second,"TPAMI")
                    await click(second,495,232)
                    verify(model.library.selected.count == 1 && model.picks[0].info.title == "IJCAI", "remove selected journal while preserving conference")
                }
                verify(shortcut("w"), "Command-W closes catalog")
                await pause(0.5)
                verify(w.isVisible && model.adding == nil, "close sheet without closing application")
                if let prev, !prev.isTerminated && prev.processIdentifier != ProcessInfo.processInfo.processIdentifier { prev.activate(options: []) }
                w.performClose(nil)
            } else if mode == "input" {
                let previous = NSWorkspace.shared.frontmostApplication
                NSApp.activate(ignoringOtherApps: true)
                w.makeKeyAndOrderFront(nil)
                await pause(0.45)
                snapshot("active")
                model.openAdd(.manual)
                await pause(0.6)
                guard let sheet = w.attachedSheet else { fatalError("Missing sheet") }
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
                verify(w.attachedSheet == nil && model.library.items.first?.title == "稿件归档测试", "Return in title creates the entry")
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
                let entered = dir.appendingPathComponent("entered")
                let exited = dir.appendingPathComponent("exited")
                try? FileManager.default.removeItem(at: entered)
                try? FileManager.default.removeItem(at: exited)
                let previous = NSWorkspace.shared.frontmostApplication
                let current = w.screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
                verify(w.isOnActiveSpace, "countdown starts on the current desktop")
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
                let visible = w.occlusionState.contains(.visible)
                say("Probe display=\(screen ?? "?") countdown display=\(current?.stringValue ?? "?") onActiveSpace=\(onActive) visible=\(visible)")
                for _ in 0..<120 {
                    if !child.isRunning { break }
                    await pause(0.1)
                }
                await pause(0.5)
                if let previous, !previous.isTerminated && previous.processIdentifier != ProcessInfo.processInfo.processIdentifier { previous.activate(options: []) }
                verify(FileManager.default.fileExists(atPath: exited.path) && sameScreen, "another process really entered and exited full screen on same display")
                verify(!onActive && !visible, "countdown absent from the other application's full-screen Space")
                verify(w.isOnActiveSpace && w.isVisible, "countdown returns with original desktop")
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
