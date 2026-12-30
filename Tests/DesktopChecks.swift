import AppKit
import Foundation

@main struct DesktopChecks {
    @MainActor static func main() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("ccf-alias-tests-" + UUID().uuidString)
        let desktop = dir.appendingPathComponent("桌面")
        let mock = dir.appendingPathComponent("CCF会议倒计时.app")
        let resources = mock.appendingPathComponent("Contents/Resources")
        let alias = desktop.appendingPathComponent(DesktopShortcut.name, isDirectory: false)
        try fm.createDirectory(at: desktop, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        func fakeApp(_ path: URL) throws {
            let resource = path.appendingPathComponent("Contents/Resources")
            try fm.createDirectory(at: resource, withIntermediateDirectories: true)
            try fm.copyItem(at: URL(fileURLWithPath: "Resources/Info.plist"), to: path.appendingPathComponent("Contents/Info.plist"))
            try fm.copyItem(at: URL(fileURLWithPath: "build/ShortcutChecks.icns"), to: resource.appendingPathComponent("Countdown.icns"))
        }
        try fakeApp(mock)
        let reference = try Data(contentsOf: resources.appendingPathComponent("Countdown.icns"))
        let oldData = Data("Do not change me".utf8)
        func expect(_ cond: @autoclosure () throws -> Bool, _ label: String) throws {
            guard try cond() else { fatalError("FAIL: " + label) }
            print("PASS: " + label)
        }
        try expect(try !DesktopShortcut.install(target: mock, in: desktop, existingOnly:true), "automatic repair never creates a missing shortcut")
        try expect(try DesktopShortcut.install(target: mock, in:desktop), "explicit create")
        try expect(DesktopShortcut.resolves(alias,to:mock), "Finder alias launches correct target")
        try expect(try alias.resourceValues(forKeys: [.isAliasFileKey]).isAliasFile == true, "Foundation marks a Finder alias")
        try expect(try (Data(contentsOf:URL(fileURLWithPath:alias.path+"/..namedfork/rsrc"))).count > 30000, "icon resource is embedded with the alias")
        try expect(try DesktopShortcut.install(target: mock,in:desktop,existingOnly:true), "managed alias refreshed")
        let retired = dir.appendingPathComponent("retired-app")
        try fm.moveItem(at:mock,to:retired)
        try fakeApp(mock)
        try expect(try DesktopShortcut.install(target:mock,in:desktop,existingOnly:true), "after a bundle swap the entry tracks the stable app path")
        try expect(DesktopShortcut.resolves(alias,to:mock), "refreshed alias avoids the retired bundle")
        try fm.removeItem(at:alias)
        try fm.createSymbolicLink(at:alias,withDestinationURL:mock)
        try expect(try DesktopShortcut.install(target:mock,in:desktop), "explicit migration from the old symlink")
        try expect(!(try alias.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink ?? true), "old symbolic link replaced by a file")
        try fm.removeItem(at:alias)
        try oldData.write(to:alias)
        try expect((try? DesktopShortcut.install(target:mock,in:desktop)) == nil, "regular file conflict refused")
        try expect(try Data(contentsOf:alias) == oldData, "unrelated file left unchanged")
        try fm.removeItem(at:alias)
        try fm.createDirectory(at:alias,withIntermediateDirectories:false)
        try expect((try? DesktopShortcut.install(target:mock,in:desktop)) == nil, "never replaces an app bundle or directory")
        try fm.removeItem(at:alias)
        let unrelated = dir.appendingPathComponent("elsewhere")
        try oldData.write(to:unrelated)
        try fm.createSymbolicLink(at:alias,withDestinationURL:unrelated)
        try expect((try? DesktopShortcut.install(target:mock,in:desktop)) == nil, "unrelated symlink refused")
        try fm.removeItem(at:alias)
        try URL.writeBookmarkData(try unrelated.bookmarkData(options: [.suitableForBookmarkFile]), to:alias)
        try expect((try? DesktopShortcut.install(target:mock,in:desktop)) == nil, "unrelated Finder alias refused")
        try expect(try Data(contentsOf:resources.appendingPathComponent("Countdown.icns")) == reference, "target application not edited")

        let url = "https://raw.githubusercontent.com/Kismeu/CCF-DDL/downloads/v3.2/CCF-Countdown-v3.2-macOS-arm64.zip"
        try expect(SoftwareUpdates.isAllowedArchive(URL(string:url),display:"3.2"), "correct update archive permitted")
        for bad in [url.replacingOccurrences(of:"https:",with:"http:"), url.replacingOccurrences(of:"raw.githubusercontent.com",with:"example.org"),
                    url.replacingOccurrences(of:"Kismeu",with:"someone"), url.replacingOccurrences(of:"downloads",with:"main"),
                    url.replacingOccurrences(of:".zip",with:".pkg"),url+"#fragment",url+"?extra=1",
                    url.replacingOccurrences(of:"//raw",with:"//guest@raw")] {
            try expect(!SoftwareUpdates.isAllowedArchive(URL(string:bad),display:"3.2"), "unexpected archive URL blocked")
        }
        try expect(!SoftwareUpdates.isAllowedArchive(URL(string:url),display:"3.2.1"), "version mismatch blocked")
        try expect(!SoftwareUpdates.isAllowedArchive(nil,display:"3.2"), "missing download blocked")
        let updates = SoftwareUpdates.shared
        updates.start()
        updates.setAutomatic(false)
        try expect(!updates.automatic, "checking can be disabled")
        updates.setAutomatic(true)
        try expect(updates.automatic, "checking can be enabled")
        let plist = try PropertyListSerialization.propertyList(from:Data(contentsOf:URL(fileURLWithPath:"Resources/Info.plist")), format:nil) as! [String:Any]
        try expect(plist["SUFeedURL"] as? String == "https://raw.githubusercontent.com/Kismeu/CCF-DDL/downloads/appcast.xml",
                   "signed feed points to the XML file on the download branch")
        for key in ["SUEnableAutomaticChecks","SUVerifyUpdateBeforeExtraction","SURequireSignedFeed","SURequireFeedBundleIdentifier"] {
            try expect(plist[key] as? Bool == true, key)
        }
        for key in ["SUAllowsAutomaticUpdates","SUAutomaticallyUpdate","SUEnableSystemProfiling","SUAllowsPackageUpdates","SUEnableJavaScript"] {
            try expect(plist[key] as? Bool == false, key + " disabled")
        }
        try expect(plist["SUScheduledCheckInterval"] as? Int == 86400, "daily software check independent of calendar")
        try expect(Data(base64Encoded:plist["SUPublicEDKey"] as? String ?? "")?.count == 32, "update verification key present")
    }
}
