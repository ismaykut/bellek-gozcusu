import Foundation
import AppKit

/// Bir uygulamanın kapatılabilirlik durumu.
enum Durum {
    case kapatilabilir
    case korumali(String)    // kullanıcı listesi ya da öndeki uygulama: bu tikte dokunulmaz
    case kapatilmaz(String)  // v1'de hiç Kapat butonu verilmez (Claude Code)
}

/// Uygulama bazında toplanmış bellek kalemi. Chrome'un onlarca süreci tek kalemdir.
struct UygulamaSkoru {
    let ad: String
    let yol: String            // .app paketinin yolu; Claude Code için boş
    let pidler: [pid_t]
    let ayakIziMB: Double
    let bosta: Bool
    let skor: Double
    let durum: Durum
}

enum Skorlayici {
    /// Süreç listesini uygulama bazında toplar ve skora göre sıralar.
    /// skor = ayak izi; boştaysa 1,5 ile çarpılır.
    static func skorla(_ olcum: Olcum, onceki: Olcum?, cfg: Yapilandirma) -> [UygulamaSkoru] {
        let onde = NSWorkspace.shared.frontmostApplication?.bundleURL?.path

        // Yalnızca ön yüzü olan (Dock'ta görünen) uygulamalar listelenir.
        var calisanlar: [String: NSRunningApplication] = [:]
        for uygulama in NSWorkspace.shared.runningApplications
        where uygulama.activationPolicy == .regular {
            if let yol = uygulama.bundleURL?.path { calisanlar[yol] = uygulama }
        }

        // CPU farkı için önceki ölçümün süreç başına değeri.
        var oncekiCPU: [pid_t: UInt64] = [:]
        var gecenNs: Double = 0
        if let onceki = onceki {
            for s in onceki.surecler { oncekiCPU[s.pid] = s.cpuNs }
            gecenNs = olcum.zaman.timeIntervalSince(onceki.zaman) * 1_000_000_000
        }

        struct Kova { var ad = ""; var yol = ""; var pidler: [pid_t] = []; var bayt: UInt64 = 0; var cpuFarki: UInt64 = 0 }
        var kovalar: [String: Kova] = [:]

        for s in olcum.surecler {
            let anahtar: String
            var kova: Kova
            if s.yol.contains("/claude-code/") {
                anahtar = "claude-code"
                kova = kovalar[anahtar] ?? Kova(ad: "Claude Code", yol: "")
            } else if let paket = anaPaketYolu(s.yol), let uygulama = calisanlar[paket] {
                anahtar = paket
                kova = kovalar[anahtar] ?? Kova(
                    ad: uygulama.localizedName ?? URL(fileURLWithPath: paket).deletingPathExtension().lastPathComponent,
                    yol: paket)
            } else {
                continue
            }
            kova.pidler.append(s.pid)
            kova.bayt += s.ayakIziBayt
            if let eski = oncekiCPU[s.pid], s.cpuNs >= eski { kova.cpuFarki += s.cpuNs - eski }
            kovalar[anahtar] = kova
        }

        let liste = kovalar.values.map { k -> UygulamaSkoru in
            let mb = Double(k.bayt) / 1_048_576
            // Önceki ölçüm yoksa boşta sayılmaz. CPU kullanımı çekirdeğin %0,5'inin altındaysa boştadır.
            let cpuOrani = gecenNs > 0 ? Double(k.cpuFarki) / gecenNs : 1
            let bosta = gecenNs > 0 && cpuOrani < 0.005 && k.yol != onde
            let durum: Durum
            if k.yol.isEmpty {
                durum = .kapatilmaz("v1'de kapatılmaz")
            } else if cfg.dokunma.contains(k.ad) {
                durum = .korumali("korumalı")
            } else if k.yol == onde {
                durum = .korumali("önde")
            } else {
                durum = .kapatilabilir
            }
            return UygulamaSkoru(ad: k.ad, yol: k.yol, pidler: k.pidler, ayakIziMB: mb,
                                 bosta: bosta, skor: bosta ? mb * 1.5 : mb, durum: durum)
        }
        return liste.sorted { $0.skor > $1.skor }
    }

    /// Süreç yolundaki en dıştaki .app paketini bulur.
    /// Örn. "/Applications/Google Chrome.app/.../Helper.app/..." -> "/Applications/Google Chrome.app"
    private static func anaPaketYolu(_ yol: String) -> String? {
        var parcalar = [String]()
        for parca in yol.split(separator: "/", omittingEmptySubsequences: true) {
            parcalar.append(String(parca))
            if parca.hasSuffix(".app") { return "/" + parcalar.joined(separator: "/") }
        }
        return nil
    }
}
