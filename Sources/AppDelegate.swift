import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let state = AppState.shared
    private var statusBar: StatusBarController!
    private var settingsWindow: NSWindow?
    private var workspaceObserver: NSObjectProtocol?
    private var keyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 纯菜单栏应用：不在 Dock 显示图标，仅通过顶部菜单栏状态图标交互
        NSApp.setActivationPolicy(.accessory)
        setupMainMenu()
        setupKeyMonitor()

        state.refreshPermission()

        statusBar = StatusBarController(
            state: state,
            openSettings: { [weak self] in self?.showSettings() },
            quit: { NSApp.terminate(nil) }
        )

        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            self?.state.handleActivation(
                bundleId: app.bundleIdentifier,
                name: app.localizedName,
                path: app.bundleURL?.path
            )
        }

        // 记录当前前台应用
        if let front = NSWorkspace.shared.frontmostApplication {
            state.handleActivation(
                bundleId: front.bundleIdentifier,
                name: front.localizedName,
                path: front.bundleURL?.path
            )
        }

        // 启动后把设置窗口带到最前；登录自启（--background）时静默驻留，不弹窗口
        let launchInBackground = CommandLine.arguments.contains("--background")
        if !launchInBackground {
            DispatchQueue.main.async { [weak self] in
                self?.showSettings()
            }
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        state.refreshPermission()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// 应用已在运行时再次双击 / 点击 Dock 图标 → 重新打开设置窗口
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    // MARK: - 主菜单（提供 ⌘W / ⌘Q / ⌘, 等标准快捷键）

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // 应用菜单
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu(title: "晚星输入法智能切换")
        appMenuItem.submenu = appMenu
        appMenu.addItem(
            withTitle: "关于晚星输入法智能切换",
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(.separator())
        let settingsItem = NSMenuItem(
            title: "设置…",
            action: #selector(openSettingsAction),
            keyEquivalent: ","
        )
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        let hideItem = NSMenuItem(
            title: "隐藏晚星输入法智能切换",
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        )
        hideItem.target = NSApp
        appMenu.addItem(hideItem)
        appMenu.addItem(.separator())
        let quitItem = NSMenuItem(
            title: "退出晚星输入法智能切换",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        quitItem.target = NSApp
        appMenu.addItem(quitItem)

        // 窗口菜单：⌘W 关闭设置窗口（应用继续在菜单栏后台运行）
        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)
        let windowMenu = NSMenu(title: "窗口")
        windowMenuItem.submenu = windowMenu
        let closeItem = NSMenuItem(
            title: "关闭窗口",
            action: #selector(closeSettingsAction),
            keyEquivalent: "w"
        )
        closeItem.target = self
        windowMenu.addItem(closeItem)
        let miniaturizeItem = NSMenuItem(
            title: "最小化",
            action: #selector(NSWindow.performMiniaturize(_:)),
            keyEquivalent: "m"
        )
        miniaturizeItem.target = nil
        windowMenu.addItem(miniaturizeItem)

        NSApp.mainMenu = mainMenu
    }

    /// 本地按键监听：accessory 应用下确保 ⌘W 关闭设置窗口（不依赖响应链/主菜单激活）
    private func setupKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.modifierFlags.contains(.command),
                  !event.modifierFlags.contains(.shift),
                  !event.modifierFlags.contains(.option) else { return event }
            if event.keyCode == 13 { // ⌘W 关闭设置窗口（应用继续后台运行）
                guard let window = self?.settingsWindow, window.isVisible else { return event }
                window.performClose(nil)
                return nil
            }
            if event.keyCode == 12 { // ⌘Q 退出应用
                NSApp.terminate(nil)
                return nil
            }
            return event
        }
    }

    @objc private func openSettingsAction() {
        showSettings()
    }

    @objc private func closeSettingsAction() {
        settingsWindow?.performClose(nil)
    }

    func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 760, height: 640),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.title = "晚星输入法智能切换"
            window.isReleasedWhenClosed = false
            window.minSize = NSSize(width: 680, height: 500)
            window.center()
            window.delegate = self
            window.contentViewController = NSHostingController(
                rootView: SettingsView().environmentObject(state)
            )
            settingsWindow = window
        }

        // 保持 accessory 模式（不显示 Dock 图标），仅将设置窗口激活并置前
        NSApp.setActivationPolicy(.accessory)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
        settingsWindow?.orderFrontRegardless()
    }
}
