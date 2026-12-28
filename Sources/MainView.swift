import AppKit
import SwiftUI

struct CountdownView: View {
    @ObservedObject var model: CountdownModel

    var body: some View {
        VStack(spacing: 0) {
            if let issue = model.storageIssue {
                StatusLine(text: issue, warning: true)
            }
            if model.managing { ManagementView(model: model) }
            else { Dashboard(model: model) }
        }
        .frame(minWidth: 388, maxWidth: .infinity, minHeight: 355, maxHeight: .infinity)
        .background(Color.white.ignoresSafeArea())
        .foregroundStyle(Paint.ink)
        .tint(Paint.blue)
        .preferredColorScheme(.light)
        .environment(\.colorScheme, .light)
        .sheet(item: $model.adding) { session in
            AddView(model: model, session: session)
        }
        .sheet(item: $model.goalEditor) { pick in
            JournalGoalView(model: model, pick: pick)
        }
        .sheet(item: $model.editor) { draft in
            EditorView(model: model, draft: draft)
        }
        .alert("删除这条内容？", isPresented: Binding(
            get: { model.pendingDelete != nil },
            set: { if !$0 { model.pendingDelete = nil } }
        ), presenting: model.pendingDelete) { item in
            Button("取消", role: .cancel) { model.pendingDelete = nil }
            Button("删除", role: .destructive) { model.delete(item) }
        } message: { item in
            Text("“" + String(item.title.prefix(60)) + "” 将从这台 Mac 上删除。")
        }
    }
}

struct StatusLine: View {
    let text: String
    var warning = false
    var close: (() -> Void)? = nil
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: warning ? "exclamationmark.triangle" : "info.circle")
            Text(text).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let close {
                ToolButton(symbol: "xmark", label: "关闭提示", tint: Paint.muted, size: 10, action: close)
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(warning ? Paint.orange : Paint.blue)
        .padding(.horizontal, 20).padding(.vertical, close == nil ? 8 : 3)
        .background((warning ? Paint.orange : Paint.blue).opacity(0.06))
    }
}

struct Dashboard: View {
    @ObservedObject var model: CountdownModel
    @State private var hoveringManage = false
    private let inset: CGFloat = 22
    private var header: some View {
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                Text("投稿倒计时")
                    .font(.system(size: 24, weight: .bold)).foregroundStyle(Paint.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button { model.toggleManagement() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "slider.horizontal.3").font(.system(size: 13, weight: .medium))
                        Text("管理").font(.system(size: 13, weight: .medium))
                    }
                    .foregroundStyle(hoveringManage ? Paint.blue : Paint.muted)
                    .padding(.horizontal, 3).frame(height: 31).contentShape(Rectangle())
                }
                .buttonStyle(.plain).onHover { hoveringManage = $0 }
                .help("管理内容与订阅  ⌘,").accessibilityLabel("管理内容与订阅")
                Button { model.openAdd() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus").font(.system(size: 12, weight: .semibold))
                        Text("添加")
                    }
                }.buttonStyle(ActionStyle(primary: true)).help("检索会议、期刊或添加自定义内容  ⌘N")
            }
            HStack(spacing: 8) {
                HStack(spacing: 1) {
                    ForEach([3, 6, 0], id: \.self) { months in
                        let selected = model.months == months
                        Button { model.months = months; model.notice = nil } label: {
                            Text(months == 3 ? "未来三个月" : months == 6 ? "未来半年" : "全部")
                                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                .lineLimit(1)
                                .foregroundStyle(selected ? Paint.ink : Paint.muted)
                                .padding(.horizontal, 10).frame(height: 25)
                                .background {
                                    if selected {
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .fill(.white)
                                            .shadow(color: .black.opacity(0.09), radius: 1.5, y: 0.5)
                                    }
                                }
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }.padding(3).background(Paint.ash, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                Spacer(minLength: 1)
                ZoneMenu(zoneID: $model.zoneID)
            }
        }
        .padding(.horizontal, inset).padding(.top, 7).padding(.bottom, 15)
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Rule()
            if let issue = model.feedIssue { StatusLine(text: issue, warning: true) }
            HStack(spacing: 7) {
                if model.library.needsCalendar {
                    Link(destination: CatalogIndex.home) {
                        HStack(spacing: 4) {
                            Text("CCFDDL 会议日历").font(.system(size: 11.5, weight: .medium))
                            Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .semibold))
                        }.foregroundStyle(Paint.muted)
                    }
                    .help("打开会议数据源 CCFDDL。投稿时间请以会议官网为准。")
                    Spacer(minLength: 4)
                    Text(model.updatedLabel).font(.system(size: 11)).foregroundStyle(Paint.muted)
                        .lineLimit(1).help("运行时每天更新一次会议日期。剩余天数向上取整，不足一天显示小时和分钟。")
                    if model.loading {
                        ProgressView().controlSize(.small).frame(width: 27, height: 27)
                    } else {
                        ToolButton(symbol: "arrow.clockwise", label: "更新会议日期  ⌘R", size: 12) { model.refresh() }
                    }
                } else {
                    Image(systemName: "tray").font(.system(size: 12))
                    Text("仅显示我的内容").font(.system(size: 12))
                    Spacer()
                    Button("管理订阅") { model.toggleManagement() }.buttonStyle(.plain).foregroundStyle(Paint.blue)
                }
            }
            .foregroundStyle(Paint.muted).frame(height: 43)
            .padding(.leading, inset).padding(.trailing, 17)
        }
    }

    var body: some View {
        let entries = model.entries
        VStack(spacing: 0) {
            header
            Rule().padding(.horizontal, inset)
            if let notice = model.notice {
                StatusLine(text: notice) { model.notice = nil }
            }
            if entries.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "calendar.badge.plus").font(.system(size: 32, weight: .light))
                        .foregroundStyle(Paint.blue)
                    Text(model.loading ? "正在更新会议日期" : "当前范围内没有待办内容")
                        .font(.system(size: 16, weight: .semibold))
                    if !model.loading {
                        Text("点「添加」选择会议、期刊或自定义内容，也可以在「管理」中恢复隐藏项。")
                            .multilineTextAlignment(.center).frame(maxWidth: 258)
                            .font(.system(size: 13)).foregroundStyle(Paint.muted)
                        Button("添加内容") { model.openAdd() }
                            .buttonStyle(ActionStyle(primary: true)).padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(entries) { item in
                                VStack(spacing: 0) {
                                    DeadlineRow(item: item, model: model)
                                    if item.id != entries.last?.id { Rule().padding(.leading, 61) }
                                }.id(item.id)
                            }
                        }.padding(.horizontal, inset)
                    }
                    .onChange(of: model.revealEntryID, initial: true) { _, id in
                        guard let id else { return }
                        DispatchQueue.main.async {
                            reader.scrollTo(id, anchor: .center)
                            model.revealEntryID = nil
                        }
                    }
                    .onChange(of: model.months) { _, _ in
                        if let first = entries.first { reader.scrollTo(first.id, anchor: .top) }
                    }
                }
            }
            footer
        }
    }
}

