import AppKit
import UserNotifications

enum Renk { case yesil, sari, kirmizi }

/// Yalnızca önizleme için: içine konan görünümün arkasına düz zemin çizer.
final class OnizlemeZemini: NSView {
    private let zemin: NSColor
    init(frame: NSRect, zemin: NSColor) {
        self.zemin = zemin
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func draw(_ alan: NSRect) {
        zemin.setFill()
        bounds.fill()
    }
}

/// Menü çubuğu simgesi, menü, zamanlayıcı ve bildirim. Eylemci yalnızca buradan çağrılır.
/// Ritim: 300 sn'de bir ölçer, kırmızıdayken 30 sn. Menü açılınca ve çekirdek bellek
/// baskısı olayı bildirince hemen yeniden ölçer.
final class Arayuz: NSObject, NSApplicationDelegate, NSMenuDelegate, UNUserNotificationCenterDelegate {
    private let cfg = Yapilandirma.yukle()
    private let simge = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private var zamanlayici: Timer?
    private var baskiKaynagi: DispatchSourceMemoryPressure?

    /// Swap-in hızı ve CPU farkı için referans ölçüm (en az 20 sn eski tutulur).
    private var referans: Olcum?
    private var son: Olcum?
    private var swapInHizi: Double = 0      // dakikada sayfa
    private var skorlar: [UygulamaSkoru] = []
    private var renk: Renk = .yesil
    private var sonBildirim: Date?
    private var sonOlcumZamani = Date.distantPast
    /// Son Kapat eyleminin sonucu; menüde `mesajSuresi` boyunca gösterilir.
    private var sonMesaj: (metin: String, uyari: Bool, zaman: Date)?
    private let mesajSuresi: TimeInterval = 120

    // MARK: - Başlangıç

    func applicationDidFinishLaunching(_ bildirim: Notification) {
        // Geliştirme yardımcısı: menüyü PNG'ye çizip çıkar. Kullanım: --onizleme dosya.png [koyu]
        if let i = CommandLine.arguments.firstIndex(of: "--onizleme"), CommandLine.arguments.count > i + 1 {
            onizlemeYaz(CommandLine.arguments[i + 1], koyu: CommandLine.arguments.contains("koyu"))
            NSApp.terminate(nil)
            return
        }
        // Geliştirme yardımcısı: Chrome sekme kilidinin sonucunu yazdırıp çık.
        if CommandLine.arguments.contains("--chrome-kilit") {
            print("Chrome sekme kilidi: \(Eylemci.chromeKilidi().map { "GEÇMEZ (\($0.okunamadi ? "Kapat sorar" : "Kapat reddeder")): \($0.neden)" } ?? "GEÇER (Kapat çalışır)")")
            NSApp.terminate(nil)
            return
        }
        let surum = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        Gunluk.yaz("başladı sürüm=\(surum) tik=\(Int(cfg.tikSaniye))sn")
        menu.delegate = self
        simge.menu = menu
        simgeyiGuncelle()

        let merkez = UNUserNotificationCenter.current()
        merkez.delegate = self
        merkez.requestAuthorization(options: [.alert, .sound]) { verildi, hata in
            Gunluk.yaz("bildirim izni verildi=\(verildi) hata=\(hata.map { "\($0)" } ?? "yok")")
        }

        // Çekirdek bellek baskısı değişince hemen ölç.
        let kaynak = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        kaynak.setEventHandler { [weak self] in self?.guncelle(neden: "baski-olayi") }
        kaynak.resume()
        baskiKaynagi = kaynak

        guncelle(neden: "acilis")
        // İlk hız ölçümü için kısa bir ikinci ölçüm.
        zamanlayiciKur(30)

        if CommandLine.arguments.contains("--bildirim-dene") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                self?.bildir(baslik: "Bellek Gözcüsü", govde: "Bildirim denemesi: bunu görüyorsanız uyarılar çalışıyor.")
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { NSApp.terminate(nil) }
        }
    }

    // MARK: - Ölçüm

