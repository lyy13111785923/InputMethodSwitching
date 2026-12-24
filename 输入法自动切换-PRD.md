# 输入法自动切换（macOS）产品需求文档 PRD

- 文档版本：v0.1（需求初稿）
- 日期：2026-12-23
- 目标平台：macOS，Apple Silicon（M1 Pro 原生 arm64），建议兼容 Intel（Universal）
- 形态：菜单栏常驻应用（LSUIElement，无 Dock 图标）
- 参考形态：截图中的"应用列表 + 每应用绑定输入法"工具（含切换次数统计）

---

## 1. 项目背景与目标

### 1.1 背景
macOS 系统不会按应用记忆输入法状态：在终端写命令时切到英文，切到聊天软件又要手动切回中文，每天重复几十次。用户希望有一个轻量工具，能识别当前前台应用，并自动把输入法切到该应用预设的状态。

### 1.2 产品目标
- 打开任意 App 的瞬间，输入法自动变为该 App 预设的输入源（如 Terminal → ABC，QQ → 简体拼音）。
- 支持用户自由维护"应用 → 输入源"规则，开箱即用、可暂停、可统计。
- 全程本地运行，零网络请求、零数据上传。

### 1.3 非目标（本期不做）
- 不接管、不改造输入法本身（不做输入法、不处理候选词）。
- 不控制拼音输入法内部的"中/英"模式（见 9.3 限制说明）。
- 不做 Windows / iOS 版本。
- 不做云同步、账号体系。

---

## 2. 可行性结论（技术预研）

**结论：可实现，无系统性障碍。**

| 能力 | 系统方案 | 说明 |
|---|---|---|
| 监听前台 App 切换 | `NSWorkspace.shared.notificationCenter` 的 `didActivateApplicationNotification` | 系统公开 API，可拿到 `bundleIdentifier`、`localizedName`、`processIdentifier`、图标 |
| 获取当前输入源 | `TISCopyCurrentKeyboardInputSource()` | Carbon HIToolbox 公开 API |
| 枚举可用输入源 | `TISCreateInputSourceList(nil, false)` | 按 `kTISPropertyInputSourceID`、`kTISPropertyLocalizedName`、`kTISPropertyInputSourceCategory` 过滤 |
| 切换输入源 | `TISSelectInputSource(_:)` | 切换后可用 `TISCopyCurrentKeyboardInputSource` 校验是否生效 |
| 输入源增删监听 | `kTISNotifyEnabledKeyboardInputSourcesChangedNotification` | 用户安装/卸载第三方输入法后刷新列表 |
| 安全输入检测 | `IsSecureEventInputEnabled()` | 密码框/锁屏状态下跳过切换 |
| 开机自启 | `SMAppService.mainApp`（macOS 13+） | 无需登录项 helper |
| 权限 | 辅助功能（Accessibility） | `AXIsProcessTrustedWithOptions` 引导授权；这是唯一的系统授权项 |

**已知约束（2026-12-23 实测更新）：**
0. 在本机 macOS 15.3.2 上用独立 ad-hoc `.app` 实测：`TISSelectInputSource` 在**未授权辅助功能**时也能成功切换输入源（返回 0，当前输入源实际改变）。因此本地自用版**无需辅助功能授权**，权限引导不再作为前置条件。
1. 原计划中的辅助功能权限仅作为兼容性兜底：若未来系统版本拒绝无权限切换，再引导授权。App Sandbox 下切换受限，**保持关闭 App Sandbox、ad-hoc 签名本地运行**；若要上架 Mac App Store，需单独立项验证沙盒兼容性（风险项）。
2. `TISSelectInputSource` 切换第三方输入法偶发不生效（系统时序问题），必须做"延迟校验 + 重试"。
3. 自用场景也需要在"系统设置 → 隐私与安全性 → 辅助功能"手动勾选一次。

---

## 3. 目标用户与典型场景

| 场景 | 行为 |
|---|---|
| 程序员 | Terminal / iTerm2 / VS Code / Cursor 绑定 ABC，微信 / QQ 绑定简体拼音 |
| 办公沟通 | 飞书 / 企业微信 / 邮件绑定中文，浏览器按习惯绑定（截图里 Edge 绑简体拼音） |
| 设计/剪辑 | Figma / PS 快捷键为英文，绑定 ABC；访达、日历按中文 |
| 临时需求 | 用户按 Caps 手动切换后，不希望被立刻"改回去"（见 4.5） |

---

## 4. 功能需求

优先级：**P0 = MVP 必须**，P1 = 首个正式版，P2 = 后续迭代。

