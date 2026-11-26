---
type: design-spec
proje: Bellek Gözcüsü
tarih: 2026-09-18
durum: onay bekliyor
---

# Bellek Gözcüsü — Tasarım

## 1. Problem

8 GB RAM'li M3 MacBook'ta açık uygulamaların toplam bellek talebi ölçüldüğünde ~21 GB
çıktı. Fark diske taşınıyor. 17 Eylül 2026 ölçümü:

| Gösterge | Değer |
| --- | --- |
| Fiziksel RAM | 8.192 MB |
| Boş RAM | 99 MB |
| Sıkıştırıcı | 3.199 MB (içinde 6,7 GB veri) |
| Swap kullanımı | 9.533 / 10.240 MB |
| Swap-in (açılıştan beri, 39 saat) | 32,3 milyon sayfa (~493 GB) |
| Disk okuma (açılıştan beri) | 2.513 GB |
| Yük ortalaması (15 dk) | 16,38 / 8 çekirdek |
| CPU boşta | %75,8 |

Yüksek yük ile boşta CPU'nun birlikte görülmesi thrashing imzasıdır: süreçler işlem
yapmıyor, diskten sayfa beklerken kilitli duruyor.

### Asıl metrik swap doluluğu değil

Swap'in %95 dolu olması tek başına zararsızdır. Kasmayı yaratan churn, yani sayfaların
diske gidip gelme hızıdır. Tetikleyici buna göre kurulur.

### Elenen fikir: süreç duraklatma

`SIGSTOP` belleği geri vermez. Duraklatılan sürecin sayfaları RAM'de, sıkıştırıcıda veya
swap'te aynen kalır, süreç yalnızca onlara dokunmayı bırakır. Zaten boşta olan
uygulamalar (ör. Teams: 1.565 MB'ın 1.555 MB'ı sıkıştırılmış) hâlihazırda dokunmuyor,
kazanç sıfır. Aktif uygulamayı duraklatmak ise kullanıcının çalıştığı şeyi dondurur.
Ayrıca macOS'te GUI uygulamasına `SIGSTOP` göndermek uygulamayı "Yanıt vermiyor"
durumuna sokar ve Chrome'un alt süreç haberleşmesini bozar.

RAM'i geri veren tek işlem düzgün çıkıştır. Duraklatma kapsam dışı.

## 2. Ne yapar

Menü çubuğunda duran, belirli aralıklarla ölçen bir uygulama. Bellek baskısı eşiği
aştığında önceden onaylanmış uygulamaları geri sayımla kapatır, onaylanmamışları
yalnızca listeler.

## 3. Kapsam dışı (v1)

