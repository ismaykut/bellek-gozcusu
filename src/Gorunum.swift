import AppKit

/// Menüdeki özel görünümler. Hepsi sistem renkleriyle çizilir, açık ve koyu temada kendiliğinden uyum sağlar.
let menuGenisligi: CGFloat = 320

extension Renk {
    var nsRenk: NSColor {
        switch self {
        case .yesil: return .systemGreen
        case .sari: return .systemOrange
        case .kirmizi: return .systemRed
        }
    }
    var etiket: String {
        switch self {
        case .yesil: return "Normal"
        case .sari: return "Uyarı"
        case .kirmizi: return "Kritik"
        }
    }
}

enum Bicim {
    static func gb(_ mb: Double) -> String {
        String(format: "%.1f GB", mb / 1024).replacingOccurrences(of: ".", with: ",")
    }
    static func boyut(_ mb: Double) -> String { mb >= 1024 ? gb(mb) : "\(Int(mb)) MB" }
    /// Mac'in son açılıştan beri geçen süresi (uyku dahil, `uptime` ile aynı). Örn. "1 gün 18 saattir".
    static func acikKalmaSuresi() -> String {
        var acilis = timeval()
        var boyut = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &acilis, &boyut, nil, 0) == 0 else { return "bilinmiyor" }
        let saniye = Int(Date().timeIntervalSince1970) - Int(acilis.tv_sec)
        let dakika = saniye / 60
        let saat = dakika / 60
        if saat >= 24 { return "\(saat / 24) gün \(saat % 24) saattir" }
        if saat >= 1 { return "\(saat) saattir" }
        return "\(max(dakika, 1)) dakikadır"
    }

    static func sayi(_ deger: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "tr_TR")
        f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: deger)) ?? "\(Int(deger))"
    }
}

/// Metin çizim yardımcısı (çevrilmiş koordinatlı görünümler için).
private func yaz(_ metin: String, x: CGFloat, y: CGFloat, genislik: CGFloat, yazi: NSFont, renk: NSColor,
                 hiza: NSTextAlignment = .left) {
    let stil = NSMutableParagraphStyle()
    stil.alignment = hiza
    stil.lineBreakMode = .byTruncatingTail
    (metin as NSString).draw(
        in: NSRect(x: x, y: y, width: genislik, height: yazi.pointSize + 6),
        withAttributes: [.font: yazi, .foregroundColor: renk, .paragraphStyle: stil])
}

// MARK: - RAM kartı

/// Başlık, durum etiketi, RAM dökümü çubuğu ve swap çubuğu.
final class RamKarti: NSView {
    private let olcum: Olcum
    private let renk: Renk
    private let swapInHizi: Double

