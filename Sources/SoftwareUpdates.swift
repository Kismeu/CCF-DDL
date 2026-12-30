import AppKit
import Combine
import Foundation
#if !CHECKS
import Sparkle
#endif

/// App version checks are independent of the weekly CCFDDL schedule.
@MainActor
final class SoftwareUpdates: NSObject, ObservableObject {
    static let shared = SoftwareUpdates()
    static let versionsURL = URL(string: "https://github.com/Kismeu/CCF-DDL/releases")!
    static let lastSuccessKey = "updates.lastSignedFeed"
    static let restoreKey = "updates.resumeDesktopOnlyFromBuild"

    @Published private(set) var versionAvailable: String?
    @Published private(set) var automatic = true
    @Published private(set) var canCheck = false
    @Published private(set) var lastSuccess: Date?
    @Published private(set) var problem: String?
    @Published var shortcutResult: String?
    var preserveDesktopMode: (() -> Bool)?
    var editing: (() -> Bool)?
    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "3.2"
    }
    var build: String { Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "" }
    var status: String {
        if let versionAvailable { return "发现新版本 " + versionAvailable }
        if let problem { return problem }
        if !canCheck { return "正在检查更新…" }
        if !automatic { return "自动检查已关闭" }
        if let lastSuccess {
            return "上次检查 " + ClockZone.string(lastSuccess, in: .current, "M月d日 HH:mm")
        }
        return "将在后台检查新版本"
    }

    #if !CHECKS
    private lazy var driver = SPUStandardUserDriver(hostBundle: .main, delegate: self)
    private lazy var updater = SPUUpdater(hostBundle: .main, applicationBundle: .main,
                                         userDriver: driver, delegate: self)
    private var readiness: NSKeyValueObservation?
    private var started = false
    #endif

    func start() {
        #if !CHECKS
        guard !started else { return }
        updater.userAgentString = "CCF-Countdown/" + currentVersion
        lastSuccess = UserDefaults.standard.object(forKey: Self.lastSuccessKey) as? Date
        do {
            try updater.start()
            started = true
            automatic = updater.automaticallyChecksForUpdates
            readiness = updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] _, change in
                let value = change.newValue ?? false
                Task { @MainActor in self?.canCheck = value }
            }
            if automatic { updater.checkForUpdatesInBackground() }
        } catch {
            problem = "无法启动更新服务，可打开版本记录下载。"
        }
        #else
        canCheck = true
        #endif
    }

    func setAutomatic(_ enabled: Bool) {
        #if !CHECKS
        guard started else { return }
        updater.automaticallyChecksForUpdates = enabled
        automatic = updater.automaticallyChecksForUpdates
        #else
        automatic = enabled
        #endif
    }

    func checkNow() {
        #if !CHECKS
        guard started, updater.canCheckForUpdates else { return }
        if editing?() == true {
            let alert = NSAlert()
            alert.messageText = "请先保存或取消正在编辑的内容"
            alert.informativeText = "安装更新会重新启动应用。处理完当前编辑后，再检查更新即可。"
            alert.addButton(withTitle: "知道了")
            alert.runModal()
            return
        }
        problem = nil
        NSApp.activate(ignoringOtherApps: true)
        updater.checkForUpdates()
        #endif
    }

    func repairShortcut() {
        #if !CHECKS
        do {
            try DesktopShortcut.repair()
            shortcutResult = "桌面时钟替身已更新。"
        } catch { shortcutResult = error.localizedDescription }
        #endif
    }

    func resumeDesktopOnly() -> Bool {
        let defaults = UserDefaults.standard
        guard let old = defaults.string(forKey: Self.restoreKey) else { return false }
        defaults.removeObject(forKey: Self.restoreKey)
        return old != build
    }

    // Constrain the signed channel to stable releases from the project download tree.
    nonisolated static func isAllowedArchive(_ url: URL?, display: String) -> Bool {
        guard let url else { return false }
        let components = display.split(separator: ".", omittingEmptySubsequences: false)
        guard (2...3).contains(components.count), components.allSatisfy({
            !$0.isEmpty && $0.count <= 9 && $0.allSatisfy { $0.isASCII && $0.isNumber }
        }) else { return false }
        return url.absoluteString == "https://raw.githubusercontent.com/Kismeu/CCF-DDL/downloads/v" + display
            + "/CCF-Countdown-v" + display + "-macOS-arm64.zip"
    }

    func presentVersion(_ display: String?) {
        versionAvailable = display
        NSApp.dockTile.badgeLabel = display == nil ? nil : "新"
    }
}

#if !CHECKS
extension SoftwareUpdates: SPUUpdaterDelegate, @preconcurrency SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem,
                                                               andInImmediateFocus immediateFocus: Bool) -> Bool {
        // The dashboard, card, menu and Dock can draw attention without raising windows.
        false
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem,
                                                   state: SPUUserUpdateState) {
        if !state.userInitiated && !handleShowingUpdate { presentVersion(update.displayVersionString) }
    }
    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) { presentVersion(nil) }
    func standardUserDriverWillFinishUpdateSession() { presentVersion(nil) }

    func updater(_ updater: SPUUpdater, didFinishLoading appcast: SUAppcast) {
        guard appcast.signingValidationStatus == .succeeded else {
            problem = "未能验证更新列表，已保留当前版本。"
            return
        }
        let date = Date()
        lastSuccess = date
        UserDefaults.standard.set(date, forKey: Self.lastSuccessKey)
        problem = nil
    }

    func updater(_ updater: SPUUpdater, shouldProceedWithUpdate updateItem: SUAppcastItem,
                 updateCheck: SPUUpdateCheck) throws {
        guard updateItem.signingValidationStatus == .succeeded,
              Self.isAllowedArchive(updateItem.fileURL, display: updateItem.displayVersionString) else {
            throw NSError(domain: "CCFCountdown.Update", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "无法确认更新签名或下载地址。已停止更新。"])
        }
    }

    func updater(_ updater: SPUUpdater, willDownloadUpdate item: SUAppcastItem, with request: NSMutableURLRequest) {
        request.timeoutInterval = 180
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: Error?) {
        if let issue = error as NSError?, issue.domain != SUSparkleErrorDomain || issue.code != SUError.noUpdateError.rawValue {
            if issue.domain == NSURLErrorDomain && issue.code == NSURLErrorCancelled { return }
            if problem == nil { problem = "本次检查未完成，可稍后重试。" }
        }
        canCheck = updater.canCheckForUpdates
    }

    func updaterWillRelaunchApplication(_ updater: SPUUpdater) {
        if preserveDesktopMode?() == true {
            UserDefaults.standard.set(build, forKey: Self.restoreKey)
        } else { UserDefaults.standard.removeObject(forKey: Self.restoreKey) }
    }
}
#endif
