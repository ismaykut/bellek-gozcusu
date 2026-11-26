# Bellek Gözcüsü

Mac'in menü çubuğunda bellek (RAM) baskısını izleyen küçük bir uygulama. Mac yavaşladığında
hangi uygulamanın ne kadar bellek tuttuğunu gösterir. İstediğin uygulamayı tek tıkla, güvenli
kurallarla kapatır.

<img src="docs/ekran.png" width="320" alt="Bellek Gözcüsü menüsü: RAM dökümü, swap, uygulama listesi ve Kapat butonları">

## Ne yapar

- Menü çubuğundaki çip simgesinin noktası durumu gösterir: yeşil normal, turuncu uyarı, kırmızı kritik.
- Menüyü açınca RAM dökümünü (uygulama, sabit, sıkıştırılmış, boş), swap kullanımını, diske taşma
  hızını (swap-in) ve en çok bellek tutan 8 uygulamayı gösterir. Bir süredir boşta duran uygulamalar
  listede öne çıkar, çünkü onları kapatmak en az işi bozar.
- Her uygulamanın yanında **Kapat** butonu vardır. Kapatma her zaman senin tıklamanla olur;
  uygulama kendi kendine hiçbir şeyi kapatmaz.
- Durum kırmızıya geçince bildirim gönderir ve kapatılabilecek uygulamaları önerir (en sık 30 dakikada bir).
- Az kaynak kullanır: 5 dakikada bir ölçer, kırmızıdayken 30 saniyede bir. Menüyü açınca ve
  macOS bellek baskısı bildirince hemen ölçer.

## Kurulum

