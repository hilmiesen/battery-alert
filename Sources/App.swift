import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let settings: AppSettings = {
        AppSettings.migrate(from: UserDefaults.standard.persistentDomain(forName: AppSettings.oldID) ?? [:], to: .standard)
        return AppSettings()
    }()
    lazy var monitor = BatteryMonitor(settings: settings)
    private lazy var updater = Updater(settings: settings) { [weak self] in self?.monitor.notifyUpdate($0.version) }
    private var window: NSWindow?
    private var aboutWindow: NSWindow?
    private var statusItem: StatusItemController?
    private let watchdog = Watchdog()
    private var sigterm: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ n: Notification) {
        // Eski kimlikle çalışan kopya varsa kapat: iki uygulama birden uyarmasın.
        NSRunningApplication.runningApplications(withBundleIdentifier: AppSettings.oldID).forEach { $0.terminate() }
        settings.enableLoginOnFirstRun()
        log.notice("Başladı; girişte başlat durumu: \(self.settings.loginStatus.rawValue, privacy: .public) \(self.settings.loginError ?? "", privacy: .public)")
        monitor.onUpdateClick = { [weak self] in self?.updater.checkNow() }
        monitor.start()
        updater.start()
        statusItem = StatusItemController(monitor: monitor, updater: updater) { [weak self] in self?.showSettings() } openAbout: { [weak self] in self?.showAbout() }
        // SIGTERM'de de ses seviyesi geri alınsın.
        signal(SIGPIPE, SIG_IGN)
        watchdog.start()
        signal(SIGTERM, SIG_IGN)
        sigterm = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        sigterm?.setEventHandler { MainActor.assumeIsolated { NSApp.terminate(nil) } }
        sigterm?.resume()
    }

    func applicationWillTerminate(_ n: Notification) {
        watchdog.stop()
        monitor.player.stop()
    }

    // Uygulama simgesine yeniden tıklanırsa ayarları aç.
    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    func showSettings() {
        settings.refreshLogin()
        monitor.refreshNotificationStatus()
        if window == nil {
            let w = NSWindow(contentViewController:
                NSHostingController(rootView: SettingsView(settings: settings, monitor: monitor)))
            w.title = "Battery Alert Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Sürüm ve telif bilgisi Info.plist'ten gelir.
    func showAbout() {
        if aboutWindow == nil {
            let w = NSWindow(contentViewController: AboutView.controller())
            w.title = ""
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            aboutWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        aboutWindow?.makeKeyAndOrderFront(nil)
    }

    // Pencere kapanınca içeriğiyle birlikte bırakılır; boşalan bellek sisteme geri verilir.
    func windowWillClose(_ n: Notification) {
        guard let w = n.object as? NSWindow else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            w.contentViewController = nil
            if w === self.window { self.window = nil }
            if w === self.aboutWindow { self.aboutWindow = nil }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { _ = malloc_zone_pressure_relief(nil, 0) }
        }
    }

    // Sistem Ayarları'ndan dönünce izin durumlarını tazele.
    func windowDidBecomeKey(_ n: Notification) {
        settings.refreshLogin()
        monitor.refreshNotificationStatus()
    }
}

/// Menü çubuğundaki pil simgesi ve menüsü.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let monitor: BatteryMonitor
    private let updater: Updater
    private let openSettings: () -> Void
    private let openAbout: () -> Void
    private var subs = Set<AnyCancellable>()

    init(monitor: BatteryMonitor, updater: Updater, openSettings: @escaping () -> Void, openAbout: @escaping () -> Void) {
        self.monitor = monitor
        self.updater = updater
        self.openSettings = openSettings
        self.openAbout = openAbout
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        item.button?.imageScaling = .scaleNone
        item.button?.imagePosition = .imageOnly
        // objectWillChange değerden önce gelir; bir sonraki döngüde çiz.
        monitor.objectWillChange.map { _ in () }
            .merge(with: NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).map { _ in () })
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in MainActor.assumeIsolated { self?.redraw() } }
            .store(in: &subs)
        redraw()
    }

    private func redraw() {
        let img = StatusIcon.image(monitor.battery, muted: monitor.mutedUntil != nil,
                                   lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
        item.button?.image = img
        item.button?.setAccessibilityLabel(monitor.battery?.menuText ?? "No Battery Found")
        item.length = img.size.width   // Kenar boşluğunu (16) sistem ekler.
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        info(menu, monitor.battery?.menuText ?? "No Battery Found")
        if let end = monitor.mutedUntil {
            info(menu, "Alerts muted until \(end.formatted(date: .omitted, time: .shortened))")
            add(menu, "Unmute", #selector(unmute))
        }
        menu.addItem(.separator())
        let sub = NSMenu()
        for (title, minutes) in [("15 minutes", 15), ("30 minutes", 30), ("1 hour", 60), ("2 hours", 120)] {
            add(sub, title, #selector(mute(_:))).tag = minutes
        }
        let parent = NSMenuItem(title: "Mute Alerts", action: nil, keyEquivalent: "")
        parent.submenu = sub
        menu.addItem(parent)
        add(menu, "Settings…", #selector(settings), ",")
        menu.addItem(.separator())
        add(menu, updater.available.map { "Update to \($0.version)…" } ?? "Check for Updates…", #selector(checkUpdates))
        add(menu, "About", #selector(about))
        add(menu, "Quit", #selector(quit), "q")
    }

    private func info(_ menu: NSMenu, _ title: String) {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        i.isEnabled = false
        menu.addItem(i)
    }
    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        menu.addItem(i)
        return i
    }
    @objc private func checkUpdates() { updater.checkNow() }
    @objc private func unmute() { monitor.unmute() }
    @objc private func mute(_ sender: NSMenuItem) { monitor.mute(minutes: sender.tag) }
    @objc private func about() { openAbout() }
    @objc private func settings() { openSettings() }
    @objc private func quit() { NSApp.terminate(nil) }
}

#if !TEST
@main
@MainActor
struct BatteryAlertApp {
    static func main() {
        if CommandLine.arguments.contains(Watchdog.argument) { Watchdog.runHelper() }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
#endif
