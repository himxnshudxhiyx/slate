// Renders Slate's app icon (a slate with a checked line) into an .iconset folder.
import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build/Slate.iconset"
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

func render(_ size: CGFloat) -> Data {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    guard let ctx = NSGraphicsContext.current?.cgContext else { image.unlockFocus(); return Data() }

    let s = size
    let inset = s * 0.085
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let path = CGPath(roundedRect: rect, cornerWidth: s * 0.225, cornerHeight: s * 0.225, transform: nil)

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    let colors = [NSColor(srgbRed: 0.29, green: 0.47, blue: 0.98, alpha: 1).cgColor,
                  NSColor(srgbRed: 0.42, green: 0.29, blue: 0.92, alpha: 1).cgColor] as CFArray
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: rect.minX, y: rect.maxY),
                           end: CGPoint(x: rect.maxX, y: rect.minY), options: [])
    ctx.restoreGState()

    // Three task lines; the top one is checked off.
    let lineX = rect.minX + rect.width * 0.24
    let lineW = rect.width * 0.46
    let thickness = s * 0.052
    for (i, alpha) in [0.98, 0.55, 0.32].enumerated() {
        let y = rect.midY + rect.height * (0.16 - CGFloat(i) * 0.19)
        let bar = CGRect(x: lineX, y: y, width: lineW * (i == 2 ? 0.65 : 1), height: thickness)
        ctx.setFillColor(NSColor.white.withAlphaComponent(alpha).cgColor)
        ctx.addPath(CGPath(roundedRect: bar, cornerWidth: thickness / 2, cornerHeight: thickness / 2, transform: nil))
        ctx.fillPath()

        let dotX = rect.minX + rect.width * 0.15
        let dotR = s * 0.034
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(alpha).cgColor)
        ctx.setLineWidth(s * 0.018)
        ctx.strokeEllipse(in: CGRect(x: dotX - dotR, y: y + thickness / 2 - dotR, width: dotR * 2, height: dotR * 2))
    }

    // Check mark over the first dot.
    let cx = rect.minX + rect.width * 0.15
    let cy = rect.midY + rect.height * 0.16 + thickness / 2
    ctx.setStrokeColor(NSColor.white.cgColor)
    ctx.setLineWidth(s * 0.026)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.move(to: CGPoint(x: cx - s * 0.022, y: cy))
    ctx.addLine(to: CGPoint(x: cx - s * 0.004, y: cy - s * 0.018))
    ctx.addLine(to: CGPoint(x: cx + s * 0.026, y: cy + s * 0.022))
    ctx.strokePath()

    image.unlockFocus()

    let tiff = image.tiffRepresentation!
    return NSBitmapImageRep(data: tiff)!.representation(using: .png, properties: [:])!
}

for (size, name) in [(16, "16x16"), (32, "16x16@2x"), (32, "32x32"), (64, "32x32@2x"),
                     (128, "128x128"), (256, "128x128@2x"), (256, "256x256"), (512, "256x256@2x"),
                     (512, "512x512"), (1024, "512x512@2x")] {
    try? render(CGFloat(size)).write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
}
print("iconset written to \(out)")
