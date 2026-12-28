import AppKit
import SwiftUI

struct AddView: View {
    @ObservedObject var model: CountdownModel
    @ObservedObject var session: AddSession
    @FocusState private var searching: Bool

    private var conference: Bool { session.filter.tab == .conference }
    private var header: some View {
        VStack(spacing: 15) {
            HStack {
                Text("添加到主页").font(.system(size: 21, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if session.filter.tab != .manual {
                    Button("完成") { model.finishAdding() }
                        .buttonStyle(ActionStyle(primary: true))
                        .keyboardShortcut(.cancelAction)
                        .help("返回主页，选择已自动保存")
                }
            }.frame(height: 31)
            HStack(spacing: 2) {
                ForEach(AddTab.allCases) { tab in
                    let active = tab == session.filter.tab
                    Button { session.setTab(tab) } label: {
                        HStack(spacing: 6) {
                            Image(systemName: tab == .conference ? "calendar" : tab == .journal ? "books.vertical" : "square.and.pencil")
                                .font(.system(size: 13, weight: .medium))
                            Text(tab.rawValue).font(.system(size: 13, weight: active ? .semibold : .medium))
                        }
                        .foregroundStyle(active ? Paint.blue : Paint.muted)
                        .frame(maxWidth: .infinity).frame(height: 30)
                        .background {
                            if active { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white)
                                .shadow(color: .black.opacity(0.09), radius: 1.5, y: 0.5) }
                        }.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel(tab.rawValue)
                    .accessibilityIdentifier("tab-" + tab.rawValue)
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }.padding(3).background(Paint.ash, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private var queryField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .medium)).foregroundStyle(Paint.soft)
            TextField(conference ? "搜索会议简称、全称、年份或关键词" : "搜索期刊简称、全称或关键词", text: $session.filter.query)
                .textFieldStyle(.plain).font(.system(size: 14))
                .focused($searching)
                .accessibilityLabel(conference ? "搜索会议" : "搜索期刊")
                .accessibilityIdentifier("venue-search")
                .onSubmit { searching = true }
            if !session.filter.query.isEmpty {
                Button { session.filter.query = ""; searching = true } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Paint.soft).font(.system(size: 14))
                }.buttonStyle(.plain).help("清除关键词").accessibilityLabel("清除关键词")
            }
        }
        .padding(.horizontal, 11).frame(height: 36)
        .background(.white, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(searching ? Paint.blue.opacity(0.7) : Paint.line, lineWidth: searching ? 1.4 : 1))
    }

    private var filters: some View {
        HStack(spacing: 9) {
            FilterMenu(title: session.filter.rank.isEmpty ? "全部等级" : session.filter.rank == "N" ? "未分级" : "CCF " + session.filter.rank,
                       highlighted: !session.filter.rank.isEmpty) {
                menuOption("全部等级", selected: session.filter.rank.isEmpty) { session.filter.rank = "" }
                ForEach(conference ? ["A","B","C","N"] : ["A","B","C"], id: \.self) { grade in
                    menuOption(grade == "N" ? "未分级" : "CCF " + grade, selected: grade == session.filter.rank) { session.filter.rank = grade }
                }
            }
            FilterMenu(title: session.filter.area.isEmpty ? "全部方向" : Area.display(session.filter.area),
                       highlighted: !session.filter.area.isEmpty) {
                menuOption("全部方向", selected: session.filter.area.isEmpty) { session.filter.area = "" }
                ForEach(Area.ordered, id: \.self) { area in
                    menuOption((Area.names[area] ?? area) + "（" + area + "）", selected: session.filter.area == area) { session.filter.area = area }
                }
            }
            FilterMenu(title: session.filter.scope.rawValue, highlighted: session.filter.scope != .any) {
                let choices: [CatalogScope] = conference ? CatalogScope.allCases : [.any, .saved, .available]
                ForEach(choices) { state in
                    menuOption(state.rawValue, selected: session.filter.scope == state) { session.filter.scope = state }
                }
            }
            if session.filter.isFiltered {
                Button("重置") { session.reset(); searching = true }
                    .font(.system(size: 12)).buttonStyle(.plain).foregroundStyle(Paint.blue)
                    .help("清除关键词及筛选条件")
            }
            Spacer(minLength: 0)
        }.frame(height: 27)
    }