### 4.1 菜单栏常驻（P0）
- 菜单栏显示图标，图标上/旁体现当前输入状态（中 / 英 或 当前输入源简写）。
- 点击弹出菜单：
  - 当前 App 名称 + 图标 + 当前输入源
  - 为当前 App 快速选择绑定输入源（下拉）
  - 常用 App 快捷列表（已配置规则的）
  - 暂停自动切换（30 分钟 / 1 小时 / 本次登录 / 直到手动恢复）
  - 打开设置… / 退出

### 4.2 应用规则管理（P0）
- 自动发现：扫描 `/Applications`、`/System/Applications`、`~/Applications` 下的应用（读取 `Info.plist` 的 `CFBundleIdentifier`、`CFBundleName`、图标），并合并"历史前台激活过的 App"。
- 列表字段（对齐参考截图）：应用图标 | 程序名称 | 输入法下拉框。
- 每个 App 的绑定模式：
  - **指定输入源**：从系统已启用的输入源中选一个（如 ABC / 简体拼音 / 搜狗拼音）。
  - **跟随上次使用**（P1）：记录该 App 上一次被手动切换到的输入源，下次进入自动恢复。
  - **不处理 / 排除**：不做任何切换。
- 支持手动 `+`（从已安装应用中选择）与 `-`（移除规则）。
- 支持搜索/筛选，支持按"已配置 / 全部"过滤。
- 列表底部显示"切换次数"累计统计（对齐截图），点击可看简单统计（P1：今日切换、Top App）。

### 4.3 切换引擎（P0）
1. 收到 `didActivateApplicationNotification`。
2. **忽略自身**（本 App 的设置窗口/菜单栏激活不触发切换）。
3. **防抖合并**：约 100–150ms 窗口内的连续切换只处理最后一次。
4. 规则匹配顺序：`bundleId` 精确匹配 → 全局默认策略。
5. 若当前输入源已等于目标 → 不操作，仅记录命中。
6. 若 `IsSecureEventInputEnabled()` 为真 → 跳过（可配置）。
7. 调用 `TISSelectInputSource(target)`。
8. 延迟约 80–150ms 后校验当前输入源；不匹配则重试，最多 2–3 次；仍失败则记录日志并在菜单栏给出一次非侵入提示。
9. 成功后 `totalSwitches += 1`，记录时间戳。

**全局默认策略**（P0）：
- 跟随系统当前（不干预）
- 默认英文（如 ABC）
- 默认中文（用户指定一个中文输入源）

**生效时机**（P1）：可配置"立即 / 延迟 N ms"。

### 4.4 输入源管理（P1）
- 展示系统已启用的全部输入源，分为"键盘布局"和"输入法"两类。
- 允许标记"中文输入源"（决定菜单栏中/英状态显示、默认中文策略的可选项）。
- 输入源被系统禁用/卸载时自动降级：规则指向不存在的输入源 → 回退全局默认并提示用户重新选择。

### 4.5 手动切换与暂停（P0）
- 用户手动切换输入法后（通过 Caps Lock / Ctrl+Space / 菜单栏），**在同一 App 内不被自动改回**；只在 App 再次激活时按规则切换。
- 暂停期间不执行任何切换，菜单栏图标显示暂停态。
- 支持排除列表：指定 App（如系统弹窗、登录界面、录屏工具）永不切换。

### 4.6 权限引导与自检（P0）
- 首次启动引导页：说明用途 → 点击"授权辅助功能" → 打开系统设置对应面板 → 检测到授权后自动继续。
- 权限被撤销时菜单栏提示并可一键重新授权。
- 自检页（P1）：显示辅助功能状态、当前输入源、规则命中情况、最近 20 条切换日志（本地内存/滚动文件）。

### 4.7 设置（P1）
- 通用：开机自启、菜单栏显示方式（图标 / 图标+文字）、切换延迟、重试次数、是否忽略安全输入。
- 规则：导入 / 导出 JSON 配置（便于迁移和备份）。
- 关于：版本、检查更新（可选 Sparkle，P2）、开源许可。

### 4.8 统计（P1）
- 累计切换次数（P0 即可有计数）。
- 每日切换次数、按 App 的切换次数 Top 列表（P1）。
- 数据仅存本地（`Application Support` 下的 JSON / SQLite）。

---

## 5. 非功能需求

| 维度 | 要求 |
|---|---|
| 兼容性 | macOS 13 Ventura 及以上（最低可评估降到 12）；Apple Silicon 原生 arm64，Intel 可用 Universal |
| 性能 | 常驻内存 < 80MB；空闲 CPU ≈ 0%；App 切换 → 输入法切换完成 < 250ms（不含系统自身延迟） |
| 稳定性 | 切换引擎异常不崩溃；输入源 API 失败走重试与降级；连续快速切换 50 次不丢状态 |
| 隐私 | 不联网、不收集任何数据、不申请输入监控权限；配置与日志全部本地 |
| 权限 | 仅申请辅助功能（Accessibility） |
| 可维护性 | 规则存储版本化（带 schema version），便于后续升级迁移 |
| 本地化 | 简体中文（默认）+ 英文（P1） |

