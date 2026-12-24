import AppKit

// 命令行开关开机自启：--login on / --login off
if let idx = CommandLine.arguments.firstIndex(of: "--login"), idx + 1 < CommandLine.arguments.count {
    let on = CommandLine.arguments[idx + 1] == "on"
    LaunchAgentManager.setEnabled(on)
    print("开机自启：\(LaunchAgentManager.isEnabled ? "已开启" : "已关闭")（\(LaunchAgentManager.plistURL.path)）")
    exit(0)
}

// 命令行自检：列出输入源与权限状态（不启动 GUI）
if CommandLine.arguments.contains("--selftest") {
    let service = InputSourceService()
    let sources = service.reload()
    print("可切换输入源：\(sources.count) 个")
    for s in sources {
        print("  \(s.isChinese ? "[中]" : "[英]") \(s.name)  id=\(s.id)  ime=\(s.isIME)")
    }
    print("当前输入源：\(service.currentSourceId ?? "未知")")
    print("辅助功能权限：\(PermissionService.isTrusted ? "已授权" : "未授权")")
    print("已安装应用：\(AppScanner.scan().count) 个")
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
