import AppKit
import SwiftUI

enum DesktopCardSize: String, CaseIterable, Identifiable {
    case small, medium, large
    var id: String { rawValue }
    var label: String {
        switch self {
        case .small: return "小号 · 1 项"
        case .medium: return "中号 · 3 项"
        case .large: return "大号 · 6 项"
        }
    }
    var count: Int {
        switch self { case .small: return 1; case .medium: return 3; case .large: return 6 }
    }
    var dimensions: NSSize {
        switch self {
        case .small: return NSSize(width: 182, height: 182)
        case .medium: return NSSize(width: 368, height: 190)
        case .large: return NSSize(width: 368, height: 368)
        }
    }
}

/// A desktop-level, nonactivating AppKit panel, independent of the main window.
/// It never becomes a floating panel, a keyboard target, or a full-screen auxiliary.
final class DesktopPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    static var desktopLevel: NSWindow.Level {
        .init(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    }
}

@MainActor final class DesktopCardController: NSObject, ObservableObject, NSWindowDelegate {
    @Published private(set) var enabled: Bool
    @Published private(set) var locked: Bool
    @Published private(set) var size: DesktopCardSize
    private(set) var panel: DesktopPanel?
    private let preferences: UserDefaults
    let model: CountdownModel
    weak var main: NSWindow?
    var showMain: ((String?) -> Void)?
    var minimizeMain: (() -> Void)?

    init(model: CountdownModel, preferences: UserDefaults) {
        self.preferences = preferences
        self.model = model
        enabled = preferences.bool(forKey: "desktopCard.enabled")
        locked = preferences.bool(forKey: "desktopCard.locked")
        size = DesktopCardSize(rawValue: preferences.string(forKey: "desktopCard.size") ?? "") ?? .medium
        super.init()
    }

    func toggle() { setEnabled(!enabled) }
    func setEnabled(_ new: Bool) {
        enabled = new
        preferences.set(new, forKey: "desktopCard.enabled")
        if new { present() }
        else { close() }
    }
    func setLocked(_ new: Bool) {
        locked = new
        preferences.set(new, forKey: "desktopCard.locked")
        panel?.isMovable = !new
    }
    func setSize(_ new: DesktopCardSize) {
        size = new
        preferences.set(new.rawValue, forKey: "desktopCard.size")
        if let panel {
            let old = panel.frame
            let bounds = (panel.screen ?? main?.screen ?? NSScreen.main)?.visibleFrame
            let next = NSRect(x: old.minX, y: old.maxY - new.dimensions.height, width: new.dimensions.width, height: new.dimensions.height)
            panel.setFrame(bounds.map { WindowRole.fitted(next, to: $0) } ?? next, display: true)
            savePosition()
        } else { setEnabled(true) }
    }

    func desktopOnly() {
        if !enabled { setEnabled(true) }
        minimizeMain?()
    }

    func present() {
        guard enabled, panel == nil else { return }
        let dimensions = size.dimensions
        let win = DesktopPanel(contentRect: NSRect(origin: .zero, size: dimensions),
                               styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: false)
        win.title = "投稿倒计时 · 桌面卡片"
        win.isFloatingPanel = false
        win.hidesOnDeactivate = false
        win.isMovableByWindowBackground = false
        win.isMovable = !locked
        win.isReleasedWhenClosed = false
        win.isExcludedFromWindowsMenu = true
        win.isRestorable = false
        win.tabbingMode = .disallowed
        win.isOpaque = false
        win.backgroundColor = .clear
        win.level = DesktopPanel.desktopLevel
        win.collectionBehavior = [.stationary, .ignoresCycle, .fullScreenNone]
        win.hasShadow = true
        win.appearance = NSAppearance(named: .aqua)
        let view = NSHostingView(rootView: DesktopCardView(model: model, desktop: self))
        view.sizingOptions = []
        win.contentView = view
        win.setContentSize(dimensions)
        panel = win
        place(recoverSaved: true)
        win.delegate = self
        win.orderFront(nil)
        savePosition()
    }

