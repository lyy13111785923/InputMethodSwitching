import AppKit
import Foundation

// 生成 App 图标：1024x1024 PNG
// 设计：圆角矩形左右分栏，左橙红「中」，右蓝「英」
let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
let px = 1024

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: px,
    pixelsHigh: px,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else { exit(1) }
rep.size = NSSize(width: px, height: px)

NSGraphicsContext.saveGraphicsState()
guard let gctx = NSGraphicsContext(bitmapImageRep: rep) else { exit(1) }
NSGraphicsContext.current = gctx
let ctx = gctx.cgContext

let s = CGFloat(px)
let inset: CGFloat = 100
let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
let radius = rect.width * 0.2237
let shape = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
let space = CGColorSpaceCreateDeviceRGB()

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [r / 255, g / 255, b / 255, a])!
}

// 裁剪到圆角矩形
ctx.saveGState()
ctx.addPath(shape)
ctx.clip()

// 左半：橙红渐变（中）
let leftGrad = CGGradient(colorsSpace: space, colors: [
    rgb(255, 138, 76), rgb(255, 69, 58)
] as CFArray, locations: [0, 1])!
ctx.saveGState()
ctx.clip(to: CGRect(x: rect.minX, y: rect.minY, width: rect.width / 2, height: rect.height))
ctx.drawLinearGradient(leftGrad,
                       start: CGPoint(x: rect.minX, y: rect.maxY),
                       end: CGPoint(x: rect.midX, y: rect.minY),
                       options: [])
ctx.restoreGState()

// 右半：蓝色渐变（英）
let rightGrad = CGGradient(colorsSpace: space, colors: [
    rgb(94, 168, 255), rgb(37, 99, 235)
] as CFArray, locations: [0, 1])!
ctx.saveGState()
ctx.clip(to: CGRect(x: rect.midX, y: rect.minY, width: rect.width / 2, height: rect.height))
ctx.drawLinearGradient(rightGrad,
                       start: CGPoint(x: rect.midX, y: rect.maxY),
                       end: CGPoint(x: rect.maxX, y: rect.minY),
                       options: [])
ctx.restoreGState()

// 顶部柔和白色高光
let sheen = CGGradient(colorsSpace: space, colors: [
    rgb(255, 255, 255, 0.22), rgb(255, 255, 255, 0.0)
] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(sheen,
                       start: CGPoint(x: rect.midX, y: rect.maxY),
                       end: CGPoint(x: rect.midX, y: rect.midY + rect.height * 0.05),
                       options: [])

// 中间分隔线
ctx.setStrokeColor(rgb(255, 255, 255, 0.38))
ctx.setLineWidth(8)
ctx.move(to: CGPoint(x: rect.midX, y: rect.minY + 28))
ctx.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - 28))
ctx.strokePath()

ctx.restoreGState()

// 内描边（只画在形状内侧，避免外溢白边）
ctx.saveGState()
ctx.addPath(shape)
ctx.clip()
ctx.addPath(shape)
ctx.setStrokeColor(rgb(255, 255, 255, 0.30))
ctx.setLineWidth(16)
ctx.strokePath()
ctx.restoreGState()

// 文字
func drawCentered(_ text: String, in box: CGRect, fontSize: CGFloat) {
    let font = NSFont(name: "PingFangSC-Semibold", size: fontSize)
        ?? NSFont.systemFont(ofSize: fontSize, weight: .semibold)
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor.white,
        .paragraphStyle: style
    ]
    let str = NSAttributedString(string: text, attributes: attrs)
    let sz = str.size()
    let origin = CGPoint(x: box.midX - sz.width / 2, y: box.midY - sz.height / 2 + 8)
    str.draw(at: origin)
}

let halfW = rect.width / 2
drawCentered("中", in: CGRect(x: rect.minX, y: rect.minY, width: halfW, height: rect.height), fontSize: 380)
drawCentered("英", in: CGRect(x: rect.midX, y: rect.minY, width: halfW, height: rect.height), fontSize: 380)

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
try png.write(to: URL(fileURLWithPath: outputPath))
print("icon written: \(outputPath)")