- Süreç duraklatma (bkz. 1)
- Chrome sekmelerini tek tek boşaltma
- Bellek kullanım geçmişi grafiği
- Uygulama dışından yapılandırma arayüzü (config düz metin dosyadır)
- Boştaki Claude Code oturumlarını otomatik kapatma (v1'de yalnızca bildirim, bkz. 8.4)

## 4. Mimari

Tek bir Swift uygulaması, dört bileşen. Her biri ayrı dosya, birbirine yalnızca
tanımlı arayüzle bağlı.

| Bileşen | Dosya | Sorumluluk | Bağımlılık |
| --- | --- | --- | --- |
| Ölçer | `src/Olcer.swift` | Sistem metriklerini okur, `Olcum` döner | yok |
| Skorlayıcı | `src/Skorlayici.swift` | `Olcum` alır, uygulama başına skor listesi döner | Ölçer çıktısı |
| Eylemci | `src/Eylemci.swift` | Bir uygulamayı kapatır, güvenlik kilitlerini uygular | Skorlayıcı çıktısı |
| Arayüz | `src/Arayuz.swift` | `NSStatusItem`, menü, geri sayım, zamanlayıcı | üçü de |

Veri akışı tek yönlü: Ölçer, Skorlayıcı, Arayüz. Eylemci yalnızca Arayüz'den çağrılır.

## 5. Ölçer

Her tikte şunları okur:

- `vm_stat` çıktısından `Swapins` toplamı. Bir önceki tikle farkı alınıp geçen süreye
  bölünerek **dakikadaki swap-in** hesaplanır. Asıl tetikleyici budur.
- `sysctl -n kern.memorystatus_vm_pressure_level` (1 normal, 2 uyarı, 4 kritik).
  Uygulama sırasında bu anahtarın macOS 27.0'da var olduğu doğrulanır; yoksa yalnızca
  swap-in hızı kullanılır.
- `sysctl vm.swapusage` içinden kullanılan swap.
- Uygulama başına ayak izi: `top -l 1 -o mem -stats pid,command,mem,cmprs,cpu`.

`memory_pressure` komutunun "boş yüzde" satırı kullanılmaz. Ölçüm sırasında makinede
99 MB boş RAM varken bu satır %33 yazdı, güvenilmez.

### Renk eşikleri (kalibre edilecek, bkz. 11.5)

| Renk | Koşul |
| --- | --- |
| Yeşil | swap-in < 2.000/dk ve baskı normal |
| Sarı | swap-in 2.000 - 10.000/dk veya baskı uyarı |
| Kırmızı | swap-in > 10.000/dk veya baskı kritik |

Başlangıç değerleri ölçülen ortalamadan türetildi: 39 saatte 32,3 milyon swap-in,
dakikada ~13.800. Bu makinenin kasarken bulunduğu seviyedir.

## 6. Skorlayıcı

Süreç değil **uygulama** bazında toplar. Chrome'un 49 süreci tek kalemdir.

Her uygulama için:

- `ayak_izi` = toplam MEM (sıkıştırılmış dahil)
- `bosta_mi` = (sıkıştırılmış / ayak izi) > 0,8 **ve** son tikten bu yana CPU farkı ~0
  **ve** önde değil
- `skor` = ayak izi, boştaysa 1,5 ile çarpılır

Sıralama skora göre. Menüde ilk 8 uygulama gösterilir.

## 7. İki kademe

Kullanıcının kararı: sabit liste değil, dinamik tespit; ama onaysız her şey kapatılmaz.

| Kademe | Davranış | v1 içeriği |
| --- | --- | --- |
| Otomatik | Geri sayım başlar, iptal edilmezse kapatılır | Google Chrome |
| Önerilen | Menüde listelenir, yanındaki "Kapat" ile kullanıcı kapatır | O an skor alan diğer her uygulama |

Bir uygulama config'deki `otomatik` listesine eklenerek terfi ettirilir. Kod değişmez.

## 8. Güvenlik kilitleri

Kilitlerden biri bile geçerliyse uygulamaya dokunulmaz. Sırayla kontrol edilir.

### 8.1 Görüşme koruması
`pmset -g assertions` çıktısında `PreventUserIdleDisplaySleep` veya
`NoDisplaySleepAssertion` tutan uygulama kapatılmaz. Toplantıdaki Teams, oynatılan video
ve sunum bu kilide takılır. Mikrofon veya kamera doğrudan dinlenmez; bu daha ucuz ve
daha güvenilir bir vekildir.

### 8.2 Öndeki uygulama
`NSWorkspace.shared.frontmostApplication` hiçbir koşulda kapatılmaz.

### 8.3 Chrome oturum geri yükleme
Chrome kapatılmadan önce
`~/Library/Application Support/Google/Chrome/Default/Preferences` içinden
`session.restore_on_startup` okunur. Değer 1 (kaldığın yerden devam et) değilse Chrome
**kapatılmaz**, menüde bunun yerine "Chrome sekmeleri geri yüklemeye ayarlı değil"
uyarısı gösterilir. Bu kilit olmadan ilk tetiklemede kullanıcı bütün sekmelerini
kaybeder.

### 8.4 Claude Code
18 Eylül 2026'da ölçüldü: `claude` süreçlerinin çoğu masaüstü uygulamasının doğrudan
çocuğu, bir kısmı ise başka bir `claude` sürecinin altında. Yani süreç ağacı düz değil.
`SIGTERM`'in oturumu düzgün kapatıp kapatmadığı, ve ara süreci öldürmenin altındakine ne
yaptığı bilinmiyor. v1'de bu süreçler yalnızca menüde listelenir,
kapatma düğmesi verilmez. Davranış 11.4'te ölçüldükten sonra v2'de açılır.

### 8.5 Kapatma yöntemi
`NSRunningApplication.terminate()` kullanılır. Bu düzgün çıkıştır, uygulamaya
kaydedilmemiş iş için sorma fırsatı verir. `kill -9` hiçbir yerde kullanılmaz.
`osascript` yalnızca `terminate()` başarısız olursa yedek yoldur.

## 9. Arayüz ve ritim

Kullanıcı kararı: sürekli çalışmasın, aralıklarla ve tıklayınca çalışsın.

- **Tik: 300 saniye.** Zamanlayıcı ölçer, rengi günceller, uyur. Tikler arasında iş yok.
- **Menü açılışı:** `menuWillOpen` anında yeniden ölçüm yapılır, menü güncel veriyle açılır.
- **Kırmızı ve geri sayım sırasında tik 30 saniyeye iner,** durum yeşile veya sarıya
  dönünce 300'e geri çıkar.

İkon: yalnızca renkli daire (yeşil, sarı, kırmızı). Menü çubuğunda rakam yoktur;
bakar bakmaz anlaşılması gereken tek şey renktir. Swap, swap-in hızı ve uygulama
listesi menünün içindedir.

Menü içeriği:

```
Bellek Gözcüsü
Swap 9,5 / 10 GB   ·   swap-in 13.800/dk   ·   KIRMIZI
Chrome 90 sn içinde kapanacak          [Ertele 30 dk]
─────────────────────────────────────
Google Chrome            8,2 GB   [Kapat]   (otomatik)
Microsoft Teams          2,1 GB   [Kapat]
ChatGPT                  1,7 GB   [Kapat]
Slack                    1,1 GB   [Kapat]
Microsoft Outlook        0,7 GB   [Kapat]
Claude Code (3 boşta)    0,3 GB   (v1'de kapatılmaz)
─────────────────────────────────────
Şimdi ölç
Günlüğü aç
Çık
```

Ekranı kesen diyalog yoktur. Geri sayım menüde ve ikon renginde durur.

## 10. Yapılandırma, kurulum, günlük

- **Config:** `~/.config/bellek-gozcusu/config.json`. Alanlar: `tikSaniye`,
  `geriSayimSaniye`, `otomatikListe`, `dokunma` (hiç dokunulmayacak uygulamalar),
  `esikSari`, `esikKirmizi`. Dosya yoksa varsayılanlarla oluşturulur.
- **Günlük:** `~/Library/Logs/bellek-gozcusu.log`. Her tik bir satır, her eylem bir satır.
- **Derleme:** `scripts/derle.sh`. `swiftc` ile derler, `.app` paketini elle kurar,
  `codesign -s -` ile ad-hoc imzalar. Xcode gerekmez, Command Line Tools yeter.
- **Kurulum yeri:** `~/Applications/Bellek Gözcüsü.app`
- **Otomatik başlatma:** `~/Library/LaunchAgents/com.ismail.bellek-gozcusu.plist`,
  `RunAtLoad` true, `LimitLoadToSessionType` Aqua. `StartInterval` **yoktur**;
  zamanlayıcı uygulamanın içindedir.

Ad-hoc imza her derlemede değiştiği için macOS otomasyon izni yeniden sorabilir.
Bu beklenen davranıştır, günlüğe not düşülür.

## 11. Test planı

Sırayla, her biri geçmeden sonrakine geçilmez.

1. **Spike (tamamlandı, 18 Eylül 2026).** `swiftc` ile derlenen `NSStatusItem`
   uygulaması macOS 27.0'da menü çubuğunda göründü. 33,5 MB RSS, %0,0 CPU, çökme yok,
   karantina damgası olmadığı için Gatekeeper engellemedi.
2. **Ölçer doğruluğu.** `vm_stat` swap-in farkı ile `top`'un raporladığı değerler elle
   karşılaştırılır. `kern.memorystatus_vm_pressure_level` anahtarının varlığı doğrulanır.
3. **Chrome kilidi.** `session.restore_on_startup` 1 değilken Chrome'un kapatılmayı
   reddettiği doğrulanır. Sonra 1 yapılıp gerçekten kapatılır ve sekmelerin döndüğü
   görülür.
4. **Claude Code sondası.** Tek bir boşta oturuma elle `SIGTERM` gönderilip masaüstü
   arayüzünde oturumun düzgün kapandığı mı yoksa hata mı verdiği ölçülür. Sonuç
   v2 kararını belirler.
5. **Eşik kalibrasyonu.** Uygulama iki gün yalnızca ölçüp günlüğe yazar, hiçbir şey
   kapatmaz. Kullanıcının "kasıyor" dediği anlar günlükle karşılaştırılıp eşikler
   düzeltilir. Bu adım geçmeden otomatik kapatma açılmaz.
6. **Görüşme koruması.** Gerçek bir Teams görüşmesi sırasında `pmset -g assertions`
   çıktısında Teams'in göründüğü ve kilide takıldığı doğrulanır.

## 12. v2 adayları

- Boştaki Claude Code oturumlarının otomatik kapatılması (11.4'e bağlı)
- Chrome yerine tek tek sekme boşaltma
- Bellek geçmişi grafiği
