import AppKit

/// About penceresi: simge, ad, sürüm, açıklama ve telif. Kapatılınca bellekten bırakılır.
enum AboutView {
    static func controller() -> NSViewController {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? ""
        let copyright = info["NSHumanReadableCopyright"] as? String ?? ""
        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.widthAnchor.constraint(equalToConstant: 64).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 64).isActive = true
        let small = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        let views: [NSView] = [
            icon,
            label("Battery Alert", .boldSystemFont(ofSize: 14), .labelColor),
            label("Version \(version)", small, .secondaryLabelColor),
            label("Sound and visual alerts when your battery runs low.", small, .labelColor),
            label(copyright, small, .secondaryLabelColor),
        ]
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 8
        stack.setCustomSpacing(12, after: icon)
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 24, bottom: 20, right: 24)
        stack.widthAnchor.constraint(equalToConstant: 280).isActive = true
        let vc = NSViewController()
        vc.view = stack
        return vc
    }

    private static func label(_ text: String, _ font: NSFont, _ color: NSColor) -> NSTextField {
        let l = NSTextField(wrappingLabelWithString: text)
        l.font = font
        l.textColor = color
        l.alignment = .center
        l.isSelectable = false
        return l
    }
}