    private func savePosition() {
        guard let panel else { return }
        preferences.set(NSStringFromRect(panel.frame), forKey: "desktopCard.frame")
    }
    func windowDidMove(_ notification: Notification) {
        guard let panel, let win = notification.object as? NSWindow, panel === win else { return }
        savePosition()
    }
    func place(recoverSaved: Bool = false) {
        guard let panel, let initial = main?.screen ?? NSScreen.main else { return }
        let saved = preferences.string(forKey: "desktopCard.frame").map(NSRectFromString)
        var frame = panel.frame
        if recoverSaved {
            if let saved, saved.width > 0, saved.height > 0 {
                frame.origin = NSPoint(x: saved.minX, y: saved.maxY - frame.height)
            } else {
                let bounds = initial.visibleFrame
                frame.origin = NSPoint(x: bounds.minX + 26, y: bounds.maxY - frame.height - 26)
                if let main, main.frame.intersects(frame), main.frame.maxX + 20 + frame.width <= bounds.maxX {
                    frame.origin.x = main.frame.maxX + 20
                }
            }
        }
        let display = NSScreen.screens.first { $0.frame.contains(NSPoint(x: frame.midX, y: frame.midY)) } ?? initial
        panel.setFrame(WindowRole.fitted(frame, to: display.visibleFrame), display: false)
    }
    func resetPosition() {
        preferences.removeObject(forKey: "desktopCard.frame")
        if !enabled { setEnabled(true) }
        place(recoverSaved: true)
        savePosition()
    }
    func close() {
        guard let panel else { return }
        savePosition()
        panel.delegate = nil
        panel.orderOut(nil)
        panel.contentView = nil
        panel.close()
        self.panel = nil
    }
}

struct DesktopActions: View {
    @ObservedObject var desktop: DesktopCardController
    @ObservedObject var updates = SoftwareUpdates.shared

    var body: some View {
        Button { desktop.showMain?(nil) } label: { Label("打开主窗口", systemImage: "macwindow") }
        Button { updates.checkNow() } label: {
            Label(updates.versionAvailable.map { "查看新版本 " + $0 + "…" } ?? "检查应用更新…",
                  systemImage: "arrow.down.circle")
        }.disabled(!updates.canCheck)
        Button { desktop.desktopOnly() } label: { Label("仅显示桌面卡片", systemImage: "rectangle.on.rectangle") }
        Divider()
        ForEach(DesktopCardSize.allCases) { size in
            Button { desktop.setSize(size) } label: {
                if size == desktop.size { Label(size.label, systemImage: "checkmark") }
                else { Text(size.label) }
            }
        }
        Divider()
        Button { desktop.setLocked(!desktop.locked) } label: {
            Label(desktop.locked ? "解锁位置" : "锁定位置", systemImage: desktop.locked ? "lock.open" : "lock")
        }
        Button("重置卡片位置") { desktop.resetPosition() }
        if desktop.enabled {
            Button { desktop.setEnabled(false) } label: { Label("移除桌面卡片", systemImage: "xmark.circle") }
        }
        Divider()
        Button("退出会议投稿倒计时") { NSApp.terminate(nil) }
    }
}

struct DesktopControl: View {
    @ObservedObject var desktop: DesktopCardController
    var body: some View {
        Toggle("桌面卡片", isOn: Binding(get: { desktop.enabled }, set: { desktop.setEnabled($0) }))
            .toggleStyle(.checkbox).controlSize(.small)
            .font(.system(size: 12, weight: .medium)).foregroundStyle(Paint.muted)
            .padding(.trailing, 9).frame(height: 26)
            .accessibilityIdentifier("desktop-toggle")
            .help("勾选后在桌面显示倒计时。可在「管理」中调整大小、锁定位置。")
    }
}

