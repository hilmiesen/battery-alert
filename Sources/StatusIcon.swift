import AppKit

/// Sistemin pil simgesi düzeninde (yüzde + pil), renkli menü çubuğu görüntüsü.
enum StatusIcon {
    // Ölçüler sistem simgesinin ekran görüntüsünden piksel karşılaştırmasıyla çıkarıldı.
    static let font = NSFont.systemFont(ofSize: 11)
    private static let gap: CGFloat = 4.1, body = NSSize(width: 23, height: 12), height: CGFloat = 18

    /// Sistem simgesi gibi bölge ayarını izler (ör. en_TR'de "5%").
    static func percentText(_ p: Int) -> String {
        let id = CFPreferencesCopyAppValue("AppleLocale" as CFString, kCFPreferencesAnyApplication) as? String
        let f = NumberFormatter()
        f.numberStyle = .percent
        f.locale = id.map { Locale(identifier: $0) } ?? .current
        return f.string(from: NSNumber(value: Double(p) / 100)) ?? "%\(p)"
    }

    static func fillColor(_ b: BatteryState, lowPower: Bool) -> NSColor {
        if b.percent <= 10 { return .systemRed }   // Sistem simgesi gibi: şarjda da kırmızı
        if !b.onBattery { return b.percent >= 20 ? .systemGreen : .systemOrange }
        if lowPower { return .systemYellow }
        return b.percent <= 20 ? .systemOrange : .systemGreen
    }

    static func image(_ b: BatteryState?, muted: Bool, lowPower: Bool) -> NSImage {
        let text = b.map { percentText($0.percent) } ?? "—"
        let textSize = (text as NSString).size(withAttributes: [.font: font])
        let bellWidth: CGFloat = muted ? 16 : 0
        let size = NSSize(width: ceil(bellWidth + textSize.width + gap + 26), height: height)
        let img = NSImage(size: size, flipped: false) { _ in
            let ink = NSColor.labelColor
            if muted, let bell = NSImage(systemSymbolName: "bell.slash.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 10, weight: .regular).applying(.init(paletteColors: [.systemOrange]))) {
                bell.draw(at: NSPoint(x: 0, y: (height - bell.size.height) / 2), from: .zero, operation: .sourceOver, fraction: 1)
            }
            (text as NSString).draw(at: NSPoint(x: bellWidth, y: 4.5 + font.descender),
                                    withAttributes: [.font: font, .foregroundColor: ink])

            let r = NSRect(x: ((bellWidth + textSize.width + gap) * 2).rounded() / 2, y: (height - body.height) / 2, width: body.width, height: body.height)
            let outline = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: 2.75, yRadius: 2.75)
            ink.withAlphaComponent(0.45).set()
            outline.lineWidth = 1
            outline.stroke()
            let nub = NSBezierPath()
            let c = NSPoint(x: r.maxX + 1, y: r.midY)
            nub.move(to: NSPoint(x: c.x, y: c.y - 2))
            nub.curve(to: NSPoint(x: c.x, y: c.y + 2), controlPoint1: NSPoint(x: c.x + 2, y: c.y - 1.8),
                      controlPoint2: NSPoint(x: c.x + 2, y: c.y + 1.8))
            ink.withAlphaComponent(0.535).set()
            nub.fill()

            guard let b else { return true }
            let inner = r.insetBy(dx: 2, dy: 2)
            fillColor(b, lowPower: lowPower).setFill()
            let level = CGFloat(min(max(b.percent, 0), 100)) / 100
            let fill = NSRect(x: inner.minX, y: inner.minY, width: max(2, inner.width * level), height: inner.height)
            let radius = min(1.25, fill.width / 2)
            NSBezierPath(roundedRect: fill, xRadius: radius, yRadius: radius).fill()

            if !b.onBattery {
                let bolt = NSBezierPath()
                let o = NSPoint(x: r.midX, y: r.midY)
                for (i, p) in [(1.2, 7.0), (-4.0, -0.9), (-0.5, -0.9), (-1.2, -7.0), (4.0, 0.9), (0.5, 0.9)].enumerated() {
                    let q = NSPoint(x: o.x + p.0, y: o.y + p.1)
                    if i == 0 { bolt.move(to: q) } else { bolt.line(to: q) }
                }
                bolt.close()
                // Şimşeğin çevresinde sistemdeki gibi ince bir boşluk aç.
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current?.compositingOperation = .clear
                bolt.lineWidth = 2
                bolt.stroke()
                NSGraphicsContext.restoreGraphicsState()
                ink.setFill()
                bolt.fill()
            }
            return true
        }
        img.cacheMode = .never   // Menü çubuğu açık/koyu değişince yeniden çizilsin.
        return img
    }
}
