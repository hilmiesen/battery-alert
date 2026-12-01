import AppKit
import CoreServices
import CryptoKit

/// GitHub'daki yayımlanmış sürüm.
struct Release: Equatable {
    static let repo = "hilmiesen/battery-alert", asset = "Battery-Alert-macOS-arm64.dmg", maxSize = 100_000_000
    let version: String, url: URL, sha256: String, size: Int

    /// Beklenen biçime uymayan yanıt (başka adres, eksik özet, taslak) kabul edilmez.
    static func parse(_ data: Data) -> Release? {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              o["draft"] as? Bool != true, o["prerelease"] as? Bool != true,
              let tag = o["tag_name"] as? String, tag.hasPrefix("v"), numbers(String(tag.dropFirst())) != nil,
              let a = (o["assets"] as? [[String: Any]])?.first(where: { $0["name"] as? String == asset }),
              a["browser_download_url"] as? String == "https://github.com/\(repo)/releases/download/\(tag)/\(asset)",
              let url = URL(string: "https://github.com/\(repo)/releases/download/\(tag)/\(asset)"),
              let digest = a["digest"] as? String, digest.hasPrefix("sha256:"),
              let size = a["size"] as? Int, (1...maxSize).contains(size) else { return nil }
        let hash = digest.dropFirst(7).lowercased()
        guard hash.count == 64, hash.allSatisfy({ "0123456789abcdef".contains($0) }) else { return nil }
        return Release(version: String(tag.dropFirst()), url: url, sha256: hash, size: size)
    }

    /// Yalnızca X.Y.Z.
    static func numbers(_ v: String) -> [Int]? {
        let p = v.split(separator: ".", omittingEmptySubsequences: false)
        guard p.count == 3, p.allSatisfy({ !$0.isEmpty && $0.count < 7 && $0.allSatisfy { "0123456789".contains($0) } }) else { return nil }
        return p.compactMap { Int($0) }
    }
    static func isNewer(_ v: String, than old: String) -> Bool {
        guard let a = numbers(v), let b = numbers(old) else { return false }
        return b.lexicographicallyPrecedes(a)
    }
    func matches(_ data: Data) -> Bool {
        data.count == size && SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == sha256
    }
}

/// Sürümü denetler, onayla indirir ve DMG'yi açar. Uygulamayı kendisi değiştirmez; kurulumu kullanıcı yapar.
@MainActor
final class Updater {
    private let settings: AppSettings, notify: (Release) -> Void
    private let defaults = UserDefaults.standard
    private var timer: Timer?
    private var busy = false
    private(set) var available: Release?
    static var current: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    init(settings: AppSettings, notify: @escaping (Release) -> Void) {
        self.settings = settings
        self.notify = notify
    }

    func start() {
        let t = Timer(timeInterval: 3600, repeats: true) { _ in MainActor.assumeIsolated { self.checkIfDue() } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { MainActor.assumeIsolated { self.checkIfDue() } }
    }

    private func checkIfDue() {
        let last = defaults.object(forKey: "sonDenetim") as? Date ?? .distantPast
        // Saat geri alınmışsa da denetle.
        guard settings.autoUpdateCheck, !busy, last > Date() || Date().timeIntervalSince(last) >= 86400 else { return }
        busy = true
        Task {
            defer { busy = false }
            defaults.set(Date(), forKey: "sonDenetim")
            do {
                let r = try await Self.fetch()
                guard Release.isNewer(r.version, than: Self.current) else { available = nil; return }
                available = r
                // Her sürüm için yalnızca bir bildirim.
                if defaults.string(forKey: "bildirilenSurum") != r.version {
                    defaults.set(r.version, forKey: "bildirilenSurum")
                    notify(r)
                }
            } catch { log.notice("Sürüm denetimi yapılamadı: \(error.localizedDescription, privacy: .public)") }
        }
    }

    /// Menüden veya bildirime tıklayınca.
    func checkNow() {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let r = try await Self.fetch()
                defaults.set(Date(), forKey: "sonDenetim")
                guard Release.isNewer(r.version, than: Self.current) else {
                    available = nil
                    _ = await ask("You’re Up to Date", "Battery Alert \(Self.current) is the latest version.", ["OK"])
                    return
                }
                available = r
                let mb = String(format: "%.1f", Double(r.size) / 1_000_000)
                guard await ask("Update Available", "Battery Alert \(r.version) is available. You have \(Self.current). The download is \(mb) MB.",
                          ["Download", "Later"]) else { return }
                let file = try await Self.download(r)
                guard await ask("Ready to Install", "The download was verified. Battery Alert will quit and the disk image will open. Drag Battery Alert to Applications and choose Replace, then open it again. macOS may ask you to allow it in Privacy & Security.",
                          ["Quit and Open", "Later"]) else { return }
                if NSWorkspace.shared.open(file) { NSApp.terminate(nil) } else { throw Failure.open }
            } catch {
                log.error("Güncelleme hatası: \(error.localizedDescription, privacy: .public)")
                _ = await ask("Update Failed", error.localizedDescription, ["OK"])
            }
        }
    }

    enum Failure: LocalizedError {
        case response, verify, open
        var errorDescription: String? {
            switch self {
            case .response: "GitHub did not return a valid release. Try again later."
            case .verify: "The download could not be verified and was not opened."
            case .open: "The disk image could not be opened."
            }
        }
    }

    private static func get(_ url: URL) async throws -> Data {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 30
        c.httpAdditionalHeaders = ["User-Agent": "BatteryAlert"]
        let s = URLSession(configuration: c)
        defer { s.finishTasksAndInvalidate() }
        let (data, resp) = try await s.data(from: url)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.response }
        return data
    }

    static func fetch() async throws -> Release {
        guard let r = Release.parse(try await get(URL(string: "https://api.github.com/repos/\(Release.repo)/releases/latest")!))
        else { throw Failure.response }
        return r
    }

    static func download(_ r: Release) async throws -> URL {
        let data = try await get(r.url)
        guard r.matches(data) else { throw Failure.verify }
        let dir = try FileManager.default.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("com.batteryalert.app/Update", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)   // Önceki indirme
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var file = dir.appendingPathComponent(Release.asset)
        try data.write(to: file, options: .atomic)
        // Karantina işareti: Gatekeeper yeni sürümü de denetlesin. İşaretlenemezse açılmaz.
        var v = URLResourceValues()
        v.quarantineProperties = [kLSQuarantineAgentNameKey as String: "Battery Alert",
                                  kLSQuarantineTypeKey as String: kLSQuarantineTypeOtherDownload as String,
                                  kLSQuarantineDataURLKey as String: r.url]
        try file.setResourceValues(v)
        guard getxattr(file.path, "com.apple.quarantine", nil, 0, 0, 0) > 0 else { throw Failure.verify }
        return file
    }

    private func ask(_ title: String, _ text: String, _ buttons: [String]) async -> Bool {
        await Self.modal {
            let a = NSAlert()
            a.messageText = title
            a.informativeText = text
            buttons.forEach { a.addButton(withTitle: $0) }
            NSApp.activate(ignoringOtherApps: true)
            return a.runModal() == .alertFirstButtonReturn
        }
    }

    /// Ana kuyruğun içinden runModal çağrılırsa kuyruk durur ve pencere açıkken pil alarmı çalmaz;
    /// bu yüzden pencere doğrudan çalışma döngüsünden açılır.
    static func modal(_ body: @escaping @MainActor () -> Bool) async -> Bool {
        await withCheckedContinuation { c in
            RunLoop.main.perform { c.resume(returning: MainActor.assumeIsolated { body() }) }
        }
    }
}
