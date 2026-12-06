import Foundation
import IOKit.ps

/// Uyarı kararı (arayüzden ve donanımdan bağımsız, test edilebilir).
struct AlertEngine {
    private(set) var lastAlerted: Int?

    mutating func reset() { lastAlerted = nil }

    /// Bu kontrolde uyarı verilmeli mi? Susturulmuşken kayıt tutulmaz; böylece
    /// susturma bittiğinde hâlâ geçerli olan uyarı kaçmaz.
    mutating func evaluate(percent: Int, onBattery: Bool, muted: Bool,
                           threshold: Int, continuousAt: Int) -> Bool {
        guard onBattery, percent <= threshold else { reset(); return false }
        if muted { return false }
        let isNewDrop = lastAlerted.map { percent < $0 } ?? true
        guard percent <= continuousAt || isNewDrop else { return false }
        lastAlerted = percent
        return true
    }

    static func isContinuous(percent: Int, onBattery: Bool, threshold: Int, continuousAt: Int) -> Bool {
        onBattery && percent <= threshold && percent <= continuousAt
    }
}

/// Erken uyarı: pil gücündeyken seviyeye inince bir kez; şarja takılınca sıfırlanır.
/// Susturulmuşken işaretlenmez, susturma bitince gösterilir.
struct EarlyWarningEngine {
    private(set) var shown = false

    mutating func evaluate(percent: Int, onBattery: Bool, muted: Bool, enabled: Bool, level: Int) -> Bool {
        guard onBattery else { shown = false; return false }
        guard enabled, !muted, !shown, percent <= level else { return false }
        shown = true
        return true
    }
}

struct BatteryState: Equatable {
    var percent: Int
    var onBattery: Bool
    var charging: Bool
    /// Boşalmaya kalan dakika; tahmin yoksa nil.
    var minutesLeft: Int?
    /// Dolmaya kalan dakika; şarj olmuyorsa veya tahmin yoksa nil.
    var minutesToFull: Int? = nil

    /// kIOPSTimeToEmptyKey: -1 = hesaplanıyor; adaptördeyken değeri anlamsız.
    static func validMinutes(_ raw: Int?, onBattery: Bool) -> Int? {
        guard onBattery, let raw, raw > 0 else { return nil }
        return raw
    }

    static func notificationBody(percent: Int, minutesLeft: Int?) -> String {
        let left = minutesLeft.map { ", about \(longTime($0)) left" } ?? ""
        return "Battery at \(percent)%\(left) — plug in now!"
    }
    static func earlyWarningBody(minutesLeft: Int?) -> String {
        (minutesLeft.map { "About \(longTime($0)) left. " } ?? "") + "Plug in your Mac soon."
    }
    static func notificationTitle(percent: Int, continuousAt: Int) -> String {
        percent <= continuousAt ? "⚠️ Battery Critically Low" : "⚠️ Battery Low"
    }
    /// Kablo takıldı/çıktı bildirimi; değişiklik yoksa (veya ilk okumada) nil.
    static func cableNotice(from old: BatteryState?, to new: BatteryState) -> (title: String, body: String)? {
        guard let old, old.onBattery != new.onBattery else { return nil }
        return (new.onBattery ? "Power Cable Disconnected" : "Power Cable Connected", "Battery at \(new.percent)%")
    }
    static func longTime(_ m: Int) -> String {
        m < 60 ? "\(m) min" : m % 60 == 0 ? "\(m / 60) hr" : "\(m / 60) hr \(m % 60) min"
    }
    /// Menünün ilk satırı: yüzde, durum ve (varsa) süre.
    var menuText: String {
        if onBattery { return "Battery: \(percent)%" + (minutesLeft.map { " — \(Self.longTime($0)) left" } ?? " — Calculating Time") }
        if charging { return "Battery: \(percent)% — Charging" + (minutesToFull.map { ", \(Self.longTime($0)) Until Full" } ?? "") }
        return "Battery: \(percent)% — Plugged In"
    }

    static func read() -> BatteryState? {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let list = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let cur = d[kIOPSCurrentCapacityKey] as? Int,
                  let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            let onBattery = d[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue
            let charging = d[kIOPSIsChargingKey] as? Bool ?? false
            let toFull = d[kIOPSTimeToFullChargeKey] as? Int ?? -1
            return BatteryState(percent: Int((Double(cur) * 100 / Double(max)).rounded()),
                                onBattery: onBattery,
                                charging: charging,
                                minutesLeft: validMinutes(d[kIOPSTimeToEmptyKey] as? Int, onBattery: onBattery),
                                minutesToFull: charging && toFull > 0 ? toFull : nil)
        }
        return nil
    }
}
