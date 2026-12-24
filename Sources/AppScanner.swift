import AppKit
import Foundation

/// 扫描本机已安装的 .app
enum AppScanner {
    static func scan() -> [InstalledApp] {
        let fm = FileManager.default
        let home = NSHomeDirectory()
        let dirs = [
            "/Applications",
            "/Applications/Utilities",
            "/System/Applications",
            "/System/Applications/Utilities",
            home + "/Applications"
        ]

        var seen = Set<String>()
        var apps: [InstalledApp] = []

        for dir in dirs {
            guard let entries = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for entry in entries where entry.hasSuffix(".app") {
                let path = dir + "/" + entry
                guard let app = makeApp(path: path) else { continue }
                if seen.insert(app.bundleId).inserted {
                    apps.append(app)
                }
            }
        }

        // 额外扫描 /Applications 下的一级子目录（例如 Adobe 系列）
        if let entries = try? fm.contentsOfDirectory(atPath: "/Applications") {
            for entry in entries {
                let sub = "/Applications/" + entry
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: sub, isDirectory: &isDir), isDir.boolValue, !entry.hasSuffix(".app") else { continue }
                guard let children = try? fm.contentsOfDirectory(atPath: sub) else { continue }
                for child in children where child.hasSuffix(".app") {
                    guard let app = makeApp(path: sub + "/" + child) else { continue }
                    if seen.insert(app.bundleId).inserted {
                        apps.append(app)
                    }
                }
            }
        }

        return apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func makeApp(path: String) -> InstalledApp? {
        guard let bundle = Bundle(path: path), let id = bundle.bundleIdentifier else { return nil }
        let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        return InstalledApp(bundleId: id, name: name, path: path)
    }
}