    init(olcum: Olcum, renk: Renk, swapInHizi: Double) {
        self.olcum = olcum
        self.renk = renk
        self.swapInHizi = swapInHizi
        super.init(frame: NSRect(x: 0, y: 0, width: menuGenisligi, height: 200))
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let sol: CGFloat = 16
        let icGenislik = menuGenisligi - 2 * sol
        let ram = olcum.ram

        // Başlık ve durum etiketi
        yaz("Bellek", x: sol, y: 10, genislik: 120, yazi: .systemFont(ofSize: 14, weight: .semibold), renk: .labelColor)
        let etiketYazisi = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
        let etiketGenisligi = (renk.etiket as NSString).size(withAttributes: [.font: etiketYazisi]).width + 16
        let hap = NSRect(x: menuGenisligi - sol - etiketGenisligi, y: 11, width: etiketGenisligi, height: 17)
        renk.nsRenk.withAlphaComponent(0.18).setFill()
        NSBezierPath(roundedRect: hap, xRadius: 8.5, yRadius: 8.5).fill()
        yaz(renk.etiket, x: hap.minX, y: hap.minY + 1.5, genislik: hap.width, yazi: etiketYazisi,
            renk: renk.nsRenk, hiza: .center)

        yaz("\(Bicim.gb(ram.kullanilanMB)) kullanılıyor  ·  toplam \(Bicim.gb(ram.toplamMB))",
            x: sol, y: 32, genislik: icGenislik, yazi: .systemFont(ofSize: 11.5), renk: .secondaryLabelColor)

        // RAM dökümü: üst üste dizilmiş çubuk
        let cubuk = NSRect(x: sol, y: 54, width: icGenislik, height: 10)
        let parcalar: [(Double, NSColor)] = [
            (ram.uygulamaMB, .systemBlue),
            (ram.sabitMB, .systemOrange),
            (ram.sikistirilmisMB, .systemPurple),
        ]
        cubukCiz(cubuk, parcalar: parcalar, toplam: ram.toplamMB)

        // Gösterge: 2 x 2
        let gosterge: [(String, Double, NSColor)] = [
            ("Uygulama", ram.uygulamaMB, .systemBlue),
            ("Sabit", ram.sabitMB, .systemOrange),
            ("Sıkıştırılmış", ram.sikistirilmisMB, .systemPurple),
            ("Boş/önbellek", ram.kalanMB, .tertiaryLabelColor),
        ]
        for (i, (ad, mb, renkDegeri)) in gosterge.enumerated() {
            let x = sol + CGFloat(i % 2) * (icGenislik / 2)
            let y = 74 + CGFloat(i / 2) * 19
            renkDegeri.setFill()
            NSBezierPath(ovalIn: NSRect(x: x, y: y + 5, width: 8, height: 8)).fill()
            yaz(ad, x: x + 14, y: y, genislik: 84, yazi: .systemFont(ofSize: 11.5), renk: .secondaryLabelColor)
            yaz(Bicim.gb(mb), x: x + 14, y: y, genislik: icGenislik / 2 - 18,
                yazi: .monospacedDigitSystemFont(ofSize: 11.5, weight: .medium), renk: .labelColor, hiza: .right)
        }

        // Ayırıcı
        NSColor.separatorColor.setFill()
        NSRect(x: sol, y: 118, width: icGenislik, height: 1).fill()

        // Swap çubuğu
        let swapOrani = olcum.swapToplamMB > 0 ? olcum.swapKullanilanMB / olcum.swapToplamMB : 0
        let swapRengi: NSColor = swapOrani > 0.85 ? .systemRed : (swapOrani > 0.5 ? .systemOrange : .systemGreen)
        yaz("Swap", x: sol, y: 126, genislik: 60, yazi: .systemFont(ofSize: 12, weight: .semibold), renk: .labelColor)
        yaz("\(Bicim.gb(olcum.swapKullanilanMB)) / \(Bicim.gb(olcum.swapToplamMB))  ·  %\(Int((swapOrani * 100).rounded()))",
            x: sol + 120, y: 127, genislik: icGenislik - 120,
            yazi: .monospacedDigitSystemFont(ofSize: 11.5, weight: .medium), renk: swapRengi, hiza: .right)
        cubukCiz(NSRect(x: sol, y: 148, width: icGenislik, height: 6),
                 parcalar: [(olcum.swapKullanilanMB, swapRengi)], toplam: olcum.swapToplamMB)

        yaz("Diske taşma hızı (swap-in)  \(Bicim.sayi(swapInHizi)) sayfa/dk", x: sol, y: 157, genislik: icGenislik,
            yazi: .systemFont(ofSize: 11), renk: .secondaryLabelColor)

        yaz("Mac \(Bicim.acikKalmaSuresi()) açık", x: sol, y: 177, genislik: icGenislik,
            yazi: .systemFont(ofSize: 11), renk: .secondaryLabelColor)
    }