    private func menuOption(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if selected { Label(title, systemImage: "checkmark") }
            else { Text(title) }
        }
    }

    private var browser: some View {
        let selection = model.selectedIDs
        let rows = session.filter.results(model.catalog, now: model.now, selected: selection)
        return VStack(spacing: 0) {
            VStack(spacing: 10) {
                queryField
                filters
            }.padding(.horizontal, 22).padding(.top, 14).padding(.bottom, 11)
            Rule()
            if let issue = model.storageIssue { StatusLine(text: issue, warning: true) }
            if let issue = model.feedIssue, conference { StatusLine(text: issue, warning: true) }
            if rows.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "magnifyingglass").font(.system(size: 29, weight: .light)).foregroundStyle(Paint.soft)
                    Text(conference ? "没有符合条件的会议" : "没有符合条件的期刊").font(.system(size: 15, weight: .semibold))
                    Text("试试其他简称，或放宽筛选条件。").font(.system(size: 12.5)).foregroundStyle(Paint.muted)
                    Button("清除筛选") { session.reset(); searching = true }.buttonStyle(ActionStyle())
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(rows) { row in
                            CatalogRow(result: row, model: model, session: session, selection: selection)
                            if row.id != rows.last?.id { Rule() }
                        }
                    }.padding(.horizontal, 22)
                }
                .id(session.filter)
            }
            Rule()
            HStack(spacing: 6) {
                if let message = session.message {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Paint.teal)
                    Text(message).lineLimit(1).truncationMode(.middle).foregroundStyle(Paint.teal)
                } else {
                    Text(String(rows.count) + (conference ? " 个会议" : " 种期刊")).fontWeight(.medium)
                    Text("·")
                    Text(conference ? model.zoneLabel + "  ·  按最近截止时间排序" : "无统一截止日期，可在主页设置个人目标")
                        .lineLimit(1).minimumScaleFactor(0.9)
                }
                Spacer(minLength: 4)
                if conference {
                    if model.loading { ProgressView().controlSize(.small).frame(width: 25, height: 25) }
                    else {
                        Button { model.refresh() } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.clockwise").font(.system(size: 11.5, weight: .medium))
                                Text("更新会议")
                            }.foregroundStyle(Paint.blue)
                        }
                        .buttonStyle(.plain)
                        .help("从 CCFDDL 更新会议截止日期，检索在本机完成")
                    }
                } else {
                    Text("CCF 第七版").foregroundStyle(Paint.muted)
                }
            }
            .font(.system(size: 11.5)).foregroundStyle(Paint.muted)
            .frame(height: 42).padding(.horizontal, 22)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, 22).padding(.top, 18)
            if session.filter.tab == .manual {
                EditorForm(model: model, draft: $session.draft, embedded: true)
            } else { browser }
        }
        .frame(width: 554, height: 574, alignment: .top)
        .background(Color.white).foregroundStyle(Paint.ink)
        .tint(Paint.blue).preferredColorScheme(.light).environment(\.colorScheme, .light)
        .onAppear { searching = session.filter.tab != .manual }
        .onChange(of: session.filter.tab) { _, tab in
            searching = tab != .manual
            if tab == .conference { model.refreshBrowsingData() }
        }
        .onChange(of: session.focusRequest) { _, _ in
            searching = true
            DispatchQueue.main.async {
                if let field = NSApp.keyWindow?.firstResponder as? NSTextView { field.selectAll(nil) }
            }
        }
        .onChange(of: session.filter) { _, _ in session.message = nil }
    }
}

private struct FilterMenu<Content: View>: View {
    let title: String
    let highlighted: Bool
    @ViewBuilder var content: () -> Content
    var body: some View {
        Menu(content: content) {
            Text(title).font(.system(size: 12, weight: .medium)).lineLimit(1)
        }
        .menuStyle(.borderlessButton).menuIndicator(.visible)
        .tint(highlighted ? Paint.blue : Paint.ink)
        .fixedSize().padding(.leading, 9).padding(.trailing, 6).frame(height: 27)
        .background(highlighted ? Paint.blue.opacity(0.09) : Paint.ash, in: RoundedRectangle(cornerRadius: 7))
        .accessibilityLabel(title)
    }
}

struct CatalogRow: View {
    let result: CatalogResult
    @ObservedObject var model: CountdownModel
    @ObservedObject var session: AddSession
    let selection: Set<String>

    private var info: VenueInfo { result.venue.info }
    private var expanded: Bool { session.expanded.contains(result.id) }
    private var title: String {
        if let first = result.dates.first, result.dates.allSatisfy({ $0.editionYear == first.editionYear }) {
            return first.conference
        }
        return info.title
    }
    private var fullTitle: String { info.full == info.title ? info.areaLabel : info.full }

