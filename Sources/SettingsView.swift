import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 主设置窗口

enum ListTab: Hashable {
    case frequent
    case all
}

struct SettingsView: View {
    @EnvironmentObject var state: AppState
    @State private var searchText = ""
    @State private var onlyConfigured = false
    @State private var selectedBundleId: String?
    @State private var showGeneral = false
    @State private var tab: ListTab = .frequent

    private func matchesSearch(_ app: InstalledApp) -> Bool {
        guard !searchText.isEmpty else { return true }
        let q = searchText.lowercased()
        return app.name.lowercased().contains(q) || app.bundleId.lowercased().contains(q)
    }

    private var filteredApps: [InstalledApp] {
        state.installedApps.filter { app in
            if onlyConfigured && state.ruleValue(for: app.bundleId).isEmpty { return false }
            return matchesSearch(app)
        }
    }

    private var configuredIds: Set<String> {
        Set(state.config.rules.map { $0.bundleId })
    }

    /// 已配置规则的应用（按列表顺序）
    private var configuredApps: [InstalledApp] {
        state.installedApps.filter { configuredIds.contains($0.bundleId) && matchesSearch($0) }
    }

    /// 最近使用过、且尚未配置规则的应用
    private var recentApps: [InstalledApp] {
        var result: [InstalledApp] = []
        var seen = Set<String>()
        for id in state.config.recentApps where !configuredIds.contains(id) {
            guard seen.insert(id).inserted else { continue }
            guard let app = state.installedApps.first(where: { $0.bundleId == id }), matchesSearch(app) else { continue }
            result.append(app)
            if result.count >= 8 { break }
        }
        return result
    }

    /// 首次使用时展示的推荐常用应用
    private static let presetBundleIds: [String] = [
        "com.apple.finder", "com.tencent.xinWeChat", "com.tencent.qq", "com.apple.Safari",
        "com.google.Chrome", "com.microsoft.edgemac", "com.apple.Terminal", "com.googlecode.iterm2",
        "com.microsoft.VSCode", "com.apple.Notes", "com.apple.systempreferences",
        "com.alibaba.DingTalkMac", "com.bytedance.macos.feishu", "com.tencent.WeWorkMac"
    ]

    private var presetApps: [InstalledApp] {
        let excluded = configuredIds.union(recentApps.map { $0.bundleId })
        var result: [InstalledApp] = []
        for id in Self.presetBundleIds where !excluded.contains(id) {
            guard let app = state.installedApps.first(where: { $0.bundleId == id }), matchesSearch(app) else { continue }
            result.append(app)
            if result.count >= 8 { break }
        }
        return result
    }