1. [Releases](https://github.com/ismaykut/bellek-gozcusu/releases/latest) sayfasından
   `BellekGozcusu-<sürüm>.zip` dosyasını indir.
2. Zip'i aç, `Bellek Gözcüsü.app`'i **Uygulamalar** klasörüne sürükle.
3. Çift tıklayarak aç. Uygulama Apple onaylıdır (notarize), uyarısız açılır. Dock'ta görünmez,
   menü çubuğunda çip simgesi olarak durur.
4. Bildirim izni sorulursa **İzin Ver**'e bas; kırmızı uyarıları böyle görürsün.
5. Mac açılınca kendiliğinden başlasın istersen: **Sistem Ayarları > Genel > Giriş Öğeleri**,
   "Girişte Aç" listesine `+` ile ekle.

Gereksinim: macOS 13 (Ventura) veya üstü. Apple Silicon ve Intel Mac'lerde çalışır.

## Renkler nasıl belirlenir

| Durum | Koşul |
| --- | --- |
| Yeşil (Normal) | macOS bellek baskısı normal ve swap-in dakikada 2.000 sayfanın altında |
| Turuncu (Uyarı) | macOS bellek baskısı "uyarı" ya da swap-in dakikada 2.000 sayfanın üstünde |
| Kırmızı (Kritik) | macOS bellek baskısı "kritik" ya da swap-in dakikada 10.000 sayfanın üstünde |

Ölçüt swap doluluğu değil, swap-in hızıdır. Swap'in dolu olması tek başına sorun değildir;
Mac'i kasan, sayfaların diske gidip gelme hızıdır.

Eşikler 8 GB RAM'li bir MacBook'ta belirlendi ve henüz kalibre edilmedi. Farklı bir Mac'te
[Ayarlar](#ayarlar) bölümündeki `esikSari` ve `esikKirmizi` ile değiştirilebilir.

## Kapat neyi kapatmaz

Kapat düzgün çıkış kullanır (Cmd+Q ile aynı). Uygulama kaydedilmemiş iş için sorabilir; zorla
kapatma (`kill -9`) hiçbir yerde yoktur. Şu durumlarda Kapat çalışmaz ve nedenini menüde yazar:

- Uygulama korumalı listede (`dokunma` ayarı).
- Uygulama şu an önde, yani kullandığın pencere onun.
- Uygulama ekranı uyanık tutuyor: görüşme, video ya da sunum olabilir (ör. toplantıdaki Teams).
- Google Chrome'da "Kaldığın yerden devam et" kapalı olan bir profil açıksa: kapatılırsa sekmeler
  kaybolur. macOS bu ayarın okunmasına izin vermezse uygulama "yine de kapatılsın mı?" diye sorar.
- Claude Code oturumları listelenir ama kapatılmaz.

## Ayarlar

İlk açılışta `~/.config/bellek-gozcusu/config.json` oluşturulur. Değiştirdikten sonra uygulamayı
yeniden başlat (menü > **Çık**, sonra tekrar aç).

| Anahtar | Varsayılan | Anlamı |
| --- | --- | --- |
| `tikSaniye` | `300` | Normal durumda iki ölçüm arası saniye |
| `kirmiziTikSaniye` | `30` | Kırmızıdayken iki ölçüm arası saniye |
| `esikSari` | `2000` | Turuncu için dakikadaki swap-in sayfa eşiği |
| `esikKirmizi` | `10000` | Kırmızı için dakikadaki swap-in sayfa eşiği |
| `bildirimBeklemeDk` | `30` | İki bildirim arası en az dakika |
| `dokunma` | `["Claude", "Finder", "Carry", "Obsidian", "Terminal"]` | Hiç kapatılmayacak uygulamalar, menüde görünen adlarıyla |

## Günlük, gizlilik ve izinler

- Her ölçüm ve her Kapat, `~/Library/Logs/bellek-gozcusu.log` dosyasına bir satır olarak yazılır.
  Menüden **Günlüğü aç** ile açılır.
- Uygulama ağ bağlantısı kurmaz, hiçbir veriyi bir yere göndermez.
- İstediği izin: bildirim. Kapat normal yolla işlemezse yedek yol olarak kapanma isteği gönderir;
  macOS bunun için bir kez otomasyon izni sorabilir.
- Okuduğu dosyalar: kendi ayar dosyası ve Chrome'un ayar dosyaları (yalnız "Kaldığın yerden devam et"
  ayarı için).

## Kaldırma

Menüden **Çık**'a bas, sonra:

```bash
rm -rf "/Applications/Bellek Gözcüsü.app" ~/.config/bellek-gozcusu ~/Library/Logs/bellek-gozcusu.log
```

Giriş Öğeleri'ne eklediysen oradan da çıkar.

## Kaynaktan derleme

Xcode gerekmez, Command Line Tools yeter (`xcode-select --install`).

```bash
scripts/derle.sh      # derler, ~/Applications'a kurar ve başlatır
scripts/paketle.sh    # dist/ altına universal .app ve zip üretir
```

Keychain'de "Developer ID Application" sertifikası varsa uygulama onunla imzalanır, yoksa ad-hoc
imzalanır. Ad-hoc imzalı uygulama başka bir Mac'e gönderilirse ilk açılışta **Sistem Ayarları >
Gizlilik ve Güvenlik > Yine de Aç** gerekir.

Apple onaylı paket için bir kez noter profili kaydedilir (Apple ID ve uygulamaya özel şifre sorar),
sonra paket onaylatılır:

```bash
xcrun notarytool store-credentials bellek-gozcusu --team-id <TAKIM_KIMLIGI>
```

```bash
scripts/paketle.sh --notarize
```

Geliştirme yardımcıları: `--onizleme dosya.png [koyu]` menüyü PNG'ye çizer, `--chrome-kilit`
Chrome kontrolünün sonucunu yazar.

## Kod yapısı

| Dosya | Görevi |
| --- | --- |
| `src/main.swift` | Giriş noktası; Dock'ta görünmeyen menü çubuğu uygulaması |
| `src/Arayuz.swift` | Menü, zamanlayıcı, bildirim ve Kapat akışı |
| `src/Olcer.swift` | RAM, swap, swap-in ve süreç ölçümü (`sysctl`, `host_statistics64`) |
| `src/Skorlayici.swift` | Süreçleri uygulama bazında toplar, sıralar, kapatılabilirliği belirler |
| `src/Eylemci.swift` | Kapatma kuralları ve düzgün çıkış |
| `src/Gorunum.swift` | Menüdeki özel görünümler ve menü çubuğu simgesi |
| `src/Yapilandirma.swift` | `config.json` ve günlük dosyası |

İlk tasarım dokümanı: [`docs/specs/2026-09-18-bellek-gozcusu-design.md`](docs/specs/2026-09-18-bellek-gozcusu-design.md).
Uygulamada tasarımdan farklı olarak otomatik kapatma yoktur; her kapatma kullanıcının Kapat'ına bağlıdır.

## Lisans

[MIT](LICENSE)
