import AppKit
import Darwin
import Foundation

/// A Finder alias has its own icon resource. A symbolic link to an .app may
/// instead show a cached, generic application icon on the desktop.
@MainActor
enum DesktopShortcut {
    static let name = "会议投稿倒计时.app"
    static let identifier = "com.kismet.ccfcountdown"
    static let managedTargetKey = "shortcut.managedTarget"
    static let repairedBuildKey = "shortcut.repairedBuild"
    private static let ownerAttribute = "com.kismet.ccfcountdown.alias-target"

    enum Failure: LocalizedError {
        case wrongApplication, notWritable, unrelated, invalidAlias, changedFile
        var errorDescription: String? {
            switch self {
            case .wrongApplication: return "未找到完整的倒计时应用或图标。请先将应用安装到「应用程序」。"
            case .notWritable: return "无法写入桌面，请检查应用是否有桌面文件夹的访问权限。"
            case .unrelated: return "桌面上已有同名文件或其他应用的替身。为避免覆盖，未作更改。"
            case .invalidAlias: return "无法创建带图标的访达替身，原来的桌面入口已保留。"
            case .changedFile: return "桌面入口在处理期间发生了变化，请重试。"
            }
        }
    }

    private struct FileID: Equatable {
        let volume: dev_t
        let inode: ino_t
        let mode: mode_t
    }

    private static func identity(_ url: URL) throws -> FileID? {
        var info = stat()
        if lstat(url.path, &info) == 0 {
            return FileID(volume: info.st_dev, inode: info.st_ino, mode: info.st_mode & S_IFMT)
        }
        if errno == ENOENT { return nil }
        throw Failure.notWritable
    }

    static func resolves(_ url: URL, to target: URL) -> Bool {
        guard let resolved = try? URL(resolvingAliasFileAt: url, options: [.withoutUI, .withoutMounting]) else { return false }
        return resolved.standardizedFileURL.path == target.standardizedFileURL.path
    }

    private static func managed(_ file: URL, target: URL) -> Bool {
        let expected = Array(target.path.utf8)
        var bytes = [UInt8](repeating: 0, count: expected.count)
        let count = bytes.withUnsafeMutableBytes { raw in
            getxattr(file.path, ownerAttribute, raw.baseAddress, raw.count, 0, XATTR_NOFOLLOW)
        }
        return count == expected.count && bytes == expected
    }

    private static func eligible(_ url: URL, id: FileID, target: URL) -> Bool {
        if id.mode == S_IFLNK {
            guard let link = try? FileManager.default.destinationOfSymbolicLink(atPath: url.path) else { return false }
            let actual = URL(fileURLWithPath: link, relativeTo: url.deletingLastPathComponent()).standardizedFileURL.path
            return actual == target.standardizedFileURL.path
        }
        guard id.mode == S_IFREG,
              (try? url.resourceValues(forKeys: [.isAliasFileKey]).isAliasFile) == true else { return false }
        return resolves(url, to: target) || managed(url, target: target)
    }

    /// The caller can ask to refresh a previously created alias after an update.
    /// This mode never recreates a shortcut the user moved or deleted.
    @discardableResult
    static func install(target: URL, in directory: URL, existingOnly: Bool = false) throws -> Bool {
        let manager = FileManager.default
        let file = directory.appendingPathComponent(name, isDirectory: false)
        guard let bundle = Bundle(url: target), bundle.bundleIdentifier == identifier,
              let iconURL = bundle.url(forResource: "Countdown", withExtension: "icns"),
              let icon = NSImage(contentsOf: iconURL), icon.isValid else { throw Failure.wrongApplication }

        let old = try identity(file)
        if let old {
            guard eligible(file, id: old, target: target) else { throw Failure.unrelated }
            if existingOnly && !managed(file, target: target) { return false }
        } else if existingOnly { return false }

        let temp: URL
        do {
            temp = try manager.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                   appropriateFor: directory, create: true)
        } catch { throw Failure.notWritable }
        let staged = temp.appendingPathComponent(name, isDirectory: false)
        var mayCleanUp = true
        defer { if mayCleanUp { try? manager.removeItem(at: temp) } }

        let bookmark = try target.bookmarkData(options: [.suitableForBookmarkFile],
                                               includingResourceValuesForKeys: nil, relativeTo: nil)
        try URL.writeBookmarkData(bookmark, to: staged)
        guard NSWorkspace.shared.setIcon(icon, forFile: staged.path, options: []),
              resolves(staged, to: target),
              getxattr(staged.path, "com.apple.ResourceFork", nil, 0, 0, XATTR_NOFOLLOW) > 0 else {
            throw Failure.invalidAlias
        }
        let tag = Array(target.path.utf8)
        let result = tag.withUnsafeBytes { bytes in
            setxattr(staged.path, ownerAttribute, bytes.baseAddress, bytes.count, 0, XATTR_NOFOLLOW)
        }
        guard result == 0 else { throw Failure.invalidAlias }
        guard try identity(file) == old else { throw Failure.changedFile }
        if old != nil {
            guard renamex_np(staged.path, file.path, UInt32(RENAME_SWAP)) == 0 else { throw Failure.notWritable }
            // Only discard the previous alias after checking its identity again.
            mayCleanUp = false
            guard (try? identity(staged)) == old, resolves(file, to: target) else {
                if renamex_np(staged.path, file.path, UInt32(RENAME_SWAP)) == 0 { mayCleanUp = true }
                throw Failure.changedFile
            }
            mayCleanUp = true
        } else {
            guard renamex_np(staged.path, file.path, UInt32(RENAME_EXCL)) == 0 else {
                throw errno == EEXIST ? Failure.changedFile : Failure.notWritable
            }
        }
        NSWorkspace.shared.noteFileSystemChanged(file.path)
        NSWorkspace.shared.noteFileSystemChanged(directory.path)
        return true
    }

    static func repair(afterUpdate: Bool = false) throws {
        let preferences = UserDefaults.standard
        let app = Bundle.main.bundleURL
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        if afterUpdate {
            guard preferences.string(forKey: managedTargetKey) == app.path,
                  preferences.string(forKey: repairedBuildKey) != build else { return }
        }
        let desktop = try FileManager.default.url(for: .desktopDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: false)
        let installed = try install(target: app, in: desktop, existingOnly: afterUpdate)
        if installed { preferences.set(app.path, forKey: managedTargetKey) }
        else { preferences.removeObject(forKey: managedTargetKey) }
        preferences.set(build, forKey: repairedBuildKey)
    }
}
