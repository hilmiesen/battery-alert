import AppKit
// Kullanım: make_dmg_bg <çıktı.png> <ölçek>
let scale = CGFloat(Double(CommandLine.arguments[2])!), W: CGFloat = 640, H: CGFloat = 440
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W * scale), pixelsHigh: Int(H * scale), bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: W, height: H)
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSColor(white: 0.97, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill()
// Ok (simgeler üstten y=130)
let y = H - 130
let arrow = NSBezierPath()
arrow.lineWidth = 4; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
arrow.move(to: NSPoint(x: 275, y: y)); arrow.line(to: NSPoint(x: 362, y: y))
arrow.move(to: NSPoint(x: 346, y: y + 14)); arrow.line(to: NSPoint(x: 364, y: y)); arrow.line(to: NSPoint(x: 346, y: y - 14))
NSColor.systemOrange.setStroke(); arrow.stroke()
// Talimat kutusu
let box = NSRect(x: 40, y: 28, width: 560, height: 176)
let p = NSBezierPath(roundedRect: box, xRadius: 12, yRadius: 12)
NSColor.white.setFill(); p.fill(); NSColor(white: 0.82, alpha: 1).setStroke(); p.stroke()
func text(_ s: String, _ x: CGFloat, _ top: CGFloat, _ size: CGFloat, _ w: NSFont.Weight, _ c: NSColor) {
    let a: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: w), .foregroundColor: c]
    (s as NSString).draw(at: NSPoint(x: x, y: H - top - (s as NSString).size(withAttributes: a).height), withAttributes: a)
}
let dark = NSColor(white: 0.13, alpha: 1), gray = NSColor(white: 0.4, alpha: 1)
text("First Launch", 62, 248, 16, .semibold, dark)
let steps = ["Open Battery Alert from Applications. When macOS blocks it, click Done.",
             "Go to System Settings → Privacy & Security and scroll down to Security.",
             "Click Open Anyway next to Battery Alert, then confirm."]
for (i, s) in steps.enumerated() {
    let top = 280 + CGFloat(i) * 30
    NSColor.systemOrange.setFill()
    NSBezierPath(ovalIn: NSRect(x: 62, y: H - top - 20, width: 20, height: 20)).fill()
    text("\(i + 1)", i == 0 ? 69 : 68, top + 2, 12, .bold, .white)
    text(s, 92, top + 2, 13, .regular, dark)
}
text("macOS shows this because the app is not notarized by Apple. Continue only if you trust the source.", 62, 378, 11, .regular, gray)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
