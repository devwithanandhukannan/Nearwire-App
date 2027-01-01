// Draws every platform's app icon from assets/icon.svg.
// Run from the repository root on macOS: swift tool/icons.swift
import AppKit

let svg = try String(contentsOfFile: "assets/icon.svg", encoding: .utf8)

/// `inset` is the transparent border, as a part of the width.
func png(_ pixels: Int, rounded: Bool = true, inset: Double = 0, opaque: Bool = false) -> Data {
    let source = rounded ? svg : svg.replacingOccurrences(of: "rx=\"232\"", with: "rx=\"0\"")
    let image = NSImage(data: Data(source.utf8))!
    let info = opaque ? CGImageAlphaInfo.noneSkipLast : .premultipliedLast
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info.rawValue)!
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    let edge = Double(pixels) * inset
    let side = Double(pixels) - 2 * edge
    image.draw(in: NSRect(x: edge, y: edge, width: side, height: side))
    return NSBitmapImageRep(cgImage: context.makeImage()!)
        .representation(using: .png, properties: [:])!
}

func write(_ data: Data, _ path: String) {
    try! data.write(to: URL(fileURLWithPath: path))
}

for (folder, pixels) in [("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192)] {
    write(png(pixels), "android/app/src/main/res/mipmap-\(folder)/ic_launcher.png")
}

for pixels in [16, 32, 64, 128, 256, 512, 1024] {
    // Apple's macOS grid leaves a margin around the tile.
    write(png(pixels, inset: 100.0 / 1024), "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_\(pixels).png")
}

// iOS rounds the corners itself and rejects transparency.
let ios = "ios/Runner/Assets.xcassets/AppIcon.appiconset"
for file in try FileManager.default.contentsOfDirectory(atPath: ios) where file.hasSuffix(".png") {
    let old = NSBitmapImageRep(data: try Data(contentsOf: URL(fileURLWithPath: "\(ios)/\(file)")))!
    write(png(old.pixelsWide, rounded: false, opaque: true), "\(ios)/\(file)")
}

// A Windows .ico is a small directory followed by PNG images.
let sizes = [16, 24, 32, 48, 64, 128, 256]
let images = sizes.map { png($0) }
var ico = Data()
func le(_ value: Int, _ bytes: Int) {
    for i in 0..<bytes { ico.append(UInt8((value >> (8 * i)) & 0xff)) }
}
le(0, 2); le(1, 2); le(sizes.count, 2)
var offset = 6 + 16 * sizes.count
for (size, image) in zip(sizes, images) {
    le(size % 256, 1); le(size % 256, 1); le(0, 2)
    le(1, 2); le(32, 2); le(image.count, 4); le(offset, 4)
    offset += image.count
}
images.forEach { ico.append($0) }
write(ico, "windows/runner/resources/app_icon.ico")

write(png(256), "linux/runner/app_icon.png")