    private var frequentCount: Int {
        configuredApps.count + recentApps.count + (recentApps.isEmpty ? presetApps.count : 0)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if state.isPaused { pausedBanner }
            controls
            Divider()
            appList
            Divider()
            footer
        }
        .frame(minWidth: 680, minHeight: 500)
        .sheet(isPresented: $showGeneral) {
            GeneralSettingsView().environmentObject(state)
        }
    }

    // MARK: 顶部

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "keyboard")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text("晚星输入法智能切换").font(.system(size: 17, weight: .semibold))
                Text("为每个应用指定进入时使用的输入法").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            if state.isPaused {
                Button("恢复自动切换") { state.resume() }.controlSize(.small)
            }
            Button {
                showGeneral = true
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .help("通用设置")
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var pausedBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "pause.circle.fill").foregroundStyle(.blue)
            Text("自动切换已暂停，期间不会切换输入法").font(.system(size: 12))
            Spacer()
            Button("恢复") { state.resume() }.controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.blue.opacity(0.10))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var controls: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("搜索应用名称或 Bundle ID", text: $searchText)
                    .textFieldStyle(.plain)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color(nsColor: .separatorColor), lineWidth: 0.5))
            .frame(width: 280)

            Picker("", selection: $tab) {
                Text("常用应用").tag(ListTab.frequent)
                Text("全部应用").tag(ListTab.all)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 180)

            if tab == .all {
                Toggle("仅显示已配置", isOn: $onlyConfigured).toggleStyle(.checkbox)
            }
            Spacer()
            Text(tab == .frequent ? "\(frequentCount) 个常用" : "\(filteredApps.count) 个应用")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    // MARK: 应用列表

    private var appList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if tab == .frequent {
                    frequentList
                } else {
                    ForEach(filteredApps) { app in
                        row(app)
                    }
                    if filteredApps.isEmpty {
                        emptyHint("没有匹配的应用")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var frequentList: some View {
        if configuredApps.isEmpty && recentApps.isEmpty && presetApps.isEmpty {
            emptyHint(searchText.isEmpty ? "还没有常用应用，在「全部应用」里配置或切换应用后会自动出现" : "没有匹配的应用")
        } else {
            if !configuredApps.isEmpty {
                sectionHeader("已配置规则", count: configuredApps.count)
                ForEach(configuredApps) { app in row(app) }
            }
            if !recentApps.isEmpty {
                sectionHeader("最近使用", count: recentApps.count)
                ForEach(recentApps) { app in row(app) }
            } else if !presetApps.isEmpty {
                sectionHeader("推荐常用", count: presetApps.count)
                ForEach(presetApps) { app in row(app) }
            }
        }
    }

    @ViewBuilder
    private func row(_ app: InstalledApp) -> some View {
        AppRow(app: app, isSelected: selectedBundleId == app.bundleId)
            .contentShape(Rectangle())
            .onTapGesture { selectedBundleId = app.bundleId }
            .contextMenu {
                Button("清除规则") {
                    state.clearRule(for: app.bundleId)
                    if selectedBundleId == app.bundleId { selectedBundleId = nil }
                }
            }
        Divider().padding(.leading, 54)
    }

    private func sectionHeader(_ title: String, count: Int) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            Text("\(count)").font(.system(size: 10)).foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    private func emptyHint(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .padding(.vertical, 40)
    }

    // MARK: 底部

    private var footer: some View {
        HStack(spacing: 10) {
            Text("累计切换 \(state.config.stats.totalSwitches) 次")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            if let err = state.lastError {
                Text(err).font(.system(size: 11)).foregroundStyle(.red).lineLimit(1)
            }
            Spacer()
            Button {
                addApp()
            } label: {
                Image(systemName: "plus")
            }
            .help("添加应用")

            Button {
                removeSelectedRule()
            } label: {
                Image(systemName: "minus")
            }
            .disabled(selectedBundleId == nil)
            .help("清除所选应用的规则")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        if panel.runModal() == .OK, let url = panel.url, let app = AppScanner.makeApp(path: url.path) {
            state.addInstalledApp(app)
            tab = .all
            selectedBundleId = app.bundleId
        }
    }

    private func removeSelectedRule() {
        guard let id = selectedBundleId else { return }
        state.clearRule(for: id)
    }
}

// MARK: - 单行应用

struct AppRow: View {
    @EnvironmentObject var state: AppState
    let app: InstalledApp
    let isSelected: Bool

    private var icon: NSImage {
        if app.path.isEmpty { return NSWorkspace.shared.icon(for: .application) }
        return NSWorkspace.shared.icon(forFile: app.path)
    }

    private var selection: Binding<String> {
        Binding(
            get: { state.ruleValue(for: app.bundleId) },
            set: { state.setRuleValue($0, for: app) }
        )
    }

    private var valueIsStale: Bool {
        let v = state.ruleValue(for: app.bundleId)
        return !v.isEmpty && v != "__none__" && !state.inputSources.contains { $0.id == v }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: icon)
                .resizable()
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.name).font(.system(size: 13)).lineLimit(1)
                Text(app.bundleId).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Picker("", selection: selection) {
                Text("跟随默认（\(state.defaultPolicyLabel)）").tag("")
                Text("不处理").tag("__none__")
                if valueIsStale {
                    Text("已失效").tag(state.ruleValue(for: app.bundleId))
                }
                ForEach(state.inputSources) { src in
                    Text(src.name).tag(src.id)
                }
            }
            .labelsHidden()
            .frame(width: 190)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(isSelected ? Color.accentColor.opacity(0.12) : Color.clear)
    }
}

