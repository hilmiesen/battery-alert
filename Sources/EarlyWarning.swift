import AppKit
import SwiftUI

/// Kullanıcı kapatana (veya şarja takılana) kadar ekranda kalan erken uyarı penceresi.
@MainActor
final class EarlyWarningPanel {
    private(set) var panel: NSPanel?

    var isShown: Bool { panel != nil }

    func show(percent: Int, minutesLeft: Int?) {
        close()
        let view = NSHostingView(rootView: EarlyWarningView(
            percent: percent, detail: BatteryState.earlyWarningBody(minutesLeft: minutesLeft)) { [weak self] in self?.close() })
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: view.fittingSize),
                        styleMask: [.titled, .nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: false)
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { p.standardWindowButton(b)?.isHidden = true }
        p.isMovableByWindowBackground = true
        p.level = .floating
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = view
        if let f = NSScreen.main?.visibleFrame {
            p.setFrameOrigin(NSPoint(x: f.maxX - p.frame.width - 16, y: f.maxY - p.frame.height - 16))
        }
        p.orderFrontRegardless()
        panel = p
    }

    func close() {
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
    }
}

struct EarlyWarningView: View {
    let percent: Int
    let detail: String
    let dismiss: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "battery.25percent")
                .font(.system(size: 30))
                .foregroundStyle(.orange)
            Text("Battery at \(percent)%").font(.headline)
            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: dismiss) { Text("Dismiss").frame(maxWidth: .infinity) }
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
                .padding(.top, 4)
        }
        .padding(20)
        .frame(width: 280)
    }
}