    private func guncelle(neden: String) {
        // Olay fırtınasına karşı: 5 sn içinde ikinci ölçüm yapılmaz (menü açılışı hariç).
        if neden == "baski-olayi", Date().timeIntervalSince(sonOlcumZamani) < 5 { return }
        sonOlcumZamani = Date()

        let olcum = Olcer.olc()
        skorlar = Skorlayici.skorla(olcum, onceki: referans, cfg: cfg)

        if let ref = referans {
            let dakika = olcum.zaman.timeIntervalSince(ref.zaman) / 60
            if dakika >= 20.0 / 60 {
                swapInHizi = Double(olcum.swapInSayfa &- ref.swapInSayfa) / dakika
                referans = olcum
            }
        } else {
            referans = olcum
        }
        son = olcum

        let eski = renk
        renk = renkHesapla(olcum)
        simgeyiGuncelle()

        let ilk = skorlar.prefix(3).map { "\($0.ad):\(Int($0.ayakIziMB))MB" }.joined(separator: ",")
        Gunluk.yaz("olcum neden=\(neden) renk=\(renk) swap=\(Int(olcum.swapKullanilanMB))/\(Int(olcum.swapToplamMB))MB swapin_dk=\(Int(swapInHizi)) baski=\(olcum.baski) ilk=\(ilk)")

        if renk == .kirmizi && eski != .kirmizi { kirmiziUyarisi() }
        zamanlayiciKur(renk == .kirmizi ? cfg.kirmiziTikSaniye : cfg.tikSaniye)
    }

    private func renkHesapla(_ o: Olcum) -> Renk {
        if o.baski >= 4 || swapInHizi > cfg.esikKirmizi { return .kirmizi }
        if o.baski >= 2 || swapInHizi > cfg.esikSari { return .sari }
        return .yesil
    }

    private func zamanlayiciKur(_ saniye: Double) {
        zamanlayici?.invalidate()
        let t = Timer(timeInterval: saniye, repeats: false) { [weak self] _ in self?.guncelle(neden: "tik") }
        RunLoop.main.add(t, forMode: .common)
        zamanlayici = t
    }

    // MARK: - Simge

    private func simgeyiGuncelle() {
        simge.button?.image = Simge.menuCubugu(renk: renk)
        simge.button?.toolTip = "Bellek Gözcüsü · \(renk.etiket)"
    }

    // MARK: - Bildirim

    /// Kırmızıya geçişte, bekleme süresi dolmuşsa bildirir. Eşikler kalibre edilmediği için
    /// yalnızca geçişte ve bekleme süresiyle tetiklenir.
    private func kirmiziUyarisi() {
        if let onceki = sonBildirim, Date().timeIntervalSince(onceki) < cfg.bildirimBeklemeDk * 60 { return }
        sonBildirim = Date()
        let oneriler = skorlar.filter { if case .kapatilabilir = $0.durum { return true } else { return false } }
            .prefix(3)
            .map { "\($0.ad) \(Bicim.boyut($0.ayakIziMB))" }
        let govde = oneriler.isEmpty
            ? "Bellek baskısı yüksek, kapatılabilir uygulama bulunamadı."
            : "Kapatmayı düşünün: " + oneriler.joined(separator: ", ") + ". Menü çubuğundaki daireden kapatabilirsiniz."
        bildir(baslik: "RAM baskısı yüksek", govde: govde)
    }

    private func bildir(baslik: String, govde: String) {
        let icerik = UNMutableNotificationContent()
        icerik.title = baslik
        icerik.body = govde
        icerik.sound = .default
        let istek = UNNotificationRequest(identifier: UUID().uuidString, content: icerik, trigger: nil)
        UNUserNotificationCenter.current().add(istek) { hata in
            Gunluk.yaz("bildirim \(hata == nil ? "gönderildi" : "HATA \(hata!)"): \(baslik)")
        }
    }

    /// Uygulama öndeymiş gibi sayıldığı için bildirimin yine de görünmesini sağlar.
    func userNotificationCenter(_ merkez: UNUserNotificationCenter, willPresent bildirim: UNNotification,
                                withCompletionHandler tamamlayici: @escaping (UNNotificationPresentationOptions) -> Void) {
        tamamlayici([.banner, .sound])
    }

