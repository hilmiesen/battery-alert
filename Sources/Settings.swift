import Foundation
import ServiceManagement

@MainActor
final class AppSettings: ObservableObject {
    private let d: UserDefaults
    var onChange: (() -> Void)?

    @Published var threshold: Int { didSet { save("esik", threshold); if continuousAt > threshold { continuousAt = threshold } } }
    @Published var continuousAt: Int { didSet { save("surekliSinir", continuousAt) } }
    @Published var interval: Int { didSet { save("aralik", interval) } }
    @Published var criticalInterval: Int { didSet { save("kritikAralik", criticalInterval) } }
    @Published var soundEnabled: Bool { didSet { save("sesliUyari", soundEnabled) } }
    /// Sesli Uyarı kapalıyken sürekli uyarı yine sesli olsun mu?
    @Published var continuousSound: Bool { didSet { save("surekliSesli", continuousSound) } }
    @Published var sound: String { didSet { save("ses", sound) } }
    @Published var repeatCount: Int { didSet { save("tekrar", repeatCount) } }
    @Published var volume: Int { didSet { save("uyariSesi", volume) } }
    @Published var autoUpdateCheck: Bool { didSet { save("otoGuncelleme", autoUpdateCheck) } }
    /// Ana eşikten bağımsız, kapatılana kadar kalan erken uyarı penceresi.
    @Published var earlyWarning: Bool { didSet { save("erkenUyari", earlyWarning) } }
    @Published var earlyLevel: Int { didSet { save("erkenSeviye", earlyLevel) } }
    @Published private(set) var loginStatus = SMAppService.mainApp.status
    @Published var loginError: String?

    init(defaults: UserDefaults = .standard) {
        d = defaults
        func int(_ key: String, _ def: Int, _ range: ClosedRange<Int>) -> Int {
            let v = defaults.object(forKey: key) as? Int ?? def
            return min(max(v, range.lowerBound), range.upperBound)
        }
        let t = int("esik", 10, 1...50)
        threshold = t
        continuousAt = int("surekliSinir", min(5, t), 0...t)
        interval = int("aralik", 30, 5...300)
        criticalInterval = int("kritikAralik", 15, 5...300)
        soundEnabled = defaults.object(forKey: "sesliUyari") as? Bool ?? true
        // 1.2.1'de sesi tamamen kapatmış olanın tercihi korunur.
        continuousSound = defaults.object(forKey: "surekliSesli") as? Bool ?? (defaults.object(forKey: "sesliUyari") as? Bool ?? true)
        sound = defaults.string(forKey: "ses") ?? "Glass"
        repeatCount = int("tekrar", 3, 1...10)
        autoUpdateCheck = defaults.object(forKey: "otoGuncelleme") as? Bool ?? true
        volume = int("uyariSesi", 80, 10...100)
        earlyWarning = defaults.object(forKey: "erkenUyari") as? Bool ?? true
        earlyLevel = int("erkenSeviye", 20, 5...90)
    }

    /// 1.2.7 ve öncesinin kimliği.
    static let oldID = "com.kullanici.piluyari"
    /// Eski ayarları bir kez taşır; yeni kimlikte kayıtlı değerlerin üzerine yazmaz. ilkKurulumTamam
    /// taşınmaz: girişte başlatma yeni kimlikle yeniden kaydedilmeli.
    static func migrate(from old: [String: Any], to new: UserDefaults) {
        guard !new.bool(forKey: "ayarlarTasindi") else { return }
        for (k, v) in old where k != "ilkKurulumTamam" && new.object(forKey: k) == nil { new.set(v, forKey: k) }
        new.set(true, forKey: "ayarlarTasindi")
    }

    private func save(_ key: String, _ value: Any) {
        d.set(value, forKey: key)
        onChange?()
    }

    var anySound: Bool { soundEnabled || continuousSound }
    func soundAllowed(percent: Int) -> Bool { soundEnabled || (continuousSound && percent <= continuousAt) }

    func restoreDefaults() {
        threshold = 10; continuousAt = 5; interval = 30; criticalInterval = 15
        soundEnabled = true; continuousSound = true; sound = "Glass"; repeatCount = 3; volume = 80
        autoUpdateCheck = true; earlyWarning = true; earlyLevel = 20
    }

    var launchAtLogin: Bool { loginStatus == .enabled || loginStatus == .requiresApproval }
    func refreshLogin() { loginStatus = SMAppService.mainApp.status }
    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch { loginError = error.localizedDescription }
        refreshLogin()
    }

    /// Eski LaunchAgent girişte başladığı için ilk açılışta bu davranış korunur.
    func enableLoginOnFirstRun() {
        guard !d.bool(forKey: "ilkKurulumTamam") else { return }
        setLaunchAtLogin(true)
        if loginError == nil { d.set(true, forKey: "ilkKurulumTamam") }
    }
}
