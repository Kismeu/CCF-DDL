import AppKit
import SwiftUI

struct ManagementView: View {
    @ObservedObject var model: CountdownModel
    @ObservedObject var desktop: DesktopCardController
    @Environment(\.compactWindow) private var compact
    @State private var section = 0
    @State private var subscriptionQuery = ""
    @State private var stoppedOnly = false

    private func binding(_ key: WritableKeyPath<ContentLibrary, Bool>) -> Binding<Bool> {
        Binding(get: { model.library[keyPath: key] },
                set: { value in model.update { $0[keyPath: key] = value } })
    }
    private func visibility(_ item: PersonalItem) -> Binding<Bool> {
        Binding(get: { model.library.items.first(where: { $0.id == item.id })?.visible ?? false },
                set: { value in
            model.update { library in
                if let index = library.items.firstIndex(where: { $0.id == item.id }) {
                    library.items[index].visible = value
                }
            }
        })
    }
    private var myContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("自定义内容").font(.system(size: 15, weight: .semibold))
                Text(String(model.library.items.count)).font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Paint.soft)
                Spacer()
                Button { model.openAdd(.manual) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus").font(.system(size: 11, weight: .semibold))
                        Text("添加")
                    }
                }.buttonStyle(ActionStyle(compact: true))
            }
            if model.library.items.isEmpty {
                Text("添加自己的会议、任务或常驻备注，内容仅保存在这台 Mac 上。")
                    .font(.system(size: 12.5)).foregroundStyle(Paint.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 0) {
                    ForEach(model.library.items) { item in
                        let expired = (item.date ?? .distantFuture) <= model.now
                        HStack(spacing: 9) {
                            Toggle("显示", isOn: visibility(item)).labelsHidden().toggleStyle(.checkbox)
                                .disabled(expired).accessibilityLabel("显示 " + item.title)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title).lineLimit(2).font(.system(size: 13, weight: .medium))
                                if let date = item.date {
                                    let dateLabel = ClockZone.string(date, in: model.zone, "yyyy年M月d日 HH:mm")
                                    Text((expired ? "已过期 · " : "") + dateLabel)
                                        .font(.system(size: 11.5)).foregroundStyle(expired ? Paint.orange : Paint.muted)
                                } else {
                                    Text("常驻备注").font(.system(size: 11.5)).foregroundStyle(Paint.muted)
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            ToolButton(symbol: "pencil", label: "编辑 " + item.title) { model.openEditor(item) }
                            ToolButton(symbol: "trash", label: "删除 " + item.title) { model.pendingDelete = item }
                        }
                        .padding(.vertical, 9)
                        if item.id != model.library.items.last?.id { Rule() }
                    }
                }
            }
        }
    }

    private var pickedVenues: some View {
        let picks = model.picks
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("已选会议与期刊").font(.system(size: 15, weight: .semibold))
                Text(String(picks.count)).font(.system(size: 12, weight: .medium)).foregroundStyle(Paint.soft)
                Spacer()
                Button { model.openAdd() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus").font(.system(size: 11, weight: .semibold))
                        Text("选择投稿")
                    }
                }.buttonStyle(ActionStyle(compact: true))
            }
            if picks.isEmpty {
                Text("在「添加」中检索会议或期刊，选择需要跟踪的投稿日期。")
                    .font(.system(size: 12.5)).foregroundStyle(Paint.muted).fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 0) {
                    ForEach(picks) { row in
                        HStack(spacing: 9) {
                            Image(systemName: row.info.journal ? "books.vertical" : "calendar")
                                .font(.system(size: 14)).foregroundStyle(Paint.blue)
                                .frame(width: 19)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(row.title).font(.system(size: 13, weight: .medium)).lineLimit(2)
                                let date = row.date.map { ClockZone.string($0, in: model.zone, "yyyy/MM/dd HH:mm") }
                                let status = row.expired ? "已截止" : row.badge
                                let values = [status, row.event?.round, date].compactMap { $0 }.joined(separator: " · ")
                                Text(values).font(.system(size: 11.5)).foregroundStyle(row.expired ? Paint.orange : Paint.muted)
                                    .lineLimit(2)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            if row.info.journal {
                                ToolButton(symbol: "calendar.badge.clock", label: "设置个人目标日期") { model.goalEditor = row.saved }
                            }
                            ToolButton(symbol: "trash", label: "从主页移除 " + row.title) { model.removePick(row) }
                        }.padding(.vertical, 9)
                        if row.id != picks.last?.id { Rule() }
                    }
                }
            }
        }
    }
    private func subscribe(_ venue: Venue) -> Binding<Bool> {
        Binding(get: { !model.library.stopped(venue.id) }, set: { include in
            if include { model.resumeTracking(venue) }
            else { model.stopTracking(venue) }
        })
    }

    private var subscription: some View {
        let all = model.eligibleConferences
        let inactive = all.filter { model.library.stopped($0.id) }.count
        let words = subscriptionQuery.split(whereSeparator: { $0.isWhitespace }).map { CatalogSearch.normalized(String($0)) }
        let filtered = all.filter { venue in
            (!stoppedOnly || model.library.stopped(venue.id)) && words.allSatisfy { venue.textIndex.contains($0) }
        }
        return VStack(alignment: .leading, spacing: 13) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("自动订阅").font(.system(size: 15, weight: .semibold))
                    Text("CCF A · " + String(all.count - inactive) + " 个会议 · 每 7 天更新")
                        .font(.system(size: 11.5)).foregroundStyle(Paint.muted).lineLimit(1)
                }
                Spacer()
                Toggle("启用", isOn: binding(\.showFeed))
                    .toggleStyle(.checkbox).font(.system(size: 13))
                    .accessibilityLabel("启用 A 类会议自动订阅")
                    .help("关闭后只保留你单独添加的会议、期刊和自定义内容")
            }
            if model.library.showFeed {
                AreaGrid(selection: Binding(get: { model.library.activeAreas }, set: { model.setSubscriptionAreas($0) }),
                         subscription: true)
                HStack(spacing: compact ? 8 : 14) {
                    Toggle("摘要截止", isOn: binding(\.showAbstracts))
                    Toggle("全文截止", isOn: binding(\.showPapers))
                    Spacer(minLength: 3)
                    if !model.library.hidden.isEmpty {
                        Button("恢复隐藏项") { model.update { $0.hidden.removeAll() } }
                            .buttonStyle(.plain).foregroundStyle(Paint.blue).font(.system(size: 11.5))
                            .help("仅恢复单独移除的截止时间，已退订的会议不会恢复")
                    }
                }.toggleStyle(.checkbox).font(.system(size: 12.5))
                Rule()
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Paint.soft)
                    TextField("搜索 A 类会议", text: $subscriptionQuery)
                        .font(.system(size: 13)).textFieldStyle(.plain)
                        .accessibilityLabel("搜索 A 类会议")
                    if !subscriptionQuery.isEmpty {
                        Button { subscriptionQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(Paint.soft)
                        }.buttonStyle(.plain).help("清除搜索")
                    }
                    Toggle("已删除 " + String(inactive), isOn: $stoppedOnly)
                        .toggleStyle(.checkbox).controlSize(.small).font(.system(size: 12))
                        .help("仅查看已停止跟踪的会议")
                }
                .padding(.horizontal, 9).frame(height: 32)
                .background(Paint.ash.opacity(0.72), in: RoundedRectangle(cornerRadius: 8))
                Text("取消勾选会移除该会议的全部轮次。重新勾选即可恢复。")
                    .font(.system(size: 11.5)).foregroundStyle(Paint.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if filtered.isEmpty {
                    Text(stoppedOnly ? "当前范围内没有已删除的会议。" : "没有匹配的会议，请调整方向或关键词。")
                        .font(.system(size: 12.5)).foregroundStyle(Paint.muted)
                        .frame(maxWidth: .infinity).padding(.vertical, 18)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(filtered) { venue in
                            let stopped = model.library.stopped(venue.id)
                            let next = stopped ? nil : venue.milestones.first { $0.date > model.now && model.library.shows($0) }
                            Toggle(isOn: subscribe(venue)) {
                                HStack(spacing: 5) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(venue.info.title).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                                        Text(venue.info.areaLabel).font(.system(size: 11)).foregroundStyle(Paint.muted).lineLimit(1)
                                    }
                                    Spacer(minLength: 0)
                                    if stopped {
                                        Text("已停止更新").font(.system(size: 11.5)).foregroundStyle(Paint.muted)
                                    } else if let next {
                                        Text(ClockZone.string(next.date, in: model.zone, compact ? "M/d HH:mm" : "M月d日 HH:mm"))
                                            .font(.system(size: 11.5)).monospacedDigit().foregroundStyle(Paint.muted)
                                    } else {
                                        Text(venue.milestones.contains { $0.date > model.now } ? "已隐藏" : "待公布")
                                            .font(.system(size: 11.5)).foregroundStyle(Paint.muted)
                                    }
                                }.contentShape(Rectangle())
                            }
                            .toggleStyle(.checkbox).frame(height: 50)
                            .help(venue.info.full).accessibilityLabel("订阅 " + venue.info.title)
                            .accessibilityIdentifier("subscription-" + venue.id)
                            if venue.id != filtered.last?.id { Rule() }
                        }
                    }
                }
            } else {
                Text("自动订阅已关闭。主页只显示你单独添加的会议、期刊和自定义内容。")
                    .font(.system(size: 12.5)).foregroundStyle(Paint.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                WindowHeading(title: "管理内容", size: 22)
                Button("完成") { model.toggleManagement() }.buttonStyle(ActionStyle(primary: true))
                    .keyboardShortcut(.cancelAction)
            }.padding(.horizontal, compact ? 13 : 22).padding(.top, 7).padding(.bottom, 14)
            Picker("管理分区", selection: $section) {
                Text("A 类会议").tag(0)
                Text("我的内容").tag(1)
                Text("桌面卡片").tag(2)
                Text("应用").tag(3)
            }.pickerStyle(.segmented).labelsHidden()
                .padding(.horizontal, 14).padding(.bottom, 12)
            Rule()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch section {
                    case 1:
                        pickedVenues
                        Rule()
                        myContent
                    case 2: DesktopSettings(desktop: desktop)
                    case 3: ApplicationSettings()
                    default: subscription
                    }
                }.padding(.horizontal, compact ? 13 : 22).padding(.vertical, 16)
            }.id(section)
            Rule()
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle").foregroundStyle(Paint.teal)
                Text("修改自动保存")
                Spacer()
                Text(model.zoneLabel)
            }.font(.system(size: 11.5)).foregroundStyle(Paint.muted)
                .padding(.horizontal, compact ? 13 : 22).frame(height: 40)
        }
    }
}

