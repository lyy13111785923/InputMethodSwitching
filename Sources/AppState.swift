import AppKit
import Carbon
import Combine
import Foundation

/// 全局状态 + 切换引擎
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var config: Config {
        didSet { if !isLoading { persist() } }
    }
    @Published private(set) var inputSources: [InputSourceInfo] = []
    @Published private(set) var installedApps: [InstalledApp] = []
    @Published private(set) var currentSourceId: String?
    @Published private(set) var frontmostBundleId: String?
    @Published private(set) var frontmostName: String = ""
    @Published private(set) var frontmostPath: String = ""
    @Published private(set) var isPaused: Bool = false
    @Published private(set) var isTrusted: Bool = PermissionService.isTrusted
    @Published private(set) var launchAtLogin: Bool = LaunchAgentManager.isEnabled
    @Published var lastError: String?

    private let inputSourceService = InputSourceService()
    private let configURL: URL
    private var isLoading = true
    private var pauseUntilQuit = false
    private var debounceWork: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []
    private var pauseTimer: Timer?

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    private init() {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("InputSwitcher", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        configURL = dir.appendingPathComponent("config.json")

        config = Config()
        load()
        isLoading = false

        reloadSources()
        installedApps = AppScanner.scan()
        mergeSeenApps()
        currentSourceId = inputSourceService.currentSourceId
        refreshPauseState()
        if launchAtLogin {
            // 刷新自启 plist 中的 App 路径（应用可能被移动过）
            LaunchAgentManager.setEnabled(true)
        }
        observeSystemNotifications()

        pauseTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            self?.refreshPauseState()
        }
    }

    deinit {
        pauseTimer?.invalidate()
        observers.forEach { DistributedNotificationCenter.default().removeObserver($0) }
    }

    // MARK: - 持久化

    var configFileURL: URL { configURL }

    private func load() {
        guard let data = try? Data(contentsOf: configURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode(Config.self, from: data) {
            config = decoded
        } else {
            NSLog("[InputSwitcher] 配置文件解析失败，使用默认配置")
        }
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        do {
            let data = try encoder.encode(config)
            try data.write(to: configURL, options: .atomic)
        } catch {
            NSLog("[InputSwitcher] 保存配置失败: \(error.localizedDescription)")
        }
    }

    // MARK: - 系统通知

    private func observeSystemNotifications() {
        let dc = DistributedNotificationCenter.default()

        let selected = NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String)
        observers.append(dc.addObserver(forName: selected, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.currentSourceId = self.inputSourceService.currentSourceId
        })

        let enabled = NSNotification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String)
        observers.append(dc.addObserver(forName: enabled, object: nil, queue: .main) { [weak self] _ in
            self?.reloadSources()
        })
    }

    func reloadSources() {
        inputSources = inputSourceService.reload()
        if let cur = inputSourceService.currentSourceId {
            currentSourceId = cur
        }
    }

    func refreshPermission() {
        let trusted = PermissionService.isTrusted
        if trusted != isTrusted { isTrusted = trusted }
    }

    // MARK: - 派生展示数据

    var currentSourceName: String {
        inputSources.first(where: { $0.id == currentSourceId })?.name ?? "未知"
    }

    var currentSourceIsChinese: Bool {
        inputSources.first(where: { $0.id == currentSourceId })?.isChinese ?? false
    }

    var defaultPolicyLabel: String {
        if config.defaultMode == "specific",
           let id = config.defaultInputSourceId,
           let src = inputSources.first(where: { $0.id == id }) {
            return src.name
        }
        return "不处理"
    }

    var frontmostApp: InstalledApp? {
        guard let bundleId = frontmostBundleId else { return nil }
        return InstalledApp(bundleId: bundleId, name: frontmostName, path: frontmostPath)
    }

    var frontmostRuleValue: String {
        guard let bundleId = frontmostBundleId else { return "" }
        return ruleValue(for: bundleId)
    }

    // MARK: - 规则编辑

    /// 返回 ""（跟随默认）/ "__none__"（不处理）/ 输入源 ID
    func ruleValue(for bundleId: String) -> String {
        guard let rule = config.rules.first(where: { $0.bundleId == bundleId }) else { return "" }
        return rule.mode == "specific" ? (rule.inputSourceId ?? "") : "__none__"
    }

    func setRuleValue(_ value: String, for app: InstalledApp) {
        config.rules.removeAll { $0.bundleId == app.bundleId }
        if value.isEmpty { return }
        if value == "__none__" {
            config.rules.append(AppRule(bundleId: app.bundleId, appName: app.name, mode: "none", inputSourceId: nil))
        } else {
            config.rules.append(AppRule(bundleId: app.bundleId, appName: app.name, mode: "specific", inputSourceId: value))
        }
    }

    func clearRule(for bundleId: String) {
        config.rules.removeAll { $0.bundleId == bundleId }
    }

    func quickSetFrontmost(_ value: String) {
        guard let app = frontmostApp else { return }
        setRuleValue(value, for: app)
    }

    func addInstalledApp(_ app: InstalledApp) {
        guard !installedApps.contains(where: { $0.bundleId == app.bundleId }) else { return }
        installedApps.append(app)
        installedApps.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func setDefaultMode(_ mode: String) {
        config.defaultMode = mode
        if mode == "specific" && config.defaultInputSourceId == nil {
            config.defaultInputSourceId = inputSources.first(where: { $0.isChinese })?.id ?? inputSources.first?.id
        }
    }

    func setDefaultSource(_ id: String) {
        config.defaultInputSourceId = id.isEmpty ? nil : id
    }

    func resetStats() {
        config.stats = Stats()
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        LaunchAgentManager.setEnabled(enabled)
        launchAtLogin = LaunchAgentManager.isEnabled
    }

    // MARK: - 暂停

    func refreshPauseState() {
        var active = pauseUntilQuit
        if let until = config.pausedUntil {
            if until > Date() {
                active = true
            } else {
                config.pausedUntil = nil
            }
        }
        if active != isPaused { isPaused = active }
    }

    func pause(minutes: Int) {
        pauseUntilQuit = false
        config.pausedUntil = Date().addingTimeInterval(TimeInterval(minutes * 60))
        refreshPauseState()
    }

    func pauseUntilQuitNow() {
        pauseUntilQuit = true
        config.pausedUntil = nil
        refreshPauseState()
    }

    func resume() {
        pauseUntilQuit = false
        config.pausedUntil = nil
        refreshPauseState()
    }

    // MARK: - 切换引擎

    func handleActivation(bundleId: String?, name: String?, path: String?) {
        // 忽略本应用自身（打开设置窗口/菜单时不触发切换）
        guard bundleId != Bundle.main.bundleIdentifier else { return }

        frontmostBundleId = bundleId
        frontmostName = name ?? ""
        frontmostPath = path ?? ""

        // 记录最近使用的应用（供「常用应用」模块使用）
        if let bundleId, bundleId != Bundle.main.bundleIdentifier {
            var recent = config.recentApps.filter { $0 != bundleId }
            recent.insert(bundleId, at: 0)
            if recent.count > 30 { recent = Array(recent.prefix(30)) }
            if recent != config.recentApps { config.recentApps = recent }
        }

        if let bundleId, let path, !path.isEmpty {
            if config.seenApps[bundleId] != path {
                config.seenApps[bundleId] = path
                if !installedApps.contains(where: { $0.bundleId == bundleId }),
                   let app = AppScanner.makeApp(path: path) {
                    addInstalledApp(app)
                }
            }
        }

        refreshPauseState()
        currentSourceId = inputSourceService.currentSourceId
        refreshPermission()

        // 说明：实测 macOS 15 下 TISSelectInputSource 无需辅助功能权限即可生效，
        // 因此这里不因未授权而跳过切换（权限仅作为诊断信息保留）
        debounceWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.performSwitch(bundleId: bundleId)
        }
        debounceWork = work
        let delay = max(0.02, Double(config.settings.switchDelayMs) / 1000.0)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func mergeSeenApps() {
        for (bundleId, path) in config.seenApps where !installedApps.contains(where: { $0.bundleId == bundleId }) {
            if let app = AppScanner.makeApp(path: path) {
                installedApps.append(app)
            }
        }
        installedApps.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// 计算某应用应切换到的输入源；nil 表示不处理
    func targetSourceId(for bundleId: String) -> String? {
        if config.excludedBundleIds.contains(bundleId) { return nil }

        if let rule = config.rules.first(where: { $0.bundleId == bundleId }) {
            if rule.mode == "none" { return nil }
            if rule.mode == "specific", let id = rule.inputSourceId {
                if inputSources.contains(where: { $0.id == id }) { return id }
                // 规则指向的输入源已不存在 → 回退默认策略
            }
        }

        if config.defaultMode == "specific",
           let id = config.defaultInputSourceId,
           inputSources.contains(where: { $0.id == id }) {
            return id
        }
        return nil
    }

    private func performSwitch(bundleId: String?) {
        guard !isPaused, let bundleId else { return }
        guard let target = targetSourceId(for: bundleId) else { return }

        let current = inputSourceService.currentSourceId
        if current == target {
            currentSourceId = current
            return
        }

        if config.settings.ignoreSecureInput && IsSecureEventInputEnabled() {
            return
        }

        switchWithRetry(to: target, remaining: config.settings.retryCount, bundleId: bundleId)
    }

    private func switchWithRetry(to id: String, remaining: Int, bundleId: String) {
        guard let status = inputSourceService.select(id: id) else {
            lastError = "找不到输入源：\(id)"
            return
        }
        if status != noErr {
            NSLog("[InputSwitcher] TISSelectInputSource 返回 \(status)")
        }

        let delay = max(0.04, Double(config.settings.verifyDelayMs) / 1000.0)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            let now = self.inputSourceService.currentSourceId
            self.currentSourceId = now

            if now == id {
                self.recordSwitch(bundleId: bundleId)
                self.lastError = nil
            } else if remaining > 0 {
                self.switchWithRetry(to: id, remaining: remaining - 1, bundleId: bundleId)
            } else {
                let msg = "切换失败：目标 \(id)，当前 \(now ?? "未知")"
                self.lastError = msg
                NSLog("[InputSwitcher] \(msg)")
            }
        }
    }

    private func recordSwitch(bundleId: String) {
        var stats = config.stats
        stats.totalSwitches += 1
        stats.byApp[bundleId, default: 0] += 1
        let day = Self.dayFormatter.string(from: Date())
        stats.daily[day, default: 0] += 1
        config.stats = stats
    }
}
