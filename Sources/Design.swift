import SwiftUI
import AppKit

enum Paint {
    static let ink = Color(nsColor: NSColor(srgbRed: 0.095, green: 0.135, blue: 0.210, alpha: 1))
    static let muted = Color(srgbRed: 0.345, green: 0.394, blue: 0.468)
    static let soft = Color(srgbRed: 0.440, green: 0.487, blue: 0.558)
    static let blue = Color(srgbRed: 0.115, green: 0.35, blue: 0.795)
    static let teal = Color(srgbRed: 0.01, green: 0.44, blue: 0.37)
    static let violet = Color(srgbRed: 0.414, green: 0.294, blue: 0.72)
    static let orange = Color(srgbRed: 0.775, green: 0.270, blue: 0.048)
    static let ash = Color(srgbRed: 0.947, green: 0.957, blue: 0.970)
    static let line = Color(srgbRed: 0.89, green: 0.907, blue: 0.930)
}

private extension Color {
    init(srgbRed: Double, green: Double, blue: Double) {
        self.init(.sRGB, red: srgbRed, green: green, blue: blue, opacity: 1)
    }
}

struct Rule: View {
    var body: some View { Rectangle().fill(Paint.line).frame(height: 0.75) }
}

struct ActionStyle: ButtonStyle {
    var primary = false
    var compact = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 12 : 13, weight: .medium))
            .foregroundStyle(primary ? Color.white : Paint.ink)
            .padding(.horizontal, compact ? 10 : 13)
            .frame(height: compact ? 27 : 31)
            .background(primary ? Paint.blue : Paint.ash, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .opacity(enabled ? configuration.isPressed ? 0.74 : 1 : 0.45)
            .contentShape(Rectangle())
    }
}

struct ToolButton: View {
    let symbol: String
    let label: String
    var tint: Color = Paint.muted
    var size: CGFloat = 13
    var action: () -> Void
    @State private var hovered = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(hovered ? Paint.blue : tint)
                .frame(width: 27, height: 27)
                .background(hovered ? Paint.ash : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(label).help(label)
            .onHover { hovered = $0 }
    }
}

struct ZoneMenu: View {
    @Binding var zoneID: String
    var compact = false
    var body: some View {
        Menu {
            ForEach(ClockZone.choices, id: \.self) { id in
                Button { zoneID = id } label: {
                    let title = id == ClockZone.system ? "系统时区（" + TimeZone.current.identifier + "）" : ClockZone.label(id)
                    if id == zoneID { Label(title, systemImage: "checkmark") } else { Text(title) }
                }
            }
        } label: {
            HStack(spacing: 5) {
                if !compact { Image(systemName: "globe.asia.australia").font(.system(size: 12)) }
                Text(ClockZone.label(zoneID)).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Paint.muted)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .help("选择时区").accessibilityLabel("时区，" + ClockZone.label(zoneID))
    }
}

struct StageBadge: View {
    let item: DisplayEntry
    var color: Color {
        switch item {
        case .personal: return Paint.violet
        case .catalog(let row):
            if let event = row.event { return event.stage == .abstract ? Paint.blue : Paint.teal }
            return row.info.journal ? Paint.violet : Paint.muted
        case .subscribed(let event): return event.stage == .abstract ? Paint.blue : Paint.teal
        }
    }
    var body: some View {
        Text(item.badge)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(color.opacity(0.085), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}
