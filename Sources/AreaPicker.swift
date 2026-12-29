import SwiftUI

/// A visible matrix of independent checkboxes. Empty search criteria mean
/// unrestricted results. A live subscription keeps at least one direction.
struct AreaGrid: View {
    @Binding var selection: Set<String>
    var subscription = false
    @Environment(\.compactWindow) private var compact

    private func checked(_ code: String) -> Binding<Bool> {
        Binding(get: { selection.contains(code) }, set: { enabled in
            var next = selection
            if enabled { next.insert(code) } else { next.remove(code) }
            if subscription && next.isEmpty { return }
            selection = next
        })
    }

    private func option(_ code: String) -> some View {
        let active = selection.contains(code)
        return Toggle(isOn: checked(code)) {
            HStack(spacing: 4) {
                Text(Area.display(code))
                    .font(.system(size: 12.5, weight: active ? .semibold : .regular))
                    .foregroundStyle(active ? Paint.blue : Paint.ink)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if !compact {
                    Text(code).font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(active ? Paint.blue : Paint.soft)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
            .contentShape(Rectangle())
        }
        .toggleStyle(.checkbox)
        .controlSize(.small)
        .disabled(subscription && active && selection.count == 1)
        .accessibilityLabel(Area.names[code] ?? code)
        .accessibilityIdentifier("area-" + code)
        .help((Area.names[code] ?? code) + "（" + code + "）")
    }

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 12) {
                Text("研究方向").font(.system(size: 12, weight: .semibold)).foregroundStyle(Paint.ink)
                if !compact {
                    Text(selection.isEmpty ? "不限" : "已选 " + String(selection.count) + " 项")
                        .font(.system(size: 11.5)).foregroundStyle(Paint.muted)
                }
                Spacer(minLength: 0)
                Button("全选") { selection = Set(Area.ordered) }.disabled(selection.count == Area.ordered.count)
                if subscription {
                    Button("仅人工智能") { selection = ContentLibrary.defaultAreas }
                        .disabled(selection == ContentLibrary.defaultAreas)
                        .help("恢复默认订阅方向，保留单独添加的内容和退订记录")
                } else {
                    Button("清空") { selection = [] }.disabled(selection.isEmpty)
                }
            }
            .font(.system(size: 12, weight: .medium)).buttonStyle(.plain).foregroundStyle(Paint.blue)
            .frame(height: 19)
            Grid(horizontalSpacing: compact ? 10 : 23, verticalSpacing: 1) {
                ForEach(0..<(Area.ordered.count / 2), id: \.self) { row in
                    GridRow { option(Area.ordered[row * 2]); option(Area.ordered[row * 2 + 1]) }
                }
            }
        }
        .padding(.vertical, 8).padding(.horizontal, compact ? 9 : 12)
        .background(Paint.ash.opacity(0.60), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Paint.line, lineWidth: 0.7))
    }
}
