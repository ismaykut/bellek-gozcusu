import Foundation
import Darwin

/// Tek bir sürecin anlık okuması.
struct SurecOlcumu {
    let pid: pid_t
    let yol: String
    let ayakIziBayt: UInt64   // phys_footprint: sıkıştırılmış sayfalar dahil
    let cpuNs: UInt64         // toplam kullanıcı + sistem CPU süresi (nanosaniye)
}

/// RAM'in Etkinlik Monitörü'ndeki gibi dökümü.
struct RamDokumu {
    let toplamMB: Double
    let uygulamaMB: Double        // internal - purgeable
    let sabitMB: Double           // wired
    let sikistirilmisMB: Double   // sıkıştırıcının kapladığı yer
    var kullanilanMB: Double { min(uygulamaMB + sabitMB + sikistirilmisMB, toplamMB) }
    var kalanMB: Double { max(toplamMB - kullanilanMB, 0) }   // önbellek + boş
}

/// Bir ölçüm anının tamamı.
struct Olcum {
    let zaman: Date
    let ram: RamDokumu
    let swapKullanilanMB: Double
    let swapToplamMB: Double
    let swapInSayfa: UInt64   // açılıştan beri toplam swap-in sayfası
    let baski: Int            // 1 normal, 2 uyarı, 4 kritik
    let surecler: [SurecOlcumu]
}

/// Sistem metriklerini okur. Dış süreç çalıştırmaz, doğrudan çekirdek çağrıları kullanır.
enum Olcer {
    static func olc() -> Olcum {
        let swap = swapKullanimi()
        let vm = vmOku()
        return Olcum(
            zaman: Date(),
            ram: vm.ram,
            swapKullanilanMB: swap.kullanilan,
            swapToplamMB: swap.toplam,
            swapInSayfa: vm.swapIn,
            baski: baskiSeviyesi(),
            surecler: surecleriOku()
        )
    }

    private static func swapKullanimi() -> (kullanilan: Double, toplam: Double) {
        var kullanim = xsw_usage()
        var boyut = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &kullanim, &boyut, nil, 0) == 0 else { return (0, 0) }
        return (Double(kullanim.xsu_used) / 1_048_576, Double(kullanim.xsu_total) / 1_048_576)
    }

    /// host_statistics64'ten swap-in toplamı ve RAM dökümü.
    private static func vmOku() -> (swapIn: UInt64, ram: RamDokumu) {
        var toplamBayt: UInt64 = 0
        var boyut = MemoryLayout<UInt64>.size
        sysctlbyname("hw.memsize", &toplamBayt, &boyut, nil, 0)
        let toplamMB = Double(toplamBayt) / 1_048_576

        var bilgi = vm_statistics64_data_t()
        var sayac = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let sonuc = withUnsafeMutablePointer(to: &bilgi) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(sayac)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &sayac)
            }
        }
        guard sonuc == KERN_SUCCESS else {
            return (0, RamDokumu(toplamMB: toplamMB, uygulamaMB: 0, sabitMB: 0, sikistirilmisMB: 0))
        }
        let sayfaMB = Double(sysconf(_SC_PAGESIZE)) / 1_048_576
        let uygulamaSayfa = max(Double(bilgi.internal_page_count) - Double(bilgi.purgeable_count), 0)
        let ram = RamDokumu(
            toplamMB: toplamMB,
            uygulamaMB: uygulamaSayfa * sayfaMB,
            sabitMB: Double(bilgi.wire_count) * sayfaMB,
            sikistirilmisMB: Double(bilgi.compressor_page_count) * sayfaMB
        )
        return (bilgi.swapins, ram)
    }

    /// kern.memorystatus_vm_pressure_level: 1 normal, 2 uyarı, 4 kritik.
    private static func baskiSeviyesi() -> Int {
        var seviye: Int32 = 1
        var boyut = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &seviye, &boyut, nil, 0) == 0 else { return 1 }
        return Int(seviye)
    }

    private static func surecleriOku() -> [SurecOlcumu] {
        let adet = proc_listallpids(nil, 0)
        guard adet > 0 else { return [] }
        var pidler = [pid_t](repeating: 0, count: Int(adet) + 64)
        let okunan = proc_listallpids(&pidler, Int32(pidler.count * MemoryLayout<pid_t>.size))
        guard okunan > 0 else { return [] }

        var zamanTabani = mach_timebase_info_data_t()
        mach_timebase_info(&zamanTabani)

        var sonuc: [SurecOlcumu] = []
        var yolTamponu = [CChar](repeating: 0, count: 4096)
        for pid in pidler.prefix(Int(okunan)) where pid > 0 {
            var kullanim = rusage_info_current()
            let basari = withUnsafeMutablePointer(to: &kullanim) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_CURRENT, $0)
                }
            }
            // Başka kullanıcıya ait süreçler okunamaz; atlanır.
            guard basari == 0 else { continue }
            let yolUzunlugu = proc_pidpath(pid, &yolTamponu, UInt32(yolTamponu.count))
            guard yolUzunlugu > 0 else { continue }
            let ham = kullanim.ri_user_time &+ kullanim.ri_system_time
            let ns = ham &* UInt64(zamanTabani.numer) / UInt64(max(zamanTabani.denom, 1))
            sonuc.append(SurecOlcumu(
                pid: pid,
                yol: String(cString: yolTamponu),
                ayakIziBayt: kullanim.ri_phys_footprint,
                cpuNs: ns
            ))
        }
        return sonuc
    }
}