struct DesktopSettings: View {
    @ObservedObject var desktop: DesktopCardController
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("桌面卡片").font(.system(size: 15, weight: .semibold))
                Spacer()
                Toggle("显示在桌面", isOn: Binding(get: { desktop.enabled }, set: { desktop.setEnabled($0) }))
                    .toggleStyle(.checkbox).font(.system(size: 12.5))
            }
            if desktop.enabled {
                Picker("卡片大小", selection: Binding(get: { desktop.size }, set: { desktop.setSize($0) })) {
                    ForEach(DesktopCardSize.allCases) { size in Text(size.label).tag(size) }
                }.labelsHidden().pickerStyle(.segmented).accessibilityLabel("卡片大小")
                HStack(spacing: 12) {
                    Toggle("锁定位置", isOn: Binding(get: { desktop.locked }, set: { desktop.setLocked($0) }))
                        .toggleStyle(.checkbox)
                    Spacer(minLength: 0)
                    Button("重置位置") { desktop.resetPosition() }.buttonStyle(.plain).foregroundStyle(Paint.blue)
                    Button("仅显示卡片") { desktop.desktopOnly() }.buttonStyle(ActionStyle(compact: true))
                }.font(.system(size: 12))
            }
            Text(desktop.enabled ? "拖动卡片标题可移动。最小化主窗口后卡片仍显示，退出应用时一起关闭。" : "在桌面上查看最近的投稿日期，其他窗口会盖在卡片上方。")
                .font(.system(size: 12)).foregroundStyle(Paint.muted).fixedSize(horizontal: false, vertical: true)
            Text("桌面效果预览").font(.system(size: 12, weight: .semibold)).foregroundStyle(Paint.ink)
                .padding(.top, 8)
            DesktopCardView(model: desktop.model, desktop: desktop)
                .frame(maxWidth: desktop.size.dimensions.width)
                .frame(height: desktop.size.dimensions.height)
                .shadow(color: .black.opacity(0.09), radius: 6, y: 3)
                .allowsHitTesting(false).accessibilityHidden(true)
                .padding(13)
                .frame(maxWidth: .infinity)
                .background(LinearGradient(colors: [Color(red: 0.85, green: 0.904, blue: 0.982), Color(red: 0.82, green: 0.9, blue: 0.915)], startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        }
    }
}

struct DesktopCardView: View {
    @ObservedObject var model: CountdownModel
    @ObservedObject var updates = SoftwareUpdates.shared
    @ObservedObject var desktop: DesktopCardController

    private var small: Bool { desktop.size == .small }
    private var large: Bool { desktop.size == .large }
    private var entries: [DisplayEntry] {
        let visible = model.entries
        return visible.filter { $0.date != nil } + visible.filter { $0.date == nil }
    }
    private func caption(_ item: DisplayEntry) -> String {
        let segments = [item.badge, item.date.map { ClockZone.string($0, in: model.zone, "M月d日 HH:mm") }]
        return segments.compactMap { $0 }.joined(separator: " · ")
    }