    // MARK: - Menü

    func menuWillOpen(_ menu: NSMenu) {
        guncelle(neden: "menu")
        menuyuKur()
    }

    private func menuyuKur() {
        menu.removeAllItems()
        func etiket(_ metin: String, kucuk: Bool = false) {
            let oge = NSMenuItem(title: metin, action: nil, keyEquivalent: "")
            oge.isEnabled = false
            oge.attributedTitle = NSAttributedString(string: metin, attributes: [
                .font: NSFont.systemFont(ofSize: kucuk ? 11 : 12, weight: kucuk ? .semibold : .regular),
                .foregroundColor: NSColor.secondaryLabelColor,
            ])
            menu.addItem(oge)
        }

        if let o = son {
            let kart = NSMenuItem()
            kart.view = RamKarti(olcum: o, renk: renk, swapInHizi: swapInHizi)
            menu.addItem(kart)
        }
        if let m = sonMesaj, Date().timeIntervalSince(m.zaman) > mesajSuresi { sonMesaj = nil }
        if let m = sonMesaj {
            menu.addItem(.separator())
            let oge = NSMenuItem()
            oge.view = MesajSatiri(metin: m.metin, uyari: m.uyari)
            menu.addItem(oge)
        }
        menu.addItem(.separator())
        etiket("EN ÇOK BELLEK KULLANANLAR", kucuk: true)

        let ramToplam = son?.ram.toplamMB ?? 0
        for s in skorlar.prefix(8) {
            let oge = NSMenuItem()
            oge.view = UygulamaSatiri(uygulama: s, ramToplamMB: ramToplam, hedef: self,
                                      islem: #selector(kapatButonu(_:)))
            menu.addItem(oge)
        }
        if skorlar.isEmpty { etiket("Listelenecek uygulama yok") }

        menu.addItem(.separator())
        for (baslik, sembol, islem) in [("Şimdi ölç", "arrow.clockwise", #selector(simdiOlc)),
                                        ("Bildirimi dene", "bell", #selector(bildirimiDene)),
                                        ("Günlüğü aç", "doc.text", #selector(gunluguAc))] {
            let oge = NSMenuItem(title: baslik, action: islem, keyEquivalent: "")
            oge.target = self
            oge.image = NSImage(systemSymbolName: sembol, accessibilityDescription: nil)
            menu.addItem(oge)
        }
        menu.addItem(.separator())
        let cik = NSMenuItem(title: "Çık", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        cik.image = NSImage(systemSymbolName: "power", accessibilityDescription: nil)
        menu.addItem(cik)
    }

    /// Satırdaki Kapat butonu. Özel görünümlerde menü kendiliğinden kapanmaz, elle kapatılır.
    @objc private func kapatButonu(_ buton: NSButton) {
        guard let yol = buton.identifier?.rawValue else { return }
        menu.cancelTracking()
        DispatchQueue.main.async { [weak self] in self?.kapat(yol: yol) }
    }

    private func kapat(yol: String, chromeOnayli: Bool = false) {
        guard let s = skorlar.first(where: { $0.yol == yol }) else { return }
        switch Eylemci.kapat(s, cfg: cfg, chromeOnayli: chromeOnayli) {
        case .kapatildi:
            sonMesaj = ("\(s.ad) için kapatma isteği gönderildi", false, Date())
            Gunluk.yaz("eylem kapat=\(s.ad) sonuc=istek-gonderildi")
        case .reddedildi(let neden):
            sonMesaj = ("\(s.ad) kapatılmadı: \(neden)", true, Date())
            Gunluk.yaz("eylem kapat=\(s.ad) sonuc=reddedildi neden=\(neden)")
            bildir(baslik: "\(s.ad) kapatılmadı", govde: neden)
        case .onayGerekli(let neden):
            let evet = onayIste(uygulama: s.ad, neden: neden)
            Gunluk.yaz("eylem kapat=\(s.ad) sonuc=onay-soruldu cevap=\(evet ? "kapat" : "vazgec") neden=\(neden)")
            if evet {
                kapat(yol: yol, chromeOnayli: true)
            } else {
                sonMesaj = ("\(s.ad) kapatılmadı: vazgeçildi", true, Date())
            }
        }
    }

    /// Chrome ayarı okunamadığında "yine de kapatılsın mı" diye sorar. Kapat'a basılırsa true.
    private func onayIste(uygulama: String, neden: String) -> Bool {
        let uyari = NSAlert()
        uyari.alertStyle = .warning
        uyari.messageText = "\(uygulama) yine de kapatılsın mı?"
        uyari.informativeText = "\(neden).\n\nChrome'da \"Kaldığın yerden devam et\" açık olan profillerin "
            + "sekmeleri Chrome yeniden açılınca geri gelir; kapalı olanlarınki kaybolur."
        uyari.addButton(withTitle: "Kapat")
        uyari.addButton(withTitle: "Vazgeç")
        NSApp.activate(ignoringOtherApps: true)
        uyari.window.level = .floating
        return uyari.runModal() == .alertFirstButtonReturn
    }

    @objc private func simdiOlc() { guncelle(neden: "elle") }
    @objc private func bildirimiDene() {
        bildir(baslik: "Bellek Gözcüsü", govde: "Bildirim denemesi: bunu görüyorsanız uyarılar çalışıyor.")
    }
    @objc private func gunluguAc() { NSWorkspace.shared.open(Gunluk.dosya) }

    // MARK: - Önizleme (geliştirme)

    /// Menü görünümlerini ve üç durum simgesini tek bir PNG'ye çizer; ekrana bağımlı değildir.
    private func onizlemeYaz(_ dosya: String, koyu: Bool) {
        let olcum = Olcer.olc()
        let skor = Skorlayici.skorla(olcum, onceki: nil, cfg: cfg)
        let tema = NSAppearance(named: koyu ? .darkAqua : .aqua)
        let zemin = koyu ? NSColor(white: 0.17, alpha: 1) : NSColor(white: 0.95, alpha: 1)

        var gorunumler: [NSView] = [
            RamKarti(olcum: olcum, renk: renkHesapla(olcum), swapInHizi: 50726),
            MesajSatiri(metin: "Slack için kapatma isteği gönderildi", uyari: false),
        ]
        gorunumler += skor.prefix(8).map {
            UygulamaSatiri(uygulama: $0, ramToplamMB: olcum.ram.toplamMB, hedef: self, islem: #selector(kapatButonu(_:)))
        }
        let simgeSeridi: CGFloat = 48
        let yukseklik = simgeSeridi + gorunumler.reduce(0) { $0 + $1.frame.height }
        let resim = NSImage(size: NSSize(width: menuGenisligi, height: yukseklik))
        resim.lockFocus()
        zemin.setFill()
        NSRect(x: 0, y: 0, width: menuGenisligi, height: yukseklik).fill()

        // Üst şerit: üç durum simgesi, 2 kat büyütülmüş
        var x: CGFloat = 16
        tema?.performAsCurrentDrawingAppearance {
            for r in [Renk.yesil, .sari, .kirmizi] {
                Simge.menuCubugu(renk: r).draw(in: NSRect(x: x, y: yukseklik - 40, width: 48, height: 36))
                x += 64
            }
        }
        // Görünümler
        var ust = yukseklik - simgeSeridi
        for g in gorunumler {
            // Menü zemini saydam olduğundan, görünümü zemin rengi çizen bir kaba koyup çiz.
            let kap = OnizlemeZemini(frame: g.frame, zemin: zemin)
            kap.appearance = tema
            g.frame.origin = .zero
            kap.addSubview(g)
            kap.layoutSubtreeIfNeeded()
            if let temsil = kap.bitmapImageRepForCachingDisplay(in: kap.bounds) {
                kap.cacheDisplay(in: kap.bounds, to: temsil)
                ust -= kap.frame.height
                temsil.draw(in: NSRect(x: 0, y: ust, width: kap.frame.width, height: kap.frame.height))
            }
        }
        resim.unlockFocus()
        if let tiff = resim.tiffRepresentation, let t = NSBitmapImageRep(data: tiff),
           let png = t.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dosya))
        }
    }
}