struct DeadlineRow: View {
    let item: DisplayEntry
    @ObservedObject var model: CountdownModel
    @State private var hoverTitle = false

    private var displayHint: String {
        var parts = [item.title, item.badge]
        if let date = item.date {
            parts.append(ClockZone.string(date, in: model.zone, "yyyy年M月d日 EEEE HH:mm:ss") + "（" + model.zoneLabel + "）")
        }
        if !item.subtitle.isEmpty { parts.append(item.subtitle) }
        if case let .subscribed(event) = item { parts.append("原始时区 " + event.originalZone); parts.append("点击可在应用内查看投稿节点") }
        if case let .catalog(pick) = item {
            parts.append(pick.info.full)
            if let event = pick.event { parts.append("原始时区 " + event.originalZone) }
            if pick.info.journal { parts.append("点击可设置个人投稿目标") }
        }
        if opensWeb { parts.append("点击标题打开网页") }
        return parts.joined(separator: "\n")
    }

    private var opensWeb: Bool {
        if case .personal = item { return item.url != nil }
        return false
    }
    private var noDateSymbol: String {
        if case let .catalog(pick) = item { return pick.info.journal ? "books.vertical" : "calendar.badge.clock" }
        return "note.text"
    }
    @ViewBuilder private var dateTile: some View {
        if let date = item.date {
            VStack(spacing: 1) {
                Text(ClockZone.string(date, in: model.zone, "M月"))
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(Paint.muted)
                Text(ClockZone.string(date, in: model.zone, "dd"))
                    .font(.system(size: 21, weight: .semibold, design: .rounded))
                    .monospacedDigit().foregroundStyle(Paint.ink)
            }
            .frame(width: 48, height: 51)
            .background(Paint.ash, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .accessibilityHidden(true)
        } else {
            Image(systemName: noDateSymbol)
                .font(.system(size: 21, weight: .medium)).foregroundStyle(Paint.violet)
                .frame(width: 48, height: 51)
                .background(Paint.violet.opacity(0.075), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(item.title).font(.system(size: 16.5, weight: .semibold))
                    .lineLimit(2).multilineTextAlignment(.leading)
                    .foregroundStyle(hoverTitle ? Paint.blue : Paint.ink)
                if opensWeb {
                    Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(hoverTitle ? Paint.blue : Paint.soft)
                } else if hoverTitle {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Paint.blue)
                }
            }
            if let date = item.date {
                HStack(spacing: 7) {
                    StageBadge(item: item)
                    let showYear = !item.title.contains(ClockZone.string(date, in: model.zone, "yyyy")) &&
                        ClockZone.calendar(model.zone).component(.year, from: date) != ClockZone.calendar(model.zone).component(.year, from: model.now)
                    Text(ClockZone.string(date, in: model.zone, showYear ? "yyyy年 EEE HH:mm" : "EEE HH:mm"))
                        .font(.system(size: 12)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.86).foregroundStyle(Paint.muted)
                }
            }
            if case let .catalog(pick) = item, item.date == nil {
                HStack(spacing: 6) {
                    StageBadge(item: item)
                    Text(pick.subtitle).font(.system(size: 11.5)).foregroundStyle(Paint.muted).lineLimit(2)
                }
            } else if !item.subtitle.isEmpty {
                Text(item.subtitle).font(.system(size: 12.5))
                    .lineLimit(item.date == nil ? 4 : 3).multilineTextAlignment(.leading)
                    .foregroundStyle(Paint.muted).fixedSize(horizontal: false, vertical: true)
            } else if item.date == nil {
                StageBadge(item: item)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var actions: some View {
        if case let .personal(personal) = item {
            Button { model.openEditor(personal) } label: { Label("编辑内容…", systemImage: "pencil") }
        }
        if case let .catalog(pick) = item, pick.info.journal {
            Button { model.goalEditor = pick.saved } label: { Label("设置个人投稿目标…", systemImage: "calendar.badge.clock") }
        }
        if let link = item.url {
            Button { NSWorkspace.shared.open(link) } label: { Label("打开网页", systemImage: "arrow.up.right.square") }
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(link.absoluteString, forType: .string)
            } label: { Label("复制链接", systemImage: "doc.on.doc") }
        }
        Divider()
        if case let .personal(personal) = item {
            Button { model.hide(item) } label: { Label("隐藏此条", systemImage: "eye.slash") }
            Button(role: .destructive) { model.pendingDelete = personal } label: { Label("删除…", systemImage: "trash") }
        } else {
            Button(role: .destructive) { model.hide(item) } label: { Label("从主页移除", systemImage: "trash") }
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            dateTile.padding(.trailing, 13)
            Button {
                if case let .catalog(pick) = item {
                    if pick.info.journal { model.goalEditor = pick.saved }
                    else {
                        model.browseVenue(pick.info.id, fallback: pick.info.title)
                    }
                } else if case let .subscribed(event) = item {
                    model.browseVenue(event.seriesID, fallback: event.conference)
                } else if let url = item.url { NSWorkspace.shared.open(url) }
                else if case let .personal(personal) = item { model.openEditor(personal) }
            } label: {
                details.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hoverTitle = $0 }
            .help(displayHint)
            .accessibilityLabel(displayHint)
            if let date = item.date {
                let remaining = Remaining(until: date, now: model.now)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(remaining.number)
                        .font(.system(size: remaining.additionalMinutes == nil && remaining.number.count <= 4 ? 30 : 23, weight: .semibold, design: .rounded)).monospacedDigit()
                    Text(remaining.unit).font(.system(size: 12, weight: .medium))
                    if let minutes = remaining.additionalMinutes {
                        Text(String(minutes)).font(.system(size: 23, weight: .semibold, design: .rounded)).monospacedDigit()
                        Text("分").font(.system(size: 12, weight: .medium))
                    }
                }
                .fixedSize().foregroundStyle(remaining.soon ? Paint.orange : Paint.blue)
                .padding(.leading, 9)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("还剩 " + remaining.spoken)
                .help("剩余 " + remaining.spoken + (remaining.unit == "天" ? "（天数向上取整）" : "") + "\n" + displayHint)
            }
            if case let .catalog(pick) = item, pick.info.journal && item.date == nil {
                Button("设目标") { model.goalEditor = pick.saved }
                    .buttonStyle(ActionStyle(compact: true)).help("设置个人投稿目标日期")
            }
            Menu { actions } label: {
                Image(systemName: "ellipsis").font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Paint.soft).frame(width: 24, height: 28)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .padding(.leading, 8).padding(.trailing, -4)
            .help("更多操作").accessibilityLabel(item.title + " 的更多操作")
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle()).contextMenu { actions }
    }
}
