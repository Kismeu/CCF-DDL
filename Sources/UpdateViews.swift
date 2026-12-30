import AppKit
import SwiftUI

struct UpdateBanner: View {
    @ObservedObject var updates = SoftwareUpdates.shared
    var body: some View {
        if let version = updates.versionAvailable {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill").font(.system(size: 16))
                Text("有新版本 " + version).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                Spacer(minLength: 0)
                Button("查看更新") { updates.checkNow() }
                    .buttonStyle(ActionStyle(primary: true, compact: true))
                    .disabled(!updates.canCheck)
            }
            .foregroundStyle(Paint.blue)
            .padding(.horizontal, 18).padding(.vertical, 7)
            .background(Paint.blue.opacity(0.06))
        }
    }
}

struct ApplicationSettings: View {
    @ObservedObject var updates = SoftwareUpdates.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 11) {
                Image(nsImage: NSApp.applicationIconImage ?? NSImage())
                    .resizable().interpolation(.high).frame(width: 48, height: 48)
                VStack(alignment:.leading, spacing: 4) {
                    Text("会议投稿倒计时").font(.system(size: 15, weight: .semibold))
                    Text("版本 " + updates.currentVersion)
                        .font(.system(size: 12)).foregroundStyle(Paint.muted)
                }
                Spacer(minLength: 0)
                Link("版本记录 ↗", destination: SoftwareUpdates.versionsURL)
                    .font(.system(size: 12))
            }
            Rule()
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text("应用更新").font(.system(size: 15, weight: .semibold))
                    Spacer(minLength: 0)
                    Button(updates.versionAvailable == nil ? "立即检查更新" : "查看更新") { updates.checkNow() }
                        .buttonStyle(ActionStyle(primary: true, compact: true))
                        .disabled(!updates.canCheck)
                }
                Toggle("自动检查新版本", isOn: Binding(
                    get: { updates.automatic }, set: { updates.setAutomatic($0) }
                )).toggleStyle(.checkbox).font(.system(size: 13))
                Text(updates.status).font(.system(size: 12, weight: .medium))
                    .foregroundStyle(updates.problem == nil ? Paint.teal : Paint.orange)
                    .fixedSize(horizontal: false, vertical: true)
                Text(updates.automatic
                     ? "启动时检查一次，运行期间每天检查。发现新版本时会在主页、桌面卡片和 Dock 提醒你。确认后才下载并安装。"
                     : "你仍可手动检查新版本。关闭自动检查不会影响每周同步会议日程。")
                    .font(.system(size: 12)).foregroundStyle(Paint.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Rule()
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    Text("桌面入口").font(.system(size: 15, weight: .semibold))
                    Spacer(minLength: 0)
                    Button("创建或修复图标") { updates.repairShortcut() }
                        .buttonStyle(ActionStyle(compact: true))
                }
                Text("为当前应用创建带时钟图标的访达替身。已有同名文件时，只会更新指向本应用的替身。")
                    .font(.system(size: 12)).foregroundStyle(Paint.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if let result = updates.shortcutResult {
                    Text(result).font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Paint.ink).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
