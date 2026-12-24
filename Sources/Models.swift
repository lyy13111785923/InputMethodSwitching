import Foundation

// MARK: - 输入源

struct InputSourceInfo: Identifiable, Hashable {
    let id: String          // kTISPropertyInputSourceID
    let name: String        // 本地化名称
    let isIME: Bool         // 是否为输入法（非键盘布局）

    /// 是否属于中文输入源（用于菜单栏"中/英"显示与默认中文策略）
    var isChinese: Bool {
        let text = (id + " " + name).lowercased()
        let keywords = [
            "scim", "pinyin", "拼音", "双拼", "五笔", "注音", "仓颉", "简体", "繁体", "中文", "汉字",
            "sogou", "搜狗", "wetype", "微信输入法", "rime", "鼠须管", "baidu", "百度", "hanin", "华宇"
        ]
        return keywords.contains { text.contains($0) }
    }
}

// MARK: - 应用规则

struct AppRule: Codable, Hashable, Identifiable {
    var bundleId: String
    var appName: String
    var mode: String            // "specific" | "none"
    var inputSourceId: String?

    var id: String { bundleId }
}

struct InstalledApp: Identifiable, Hashable {
    let bundleId: String
    let name: String
    let path: String

    var id: String { bundleId }
}

// MARK: - 设置与统计

struct AppSettings: Codable, Hashable {
    var switchDelayMs: Int = 120     // 激活后的防抖延迟
    var verifyDelayMs: Int = 120     // 切换后校验延迟
    var retryCount: Int = 2          // 失败重试次数
    var ignoreSecureInput: Bool = true
    var statusStyle: String = "text"        // "text" | "custom" | "dot" | "keyboard"
    var customStatusText: String = "晚"      // 自定义文字样式下的中文状态文字
    var statusFontSize: Double = 13          // 菜单栏图标字号

    enum CodingKeys: String, CodingKey {
        case switchDelayMs, verifyDelayMs, retryCount, ignoreSecureInput
        case statusStyle, customStatusText, statusFontSize
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switchDelayMs = try c.decodeIfPresent(Int.self, forKey: .switchDelayMs) ?? 120
        verifyDelayMs = try c.decodeIfPresent(Int.self, forKey: .verifyDelayMs) ?? 120
        retryCount = try c.decodeIfPresent(Int.self, forKey: .retryCount) ?? 2
        ignoreSecureInput = try c.decodeIfPresent(Bool.self, forKey: .ignoreSecureInput) ?? true
        statusStyle = try c.decodeIfPresent(String.self, forKey: .statusStyle) ?? "text"
        customStatusText = try c.decodeIfPresent(String.self, forKey: .customStatusText) ?? "晚"
        statusFontSize = try c.decodeIfPresent(Double.self, forKey: .statusFontSize) ?? 13
    }
}

struct Stats: Codable, Hashable {
    var totalSwitches: Int = 0
    var byApp: [String: Int] = [:]
    var daily: [String: Int] = [:]

    enum CodingKeys: String, CodingKey {
        case totalSwitches, byApp, daily
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        totalSwitches = try c.decodeIfPresent(Int.self, forKey: .totalSwitches) ?? 0
        byApp = try c.decodeIfPresent([String: Int].self, forKey: .byApp) ?? [:]
        daily = try c.decodeIfPresent([String: Int].self, forKey: .daily) ?? [:]
    }
}

// MARK: - 配置

struct Config: Codable {
    var version: Int = 1
    var rules: [AppRule] = []
    var defaultMode: String = "none"          // "none" | "specific"
    var defaultInputSourceId: String? = nil
    var excludedBundleIds: [String] = ["com.apple.loginwindow", "com.apple.ScreenSaver.Engine"]
    var pausedUntil: Date? = nil
    var settings: AppSettings = AppSettings()
    var stats: Stats = Stats()
    var seenApps: [String: String] = [:]      // bundleId -> path（曾作为前台出现过的应用）
    var recentApps: [String] = []             // 最近使用过的 bundleId，最新在前

    enum CodingKeys: String, CodingKey {
        case version, rules, defaultMode, defaultInputSourceId, excludedBundleIds
        case pausedUntil, settings, stats, seenApps, recentApps
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        rules = try c.decodeIfPresent([AppRule].self, forKey: .rules) ?? []
        defaultMode = try c.decodeIfPresent(String.self, forKey: .defaultMode) ?? "none"
        defaultInputSourceId = try c.decodeIfPresent(String.self, forKey: .defaultInputSourceId)
        excludedBundleIds = try c.decodeIfPresent([String].self, forKey: .excludedBundleIds)
            ?? ["com.apple.loginwindow", "com.apple.ScreenSaver.Engine"]
        pausedUntil = try c.decodeIfPresent(Date.self, forKey: .pausedUntil)
        settings = try c.decodeIfPresent(AppSettings.self, forKey: .settings) ?? AppSettings()
        stats = try c.decodeIfPresent(Stats.self, forKey: .stats) ?? Stats()
        seenApps = try c.decodeIfPresent([String: String].self, forKey: .seenApps) ?? [:]
        recentApps = try c.decodeIfPresent([String].self, forKey: .recentApps) ?? []
    }
}