    private func action(_ event: ConferenceDeadline? = nil) -> some View {
        let choice = CatalogSelection(venue: result.venue, event: event)
        return SelectionButton(choice: choice, active: selection.contains(choice.id)) {
            if selection.contains(choice.id) { _ = model.remove(choice) }
            else { _ = model.add(choice) }
        }
    }

    private func dateRow(_ event: ConferenceDeadline) -> some View {
        HStack(spacing: 8) {
            StageBadge(item: .subscribed(event))
            Text(ClockZone.string(event.date, in: model.zone, "yyyy/MM/dd  HH:mm"))
                .font(.system(size: 12.5, weight: .medium)).monospacedDigit().foregroundStyle(Paint.ink)
                .fixedSize()
            if let round = event.round {
                Text(round).font(.system(size: 11.5)).foregroundStyle(Paint.muted).lineLimit(1).help(event.note)
            }
            if let initial = event.priorAbstract, initial <= model.now {
                Text("摘要已截止").font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Paint.orange).help("请确认是否需要事先提交摘要。")
            }
            if event.conference != title, let year = event.editionYear {
                Text(String(year) + " 届").font(.system(size: 11)).foregroundStyle(Paint.muted)
            }
            Spacer(minLength: 1)
            action(event)
        }
        .frame(minHeight: 26)
        .help(event.conference + " · " + event.shortStage + "\n" +
                ClockZone.string(event.date, in: model.zone, "yyyy年M月d日 EEEE HH:mm:ss") + "（" + model.zoneLabel + "）" +
                "\n原始时区 " + event.originalZone + (event.note.isEmpty ? "" : "\n" + event.note))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        Text(title).font(.system(size: 15.5, weight: .semibold)).lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true).layoutPriority(1)
                        Text(info.grade).font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(info.rank == "A" ? Paint.blue : Paint.muted)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(info.rank == "A" ? Paint.blue.opacity(0.08) : Paint.ash, in: RoundedRectangle(cornerRadius: 5))
                            .fixedSize()
                        if info.title != info.full {
                            Text(info.areaLabel).font(.system(size: 11.5)).foregroundStyle(Paint.muted).lineLimit(1)
                        }
                    }
                    Text(fullTitle)
                        .font(.system(size: 12)).foregroundStyle(Paint.muted)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true).help(info.full)
                    if result.dates.isEmpty && !info.journal {
                        Text(result.venue.milestones.isEmpty ? "暂未收录投稿日期，可先关注" : "暂无新投稿日期，关注后自动跟进").font(.system(size: 11.5)).foregroundStyle(Paint.muted)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                if result.dates.isEmpty { action() }
                else if result.dates.count > 2 {
                    Button {
                        if expanded { session.expanded.remove(result.id) }
                        else { session.expanded.insert(result.id) }
                    } label: {
                        HStack(spacing: 4) {
                            Text(expanded ? "收起" : "全部 " + String(result.dates.count) + " 项")
                            Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.system(size: 9, weight: .semibold))
                        }.foregroundStyle(Paint.blue).font(.system(size: 11.5, weight: .medium))
                        .padding(.vertical, 5).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    .accessibilityLabel((expanded ? "收起 " : "展开 ") + title + " 的截止日期")
                }
            }
            let count = expanded ? result.dates.count : min(result.dates.count, 2)
            ForEach(result.dates.prefix(count)) { event in dateRow(event) }
        }.padding(.vertical, 14)
    }
}

private struct SelectionButton: View {
    let choice: CatalogSelection
    let active: Bool
    let perform: () -> Void
    @State private var hover = false
    private var follow: Bool { !choice.venue.info.journal && choice.event == nil }
    private var color: Color { active ? (hover ? Color(nsColor: .systemRed) : Paint.teal) : Paint.blue }
    private var verb: String { active ? (hover ? "移除" : "已添加") : (follow ? "关注" : "添加") }
    var body: some View {
        Button {
            perform()
            hover = false
        } label: {
            HStack(spacing: 4) {
                Image(systemName: active ? (hover ? "minus" : "checkmark") : "plus")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(verb).font(.system(size: 12, weight: .medium))
            }.foregroundStyle(color)
            .frame(width: 74, height: 27)
            .background(color.opacity(hover ? 0.14 : 0.085), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }
        .accessibilityLabel((active ? "从主页移除 " : "添加到主页 ") + choice.summary)
        .accessibilityIdentifier("choose-" + choice.id)
        .help(active ? "点击从主页移除，可随时重新添加" : follow ? "添加到主页，新截止日期公布后自动更新" : "立即添加到主页")
    }
}
