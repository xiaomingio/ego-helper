// 文件说明: 用 AppKit 绘制应用图标并生成标准 macOS iconset。
import AppKit
import Foundation

let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let image = NSImage(size: NSSize(width: pixels, height: pixels))
        image.lockFocus()
        let unit = CGFloat(pixels) / 1024
        NSColor(calibratedRed: 0.10, green: 0.37, blue: 0.80, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: 56*unit, y: 56*unit, width: 912*unit, height: 912*unit),
                     xRadius: 205*unit, yRadius: 205*unit).fill()
        for index in 0..<3 {
            let y = CGFloat(260 + index * 185) * unit
            NSColor.white.withAlphaComponent(index == 1 ? 1 : 0.55).setFill()
            NSBezierPath(roundedRect: NSRect(x: 260*unit, y: y, width: 504*unit, height: 135*unit),
                         xRadius: 38*unit, yRadius: 38*unit).fill()
        }
        image.unlockFocus()
        let bitmap = NSBitmapImageRep(data: image.tiffRepresentation!)!
        let suffix = scale == 2 ? "@2x" : ""
        try bitmap.representation(using: .png, properties: [:])!.write(
            to: directory.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
