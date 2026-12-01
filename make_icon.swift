import AppKit
// Kullanım: swift make_icon.swift <çıktı.iconset>
let dir = CommandLine.arguments[1]
try! FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] { for scale in [1, 2] {
    let px = base * scale, f = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let box = NSBezierPath(roundedRect: NSRect(x: f*0.1, y: f*0.1, width: f*0.8, height: f*0.8), xRadius: f*0.18, yRadius: f*0.18)
    NSGradient(starting: .systemOrange, ending: .systemRed)!.draw(in: box, angle: -90)
    NSColor.white.setStroke(); NSColor.white.setFill()
    let body = NSBezierPath(roundedRect: NSRect(x: f*0.23, y: f*0.37, width: f*0.48, height: f*0.26), xRadius: f*0.05, yRadius: f*0.05)
    body.lineWidth = f*0.035; body.stroke()
    NSBezierPath(roundedRect: NSRect(x: f*0.745, y: f*0.45, width: f*0.035, height: f*0.1), xRadius: f*0.015, yRadius: f*0.015).fill()
    NSBezierPath(roundedRect: NSRect(x: f*0.265, y: f*0.405, width: f*0.09, height: f*0.19), xRadius: f*0.02, yRadius: f*0.02).fill()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/icon_\(base)x\(base)\(scale == 2 ? "@2x" : "").png"))
} }
