import AppKit
import IOKit.ps
import UserNotifications
import os

let log = Logger(subsystem: "com.batteryalert.app", category: "uygulama")

@MainActor
final class BatteryMonitor: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published private(set) var battery: BatteryState?
    @Published private(set) var mutedUntil: Date?
    @Published private(set) var notificationsDenied = false

    let settings: AppSettings
    let player = AlarmPlayer()
    private var engine = AlertEngine()
    private var weakCharger = WeakChargerEngine()
    private var early = EarlyWarningEngine()
    let earlyPanel = EarlyWarningPanel()
    private var timer: Timer?
    private var muteTimer: Timer?
    private var lastTick = Date.distantPast
    private var activity: NSObjectProtocol?

    init(settings: AppSettings) {
        self.settings = settings
        super.init()
    }

    var isMuted: Bool { mutedUntil.map { $0 > Date() } ?? false }

    func start() {
        // App Nap zamanlayıcıyı geciktirmesin (Mac'in uyumasını engellemez).
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Pil izleme")

        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert]) { ok, err in
            log.notice("Bildirim izni: \(ok, privacy: .public) \(err?.localizedDescription ?? "", privacy: .public)")
            Task { @MainActor in self.refreshNotificationStatus() }
        }

        let ctx = Unmanaged.passUnretained(self).toOpaque()
        if let src = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            let m = Unmanaged<BatteryMonitor>.fromOpaque(ctx).takeUnretainedValue()
            MainActor.assumeIsolated { m.refresh() }
        }, ctx)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { self.schedule(at: Date().addingTimeInterval(1)) }
        }
        settings.onChange = { [weak self] in
            guard let self else { return }
            if !self.settings.soundAllowed(percent: self.battery?.percent ?? 100) { self.player.stop() }   // Kapatılınca çalan alarmı kes.
            if !self.settings.earlyWarning { self.earlyPanel.close() }
            self.reschedule()
        }
        tick()
    }

    func refreshNotificationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { s in
            let denied = s.authorizationStatus == .denied
            Task { @MainActor in self.notificationsDenied = denied }
        }
    }

    /// Ekranı günceller; uyarı vermez (uyarı sıklığını yalnızca tick belirler).
    private func refresh() {
        let b = BatteryState.read()
        let old = battery
        let wasOnBattery = old?.onBattery ?? false
        if b != battery { battery = b }
        if let b, let n = BatteryState.cableNotice(from: old, to: b) {
            log.notice("\(n.title, privacy: .public): %\(b.percent, privacy: .public)")
            // Yalnızca bilgi: sessiz ve düşük pil uyarısından ayrı kimlikle.
            if !isMuted { notify(title: n.title, body: n.body, id: "kablo") }
        }
        if let b, !b.onBattery {
            engine.reset()
            early = EarlyWarningEngine()
            earlyPanel.close()
            if wasOnBattery { player.stop() }   // Şarja takıldı: çalan alarmı kes.
        }
    }

    private func tick() {
        lastTick = Date()
        refresh()
        if let b = battery,
           engine.evaluate(percent: b.percent, onBattery: b.onBattery, muted: isMuted,
                           threshold: settings.threshold, continuousAt: settings.continuousAt) {
            alert(b)
        } else if let b = battery,
                  early.evaluate(percent: b.percent, onBattery: b.onBattery, muted: isMuted,
                                 enabled: settings.earlyWarning, level: settings.earlyLevel) {
            // Aynı kontrolde düşük pil uyarısı çıktıysa erken uyarı bir sonrakine kalır (üst üste ses olmasın).
            log.notice("Erken uyarı: %\(b.percent, privacy: .public)")
            earlyPanel.show(percent: b.percent, minutesLeft: b.minutesLeft)
            playAlarm(percent: b.percent)
        }
        if let b = battery {
            // 50 mA altı ölçüm gürültüsü / dolu pilde bekleme sayılır.
            let draining = !b.onBattery && (batteryAmperage() ?? 0) < -50
            if weakCharger.evaluate(percent: b.percent, onAC: !b.onBattery, draining: draining,
                                    muted: isMuted, threshold: settings.threshold) {
                alertWeakCharger(b.percent)
            }
        }
        reschedule()
    }

    private func reschedule() {
        let critical = battery.map {
            AlertEngine.isContinuous(percent: $0.percent, onBattery: $0.onBattery,
                                     threshold: settings.threshold, continuousAt: settings.continuousAt)
        } ?? false
        let due = lastTick.addingTimeInterval(Double(critical ? settings.criticalInterval : settings.interval))
        schedule(at: max(due, Date().addingTimeInterval(0.5)))
    }

    private func schedule(at date: Date) {
        timer?.invalidate()
        let t = Timer(fire: date, interval: 0, repeats: false) { _ in
            MainActor.assumeIsolated {
                // Önceki alarm hâlâ çalıyorsa üst üste bindirme.
                if self.player.isPlaying { self.schedule(at: Date().addingTimeInterval(0.5)) } else { self.tick() }
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func alert(_ b: BatteryState) {
        log.notice("Uyarı: %\(b.percent, privacy: .public)")
        notify(title: BatteryState.notificationTitle(percent: b.percent, continuousAt: settings.continuousAt),
               body: BatteryState.notificationBody(percent: b.percent, minutesLeft: b.minutesLeft))
        playAlarm(percent: b.percent)
    }

    private func alertWeakCharger(_ percent: Int) {
        log.notice("Şarj yetersiz: %\(percent, privacy: .public)")
        notify(title: "⚠️ Insufficient Charging", body: "Plugged in but the battery is draining: \(percent)%. Check the adapter and cable.")
        // Pil düşükse tam alarm; değilse mevcut ses seviyesinde tek ses.
        if percent <= settings.threshold { playAlarm(percent: percent) } else if settings.soundEnabled { player.preview(settings.sound) }
    }

    private func notify(title: String, body: String, id: String = "pil") {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        let center = UNUserNotificationCenter.current()
        // Aynı kimlik: merkezde yığılmasın; önce silinince afiş her seferinde yeniden çıkar.
        center.removeDeliveredNotifications(withIdentifiers: [id])
        center.add(UNNotificationRequest(identifier: id, content: c, trigger: nil)) { err in
            if let err { log.error("Bildirim hatası: \(err.localizedDescription, privacy: .public)") }
        }
    }

    /// Sesli uyarı kapalıysa ses çalınmaz, ses seviyesine de dokunulmaz.
    func playAlarm(percent: Int) {
        guard settings.soundAllowed(percent: percent) else { return }
        let s = settings
        Task { await player.alarm(sound: s.sound, count: s.repeatCount, volumePercent: s.volume) }
    }

    func mute(minutes: Int) {
        let end = Date().addingTimeInterval(Double(minutes) * 60)
        mutedUntil = end
        player.stop()
        muteTimer?.invalidate()
        let t = Timer(fire: end, interval: 0, repeats: false) { _ in MainActor.assumeIsolated { self.unmute() } }
        RunLoop.main.add(t, forMode: .common)
        muteTimer = t
    }

    func unmute() {
        muteTimer?.invalidate()
        mutedUntil = nil
        schedule(at: Date().addingTimeInterval(0.5))
    }

    var onUpdateClick: (() -> Void)?
    func notifyUpdate(_ version: String) {
        notify(title: "Update Available", body: "Battery Alert \(version) is available. Click to update.", id: "guncelleme")
    }

    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse,
                                            withCompletionHandler done: @escaping () -> Void) {
        if r.notification.request.identifier == "guncelleme", r.actionIdentifier == UNNotificationDefaultActionIdentifier {
            Task { @MainActor in self.onUpdateClick?() }
        }
        done()
    }

    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async
        -> UNNotificationPresentationOptions { [.banner, .list] }
}
