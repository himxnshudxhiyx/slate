// Renders Slate's app icon into an .iconset folder: the design's brand mark —
// a Caprasimo "S" on a terracotta circle — on the cream Organic ground, with a
// sage circle tucked behind it. Run from the repo root so it finds the font.
import AppKit
import CoreText

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build/Slate.iconset"
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

let fontURL = URL(fileURLWithPath: "Resources/Fonts/Caprasimo-Regular.ttf")
CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, nil)

func rgb(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: 1)
}

func render(_ size: CGFloat) -> Data {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    guard let ctx = NSGraphicsContext.current?.cgContext else { image.unlockFocus(); return Data() }

    let s = size
    let inset = s * 0.085
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let w = rect.width

    // Ground: --color-bg warming into --color-surface, with a soft drop shadow.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.03,
                  color: CGColor(srgbRed: 0.18, green: 0.17, blue: 0.15, alpha: 0.3))
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: s * 0.225, cornerHeight: s * 0.225, transform: nil))
    ctx.setFillColor(rgb(0xf5ead8))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: s * 0.225, cornerHeight: s * 0.225, transform: nil))
    ctx.clip()
    let ground = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                            colors: [rgb(0xf9f4ed), rgb(0xebddc5)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(ground, start: CGPoint(x: rect.minX, y: rect.maxY),
                           end: CGPoint(x: rect.maxX, y: rect.minY), options: [])

    // Sage circle, off to the lower right — asymmetric, the way the system likes it.
    ctx.setFillColor(rgb(0xaebf92))
    ctx.fillEllipse(in: CGRect(x: rect.minX + w * 0.52, y: rect.minY - w * 0.06, width: w * 0.56, height: w * 0.56))
    ctx.restoreGState()

    // Terracotta mark.
    let r = w * 0.31
    let center = CGPoint(x: rect.midX - w * 0.04, y: rect.midY + w * 0.04)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.01), blur: s * 0.025,
                  color: CGColor(srgbRed: 0.25, green: 0.14, blue: 0.06, alpha: 0.28))
    ctx.setFillColor(rgb(0xc67139))
    ctx.fillEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
    ctx.restoreGState()

    // The "S", centred on its ink rather than its line box.
    let font = CTFontCreateWithName("Caprasimo-Regular" as CFString, r * 1.35, nil)
    let text = NSAttributedString(string: "S", attributes: [.font: font, .foregroundColor: NSColor(cgColor: rgb(0xf5ead8))!])
    let line = CTLineCreateWithAttributedString(text)
    let ink = CTLineGetImageBounds(line, ctx)
    ctx.textPosition = CGPoint(x: center.x - ink.midX, y: center.y - ink.midY)
    CTLineDraw(line, ctx)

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
