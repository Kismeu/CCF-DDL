import AppKit

@main struct CountdownApp {
    @MainActor static func main() {
        if let flag = CommandLine.arguments.firstIndex(of: "--self-test") {
            let fixture = CommandLine.arguments.count > flag + 1 ? CommandLine.arguments[flag + 1] : nil
            do { try ParserChecks.run(fixture: fixture) }
            catch { fputs("FAIL: \(error)\n", stderr); exit(1) }
            return
        }
        if CommandLine.arguments.contains("--repair-desktop-shortcut") {
            do {
                try DesktopShortcut.repair()
                print("Desktop shortcut verified.")
            } catch {
                fputs("Desktop shortcut: \(error.localizedDescription)\n", stderr)
                exit(1)
            }
            return
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
