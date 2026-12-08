import AppKit
import Foundation

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let engine = CursorEngine()
    private var statusItem: NSStatusItem?
    private var isPausedByUser = false
    private var lastAppliedCount = 0
    private var pendingReapplyWorkItem: DispatchWorkItem?
    private var sigTermSource: DispatchSourceSignal?
    private var sigIntSource: DispatchSourceSignal?
    private var didRestoreOnExit = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        if terminateIfDuplicateInstance() {
            return
        }

        do {
            _ = try engine.loadAssets()
        } catch {
            showErrorAlert(title: "无法加载奶龙光标素材", message: error.localizedDescription)
            NSApp.terminate(nil)
            return
        }

        setupStatusItem()
        setupSystemObservers()
        setupSignalHandlers()

        applyCursors()
        updateStatusIconAppearance()
    }

    func applicationWillTerminate(_ notification: Notification) {
        restoreOnce()
    }

    // MARK: - Single Instance Guard

    private func terminateIfDuplicateInstance() -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        guard !running.isEmpty else { return false }

        let alert = NSAlert()
        alert.messageText = "奶龙光标已在运行中"
        alert.informativeText = "请点击屏幕右上角菜单栏中的奶龙图标进行设置或退出。"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "好的")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
        NSApp.terminate(nil)
        return true
    }

    // MARK: - Status Bar UI

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            if let icon = engine.statusBarIconImage(pointSize: 18) {
                button.image = icon
                button.imageScaling = .scaleProportionallyDown
            } else {
                button.title = "龙"
            }
            button.toolTip = "奶龙光标 · Nailong Cursor"
        }

        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        self.statusItem = item
    }

    private func updateStatusIconAppearance() {
        guard let button = statusItem?.button else { return }
        button.alphaValue = engine.isApplied ? 1.0 : 0.45
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        // Header status
        let statusTitle: String
        if engine.isApplied {
            statusTitle = "奶龙光标 · 运行中（\(lastAppliedCount) 项指针）"
        } else {
            statusTitle = "奶龙光标 · 已暂停"
        }
        let headerItem = NSMenuItem(title: statusTitle, action: nil, keyEquivalent: "")
        headerItem.isEnabled = false
        menu.addItem(headerItem)
        menu.addItem(.separator())

        // Toggle enable / pause
        let toggleTitle = engine.isApplied ? "暂停奶龙光标（临时恢复默认）" : "启用奶龙光标"
        let toggleItem = NSMenuItem(title: toggleTitle, action: #selector(toggleCursors), keyEquivalent: "t")
        toggleItem.target = self
        menu.addItem(toggleItem)

        // Force reapply
        let refreshItem = NSMenuItem(title: "立即刷新光标", action: #selector(reapplyNow), keyEquivalent: "r")
        refreshItem.target = self
        refreshItem.isEnabled = !isPausedByUser
        menu.addItem(refreshItem)

        // Size presets submenu
        let sizeMenu = NSMenu()
        for preset in CursorSizePreset.allCases {
            let item = NSMenuItem(title: preset.title, action: #selector(selectSizePreset(_:)), keyEquivalent: "")
            item.target = self
            item.tag = preset.rawValue
            item.state = (engine.currentSize == preset) ? .on : .off
            sizeMenu.addItem(item)
        }
        let sizeParent = NSMenuItem(title: "指针大小（当前：\(engine.currentSize.title)）", action: nil, keyEquivalent: "")
        sizeParent.submenu = sizeMenu
        menu.addItem(sizeParent)

        menu.addItem(.separator())

        // Launch at login
        let loginItem = NSMenuItem(title: "开机自动启动", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = LoginItemManager.isEnabled ? .on : .off
        menu.addItem(loginItem)

        // Accessibility custom color warning (common Sonoma/Sequoia conflict)
        if engine.hasCustomAccessibilityPointerColors() {
            menu.addItem(.separator())
            let warnItem = NSMenuItem(
                title: "⚠️ 检测到自定义指针颜色，点击前往重置",
                action: #selector(openAccessibilityDisplaySettings),
                keyEquivalent: ""
            )
            warnItem.target = self
            menu.addItem(warnItem)
        }

        menu.addItem(.separator())

        // About
        let aboutItem = NSMenuItem(title: "关于奶龙光标", action: #selector(showAbout), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

        // Quit & restore
        let quitItem = NSMenuItem(title: "恢复默认并退出", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    // MARK: - Actions

    private func applyCursors() {
        let result = engine.apply()
        lastAppliedCount = result.applied
        if result.applied == 0 {
            showErrorAlert(
                title: "未能替换系统光标",
                message: "当前 macOS 版本可能限制了 CoreGraphics 光标接口，请检查系统版本或在 GitHub 提交反馈。"
            )
        }
        updateStatusIconAppearance()
    }

    @objc private func toggleCursors() {
        if engine.isApplied {
            isPausedByUser = true
            engine.restoreSystemDefaults()
        } else {
            isPausedByUser = false
            applyCursors()
        }
        updateStatusIconAppearance()
    }

    @objc private func reapplyNow() {
        isPausedByUser = false
        applyCursors()
    }

    @objc private func selectSizePreset(_ sender: NSMenuItem) {
        guard let preset = CursorSizePreset(rawValue: sender.tag) else { return }
        engine.currentSize = preset
        if !isPausedByUser {
            applyCursors()
        }
    }

    @objc private func toggleLaunchAtLogin() {
        let next = !LoginItemManager.isEnabled
        do {
            try LoginItemManager.setEnabled(next)
        } catch {
            showErrorAlert(title: "设置开机自动启动失败", message: error.localizedDescription)
        }
    }

    @objc private func openAccessibilityDisplaySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?Seeing_Display") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func showAbout() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let alert = NSAlert()
        alert.messageText = "奶龙光标 · Nailong Cursor for macOS"
        alert.informativeText = """
        版本：v\(version)
        共覆盖 \(CursorMapping.allEntries.count) 项 macOS 系统指针状态（含忙碌动画与 Retina 高清多倍帧）。

        · 退出本程序会自动恢复系统默认指针。
        · 如遇到指针颜色发灰/偏色，请在「系统设置 → 辅助功能 → 显示 → 指针」中点击「重设颜色」。

        原 Windows 奶龙光标素材来自 waverlose/NAIWA-cursors（MIT License）。
        """
        alert.icon = engine.statusBarIconImage(pointSize: 64)
        alert.alertStyle = .informational
        alert.addButton(withTitle: "好的")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc private func quitApp() {
        restoreOnce()
        NSApp.terminate(nil)
    }

    // MARK: - System Event Observers (Auto Re-apply)

    private func setupSystemObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        let wakeNotifications: [NSNotification.Name] = [
            NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification,
        ]
        for name in wakeNotifications {
            wsCenter.addObserver(self, selector: #selector(handleEnvironmentChanged), name: name, object: nil)
        }

        wsCenter.addObserver(
            self,
            selector: #selector(handlePowerOff),
            name: NSWorkspace.willPowerOffNotification,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleEnvironmentChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleEnvironmentChanged),
            name: NSNotification.Name("com.apple.universalaccess.cursorSizeChanged"),
            object: nil
        )
    }

    @objc private func handleEnvironmentChanged() {
        guard !isPausedByUser else { return }
        scheduleReapply(after: 0.8)
    }

    @objc private func handlePowerOff() {
        restoreOnce()
    }

    private func scheduleReapply(after delay: TimeInterval) {
        pendingReapplyWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, !self.isPausedByUser else { return }
            self.applyCursors()
        }
        pendingReapplyWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    // MARK: - Signal Handlers & Safe Restore

    private func setupSignalHandlers() {
        signal(SIGTERM, SIG_IGN)
        signal(SIGINT, SIG_IGN)

        let term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        term.setEventHandler { [weak self] in
            self?.restoreOnce()
            NSApp.terminate(nil)
        }
        term.resume()
        self.sigTermSource = term

        let intr = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
        intr.setEventHandler { [weak self] in
            self?.restoreOnce()
            NSApp.terminate(nil)
        }
        intr.resume()
        self.sigIntSource = intr
    }

    private func restoreOnce() {
        guard !didRestoreOnExit else { return }
        didRestoreOnExit = true
        pendingReapplyWorkItem?.cancel()
        engine.restoreSystemDefaults()
    }

    private func showErrorAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "好的")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
