import Foundation
import IOKit

/// Pil akımı (mA); eksi değer pilin boşaldığını gösterir.
func batteryAmperage() -> Int? {
    let s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
    guard s != 0 else { return nil }
    defer { IOObjectRelease(s) }
    return (IORegistryEntryCreateCFProperty(s, "Amperage" as CFString, kCFAllocatorDefault, 0)?
        .takeRetainedValue() as? NSNumber).map { Int($0.int64Value) }
}

/// Adaptör takılıyken pilin düşmeye devam ettiğini saptar.
struct WeakChargerEngine {
    private var reference: Int?
    private var steadyCount = 0
    private var alerted = false

    mutating func evaluate(percent: Int, onAC: Bool, draining: Bool, muted: Bool, threshold: Int) -> Bool {
        guard onAC else { self = Self(); return false }
        steadyCount = draining ? 0 : steadyCount + 1
        // Yükseldiyse veya art arda iki kontrolde boşalmıyorsa sorun yok: baştan ölç.
        if reference == nil || percent > reference! || steadyCount >= 2 {
            if steadyCount >= 2 { alerted = false }
            reference = percent
            return false
        }
        // İlk uyarı 2 puan düşüşte, sonrakiler 5 puanda bir; eşiğin altında her puanda.
        let step = percent <= threshold ? 1 : alerted ? 5 : 2
        guard draining, !muted, reference! - percent >= step else { return false }
        reference = percent
        alerted = true
        return true
    }
}
