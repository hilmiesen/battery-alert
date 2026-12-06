import AppKit
import SwiftUI

@main @MainActor struct Test {
    static var failed = 0
    static func check(_ ok: Bool, _ name: String) { print(ok ? "✓" : "✗ BAŞARISIZ", name); if !ok { failed += 1 } }

    static func main() async {
        var e = AlertEngine()
        func ev(_ p: Int, bat: Bool = true, mute: Bool = false) -> Bool {
            e.evaluate(percent: p, onBattery: bat, muted: mute, threshold: 5, continuousAt: 3)
        }
        check([8, 6].allSatisfy { !ev($0) }, "eşik üstünde uyarı yok")
        check([5, 5, 4, 4].map { ev($0) } == [true, false, true, false], "%5/4 birer kez")
        check([3, 3, 2, 2, 1, 1, 0, 0].allSatisfy { ev($0) }, "%3 ve altı sürekli")
        check(!ev(2, bat: false) && ev(4) && !ev(4), "şarj sıfırlar")
        e.reset()
        check(ev(4) && !ev(5) && !ev(4), "dalgalanmada tekrar yok")
        e.reset()
        check(!ev(5, mute: true) && !ev(2, mute: true) && ev(2), "susturma ve sonrası")
        check(AlertEngine.isContinuous(percent: 3, onBattery: true, threshold: 5, continuousAt: 3)
              && !AlertEngine.isContinuous(percent: 4, onBattery: true, threshold: 5, continuousAt: 3), "aralık seçimi")

        var ew = EarlyWarningEngine()
        func early(_ p: Int, bat: Bool = true, mute: Bool = false, on: Bool = true) -> Bool {
            ew.evaluate(percent: p, onBattery: bat, muted: mute, enabled: on, level: 20)
        }
        check([25, 21].allSatisfy { !early($0) } && early(20) && ![19, 15, 5].contains { early($0) }, "erken uyarı bir kez")
        check(!early(18, bat: false) && early(18), "erken uyarı şarjla sıfırlanır")
        ew = EarlyWarningEngine()
        check(!early(20, on: false) && !early(19, mute: true) && early(19), "erken uyarı kapalı/susturulmuşken çıkmaz, sonra çıkar")
        check(BatteryState.earlyWarningBody(minutesLeft: 70) == "About 1 hr 10 min left. Plug in your Mac soon."
              && BatteryState.earlyWarningBody(minutesLeft: nil) == "Plug in your Mac soon.", "erken uyarı metni")
        check(BatteryState.notificationBody(percent: 4, minutesLeft: 12) == "Battery at 4%, about 12 min left — plug in now!", "bildirimde süre")
        check(BatteryState.notificationBody(percent: 4, minutesLeft: nil) == "Battery at 4% — plug in now!", "tahmin yoksa yalnızca yüzde")
        let onBat = BatteryState(percent: 42, onBattery: true, charging: false)
        let onAC = BatteryState(percent: 42, onBattery: false, charging: true)
        check(BatteryState.cableNotice(from: onBat, to: onAC)?.title == "Power Cable Connected"
              && BatteryState.cableNotice(from: onAC, to: onBat)?.title == "Power Cable Disconnected", "kablo bildirimi")
        check(BatteryState.cableNotice(from: nil, to: onAC) == nil && BatteryState.cableNotice(from: onBat, to: onBat) == nil, "değişiklik yoksa kablo bildirimi yok")
        check(BatteryState.notificationTitle(percent: 4, continuousAt: 3) == "⚠️ Battery Low"
              && BatteryState.notificationTitle(percent: 3, continuousAt: 3) == "⚠️ Battery Critically Low", "bildirim başlığı")
        check(BatteryState.validMinutes(-1, onBattery: true) == nil && BatteryState.validMinutes(0, onBattery: true) == nil
              && BatteryState.validMinutes(90, onBattery: false) == nil && BatteryState.validMinutes(90, onBattery: true) == 90, "süre geçerliliği")
        func st(_ p: Int, _ bat: Bool, _ ch: Bool, _ left: Int?, _ full: Int?) -> BatteryState {
            BatteryState(percent: p, onBattery: bat, charging: ch, minutesLeft: left, minutesToFull: full)
        }
        check(st(45, true, false, 130, nil).menuText == "Battery: 45% — 2 hr 10 min left"
              && st(45, true, false, nil, nil).menuText == "Battery: 45% — Calculating Time"
              && st(45, false, true, nil, 80).menuText == "Battery: 45% — Charging, 1 hr 20 min Until Full"
              && st(45, false, true, nil, nil).menuText == "Battery: 45% — Charging"
              && st(100, false, false, nil, nil).menuText == "Battery: 100% — Plugged In", "menü satırı")
        check(StatusIcon.fillColor(st(10, false, true, nil, nil), lowPower: false) == .systemRed
              && StatusIcon.fillColor(st(11, false, true, nil, nil), lowPower: false) == .systemOrange
              && StatusIcon.fillColor(st(19, false, true, nil, nil), lowPower: true) == .systemOrange
              && StatusIcon.fillColor(st(20, false, true, nil, nil), lowPower: false) == .systemGreen
              && StatusIcon.fillColor(st(10, true, false, nil, nil), lowPower: true) == .systemRed
              && StatusIcon.fillColor(st(11, true, false, nil, nil), lowPower: false) == .systemOrange, "simge renkleri")
        check(ceil(StatusIcon.image(st(5, true, false, nil, nil), muted: false, lowPower: false).size.width) + 16 == 64, "sistem simgesiyle aynı genişlik")
        check(StatusIcon.image(st(7, true, false, nil, nil), muted: false, lowPower: false).size.width + 16 == 63, "%7 genişliği sistemle aynı")
        let rows: [(BatteryState?, Bool, Bool)] = [(st(100, true, false, nil, nil), false, false), (st(60, true, false, nil, nil), false, false),
            (st(18, true, false, nil, nil), false, false), (st(5, true, false, nil, nil), false, false), (st(7, false, true, nil, nil), false, false),
            (st(60, false, true, nil, nil), false, false), (st(60, true, false, nil, nil), false, true), (st(60, true, false, nil, nil), true, false), (nil, false, false)]
        let sheet = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 960, pixelsHigh: 1080, bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        for (col, name) in [NSAppearance.Name.aqua, .darkAqua].enumerated() {
            NSAppearance(named: name)!.performAsCurrentDrawingAppearance {
                for (i, r) in rows.enumerated() {
                    let img = StatusIcon.image(r.0, muted: r.1, lowPower: r.2)
                    let px = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(img.size.width * 6), pixelsHigh: 108, bitsPerSample: 8,
                        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                    px.size = img.size
                    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: px)
                    img.draw(in: NSRect(origin: .zero, size: img.size))
                    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: sheet)
                    (col == 0 ? NSColor(white: 0.9, alpha: 1) : NSColor(white: 0.15, alpha: 1)).setFill()
                    NSRect(x: col * 480, y: 1080 - (i + 1) * 120, width: 480, height: 120).fill()
                    px.draw(in: NSRect(x: CGFloat(col * 480 + 20), y: CGFloat(1080 - (i + 1) * 120 + 6), width: img.size.width * 6, height: 108))
                }
            }
        }
        try? sheet.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "build/simge.png"))
        check(BatteryState.longTime(125) == "2 hr 5 min" && BatteryState.longTime(60) == "1 hr", "süre biçimi")

        let suite = "piluyari.test"; let d = UserDefaults(suiteName: suite)!; d.removePersistentDomain(forName: suite)
        let s = AppSettings(defaults: d)
        check([s.threshold, s.continuousAt, s.interval, s.criticalInterval, s.repeatCount, s.volume] as [Int] == ([10, 5, 30, 15, 3, 80] as [Int])
              && s.sound == "Glass" && s.earlyWarning && s.earlyLevel == 20, "varsayılanlar")
        s.threshold = 2
        check(s.continuousAt == 2, "sınır eşiği aşamaz")
        s.sound = "Ping"; s.soundEnabled = false; s.continuousSound = false; s.earlyWarning = false; s.earlyLevel = 35
        let s2 = AppSettings(defaults: d)
        check(s2.threshold == 2 && s2.continuousAt == 2 && s2.sound == "Ping" && !s2.soundEnabled
              && !s2.earlyWarning && s2.earlyLevel == 35, "ayarlar kalıcı")
        s.restoreDefaults()
        check(s.threshold == 10 && s.continuousAt == 5 && s.soundEnabled && s.earlyWarning && s.earlyLevel == 20, "varsayılanlara dön")
        s.soundEnabled = false; s.continuousSound = false
        let quiet = BatteryMonitor(settings: s), before = OutputDevice.current?.volume
        quiet.playAlarm(percent: 1)
        try? await Task.sleep(for: .milliseconds(150))
        check(!quiet.player.isPlaying && OutputDevice.current?.volume == before, "ses kapalıyken alarm çalmaz, seviye değişmez")
        check(!s.soundAllowed(percent: 5) && !s.anySound, "ikisi kapalı: ses yok")
        s.continuousSound = true
        check(s.soundAllowed(percent: 5) && !s.soundAllowed(percent: 6), "yalnızca sürekli uyarıda ses")
        s.soundEnabled = true; s.continuousSound = false
        check(s.soundAllowed(percent: 5) && s.soundAllowed(percent: 1) && s.anySound, "Sesli Uyarı açık: hepsi sesli")
        d.removeObject(forKey: "surekliSesli"); d.set(false, forKey: "sesliUyari")
        check(!AppSettings(defaults: d).anySound, "eski kapalı tercih korunur")
        s.restoreDefaults()
        check(AlarmPlayer.sounds.count == 14, "ses listesi")
        print("pil:", BatteryState.read() as Any)

        func weak(_ seq: [(Int, Bool, Bool)], muted: Bool = false) -> [Bool] {
            var w = WeakChargerEngine()
            return seq.map { w.evaluate(percent: $0.0, onAC: $0.1, draining: $0.2, muted: muted, threshold: 10) }
        }
        check(weak([(50, true, true), (49, true, true), (48, true, true), (47, true, true), (43, true, true)]) == [false, false, true, false, true], "şarj yetersiz: 2 puan, sonra 5 puan")
        check(weak([(9, true, true), (8, true, true), (8, true, true), (7, true, true)]) == [false, true, false, true], "şarj yetersiz: eşik altında her puan")
        check(!weak([(50, true, false), (51, true, false), (52, true, false)]).contains(true), "normal şarjda uyarı yok")
        check(!weak([(100, true, false), (97, true, false), (95, true, false)]).contains(true), "dolu pilde doğal düşüşte uyarı yok")
        check(!weak([(50, false, true), (40, false, true)]).contains(true), "pil gücündeyken şarj uyarısı yok")
        check(!weak([(50, true, true), (45, true, true)], muted: true).contains(true), "susturulunca şarj uyarısı yok")
        check(Watchdog.restartDelay(crashes: [], now: 1000).delay == 2
              && Watchdog.restartDelay(crashes: [900, 910, 920, 930, 940], now: 1000).delay == 120
              && Watchdog.restartDelay(crashes: [1, 2, 3, 4, 5], now: 1000).kept == [1000], "çökme döngüsü koruması")
        print("akım:", batteryAmperage() as Any)

        // Gerçek ses donanımı, düşük seviyeyle.
        if ProcessInfo.processInfo.environment["SESLI_TEST"] == nil {
            print("- sesli testler atlandı (SESLI_TEST=1 ile çalışır)")
        } else if let dev = OutputDevice.current, let old = dev.volume {
            let m = dev.muted ?? false, target = min(old + 0.10, 1)
            let p = AlarmPlayer()
            func near(_ a: Float?, _ b: Float) -> Bool { abs((a ?? -1) - b) < 0.02 }
            func scenario(_ name: String, mute: Bool, early: Bool) async {
                dev.setMuted(mute)
                let start = dev.volume!
                let t = Task { await p.alarm(sound: "Tink", count: 2, volumePercent: Int((target * 100).rounded())) }
                try? await Task.sleep(for: .milliseconds(250))
                check(near(dev.volume, target) && dev.muted != true, name + ": yükseldi/açıldı")
                if early { p.stop() }
                await t.value
                check(near(dev.volume, start) && dev.muted == mute, name + ": geri döndü")
            }
            await scenario("kısık", mute: false, early: false)
            await scenario("sessiz", mute: true, early: false)
            await scenario("erken kesme", mute: false, early: true)
            dev.setVolume(old); dev.setMuted(m)
        } else { print("- ses seviyesi okunamadı, ses testi atlandı") }

        _ = NSApplication.shared
        let v = NSHostingView(rootView: SettingsView(settings: s, monitor: BatteryMonitor(settings: s)))
        v.frame = NSRect(x: 0, y: 0, width: 460, height: 760)
        let w = NSWindow(contentRect: v.frame, styleMask: [.titled], backing: .buffered, defer: false)
        w.contentView = v
        w.isReleasedWhenClosed = false
        try? await Task.sleep(for: .milliseconds(500))
        if CommandLine.arguments.count > 1, let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
            v.cacheDisplay(in: v.bounds, to: r)
            try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        }
        func find(_ v: NSView) -> [InfoButton] { ((v as? InfoButton).map { [$0] } ?? []) + v.subviews.flatMap(find) }
        let icons = find(v)
        check(icons.count == Info.allCases.count, "her ayarda soru işareti (\(icons.count))")
        s.soundEnabled = false; s.continuousSound = false
        try? await Task.sleep(for: .milliseconds(300))
        check(find(v).allSatisfy(\.isEnabled), "ses kapalıyken de soru işaretleri çalışır")
        if let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
            v.cacheDisplay(in: v.bounds, to: r)
            try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "build/ayarlar-sessiz.png"))
        }
        w.setFrameOrigin(NSPoint(x: 600, y: 200))
        w.orderFrontRegardless()
        if icons.count >= 2 {
            let (a, b) = (icons[0], icons[1])
            a.hover(true); check(a.isOpen && !a.pinned, "üzerine gelince açılır")
            a.hover(false); check(!a.isOpen, "ayrılınca kapanır")
            a.hover(true); a.performClick(nil); a.hover(false); check(a.isOpen && a.pinned, "tıklayınca açık kalır")
            b.hover(true); check(!a.isOpen && b.isOpen, "başka ikon öncekini kapatır")
            b.performClick(nil); b.performClick(nil); check(!b.isOpen, "ikinci tıklama kapatır")
            b.performClick(nil); w.orderOut(nil); w.close(); check(!b.isOpen, "pencere kapanınca kapanır")
        }
        let ep = EarlyWarningPanel()
        ep.show(percent: 20, minutesLeft: 70)
        check(ep.isShown && ep.panel?.level == .floating && ep.panel?.isVisible == true, "erken uyarı penceresi üstte açılır")
        if let cv = ep.panel?.contentView, let r = cv.bitmapImageRepForCachingDisplay(in: cv.bounds) {
            cv.cacheDisplay(in: cv.bounds, to: r)
            try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "build/erken-uyari.png"))
        }
        try? await Task.sleep(for: .seconds(1))
        check(ep.isShown, "erken uyarı penceresi kendiliğinden kapanmaz")
        ep.close()
        check(!ep.isShown, "Dismiss pencereyi kapatır")
        let sample = NSHostingView(rootView: InfoBalloon(title: Info.continuous.title, text: Info.continuous.text))
        sample.frame = NSRect(origin: .zero, size: sample.fittingSize)
        if let r = sample.bitmapImageRepForCachingDisplay(in: sample.bounds) {
            sample.cacheDisplay(in: sample.bounds, to: r)
            try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "build/balon.png"))
        }
        func json(_ tag: String, host: String = "https://github.com/hilmiesen/battery-alert/releases/download/", digest: String = "sha256:" + String(repeating: "a", count: 64)) -> Data {
            try! JSONSerialization.data(withJSONObject: ["tag_name": tag, "assets": [["name": Release.asset, "size": 5,
                "digest": digest, "browser_download_url": host + tag + "/" + Release.asset]]])
        }
        check(Release.parse(json("v1.3.0"))?.version == "1.3.0", "sürüm yanıtı okunur")
        check([json("1.3.0"), json("v1.3"), json("v1.3.0", host: "https://example.com/"), json("v1.3.0", digest: "sha256:ab"), json("v../x"), Data()]
              .allSatisfy { Release.parse($0) == nil }, "geçersiz sürüm yanıtı reddedilir")
        check(Release.isNewer("1.10.0", than: "1.9.9") && Release.isNewer("2.0.0", than: "1.9.9")
              && !Release.isNewer("1.2.7", than: "1.2.7") && !Release.isNewer("1.2.6", than: "1.2.7"), "sürüm karşılaştırma")
        let hello = Release(version: "1.0.1", url: URL(string: "https://example.com")!, sha256: "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824", size: 5)
        check(hello.matches(Data("hello".utf8)) && !hello.matches(Data("hellp".utf8)), "SHA-256 denetimi")
        let ms = "batteryalert.test.tasima", md = UserDefaults(suiteName: ms)!
        md.removePersistentDomain(forName: ms)
        md.set(40, forKey: "aralik")
        AppSettings.migrate(from: ["esik": 12, "ses": "Ping", "aralik": 60, "ilkKurulumTamam": true], to: md)
        AppSettings.migrate(from: ["esik": 30], to: md)
        check(md.integer(forKey: "esik") == 12 && md.string(forKey: "ses") == "Ping" && md.integer(forKey: "aralik") == 40
              && !md.bool(forKey: "ilkKurulumTamam"), "eski kimliğin ayarları bir kez taşınır")
        md.removePersistentDomain(forName: ms)
        var ran = false
        let alive = await Updater.modal {
            Task { @MainActor in ran = true }
            let end = Date().addingTimeInterval(2)
            while !ran && Date() < end { RunLoop.main.run(mode: .modalPanel, before: Date().addingTimeInterval(0.05)) }
            return ran
        }
        check(alive, "güncelleme penceresi açıkken alarm görevleri çalışır")
        if ProcessInfo.processInfo.environment["AG_TEST"] == "1" {
            do {
                let r = try await Updater.fetch()
                let f = try await Updater.download(r)
                print("GitHub:", r.version, r.sha256)
                check(FileManager.default.fileExists(atPath: f.path), "gerçek indirme, özet ve karantina işareti")
                do { _ = try await Updater.download(Release(version: r.version, url: r.url, sha256: hello.sha256, size: r.size)); check(false, "yanlış özet reddedilir") }
                catch { check(true, "yanlış özet reddedilir") }
            } catch { check(false, "GitHub: \(error)") }
        }
        d.removePersistentDomain(forName: suite)
        print(failed == 0 ? "TÜM TESTLER GEÇTİ" : "\(failed) TEST BAŞARISIZ")
        exit(failed == 0 ? 0 : 1)
    }
}
