import Foundation
import AppKit

enum KapatmaSonucu {
    case kapatildi
    case reddedildi(String)
    /// Kapatmanın güvenli olup olmadığı anlaşılamadı; kullanıcıya sorulur.
    case onayGerekli(String)
}

/// Uygulama kapatır. Yalnızca arayüzden, kullanıcı "Kapat"a bastığında çağrılır.
/// Düzgün çıkış (terminate) kullanılır: uygulama kaydedilmemiş iş için sorabilir.
/// kill -9 hiçbir yerde yoktur.
enum Eylemci {
    /// `chromeOnayli`: Chrome ayarı okunamadığında kullanıcı "yine de kapat" dediyse true.
    static func kapat(_ uygulama: UygulamaSkoru, cfg: Yapilandirma, chromeOnayli: Bool = false) -> KapatmaSonucu {
        // 1. Kullanıcı listesi
        if cfg.dokunma.contains(uygulama.ad) {
            return .reddedildi("\(uygulama.ad) korumalı listede")
        }
        // 2. Öndeki uygulama
        if NSWorkspace.shared.frontmostApplication?.bundleURL?.path == uygulama.yol {
            return .reddedildi("\(uygulama.ad) şu an önde")
        }
        // 3. Görüşme / video / sunum koruması
        if gorusmeTutuyor(uygulama.pidler) {
            return .reddedildi("\(uygulama.ad) ekranı uyanık tutuyor (görüşme, video ya da sunum olabilir)")
        }
        // 4. Chrome: sekmeler geri yüklenmeyecekse kapatma; ayar okunamıyorsa kullanıcıya sor
        if uygulama.ad == "Google Chrome", !chromeOnayli, let kilit = chromeKilidi() {
            return kilit.okunamadi ? .onayGerekli(kilit.neden) : .reddedildi(kilit.neden)
        }

        let calisanlar = NSWorkspace.shared.runningApplications.filter { $0.bundleURL?.path == uygulama.yol }
        guard !calisanlar.isEmpty else { return .reddedildi("\(uygulama.ad) zaten kapalı") }

        var hepsiTamam = true
        for c in calisanlar where !c.terminate() { hepsiTamam = false }
        if !hepsiTamam {
            // Yedek yol: AppleScript ile nazik çıkış.
            let betik = "tell application \"\(uygulama.ad)\" to quit"
            let surec = Process()
            surec.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            surec.arguments = ["-e", betik]
            try? surec.run()
        }
        return .kapatildi
    }

    /// pmset assertion çıktısında bu süreçlerden biri ekranı uyanık tutuyorsa true döner.
    private static func gorusmeTutuyor(_ pidler: [pid_t]) -> Bool {
        let surec = Process()
        let boru = Pipe()
        surec.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        surec.arguments = ["-g", "assertions"]
        surec.standardOutput = boru
        surec.standardError = Pipe()
        guard (try? surec.run()) != nil else { return false }
        let veri = boru.fileHandleForReading.readDataToEndOfFile()
        surec.waitUntilExit()
        guard let metin = String(data: veri, encoding: .utf8) else { return false }
        for satir in metin.split(separator: "\n")
        where satir.contains("PreventUserIdleDisplaySleep") || satir.contains("NoDisplaySleepAssertion") {
            // Biçim: "   pid 842(Microsoft Teams): [0x...] ..."
            guard let aralik = satir.range(of: "pid ") else { continue }
            let sayi = satir[aralik.upperBound...].prefix { $0.isNumber }
            if let pid = pid_t(sayi), pidler.contains(pid) { return true }
        }
        return false
    }

    /// Chrome'un "kaldığın yerden devam et" ayarı (session.restore_on_startup == 1) açık profillerin
    /// hepsinde açıksa nil döner; değilse ya da ayar dosyası okunamıyorsa nedeni döner
    /// (`okunamadi`: ayar kapalı değil, dosya okunamadı).
    /// Değer korumalı ayar olduğundan `Secure Preferences` içinde durur; `Preferences` yedek olarak okunur.
    /// Okuma hatası günlüğe tam haliyle yazılır.
    static func chromeKilidi() -> (neden: String, okunamadi: Bool)? {
        let kok = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Google/Chrome")
        // Açık profiller: Local State'teki last_active_profiles (yoksa Default).
        var profiller = ["Default"]
        var gorunenAd: [String: String] = [:]
        do {
            let veri = try Data(contentsOf: kok.appendingPathComponent("Local State"))
            if let json = try JSONSerialization.jsonObject(with: veri) as? [String: Any],
               let profil = json["profile"] as? [String: Any] {
                if let aktif = profil["last_active_profiles"] as? [String], !aktif.isEmpty { profiller = aktif }
                if let bilgi = profil["info_cache"] as? [String: [String: Any]] {
                    for (klasor, alanlar) in bilgi { if let ad = alanlar["name"] as? String { gorunenAd[klasor] = ad } }
                }
            }
        } catch {
            return (okumaHatasi("Local State", error), true)
        }
        for klasor in profiller {
            var deger: Int?
            var hata: (String, Error)?
            for dosya in ["Secure Preferences", "Preferences"] {
                do {
                    let veri = try Data(contentsOf: kok.appendingPathComponent("\(klasor)/\(dosya)"))
                    if let json = try JSONSerialization.jsonObject(with: veri) as? [String: Any],
                       let oturum = json["session"] as? [String: Any],
                       let d = oturum["restore_on_startup"] as? Int {
                        deger = d
                        break
                    }
                } catch {
                    if hata == nil { hata = ("\(klasor)/\(dosya)", error) }
                }
            }
            if deger == 1 { continue }
            if deger == nil, let (dosya, e) = hata { return (okumaHatasi(dosya, e), true) }
            let ad = gorunenAd[klasor].map { "\($0) (\(klasor))" } ?? klasor
            return ("Chrome'da \(ad) profilinde \"Kaldığın yerden devam et\" kapalı, kapatılırsa sekmeler kaybolur", false)
        }
        return nil
    }

    /// Okuma hatasını günlüğe tam yazar, menü için kısa neden döner.
    private static func okumaHatasi(_ dosya: String, _ hata: Error) -> String {
        Gunluk.yaz("chrome-kilit okuma-hatasi dosya=\(dosya) hata=\(hata)")
        let ns = hata as NSError
        let sonuc = "sekmeler geri gelir mi anlaşılamadı"
        switch ns.code {
        case NSFileReadNoPermissionError:
            return "macOS, Chrome ayar dosyasını (\(dosya)) okumaya izin vermiyor; \(sonuc)"
        case NSFileReadNoSuchFileError:
            return "Chrome ayar dosyası bulunamadı (\(dosya)); \(sonuc)"
        default:
            return "Chrome ayar dosyası okunamadı (\(dosya), hata \(ns.code)); \(sonuc)"
        }
    }
}
