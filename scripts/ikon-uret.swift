// Uygulama ikonunu (AppIcon.icns) üretir: yeşil-turkuaz degrade zemin üstünde beyaz bellek çipi.
// Kullanım: swift scripts/ikon-uret.swift assets/AppIcon.icns
import AppKit
import Foundation

func ikonCiz(boyut: Int) -> Data {
    let temsil = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: boyut, pixelsHigh: boyut, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: temsil)
    let s = CGFloat(boyut)

    // macOS ikon ızgarası: 1024'lük tuvalde 824'lük gövde.
    let govde = NSRect(x: s * 0.098, y: s * 0.098, width: s * 0.804, height: s * 0.804)
    let yol = NSBezierPath(roundedRect: govde, xRadius: s * 0.18, yRadius: s * 0.18)

    NSGraphicsContext.saveGraphicsState()
    let golge = NSShadow()
    golge.shadowColor = NSColor.black.withAlphaComponent(0.28)
    golge.shadowBlurRadius = s * 0.022
    golge.shadowOffset = NSSize(width: 0, height: -s * 0.010)
    golge.set()
    NSColor.black.setFill()
    yol.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGradient(colors: [
        NSColor(red: 0.16, green: 0.80, blue: 0.56, alpha: 1),
        NSColor(red: 0.04, green: 0.40, blue: 0.62, alpha: 1),
    ])!.draw(in: yol, angle: -60)

    // Beyaz çip
    let yapilandirma = NSImage.SymbolConfiguration(pointSize: s * 0.46, weight: .regular)
    if let sembol = NSImage(systemSymbolName: "memorychip", accessibilityDescription: nil)?
        .withSymbolConfiguration(yapilandirma) {
        let boy = sembol.size
        let beyaz = NSImage(size: boy, flipped: false) { r in
            sembol.draw(in: r)
            NSColor.white.setFill()
            r.fill(using: .sourceAtop)
            return true
        }
        beyaz.draw(in: NSRect(x: (s - boy.width) / 2, y: (s - boy.height) / 2, width: boy.width, height: boy.height))
    }

    NSGraphicsContext.restoreGraphicsState()
    return temsil.representation(using: .png, properties: [:])!
}

guard CommandLine.arguments.count > 1 else {
    FileHandle.standardError.write("Kullanım: ikon-uret.swift <cikti.icns>\n".data(using: .utf8)!)
    exit(1)
}
let cikti = CommandLine.arguments[1]
let gecici = NSTemporaryDirectory() + "AppIcon-\(getpid()).iconset"
try? FileManager.default.createDirectory(atPath: gecici, withIntermediateDirectories: true)

let boyutlar: [(String, Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32), ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256), ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]
for (ad, px) in boyutlar {
    try ikonCiz(boyut: px).write(to: URL(fileURLWithPath: "\(gecici)/\(ad).png"))
}

let surec = Process()
surec.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
surec.arguments = ["-c", "icns", gecici, "-o", cikti]
try surec.run()
surec.waitUntilExit()
try? FileManager.default.removeItem(atPath: gecici)
print("Ikon üretildi: \(cikti)")
