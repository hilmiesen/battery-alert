import AppKit
import SwiftUI

/// Soru işareti: üzerine gelince bilgi balonu hemen açılır, tıklayınca açık kalır.
final class InfoButton: NSButton {
    private static weak var active: InfoButton?
    private let popover = NSPopover()
    private var monitor: Any?
    private var observers: [NSObjectProtocol] = []
    private(set) var pinned = false
    var isOpen: Bool { popover.isShown }
    // Ayar devre dışıyken (SwiftUI düğmeyi de kapatır) bilgi yine açılabilsin.
    override var isEnabled: Bool { get { true } set { super.isEnabled = true } }

    init(title: String, text: String) {
        super.init(frame: NSRect(x: 0, y: 0, width: 16, height: 16))
        image = NSImage(systemSymbolName: "questionmark.circle", accessibilityDescription: nil)
        imagePosition = .imageOnly
        isBordered = false
        contentTintColor = .systemBlue
        target = self
        action = #selector(clicked)
        setAccessibilityLabel("Info: \(title)")
        setAccessibilityHelp(text)
        popover.behavior = .applicationDefined
        popover.animates = false
        let host = NSHostingController(rootView: InfoBalloon(title: title, text: text))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { fatalError("kullanılmıyor") }

    override func mouseEntered(with event: NSEvent) { hover(true) }
    override func mouseExited(with event: NSEvent) { hover(false) }

    func hover(_ inside: Bool) {
        if inside { open() } else if !pinned { close() }
    }

    @objc private func clicked() {
        if pinned { close() } else { open(); pinned = true }
    }

    private func open() {
        guard !popover.isShown, window != nil else { return }
        Self.active?.close()
        Self.active = self
        popover.show(relativeTo: bounds, of: self, preferredEdge: .minX)   // Ayarları örtmesin.
        // Başka yere tıklama veya Esc kapatır.
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown], handler: { [weak self] e in
            guard let self else { return e }
            if e.type == .keyDown {
                guard e.keyCode == 53 else { return e }
                self.close()
                return nil
            }
            let onSelf = e.window === self.window && self.bounds.contains(self.convert(e.locationInWindow, from: nil))
            let onBalloon = e.window === self.popover.contentViewController?.view.window
            if !onSelf && !onBalloon { self.close() }
            return e
        })
        for name in [NSWindow.willCloseNotification, NSWindow.didResignKeyNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
            })
        }
    }

    func close() {
        pinned = false
        if popover.isShown { popover.close() }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }
}

struct InfoBalloon: View {
    let title: String, text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 260, alignment: .leading)
        .padding(12)
    }
}

struct InfoIcon: NSViewRepresentable {
    let info: Info
    func makeNSView(context: Context) -> InfoButton { InfoButton(title: info.title, text: info.text) }
    func updateNSView(_ v: InfoButton, context: Context) {}
    func sizeThatFits(_ p: ProposedViewSize, nsView: InfoButton, context: Context) -> CGSize? { CGSize(width: 16, height: 16) }
    static func dismantleNSView(_ v: InfoButton, coordinator: ()) { v.close() }
}

enum Info: CaseIterable {
    case threshold, continuous, earlyWarning, earlyLevel, interval, criticalInterval, soundEnabled, continuousSound, sound, repeatCount, volume, login, updates, defaults

    var title: String {
        switch self {
        case .threshold: "Alert Threshold"
        case .continuous: "Critical Alert"
        case .earlyWarning: "Early Warning"
        case .earlyLevel: "Early Warning Level"
        case .interval: "Check Interval"
        case .criticalInterval: "Critical Alert Interval"
        case .soundEnabled: "Sound Alerts"
        case .continuousSound: "Only for Critical Alerts"
        case .sound: "Alarm Sound"
        case .repeatCount: "Repeat Count"
        case .volume: "Alert Volume"
        case .login: "Launch at Login"
        case .updates: "Check for Updates Automatically"
        case .defaults: "Restore Defaults"
        }
    }
    var text: String {
        switch self {
        case .threshold: "On battery power, alerts start at or below this percentage. You are alerted once for each new drop. Default: 10%"
        case .continuous: "On battery power, at or below this percentage the alert keeps repeating until you plug in or mute it. Cannot be higher than Alert Threshold. Default: 5%"
        case .earlyWarning: "On battery power, shows a window once when the battery drops to the early warning level. The window stays until you dismiss it or plug in. Separate from the other alerts. Default: On"
        case .earlyLevel: "The battery percentage that shows the early warning window. Default: 20%"
        case .interval: "How often the battery level is checked, in seconds. A lower value detects drops sooner. Default: 30 sec"
        case .criticalInterval: "How often the critical alert repeats, in seconds. If the alarm is longer than this, it finishes first. Default: 15 sec"
        case .soundEnabled: "When on, all alerts play a sound. When off, only a notification is shown. Default: On"
        case .continuousSound: "Plays a sound for critical alerts even when Sound Alerts is off. Cannot be turned off while Sound Alerts is on. Default: On"
        case .sound: "The sound played for alerts. The Play button plays it once at your Mac’s current volume. Default: Glass"
        case .repeatCount: "How many times the alarm sound plays in a row for each alert. Default: 3"
        case .volume: "If your Mac is muted or quieter than this, the volume is raised to this level during an alert, then restored. A higher volume is left unchanged. Default: 80%"
        case .login: "When on, Battery Alert starts automatically when you log in to your Mac."
        case .updates: "Checks GitHub for a new version once a day and shows a silent notification. Nothing is downloaded until you confirm. Default: On"
        case .defaults: "Resets thresholds, early warning, intervals, sound and update settings to their original values. Launch at Login is not changed."
        }
    }
}

/// Soru işareti + ayar adı (varsa değeriyle).
struct InfoLabel: View {
    let info: Info
    var value = ""
    var body: some View {
        HStack(spacing: 6) {
            InfoIcon(info: info)
            Text(value.isEmpty ? info.title : "\(info.title): \(value)")
        }
    }
}