struct EditorView: View {
    @ObservedObject var model: CountdownModel
    @State private var draft: ItemDraft
    init(model: CountdownModel, draft: ItemDraft) {
        self.model = model
        _draft = State(initialValue: draft)
    }
    var body: some View {
        EditorForm(model: model, draft: $draft, embedded: false)
            .frame(width: 390)
    }
}

struct EditorForm: View {
    @ObservedObject var model: CountdownModel
    @Binding var draft: ItemDraft
    let embedded: Bool
    @State private var warning: String?
    @FocusState private var focusTitle: Bool

    private func save() {
        do { try model.save(draft) }
        catch { warning = error.localizedDescription }
    }

    private var zone: Binding<String> {
        Binding(get: { draft.zoneID }, set: { newZone in
            let old = ClockZone.resolve(draft.zoneID)
            if let changed = ClockZone.keepingWallTime(draft.date, from: old, to: ClockZone.resolve(newZone)) {
                draft.zoneID = newZone
                draft.date = changed
                warning = nil
            } else {
                warning = "这个时刻在所选时区不存在，请先调整时间。"
            }
        })
    }

    private func caption(_ title: String) -> some View {
        Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Paint.ink)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !embedded {
                Text(draft.isEditing ? "编辑内容" : "添加内容")
                    .font(.system(size: 21, weight: .bold)).foregroundStyle(Paint.ink)
            }
            VStack(alignment: .leading, spacing: 7) {
                caption("标题")
                TextField("例如，论文初稿或组会汇报", text: $draft.title)
                    .focused($focusTitle).textFieldStyle(.roundedBorder).controlSize(.large)
                    .accessibilityLabel("标题").onSubmit { save() }
            }
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    caption("设置截止时间")
                    Spacer()
                    Toggle("设置截止时间", isOn: $draft.hasDeadline)
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                        .accessibilityLabel("设置截止时间")
                }
                if draft.hasDeadline {
                    HStack(spacing: 6) {
                        DatePicker("截止时间", selection: $draft.date, displayedComponents: [.date, .hourAndMinute])
                            .labelsHidden().datePickerStyle(.field)
                            .environment(\.timeZone, ClockZone.resolve(draft.zoneID))
                            .environment(\.locale, Locale(identifier: "zh_CN"))
                            .accessibilityLabel("截止日期和时间")
                        Spacer(minLength: 3)
                        ZoneMenu(zoneID: zone, compact: true)
                    }
                    if ClockZone.resolve(draft.zoneID) != model.zone {
                        Text("换算为" + model.zoneLabel + " " + ClockZone.string(draft.date, in: model.zone, "yyyy年M月d日 HH:mm"))
                            .font(.system(size: 11.5)).foregroundStyle(Paint.muted)
                    }
                } else {
                    Text("作为常驻备注显示在列表顶部。").font(.system(size: 12)).foregroundStyle(Paint.muted)
                }
            }
            VStack(alignment: .leading, spacing: 7) {
                caption("备注（选填）")
                TextField("补充说明或需要记住的事", text: $draft.note, axis: .vertical)
                    .lineLimit(2...4).textFieldStyle(.roundedBorder).controlSize(.large)
                    .accessibilityLabel("备注")
            }
            VStack(alignment: .leading, spacing: 7) {
                caption("网页链接（选填）")
                TextField("https://", text: $draft.link)
                    .textFieldStyle(.roundedBorder).controlSize(.large)
                    .accessibilityLabel("网页链接").onSubmit { save() }
            }
            if let warning {
                Text(warning).foregroundStyle(Paint.orange).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            }
            if embedded { Spacer(minLength: 0) }
            HStack(spacing: 9) {
                if draft.isEditing {
                    Toggle("在主页显示", isOn: $draft.visible).toggleStyle(.checkbox)
                        .font(.system(size: 12.5))
                }
                Spacer()
                Button("取消") { if embedded { model.finishAdding() } else { model.editor = nil } }
                    .keyboardShortcut(.cancelAction).buttonStyle(ActionStyle())
                Button(draft.isEditing ? "保存" : "添加", action: save)
                    .keyboardShortcut(.defaultAction).buttonStyle(ActionStyle(primary: true))
                    .disabled(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }.padding(.top, 3)
        }
        .padding(23)
        .background(Color.white)
        .tint(Paint.blue).preferredColorScheme(.light).environment(\.colorScheme, .light)
        .onAppear { focusTitle = true }
    }
}

