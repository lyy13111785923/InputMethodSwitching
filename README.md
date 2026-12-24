# 晚星输入法智能切换（macOS 本地版）

按应用自动切换输入法：进入 Terminal 自动切英文，进入微信/QQ 自动切中文。纯本地运行，不联网，无需 Xcode。

## 快速开始

```bash
# 仅构建
./build.sh

# 构建并启动
./build.sh --run

# 命令行自检（列出输入源 / 权限 / 应用数量，不启动界面）
./build/晚星输入法智能切换.app/Contents/MacOS/InputSwitcher --selftest
```

首次运行：
1. 启动后设置窗口会自动弹出；应用为纯菜单栏模式（不在 Dock 显示图标），仅通过顶部菜单栏的「中 / 英」状态图标交互。
2. 在应用列表里给每个应用选择输入法（或菜单栏图标 →「为当前应用指定输入法」）。
3. 切换到其他应用即可自动生效。

> 无需辅助功能授权：实测 macOS 15 下 `TISSelectInputSource` 无需该权限即可切换输入源。应用以 `LSUIElement` 常驻菜单栏，关闭设置窗口后仍在后台工作；点击菜单栏状态图标 →「打开设置…」即可重新打开窗口，再次双击 `build/晚星输入法智能切换.app` 也会弹出设置窗口。
>
> 快捷键：`⌘W` 关闭设置窗口（应用继续后台运行）、`⌘Q` 退出应用、`⌘,` 打开设置、`⌘M` 最小化窗口。

## 签名身份（固定，跨重新编译不变）

`./build.sh` 会自动使用本地自签名证书 `InputSwitcher Local Signer` 签名，无需 Apple 开发者账号：

- 证书与私钥存放在独立钥匙串 `~/Library/Keychains/InputSwitcherSigning.keychain-db`
- 钥匙串密码保存在 `scripts/signing-keychain.pass`（权限 600，仅本机使用）
- 证书已设为代码签名受信任；`codesign -d -r -` 的指定要求为
  `identifier "local.inputswitcher" and certificate root = H"7955ad..."`，重新编译不会变化
- 如需重建证书（换机器时）：运行 `scripts/setup_signing.sh`
- 若某次系统弹窗询问钥匙串密码，填 `scripts/signing-keychain.pass` 里的内容并选「始终允许」

## 功能（M1 MVP）

- 菜单栏常驻：图标显示「中 / 英 / 停」，点击弹出菜单；图标样式可在通用设置自定义（中/英文字、自定义文字、圆点、键盘图标，文字样式可调字号）
- 应用列表：分段切换「常用应用 / 全部应用」；常用应用按「已配置规则 / 最近使用 / 推荐常用」分组展示（最近使用自动记录，最多 30 个）；全部应用支持搜索、仅显示已配置；每行含图标、名称、Bundle ID、输入法下拉框；`+` 手动添加应用，`-` 或右键清除规则
- 规则模式：跟随默认 / 不处理 / 指定输入源；`+` 手动添加应用，`-` 清除所选规则，右键清除规则
- 切换引擎：激活监听 + 防抖 + 切换后校验 + 失败重试 + 安全输入跳过 + 忽略自身
- 全局默认策略（通用设置）
- 暂停自动切换：30 分钟 / 1 小时 / 2 小时 / 暂停到退出
- 累计切换次数统计
- 开机自动启动：登录时后台静默运行（不弹窗口），写入 `~/Library/LaunchAgents/local.inputswitcher.plist`；可在通用设置开关
- 配置存储：`~/Library/Application Support/InputSwitcher/config.json`

## 目录结构

```
Sources/
  main.swift                入口（含 --selftest）
  Models.swift              数据模型与配置
  InputSourceService.swift  TIS 输入源枚举/查询/切换
  AppScanner.swift          扫描已安装应用
  PermissionService.swift   辅助功能权限
  AppState.swift            全局状态 + 切换引擎 + 持久化
  StatusBarController.swift 菜单栏图标与菜单
  AppDelegate.swift         应用生命周期、设置窗口
  SettingsView.swift        SwiftUI 设置界面
Resources/Info.plist        App 配置（LSUIElement=true，CFBundleIconFile=AppIcon）
Resources/AppIcon.icns      应用图标（左橙红「中」右蓝「英」，Finder 中显示；Dock 不显示）
build.sh                    编译 → 打包 .app → 自签名证书签名
scripts/make_icon.swift     用代码绘制 1024 图标（AppKit/CoreGraphics）
scripts/make_icns.sh        生成 PNG → 各尺寸 iconset → AppIcon.icns
scripts/setup_signing.sh    初始化本地自签名代码签名证书（独立钥匙串）
scripts/signing-keychain.pass  签名钥匙串密码（600 权限，本机）
```

## 已知限制

- 无法控制拼音输入法内部的「中/英」模式（Shift 切换那一层），只能切到该输入法
- 虚拟机（Parallels 等）内的 App 对宿主不可见，只能整体绑定虚拟机
- 如果同时装了其他输入法自动切换工具（如 AutoSwitchInput Lite），可能互相抢切换，建议只保留一个
- 开机自启（已实现，通用设置可开关）：登录时通过 LaunchAgent 静默启动；plist 记录当前 App 路径，若把 App 移动到 `/Applications`，从新位置打开一次会自动刷新路径。命令行：`InputSwitcher --login on|off`
- 统计页、导入导出、跟随上次使用为后续版本（P1）
