#!/bin/zsh
# Geliştirme için: paketler, ~/Applications'a kurar ve yeniden başlatır.
# Dağıtım paketi (zip, Apple onayı) için scripts/paketle.sh kullanılır.
set -euo pipefail

KOK=${0:A:h:h}
UYG="$HOME/Applications/Bellek Gözcüsü.app"

"$KOK/scripts/paketle.sh"

# Çalışan kopya varsa kapat (yeni sürüm yerine geçsin).
pkill -x BellekGozcusu 2>/dev/null || true
mkdir -p "$HOME/Applications"
rm -rf "$UYG"
ditto "$KOK/dist/Bellek Gözcüsü.app" "$UYG"
open "$UYG"
echo "Kuruldu ve başlatıldı: $UYG"