---

## 6. 技术方案建议

### 6.1 技术栈
- Swift 5.9+ / SwiftUI + AppKit 混合；Xcode 15+
- 菜单栏：`MenuBarExtra`（macOS 13+）或 `NSStatusItem`
- 输入源：`Carbon.HIToolbox` 的 `TIS*` 系列 C API（Swift 直接桥接）
- 存储：`Application Support/<BundleID>/config.json` + `UserDefaults`
- 零第三方依赖；更新器（Sparkle）列为可选
- 签名/分发：Developer ID Application + Notarization，输出 DMG；关闭 App Sandbox

### 6.2 模块划分
```
InputSwitcher/
├── App/            入口、AppDelegate、菜单栏 StatusItem
├── Core/
│   ├── InputSourceService.swift   枚举/查询/切换/校验/输入源变化通知
│   ├── AppMonitor.swift           NSWorkspace 激活监听 + 防抖
│   ├── SwitchEngine.swift         规则匹配、切换、重试、统计
│   ├── RuleStore.swift            规则读写、版本迁移、导入导出
│   └── PermissionService.swift    辅助功能授权检查与引导
├── Models/         AppRule, InputSource, GlobalPolicy, Settings, Stats
└── UI/             SettingsView(规则列表/通用/关于), MenuBarView, OnboardingView
```

### 6.3 核心数据模型（config.json）
```json
{
  "version": 1,
  "globalDefault": { "mode": "specific", "inputSourceId": "com.apple.keylayout.ABC" },
  "rules": [
    {
      "bundleId": "com.apple.Terminal",
      "appName": "Terminal",
      "mode": "specific",
      "inputSourceId": "com.apple.keylayout.ABC",
      "enabled": true
    },
    {
      "bundleId": "com.tencent.xinWeChat",
      "appName": "微信",
      "mode": "specific",
      "inputSourceId": "com.apple.inputmethod.SCIM.ITABC",
      "enabled": true
    }
  ],
  "excludedBundleIds": ["com.apple.loginwindow"],
  "pausedUntil": null,
  "settings": {
    "switchDelayMs": 120,
    "retryCount": 2,
    "launchAtLogin": true,
    "ignoreSecureInput": true,
    "showStatusText": true
  },
  "stats": { "totalSwitches": 0, "byApp": {}, "daily": {} }
}
```

> 输入源 ID 以运行时枚举结果为准（`kTISPropertyInputSourceID`），不硬编码。常见示例：`com.apple.keylayout.ABC`、`com.apple.keylayout.US`、`com.apple.inputmethod.SCIM.ITABC`（简体拼音）、`com.apple.inputmethod.SCIM`、`com.apple.inputmethod.Pinyin`；第三方输入法 ID 各不相同，统一按枚举结果存储。

### 6.4 开发环境与构建（无需 Xcode，仅本地运行）

本机已安装 Command Line Tools（Swift 6.0.3 / macOS 15.3.2 / arm64），`swiftc` 可直接编译 SwiftUI + AppKit + Carbon，无需完整 Xcode：

```bash
# 1. 编译可执行文件（注意 @main 需要 -parse-as-library）
swiftc -O -parse-as-library Sources/*.swift -o build/InputSwitcher

# 2. 组装 .app 目录（Info.plist 需含 LSUIElement=true、CFBundleIdentifier 等）
# 3. ad-hoc 签名
codesign --force --deep --sign - build/InputSwitcher.app

# 4. 运行（首次需在 系统设置→隐私与安全性→辅助功能 勾选）
open build/InputSwitcher.app
```

- 提供 `build.sh` 一键完成"编译 → 打包 .app → 签名 → 打开"。
- 无 Xcode 的差异：无预览/断点调试器/Interface Builder；本项目 UI 全部 SwiftUI 代码，不依赖 IB，调试用 `print` + 本地日志文件即可。
- 开机自启：ad-hoc 签名下 `SMAppService` 可能不可靠，改用 `~/Library/LaunchAgents/*.plist`。
- 备选验证路线（不编译）：Hammerspoon（`hs.application.watcher` + `hs.keycodes.setSourceID`）几十行 Lua 即可验证核心逻辑。