    /// Yuvarlak uçlu, parçalı çubuk.
    private func cubukCiz(_ alan: NSRect, parcalar: [(Double, NSColor)], toplam: Double) {
        let yaricap = alan.height / 2
        let yol = NSBezierPath(roundedRect: alan, xRadius: yaricap, yRadius: yaricap)
        NSColor.quaternaryLabelColor.setFill()
        yol.fill()
        guard toplam > 0 else { return }
        NSGraphicsContext.saveGraphicsState()
        yol.addClip()
        var x = alan.minX
        for (deger, renkDegeri) in parcalar where deger > 0 {
            let genislik = min(CGFloat(deger / toplam) * alan.width, alan.maxX - x)
            guard genislik > 0 else { continue }
            renkDegeri.setFill()
            NSRect(x: x, y: alan.minY, width: genislik, height: alan.height).fill()
            x += genislik
        }
        NSGraphicsContext.restoreGraphicsState()
    }
}

// MARK: - Uygulama satırı

/// Simge, ad, RAM payı çubuğu, boyut ve Kapat butonu (ya da korunma etiketi).
final class UygulamaSatiri: NSView {
    private let uygulama: UygulamaSkoru
    private let ramToplamMB: Double
    private let simge: NSImage?

    init(uygulama: UygulamaSkoru, ramToplamMB: Double, hedef: AnyObject, islem: Selector) {
        self.uygulama = uygulama
        self.ramToplamMB = ramToplamMB
        if uygulama.yol.isEmpty {
            // Claude Code'un .app simgesi yok: temaya uyan, soluk bir terminal glifi.
            let sembol = NSImage(systemSymbolName: "terminal", accessibilityDescription: nil)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 18, weight: .regular))
            self.simge = sembol.map { s in
                NSImage(size: s.size, flipped: false) { alan in
                    s.draw(in: alan)
                    NSColor.secondaryLabelColor.setFill()
                    alan.fill(using: .sourceAtop)
                    return true
                }
            }
        } else {
            self.simge = NSWorkspace.shared.icon(forFile: uygulama.yol)
        }
        super.init(frame: NSRect(x: 0, y: 0, width: menuGenisligi, height: 42))

        if case .kapatilabilir = uygulama.durum {
            let buton = NSButton(title: "Kapat", target: hedef, action: islem)
            buton.bezelStyle = .rounded
            buton.controlSize = .small
            buton.font = .systemFont(ofSize: 11)
            buton.identifier = NSUserInterfaceItemIdentifier(uygulama.yol)
            buton.frame = NSRect(x: menuGenisligi - 16 - 58, y: 10, width: 58, height: 22)
            addSubview(buton)
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let sol: CGFloat = 16
        simge?.draw(in: NSRect(x: sol, y: 10, width: 22, height: 22))

        let korumali: Bool
        var etiket = ""
        switch uygulama.durum {
        case .kapatilabilir: korumali = false
        case .korumali(let n): korumali = true; etiket = n
        case .kapatilmaz: korumali = true; etiket = "kapatılmaz"
        }

        // Ad (boştaysa soluk bir ek)
        let adRengi: NSColor = korumali ? .secondaryLabelColor : .labelColor
        let ad = NSMutableAttributedString(
            string: uygulama.ad, attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: adRengi])
        if uygulama.bosta {
            ad.append(NSAttributedString(string: "  boşta",
                                         attributes: [.font: NSFont.systemFont(ofSize: 10.5), .foregroundColor: NSColor.tertiaryLabelColor]))
        }
        ad.draw(in: NSRect(x: 46, y: 6, width: 150, height: 18))

        // RAM payı çubuğu
        let pay = ramToplamMB > 0 ? min(uygulama.ayakIziMB / ramToplamMB, 1) : 0
        let payRengi: NSColor = pay > 0.3 ? .systemRed : (pay > 0.15 ? .systemOrange : .controlAccentColor)
        let iz = NSRect(x: 46, y: 28, width: 196, height: 4)
        NSColor.quaternaryLabelColor.setFill()
        NSBezierPath(roundedRect: iz, xRadius: 2, yRadius: 2).fill()
        payRengi.setFill()
        NSBezierPath(roundedRect: NSRect(x: iz.minX, y: iz.minY, width: max(CGFloat(pay) * iz.width, 3), height: 4),
                     xRadius: 2, yRadius: 2).fill()

        // Boyut
        yaz(Bicim.boyut(uygulama.ayakIziMB), x: 186, y: 5, genislik: 56,
            yazi: .monospacedDigitSystemFont(ofSize: 12, weight: .medium), renk: .labelColor, hiza: .right)

        // Korunma etiketi (buton yerine)
        if korumali {
            yaz(etiket, x: menuGenisligi - 16 - 62, y: 13, genislik: 62, yazi: .systemFont(ofSize: 10.5),
                renk: .tertiaryLabelColor, hiza: .right)
        }
    }
}