// MARK: - 通用设置

struct GeneralSettingsView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("通用设置").font(.system(size: 16, weight: .semibold))

            settingRow("未配置应用的默认策略") {
                Picker("", selection: Binding(
                    get: { state.config.defaultMode },
                    set: { state.setDefaultMode($0) }
                )) {
                    Text("不处理").tag("none")
                    Text("指定输入法").tag("specific")
                }
                .labelsHidden()
                .frame(width: 180)
            }

            if state.config.defaultMode == "specific" {
                settingRow("默认输入法") {
                    Picker("", selection: Binding(
                        get: { state.config.defaultInputSourceId ?? "" },
                        set: { state.setDefaultSource($0) }
                    )) {
                        Text("请选择").tag("")
                        ForEach(state.inputSources) { src in
                            Text(src.name).tag(src.id)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 180)
                }
            }

            settingRow("开机自动启动（登录时后台静默运行）") {
                Toggle("", isOn: Binding(
                    get: { state.launchAtLogin },
                    set: { state.setLaunchAtLogin($0) }
                ))
                .labelsHidden()
            }

            settingRow("菜单栏图标样式") {
                Picker("", selection: Binding(
                    get: { state.config.settings.statusStyle },
                    set: { state.config.settings.statusStyle = $0 }
                )) {
                    Text("中 / 英 文字").tag("text")
                    Text("自定义文字").tag("custom")
                    Text("圆点").tag("dot")
                    Text("键盘图标").tag("keyboard")
                }
                .labelsHidden()
                .frame(width: 180)
            }

            if state.config.settings.statusStyle == "custom" {
                settingRow("中文状态显示文字（最多 2 个字）") {
                    TextField("如：晚", text: Binding(
                        get: { state.config.settings.customStatusText },
                        set: { state.config.settings.customStatusText = String($0.prefix(2)) }
                    ))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 120)
                }
            }

            if state.config.settings.statusStyle == "text" || state.config.settings.statusStyle == "custom" {
                settingRow("菜单栏文字大小") {
                    Stepper("\(Int(state.config.settings.statusFontSize)) pt", value: Binding(
                        get: { state.config.settings.statusFontSize },
                        set: { state.config.settings.statusFontSize = $0 }
                    ), in: 10...20, step: 1)
                }
            }

            settingRow("安全输入时跳过切换") {
                Toggle("", isOn: Binding(
                    get: { state.config.settings.ignoreSecureInput },
                    set: { state.config.settings.ignoreSecureInput = $0 }
                ))
                .labelsHidden()
            }

            settingRow("切换延迟（防抖）") {
                Stepper("\(state.config.settings.switchDelayMs) ms", value: Binding(
                    get: { state.config.settings.switchDelayMs },
                    set: { state.config.settings.switchDelayMs = $0 }
                ), in: 0...500, step: 20)
            }

            settingRow("切换后校验延迟") {
                Stepper("\(state.config.settings.verifyDelayMs) ms", value: Binding(
                    get: { state.config.settings.verifyDelayMs },
                    set: { state.config.settings.verifyDelayMs = $0 }
                ), in: 40...500, step: 20)
            }

            settingRow("失败重试次数") {
                Stepper("\(state.config.settings.retryCount) 次", value: Binding(
                    get: { state.config.settings.retryCount },
                    set: { state.config.settings.retryCount = $0 }
                ), in: 0...5)
            }

            Divider()

            HStack {
                Button("重置统计") { state.resetStats() }
                Button("打开配置文件夹") {
                    NSWorkspace.shared.activateFileViewerSelecting([state.configFileURL])
                }
                Spacer()
                Button("完成") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 480)
    }

    private func settingRow<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(title).font(.system(size: 12))
            Spacer()
            content()
        }
    }
}
