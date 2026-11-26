import Foundation

/// Düz metin yapılandırma. Dosya yoksa varsayılanlarla oluşturulur.
/// Yol: ~/.config/bellek-gozcusu/config.json
struct Yapilandirma: Codable {
    /// Normal ritimde iki ölçüm arası saniye.
    var tikSaniye: Double = 300
    /// Kırmızıdayken iki ölçüm arası saniye.
    var kirmiziTikSaniye: Double = 30
    /// Sarı için dakikadaki swap-in eşiği (sayfa).
    var esikSari: Double = 2000
    /// Kırmızı için dakikadaki swap-in eşiği (sayfa).
    var esikKirmizi: Double = 10000
    /// İki bildirim arası en az bekleme (dakika).
    var bildirimBeklemeDk: Double = 30
    /// Hiçbir koşulda kapatılmayacak uygulamalar (görünen ad).
    var dokunma: [String] = ["Claude", "Finder", "Carry", "Obsidian", "Terminal"]

    static let dizin = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/bellek-gozcusu")
    static let dosya = dizin.appendingPathComponent("config.json")

    static func yukle() -> Yapilandirma {
        if let veri = try? Data(contentsOf: dosya),
           let cfg = try? JSONDecoder().decode(Yapilandirma.self, from: veri) {
            return cfg
        }
        let varsayilan = Yapilandirma()
        try? FileManager.default.createDirectory(at: dizin, withIntermediateDirectories: true)
        let kodlayici = JSONEncoder()
        kodlayici.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let veri = try? kodlayici.encode(varsayilan) {
            try? veri.write(to: dosya)
        }
        return varsayilan
    }
}

/// Günlük dosyası: her ölçüm ve her eylem bir satır.
enum Gunluk {
    static let dosya = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/bellek-gozcusu.log")

    static func yaz(_ satir: String) {
        let bicim = DateFormatter()
        bicim.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let metin = "\(bicim.string(from: Date())) \(satir)\n"
        guard let veri = metin.data(using: .utf8) else { return }
        if let tutamac = try? FileHandle(forWritingTo: dosya) {
            tutamac.seekToEndOfFile()
            tutamac.write(veri)
            try? tutamac.close()
        } else {
            try? veri.write(to: dosya)
        }
    }
}