### 6.5 关键伪代码
```swift
func handleActivation(_ app: NSRunningApplication) {
    guard app.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
    debounce(120) {
        guard !isPaused, !isExcluded(app) else { return }
        guard let target = ruleStore.targetInputSource(for: app) else { return }
        if inputSourceService.current?.id == target.id { return }
        if settings.ignoreSecureInput && IsSecureEventInputEnabled() { return }
        switchWithRetry(to: target, retries: settings.retryCount)
    }
}

func switchWithRetry(to target: InputSource, retries: Int) {
    TISSelectInputSource(target.ref)
    after(0.12) {
        if inputSourceService.current?.id != target.id, retries > 0 {
            switchWithRetry(to: target, retries: retries - 1)
        } else if inputSourceService.current?.id == target.id {
            stats.recordSwitch(for: frontmostBundleId)
        }
    }
}
```

---

## 7. 界面清单

| 界面 | 内容 | 优先级 |
|---|---|---|
| 引导页 | 功能说明 + 授权辅助功能 + 完成 | P0 |
| 菜单栏弹窗 | 当前 App、快速绑定、暂停、设置、退出 | P0 |
| 规则列表（主界面） | 图标 / 程序名称 / 输入法下拉；底部 `+` `-`、切换次数、设置齿轮 | P0 |
| 通用设置 | 自启、延迟、重试、默认策略、排除列表、导入导出 | P1 |
| 统计页 | 累计/今日切换、Top App | P1 |
| 自检/日志页 | 权限状态、最近切换日志 | P1 |
| 关于页 | 版本、更新 | P2 |

---

## 8. 里程碑与验收

| 阶段 | 内容 | 产出 | 建议工期 |
|---|---|---|---|
| M0 技术验证 | 枚举输入源、切换、权限申请、监听 App 激活的最小 Demo | 可运行 Demo | 1–2 天 |
| M1 MVP | 菜单栏 + 规则列表 + 切换引擎 + 持久化 + 权限引导 | 可日常使用的 .app | 3–5 天 |
| M2 体验完善 | 通用设置、暂停、统计、开机自启、导入导出、排除列表、图标 | 首个正式版 | 3–5 天 |
| M3 增强（可选） | 跟随上次使用、按窗口规则、自动学习、Sparkle 更新 | 迭代版 | 按需 |

**MVP 验收标准：**
1. 授权辅助功能后，切换 Terminal → 输入法为 ABC；切换微信 → 输入法为简体拼音，10 次连续切换成功率 ≥ 95%。
2. 快速 Cmd+Tab 连续切 5 个 App，最终停留在目标 App 的预设输入源，无错乱。
3. 密码输入框聚焦时（安全输入开启）不触发切换。
4. 关闭并重启应用，规则与统计完整保留。
5. 菜单栏可一键暂停/恢复；暂停期间不切换。
6. 应用空闲时 CPU < 1%，内存 < 80MB。
7. 无任何网络请求。

---

## 9. 风险与限制

| # | 风险/限制 | 影响 | 应对 |
|---|---|---|---|
| 9.1 | 辅助功能权限 + 沙盒限制，无法直接上 Mac App Store | 分发渠道受限 | 先做 Developer ID 直接分发；上架需求单独立项验证 |
| 9.2 | `TISSelectInputSource` 偶发不生效 | 切换失败 | 延迟校验 + 重试 + 降级 + 日志 |
| 9.3 | 拼音输入法内部的"中/英"状态（Shift 切换）不在 TIS 层，无法直接控制 | 只能保证"选中了拼音输入法"，不能保证其处于中文模式 | 文档明示；V2 可评估模拟 Shift 或引导用户在输入法内设置默认中文 |
| 9.4 | 第三方输入法 ID / 名称随版本变化 | 规则失效 | 运行时枚举 + 按 ID 匹配 + 失效回退并提示 |
| 9.5 | 虚拟机（Parallels 等）内前台 App 对宿主不可见 | 只能按 Parallels 整体绑定 | 文档说明，规则里对 Parallels 单独设默认 |
| 9.6 | 与同类工具（SwitchKey、Input Source Pro、Raycast 输入源切换等）共存可能互相抢切换 | 状态抖动 | 检测到同类进程时提示；提供"暂停/退出"入口 |
| 9.7 | 系统升级导致 API 行为变化 | 兼容性 | 最低版本锁定 + 回归测试清单 |
| 9.8 | 全屏应用/多桌面切换时序差异 | 偶发漏切 | 激活通知 + 防抖窗口 + 必要时补一次校验 |

---

## 10. 待确认问题（需产品/用户拍板）

1. 目标最低系统版本：macOS 13 还是 12？
2. 分发方式：仅自用 / 开源 / Developer ID 独立分发 / 上架 App Store（影响沙盒方案）？
3. 是否需要"跟随上次使用"（自动记忆每个 App 最后用的输入源）作为核心卖点？
4. 是否需要商业化（授权码/专业版）？参考截图里有"升级到专业版"。
5. 界面语言仅中文，还是中英双语？
6. 是否需要按"窗口标题/URL"细分规则（如浏览器里不同站点不同输入法）？
