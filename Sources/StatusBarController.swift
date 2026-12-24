import AppKit
import Combine

/// 菜单栏图标与弹出菜单
final class StatusBarController: NSObject, NSMenuDelegate {
    private let state: AppState
    private let statusItem: NSStatusItem
    private var cancellables = Set<AnyCancellable>()
    private let openSettings: () -> Void
    private let quit: () -> Void

    init(state: AppState, openSettings: @escaping () -> Void, quit: @escaping () -> Void) {
        self.state = state
        self.openSettings = openSettings
        self.quit = quit
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        if let button = statusItem.button {
            button.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        }

        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu

        state.$config
            .combineLatest(state.$currentSourceId, state.$isPaused, state.$frontmostName)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _, _, _ in self?.refreshTitle() }
            .store(in: &cancellables)

        refreshTitle()
    }

    func refreshTitle() {
        let settings = state.config.settings
        let isPaused = state.isPaused
        let isChinese = state.currentSourceIsChinese
        let fontSize = CGFloat(max(10, min(22, settings.statusFontSize)))

        guard let button = statusItem.button else { return }
        button.image = nil
        button.attributedTitle = NSAttributedString(string: "")

        let symbolName: String?
        switch settings.statusStyle {
        case "custom":
            let custom = settings.customStatusText.trimmingCharacters(in: .whitespacesAndNewlines)
            let text = isPaused ? "停" : (isChinese ? (custom.isEmpty ? "中" : custom) : "英")
            button.attributedTitle = NSAttributedString(
                string: text,
                attributes: [.font: NSFont.systemFont(ofSize: fontSize, weight: .semibold)]
            )
            symbolName = nil
        case "dot":
            symbolName = isPaused ? "pause.circle.fill" : (isChinese ? "circle.fill" : "circle")
        case "keyboard":
            symbolName = isPaused ? "pause.circle" : (isChinese ? "keyboard.fill" : "keyboard")
        default: // "text"
            let text = isPaused ? "停" : (isChinese ? "中" : "英")
            button.attributedTitle = NSAttributedString(
                string: text,
                attributes: [.font: NSFont.systemFont(ofSize: fontSize, weight: .semibold)]
            )
            symbolName = nil
        }

        if let symbolName {
            let cfg = NSImage.SymbolConfiguration(pointSize: fontSize, weight: .semibold)
            if let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "输入法状态")?.withSymbolConfiguration(cfg) {
                image.isTemplate = true
                button.image = image
            } else {
                button.title = isPaused ? "停" : (isChinese ? "中" : "英")
            }
        }

        let app = state.frontmostName.isEmpty ? "—" : state.frontmostName
        button.toolTip = "晚星输入法智能切换 · \(app) · \(state.currentSourceName)"
    }

    // MARK: - NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let appName = state.frontmostName.isEmpty ? "—" : state.frontmostName
        addDisabled(menu, "当前应用：\(appName)")
        addDisabled(menu, "当前输入法：\(state.currentSourceName)")
        menu.addItem(.separator())

        // 为当前应用快速指定输入法
        let bindItem = NSMenuItem(title: "为当前应用指定输入法", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        sub.autoenablesItems = false

        let currentValue = state.frontmostRuleValue
        let follow = NSMenuItem(title: "跟随默认（\(state.defaultPolicyLabel)）", action: #selector(quickFollowDefault), keyEquivalent: "")
        follow.target = self
        follow.state = currentValue.isEmpty ? .on : .off
        sub.addItem(follow)

        let none = NSMenuItem(title: "不处理", action: #selector(quickNone), keyEquivalent: "")
        none.target = self
        none.state = currentValue == "__none__" ? .on : .off
        sub.addItem(none)
        sub.addItem(.separator())

        for src in state.inputSources {
            let item = NSMenuItem(title: src.name, action: #selector(quickPickSource(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = src.id
            item.state = currentValue == src.id ? .on : .off
            sub.addItem(item)
        }
        bindItem.submenu = sub
        bindItem.isEnabled = state.frontmostApp != nil
        menu.addItem(bindItem)

        menu.addItem(.separator())

        // 暂停 / 恢复
        if state.isPaused {
            let resume = NSMenuItem(title: "恢复自动切换", action: #selector(resumeAction), keyEquivalent: "")
            resume.target = self
            menu.addItem(resume)
        } else {
            let pauseItem = NSMenuItem(title: "暂停自动切换", action: nil, keyEquivalent: "")
            let psub = NSMenu()
            psub.autoenablesItems = false
            for (title, minutes) in [("暂停 30 分钟", 30), ("暂停 1 小时", 60), ("暂停 2 小时", 120)] {
                let item = NSMenuItem(title: title, action: #selector(pauseAction(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = minutes
                psub.addItem(item)
            }
            let untilQuit = NSMenuItem(title: "暂停到退出", action: #selector(pauseUntilQuitAction), keyEquivalent: "")
            untilQuit.target = self
            psub.addItem(untilQuit)
            pauseItem.submenu = psub
            menu.addItem(pauseItem)
        }

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "打开设置…", action: #selector(openSettingsAction), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let quitItem = NSMenuItem(title: "退出晚星输入法智能切换", action: #selector(quitAction), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    private func addDisabled(_ menu: NSMenu, _ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }

    // MARK: - Actions

    @objc private func quickFollowDefault() {
        state.quickSetFrontmost("")
    }

    @objc private func quickNone() {
        state.quickSetFrontmost("__none__")
    }

    @objc private func quickPickSource(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        state.quickSetFrontmost(id)
    }

    @objc private func pauseAction(_ sender: NSMenuItem) {
        guard let minutes = sender.representedObject as? Int else { return }
        state.pause(minutes: minutes)
    }

    @objc private func pauseUntilQuitAction() {
        state.pauseUntilQuitNow()
    }

    @objc private func resumeAction() {
        state.resume()
    }

    @objc private func openSettingsAction() {
        openSettings()
    }

    @objc private func quitAction() {
        quit()
    }
}
