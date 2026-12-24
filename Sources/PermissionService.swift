import AppKit
import ApplicationServices
import Foundation

enum PermissionService {
    static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// 弹出系统授权提示（会引导到 系统设置 → 隐私与安全性 → 辅助功能）
    static func request() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openSystemSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }
}
