#!/bin/bash
# PencereBöl'ü derler ve build/PencereBol.app oluşturur. Xcode (veya Command Line Tools) gerekir.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/PencereBol.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS"

swiftc -O -swift-version 5 -parse-as-library \
  Sources/*.swift \
  -o "$APP/Contents/MacOS/PencereBol"

cp Info.plist "$APP/Contents/Info.plist"
# Sabit bir sertifikayla imzala: böylece Erişilebilirlik izni her derlemede düşmez
# (ad-hoc imzada izin değişen cdhash'e bağlı kalır). Sırası:
#   1) PENCEREBOL_SIGN_IDENTITY ortam değişkeni
#   2) anahtar zincirindeki ilk "Apple Development" ya da "Developer ID Application" sertifikası
#   3) bulunamazsa ad-hoc ("-")
KIMLIK="${PENCEREBOL_SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null \
  | awk '/Apple Development|Developer ID Application/ {print $2; exit}')}"
codesign --force --sign "${KIMLIK:--}" "$APP"
echo "İmza: ${KIMLIK:-ad-hoc}"

# Çalışan kopya iç diske (/Applications) kurulur: uygulama harici SSD'den çalışırsa disk bir anlığına
# koptuğunda macOS kodu okuyamaz ve uygulama çöker (SIGBUS). Ayrıca girişte SSD henüz
# bağlanmamış olabilir. Uygulama ~1 MB, iç diske yük değil.
KURULUM="/Applications/PencereBol.app"
if [ "${PENCEREBOL_KURMA:-}" != "1" ]; then
  pkill -x PencereBol 2>/dev/null || true
  rm -rf "$KURULUM"
  ditto "$APP" "$KURULUM"
  echo "Kuruldu: $KURULUM"
fi

echo "Hazır: $APP"
echo "Çalıştır:  open $KURULUM"
