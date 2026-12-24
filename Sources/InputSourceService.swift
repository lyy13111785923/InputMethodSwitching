import Carbon
import Foundation

/// 封装 Carbon Text Input Sources（TIS）API：枚举、查询、切换输入源
final class InputSourceService {
    private var refs: [String: TISInputSource] = [:]

    var currentSourceId: String? {
        guard let src = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return Self.string(src, kTISPropertyInputSourceID)
    }

    /// 枚举系统当前已启用且可切换的键盘输入源
    func reload() -> [InputSourceInfo] {
        refs.removeAll()
        var result: [InputSourceInfo] = []
        var seen = Set<String>()

        guard let list = TISCreateInputSourceList(nil, false)?.takeRetainedValue() else { return [] }
        let count = CFArrayGetCount(list)
        for i in 0..<count {
            guard let raw = CFArrayGetValueAtIndex(list, i) else { continue }
            let src = Unmanaged<TISInputSource>.fromOpaque(raw).takeUnretainedValue()

            guard let id = Self.string(src, kTISPropertyInputSourceID) else { continue }
            let category = Self.string(src, kTISPropertyInputSourceCategory) ?? ""
            guard category == (kTISCategoryKeyboardInputSource as String) else { continue }
            guard Self.bool(src, kTISPropertyInputSourceIsEnabled),
                  Self.bool(src, kTISPropertyInputSourceIsSelectCapable) else { continue }
            guard seen.insert(id).inserted else { continue }

            let name = Self.string(src, kTISPropertyLocalizedName) ?? id
            let type = Self.string(src, kTISPropertyInputSourceType) ?? ""
            let isIME = type != (kTISTypeKeyboardLayout as String)

            refs[id] = src
            result.append(InputSourceInfo(id: id, name: name, isIME: isIME))
        }
        return result
    }

    /// 切换输入源。返回 nil 表示找不到该输入源
    @discardableResult
    func select(id: String) -> OSStatus? {
        if refs.isEmpty { _ = reload() }
        guard let src = refs[id] else { return nil }
        return TISSelectInputSource(src)
    }

    // MARK: - 属性读取

    private static func string(_ src: TISInputSource, _ key: CFString) -> String? {
        guard let ptr = TISGetInputSourceProperty(src, key) else { return nil }
        let value = Unmanaged<CFTypeRef>.fromOpaque(UnsafeRawPointer(ptr)).takeUnretainedValue()
        return value as? String
    }

    private static func bool(_ src: TISInputSource, _ key: CFString) -> Bool {
        guard let ptr = TISGetInputSourceProperty(src, key) else { return false }
        let value = Unmanaged<CFTypeRef>.fromOpaque(UnsafeRawPointer(ptr)).takeUnretainedValue()
        return (value as? Bool) ?? false
    }
}
