import Cocoa

// ディレクトリの置換保存と、同じファイルへの上書きの両方を監視する。
final class ConfigFile {
    private let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/remap/config.json")
    private var directory, file: DispatchSourceFileSystemObject?
    private var pending = false

    func watch(_ apply: @escaping (Config) -> Void) {
        let folder = url.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: url.path) {
                try Config.defaultFileContents.write(to: url, atomically: true, encoding: .utf8)
            }
            apply(Config.load(from: try Data(contentsOf: url)))
        } catch {
            NSLog("[remap] 設定を読み込めません: \(error)")
            apply(Config())
        }

        func observe(_ target: URL) -> DispatchSourceFileSystemObject? {
            let fd = open(target.path, O_EVTONLY)
            guard fd >= 0 else { return nil }
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd,
                eventMask: [.write, .delete, .rename, .extend], queue: .main)
            source.setCancelHandler { close(fd) }
            source.setEventHandler { [weak self] in
                guard let self, !self.pending else { return }
                self.pending = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    self.pending = false
                    self.watch(apply)
                }
            }
            source.resume()
            return source
        }
        directory?.cancel()
        file?.cancel()
        directory = observe(folder)
        file = observe(url)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let input = Input()
    private let caps = CapsLock()
    private let file = ConfigFile()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var signals = [DispatchSourceSignal]()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let button = item.button
        button?.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "remap")
        if button?.image == nil { button?.title = "⌨" }
        let menu = NSMenu()
        let toggle = menu.addItem(withTitle: "", action: #selector(toggleEnabled), keyEquivalent: "")
        toggle.target = self
        updateTitle(toggle)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu

        for sig in [SIGINT, SIGTERM] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { NSApp.terminate(nil) }
            signals.append(source)
            source.resume()
        }

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(sleeping), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(refresh), name: NSWorkspace.didWakeNotification, object: nil)
        input.updateScreens()
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        file.watch { [weak self] config in
            self?.input.configure(config)
            self?.refresh()
        }
        // 再許可とキーボードの再接続も、再起動せずに反映する。
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refresh() }.tolerance = 0.5
    }

    @objc private func refresh() {
        input.checkAccess()
        caps.apply(input.capsEnabled)
    }

    @objc private func sleeping() { input.reset() }

    func applicationDidChangeScreenParameters(_ notification: Notification) { input.updateScreens() }

    func applicationWillTerminate(_ notification: Notification) {
        input.reset()
        caps.apply(false)
    }

    @objc private func toggleEnabled(_ sender: NSMenuItem) {
        input.setEnabled(!input.enabled)
        caps.apply(input.capsEnabled)
        updateTitle(sender)
    }

    private func updateTitle(_ sender: NSMenuItem) {
        sender.state = input.enabled ? .on : .off
        sender.title = input.enabled ? "ON (クリックで OFF)" : "OFF (クリックで ON)"
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
