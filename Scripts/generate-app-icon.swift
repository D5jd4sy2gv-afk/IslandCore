import AppKit
import CoreGraphics
import Foundation

let size = 1024
let colorSpace = CGColorSpaceCreateDeviceRGB()
guard let context = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fatalError("Unable to create icon drawing context")
}

let bounds = CGRect(x: 0, y: 0, width: size, height: size)
let colors = [
    CGColor(red: 0.20, green: 0.13, blue: 0.52, alpha: 1),
    CGColor(red: 0.30, green: 0.31, blue: 0.86, alpha: 1),
    CGColor(red: 0.12, green: 0.62, blue: 0.78, alpha: 1)
] as CFArray
let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0, 0.55, 1])!
context.drawLinearGradient(gradient, start: CGPoint(x: 90, y: 950), end: CGPoint(x: 930, y: 70), options: [])

func glow(_ center: CGPoint, radius: CGFloat, color: CGColor) {
    let components = color.components ?? [1, 1, 1, 0.3]
    let inner = CGColor(colorSpace: colorSpace, components: [components[0], components[1], components[2], 0.32])!
    let outer = CGColor(colorSpace: colorSpace, components: [components[0], components[1], components[2], 0])!
    let g = CGGradient(colorsSpace: colorSpace, colors: [inner, outer] as CFArray, locations: [0, 1])!
    context.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
}
glow(CGPoint(x: 280, y: 760), radius: 390, color: CGColor(red: 0.75, green: 0.48, blue: 1, alpha: 1))
glow(CGPoint(x: 790, y: 260), radius: 360, color: CGColor(red: 0.36, green: 0.92, blue: 1, alpha: 1))

// A luminous four-point mark: no pill or capsule motif.
let star = CGMutablePath()
star.move(to: CGPoint(x: 512, y: 260))
star.addCurve(to: CGPoint(x: 590, y: 434), control1: CGPoint(x: 535, y: 340), control2: CGPoint(x: 552, y: 405))
star.addCurve(to: CGPoint(x: 764, y: 512), control1: CGPoint(x: 666, y: 455), control2: CGPoint(x: 730, y: 489))
star.addCurve(to: CGPoint(x: 590, y: 590), control1: CGPoint(x: 690, y: 535), control2: CGPoint(x: 620, y: 568))
star.addCurve(to: CGPoint(x: 512, y: 764), control1: CGPoint(x: 568, y: 666), control2: CGPoint(x: 535, y: 730))
star.addCurve(to: CGPoint(x: 434, y: 590), control1: CGPoint(x: 489, y: 690), control2: CGPoint(x: 455, y: 620))
star.addCurve(to: CGPoint(x: 260, y: 512), control1: CGPoint(x: 358, y: 568), control2: CGPoint(x: 294, y: 535))
star.addCurve(to: CGPoint(x: 434, y: 434), control1: CGPoint(x: 334, y: 489), control2: CGPoint(x: 405, y: 455))
star.closeSubpath()

context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -8), blur: 42, color: CGColor(red: 0.8, green: 0.9, blue: 1, alpha: 0.55))
context.addPath(star)
context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.96))
context.fillPath()
context.restoreGState()

func sparkle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
    context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.88))
    context.fillEllipse(in: CGRect(x: x-r, y: y-r, width: 2*r, height: 2*r))
}
sparkle(250, 300, 13)
sparkle(760, 760, 17)
sparkle(790, 390, 8)

guard let image = context.makeImage() else { fatalError("Unable to create icon image") }
let bitmap = NSBitmapImageRep(cgImage: image)
guard let png = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("Unable to encode PNG")
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let appIcon = root.appendingPathComponent("Sources/IslandCoreApp/Assets.xcassets/AppIcon.appiconset")
let mark = root.appendingPathComponent("Sources/IslandCoreApp/Assets.xcassets/IslandMark.imageset")
try FileManager.default.createDirectory(at: appIcon, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: mark, withIntermediateDirectories: true)
try png.write(to: appIcon.appendingPathComponent("AppIcon.png"), options: .atomic)
try png.write(to: mark.appendingPathComponent("IslandMark.png"), options: .atomic)
print("Generated 1024px app icon and in-app brand mark.")