    private var top: some View {
        HStack(spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "calendar.badge.clock").font(.system(size: 14, weight: .semibold)).foregroundStyle(Paint.blue)
                Text("投稿倒计时").font(.system(size: 13, weight: .semibold)).foregroundStyle(Paint.ink)
                Spacer(minLength: 0)
                if !small {
                    Text(model.zoneLabel).font(.system(size: 11)).foregroundStyle(Paint.muted).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 24)
            .overlay {
                if !desktop.locked { DragRegion(card: true).accessibilityHidden(true) }
            }
            if let version = updates.versionAvailable {
                Button { updates.checkNow() } label: {
                    Image(systemName: "arrow.down.circle.fill").font(.system(size: 15)).foregroundStyle(Paint.blue)
                        .frame(width: 19, height: 22).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("有新版本 " + version + "，点击查看")
                .accessibilityLabel("查看新版本 " + version)
                .disabled(!updates.canCheck)
            }
            if desktop.locked && (!small || updates.versionAvailable == nil) { Image(systemName: "lock.fill").font(.system(size: 9)).foregroundStyle(Paint.soft) }
            Menu { DesktopActions(desktop: desktop) } label: {
                Image(systemName: "ellipsis").font(.system(size: 14, weight: .semibold))
                    .frame(width: 22, height: 24).contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .tint(Paint.muted).accessibilityLabel("桌面卡片选项").help("卡片大小、锁定、移除或退出")
        }
    }

    @ViewBuilder private func remaining(_ entry: DisplayEntry, fontSize: CGFloat) -> some View {
        if let date = entry.date {
            let value = Remaining(until: date, now: model.now)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value.number).font(.system(size: fontSize, weight: .semibold, design: .rounded)).monospacedDigit()
                Text(value.unit).font(.system(size: 11, weight: .medium))
                if let minutes = value.additionalMinutes {
                    Text(String(minutes)).font(.system(size: fontSize * 0.8, weight: .semibold, design: .rounded)).monospacedDigit()
                    Text("分").font(.system(size: 11, weight: .medium))
                }
            }
            .foregroundStyle(value.soon ? Paint.orange : Paint.blue)
            .lineLimit(1).minimumScaleFactor(0.82)
            .accessibilityElement(children: .ignore).accessibilityLabel("还剩 " + value.spoken)
        } else {
            Image(systemName: "bookmark.fill").font(.system(size: fontSize * 0.62)).foregroundStyle(Paint.violet)
        }
    }

    private func row(_ item: DisplayEntry) -> some View {
        Button { desktop.showMain?(item.id) } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(item.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        if let round = item.milestone?.round {
                            Text(round).font(.system(size: 10)).foregroundStyle(Paint.muted).lineLimit(1)
                        }
                    }
                    Text(caption(item)).font(.system(size: 11)).monospacedDigit().foregroundStyle(Paint.muted).lineLimit(1)
                }.frame(maxWidth: .infinity, alignment: .leading)
                remaining(item, fontSize: large ? 25 : 23).fixedSize()
            }
            .frame(height: large ? 48 : 42).contentShape(Rectangle())
        }.buttonStyle(.plain).help("在主窗口中查看 " + item.title)
    }

    private func single(_ item: DisplayEntry) -> some View {
        Button { desktop.showMain?(item.id) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                Text(item.badge).font(.system(size: 11.5)).foregroundStyle(Paint.muted)
                Spacer(minLength: 0)
                remaining(item, fontSize: item.date == nil ? 32 : 35)
                if let date = item.date {
                    Text(ClockZone.string(date, in: model.zone, "M月d日 HH:mm"))
                        .font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(Paint.ink)
                    Text(model.zoneLabel).font(.system(size: 10)).foregroundStyle(Paint.muted)
                } else if case .catalog(let pick) = item {
                    Text(pick.info.grade + " · " + pick.info.areaLabel).font(.system(size: 11)).foregroundStyle(Paint.muted).lineLimit(2)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain).help("打开主窗口")
    }

    var body: some View {
        let all = entries
        let visible = Array(all.prefix(desktop.size.count))
        VStack(alignment: .leading, spacing: 0) {
            top.padding(.bottom, small ? 10 : 4)
            if visible.isEmpty {
                Button { desktop.showMain?(nil) } label: {
                    VStack(spacing: 8) {
                        Image(systemName: "calendar.badge.plus").font(.system(size: 24)).foregroundStyle(Paint.blue)
                        Text("暂无投稿日期").font(.system(size: 13, weight: .medium))
                        Text("打开主页添加").font(.system(size: 11)).foregroundStyle(Paint.muted)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
                }.buttonStyle(.plain)
            } else if small {
                single(visible[0])
            } else {
                ForEach(visible) { entry in
                    row(entry)
                    if entry.id != visible.last?.id { Rule() }
                }
                Spacer(minLength: 0)
                if large {
                    HStack {
                        Text("共 " + String(all.count) + " 项")
                        Spacer()
                        Button("查看全部  ›") { desktop.showMain?(nil) }
                            .buttonStyle(.plain).foregroundStyle(Paint.blue)
                    }.font(.system(size: 11.5, weight: .medium)).foregroundStyle(Paint.muted)
                }
            }
        }
        .padding(.horizontal, small ? 15 : 18).padding(.vertical, 13)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(Paint.ink)
        .background(LinearGradient(colors: [Color(red: 0.96, green: 0.978, blue: 1), .white, .white],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.9)))
        .contextMenu { DesktopActions(desktop: desktop) }
        .environment(\.colorScheme, .light)
    }
}
