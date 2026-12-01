import Foundation

/// Çökme bekçisi: uygulama, kendi dosyasını "--bekci" ile ikinci bir süreç olarak başlatır ve
/// aradaki boruyu açık tutar. Normal çıkışta boruya "Q" yazılır; "Q" gelmeden boru kapanırsa
/// uygulama çökmüştür ve bekçi yeniden açar.
@MainActor
final class Watchdog {
    static let argument = "--bekci"
    private var process: Process?
    private var pipe: Pipe?
    private var stopping = false

    func start() {
        guard !stopping, let exe = Bundle.main.executableURL else { return }
        let p = Process(), channel = Pipe()
        p.executableURL = exe
        p.arguments = [Self.argument]
        p.standardInput = channel
        p.terminationHandler = { _ in
            // Bekçi ölürse (döngüye girmeden) yeniden başlat.
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { MainActor.assumeIsolated { self.start() } }
        }
        do {
            try p.run()
            try? channel.fileHandleForReading.close()
            process = p
            pipe = channel
        } catch { log.error("Bekçi başlatılamadı: \(error.localizedDescription, privacy: .public)") }
    }

    func stop() {
        stopping = true
        try? pipe?.fileHandleForWriting.write(contentsOf: Data("Q".utf8))
        try? pipe?.fileHandleForWriting.close()
    }

    /// Sürekli çöken uygulama döngüye girmesin: 10 dakikada 5'ten fazla çökmede 2 dk bekle.
    nonisolated static func restartDelay(crashes: [Double], now: Double) -> (delay: UInt32, kept: [Double]) {
        let kept = crashes.filter { now - $0 < 600 && $0 <= now } + [now]
        return (kept.count > 5 ? 120 : 2, kept)
    }

    /// Bekçi sürecinin gövdesi.
    nonisolated static func runHelper() -> Never {
        let data = FileHandle.standardInput.readDataToEndOfFile()
        guard data.isEmpty else { exit(0) }
        let key = "cokmeZamanlari", d = UserDefaults.standard
        let r = restartDelay(crashes: d.array(forKey: key) as? [Double] ?? [], now: Date().timeIntervalSince1970)
        d.set(r.kept, forKey: key)
        log.error("Uygulama beklenmedik şekilde kapandı; \(r.delay, privacy: .public) sn sonra yeniden açılacak")
        sleep(r.delay)
        let open = Process()
        open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        open.arguments = ["-g", Bundle.main.bundlePath]
        try? open.run()
        open.waitUntilExit()
        exit(open.terminationStatus)
    }
}
