import AppKit

// Giriş noktası: Dock simgesiz (accessory) menü çubuğu uygulaması.
let uygulama = NSApplication.shared
let temsilci = Arayuz()
uygulama.delegate = temsilci
uygulama.setActivationPolicy(.accessory)
uygulama.run()
