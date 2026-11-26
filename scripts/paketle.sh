#!/bin/zsh
# Bellek Gözcüsü'nü dağıtım için paketler: Apple Silicon + Intel (universal), macOS 13 ve üstü.
# Xcode gerekmez, Command Line Tools yeter.
# Çıktı: dist/Bellek Gözcüsü.app ve dist/BellekGozcusu-<sürüm>.zip
#
# İmza: Keychain'de "Developer ID Application" sertifikası varsa onunla (hardened runtime),
# yoksa ad-hoc. Başka bir kimlik için: KIMLIK="..." scripts/paketle.sh
#
# Apple onayı (notarize): scripts/paketle.sh --notarize
# Önce bir kez noter profili kaydedilir (Apple ID ve uygulamaya özel şifre sorar):
#   xcrun notarytool store-credentials bellek-gozcusu --team-id <TAKIM_KIMLIGI>
# Başka bir profil adı için: NOTER_PROFILI="..." scripts/paketle.sh --notarize
set -euo pipefail

KOK=${0:A:h:h}
DIST="$KOK/dist"
UYG="$DIST/Bellek Gözcüsü.app"
IKON="$KOK/assets/AppIcon.icns"
PLIST="$KOK/scripts/Info.plist"
YETKI="$KOK/scripts/yetkiler.entitlements"
SURUM=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$PLIST")
ZIP="$DIST/BellekGozcusu-$SURUM.zip"
NOTER=0
[[ "${1:-}" == "--notarize" ]] && NOTER=1

# İkon yoksa üret (assets/ klasöründe saklanır).
if [[ ! -f "$IKON" ]]; then
    mkdir -p "$KOK/assets"
    swift "$KOK/scripts/ikon-uret.swift" "$IKON"
fi

# Derle: iki mimari ayrı ayrı, sonra tek dosyada birleştir.
rm -rf "$UYG" "$ZIP"
mkdir -p "$UYG/Contents/MacOS" "$UYG/Contents/Resources"
GECICI=$(mktemp -d)
trap 'rm -rf "$GECICI"' EXIT
for mimari in arm64 x86_64; do
    swiftc -O -swift-version 5 -target "$mimari-apple-macos13" -o "$GECICI/$mimari" "$KOK"/src/*.swift
done
lipo -create -output "$UYG/Contents/MacOS/BellekGozcusu" "$GECICI/arm64" "$GECICI/x86_64"
cp "$PLIST" "$UYG/Contents/Info.plist"
cp "$IKON" "$UYG/Contents/Resources/AppIcon.icns"

# İmzala.
# Kimlik SHA-1 özetiyle seçilir (adındaki Türkçe harfler kabukta bozulabiliyor).
KIMLIK=${KIMLIK:-$(security find-identity -v -p codesigning | awk '/Developer ID Application/ {print $2; exit}')}
if [[ -n "$KIMLIK" ]]; then
    codesign --force --options runtime --timestamp --entitlements "$YETKI" --sign "$KIMLIK" "$UYG"
    echo "İmza: Developer ID"
else
    if (( NOTER )); then echo "Apple onayı için Developer ID sertifikası gerekir." >&2; exit 1; fi
    codesign --force --sign - "$UYG"
    echo "İmza: ad-hoc (Developer ID bulunamadı)"
fi
codesign --verify --strict "$UYG"

# Paketle; istenirse Apple'a onaylat ve onay damgasını uygulamaya iliştir.
ditto -c -k --keepParent "$UYG" "$ZIP"
if (( NOTER )); then
    xcrun notarytool submit "$ZIP" --keychain-profile "${NOTER_PROFILI:-bellek-gozcusu}" --wait
    xcrun stapler staple "$UYG"
    rm -f "$ZIP"
    ditto -c -k --keepParent "$UYG" "$ZIP"
    spctl --assess --type execute --verbose "$UYG"
fi
echo "Paket: $ZIP"