// MARK: - Mesaj satırı

/// Son Kapat eyleminin sonucu. Metin menü genişliğinde alt satıra kayar, menüyü genişletmez.
final class MesajSatiri: NSView {
    private static let sol: CGFloat = 16
    private static let simgeAlani: CGFloat = 20
    private static var metinGenisligi: CGFloat { menuGenisligi - 2 * sol - simgeAlani }
    private let metin: NSAttributedString
    private let uyari: Bool

    init(metin: String, uyari: Bool) {
        let stil = NSMutableParagraphStyle()
        stil.lineBreakMode = .byWordWrapping
        self.metin = NSAttributedString(string: metin, attributes: [
            .font: NSFont.systemFont(ofSize: 11.5),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: stil,
        ])
        self.uyari = uyari
        let yukseklik = ceil(self.metin.boundingRect(
            with: NSSize(width: MesajSatiri.metinGenisligi, height: 400),
            options: [.usesLineFragmentOrigin, .usesFontLeading]).height)
        super.init(frame: NSRect(x: 0, y: 0, width: menuGenisligi, height: max(yukseklik, 16) + 12))
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let renk: NSColor = uyari ? .systemOrange : .systemGreen
        if let sembol = NSImage(systemSymbolName: uyari ? "exclamationmark.triangle.fill" : "checkmark.circle.fill",
                                accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 11, weight: .regular)) {
            let boyanmis = NSImage(size: sembol.size, flipped: false) { alan in
                sembol.draw(in: alan)
                renk.setFill()
                alan.fill(using: .sourceAtop)
                return true
            }
            boyanmis.draw(in: NSRect(x: MesajSatiri.sol, y: 7, width: sembol.size.width, height: sembol.size.height),
                          from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        metin.draw(with: NSRect(x: MesajSatiri.sol + MesajSatiri.simgeAlani, y: 6,
                                width: MesajSatiri.metinGenisligi, height: bounds.height - 12),
                   options: [.usesLineFragmentOrigin, .usesFontLeading])
    }
}

// MARK: - Menü çubuğu simgesi

enum Simge {
    /// Çip glifi + durum noktası. Glif temaya göre (açık/koyu) renk değiştirir, nokta durum rengindedir.
    static func menuCubugu(renk: Renk) -> NSImage {
        let yapilandirma = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        let sembol = NSImage(systemSymbolName: "memorychip", accessibilityDescription: "Bellek Gözcüsü")?
            .withSymbolConfiguration(yapilandirma)
        let boyut = NSSize(width: 24, height: 18)
        let resim = NSImage(size: boyut, flipped: false) { alan in
            if let sembol = sembol {
                let kutu = NSRect(x: 0, y: (alan.height - sembol.size.height) / 2 + 1,
                                  width: sembol.size.width, height: sembol.size.height)
                sembol.draw(in: kutu)
                NSColor.labelColor.setFill()
                kutu.fill(using: .sourceAtop)
            }
            // Noktanın altındaki glifi oy, sonra noktayı çiz.
            let merkez = NSPoint(x: alan.width - 6, y: 5)
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            NSBezierPath(ovalIn: NSRect(x: merkez.x - 5.5, y: merkez.y - 5.5, width: 11, height: 11)).fill()
            NSGraphicsContext.current?.compositingOperation = .sourceOver
            renk.nsRenk.setFill()
            NSBezierPath(ovalIn: NSRect(x: merkez.x - 4, y: merkez.y - 4, width: 8, height: 8)).fill()
            return true
        }
        resim.isTemplate = false
        return resim
    }
}