struct JournalGoalView: View {
    @ObservedObject var model: CountdownModel
    let pick: CatalogPick
    @State private var date: Date
    @State private var zoneID: String
    @State private var issue: String?

    init(model: CountdownModel, pick: CatalogPick) {
        self.model = model
        self.pick = pick
        let zone = pick.goalZone ?? model.zoneID
        _zoneID = State(initialValue: zone)
        let cal = ClockZone.calendar(ClockZone.resolve(zone))
        let next = cal.date(byAdding: .month, value: 1, to: model.now) ?? model.now.addingTimeInterval(30 * 86400)
        let defaultDate = cal.date(bySettingHour: 23, minute: 59, second: 0, of: next) ?? next
        _date = State(initialValue: pick.goal.flatMap { $0 > model.now ? $0 : nil } ?? defaultDate)
    }

    private func commit(_ value: Date?) {
        do { try model.setGoal(for: pick, date: value, zoneID: zoneID) }
        catch FormIssue.pastDate { issue = "请选择未来的目标日期。" }
        catch { issue = error.localizedDescription }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("个人投稿目标").font(.system(size: 20, weight: .bold))
            VStack(alignment: .leading, spacing: 6) {
                Text(pick.info.title).font(.system(size: 15, weight: .semibold)).lineLimit(2)
                if pick.info.full != pick.info.title {
                    Text(pick.info.full).font(.system(size: 12)).foregroundStyle(Paint.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Text("自行设定计划投稿的时间，主页会标为「个人目标」。")
                .font(.system(size: 12.5)).foregroundStyle(Paint.muted).fixedSize(horizontal: false, vertical: true)
            HStack {
                DatePicker("目标时间", selection: $date, displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden().datePickerStyle(.field)
                    .environment(\.timeZone, ClockZone.resolve(zoneID))
                    .environment(\.locale, Locale(identifier: "zh_CN"))
                Spacer()
                ZoneMenu(zoneID: Binding(get: { zoneID }, set: { next in
                    if let fixed = ClockZone.keepingWallTime(date, from: ClockZone.resolve(zoneID), to: ClockZone.resolve(next)) {
                        zoneID = next; date = fixed; issue = nil
                    } else { issue = "这个时刻在所选时区不存在，请先调整时间。" }
                }), compact: true)
            }
            if let issue {
                Text(issue).font(.system(size: 12)).foregroundStyle(Paint.orange)
            }
            HStack {
                if pick.goal != nil {
                    Button("清除目标") { commit(nil) }.buttonStyle(.plain).foregroundStyle(Paint.orange)
                }
                Spacer()
                Button("取消") { model.goalEditor = nil }.buttonStyle(ActionStyle()).keyboardShortcut(.cancelAction)
                Button("保存") { commit(date) }.buttonStyle(ActionStyle(primary: true)).keyboardShortcut(.defaultAction)
            }.padding(.top, 5)
        }
        .padding(23).frame(width: 395).background(Color.white).foregroundStyle(Paint.ink)
        .tint(Paint.blue).preferredColorScheme(.light).environment(\.colorScheme, .light)
    }
}
