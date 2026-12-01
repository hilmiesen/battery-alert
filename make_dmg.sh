#!/bin/bash
# build/ içindeki uygulamadan talimatlı DMG üretir (sürümü artırmaz). Pencere düzeni için Finder kullanılır.
set -euo pipefail
cd "$(dirname "$0")"
APP="build/Battery Alert.app"; OUT="build/Battery-Alert-macOS-arm64.dmg"; VOL="Battery Alert"; 
# Finder, geçici imajın yolunu DMG içindeki .DS_Store'a yazar; kişisel klasör yolu sızmasın diye nötr konum.
N=/Users/Shared/battery-alert-dmg; RW=$N/rw.dmg
[ -e "/Volumes/$VOL" ] && { echo "/Volumes/$VOL zaten bağlı, önce çıkarın." >&2; exit 1; }
codesign --verify --strict "$APP"
O=(); [ -f build/overlay.yaml ] && O=(-vfsoverlay "$PWD/build/overlay.yaml" -Xcc -ivfsoverlay -Xcc "$PWD/build/overlay.yaml")
swiftc ${O[@]+"${O[@]}"} make_dmg_bg.swift -o build/make_dmg_bg
build/make_dmg_bg build/bg1.png 1; build/make_dmg_bg build/bg2.png 2
tiffutil -cathidpicheck build/bg1.png build/bg2.png -out build/bg.tiff >/dev/null 2>&1
rm -rf build/dmg "$N" "$OUT"; mkdir -p "$N"; mkdir -p build/dmg/.background
ditto --norsrc --noextattr "$APP" "build/dmg/Battery Alert.app"
cp build/bg.tiff build/dmg/.background/bg.tiff
ln -s /Applications build/dmg/Applications
hdiutil create -quiet -volname "$VOL" -srcfolder build/dmg -fs HFS+ -format UDRW "$RW"
hdiutil attach -quiet -noautoopen "$RW"
trap 'hdiutil detach -quiet "/Volumes/$VOL" 2>/dev/null || true; rm -rf "$N"' EXIT
osascript <<A
with timeout of 60 seconds
tell application "Finder"
  tell disk "$VOL"
    open
    set w to container window
    set current view of w to icon view
    set toolbar visible of w to false
    set statusbar visible of w to false
    set bounds of w to {200, 120, 840, 588}
    set o to icon view options of w
    set arrangement of o to not arranged
    set icon size of o to 96
    set text size of o to 13
    set background picture of o to file ".background:bg.tiff"
    set position of item "Battery Alert.app" of w to {180, 130}
    set position of item "Applications" of w to {460, 130}
    update without registering applications
    delay 2
    close
  end tell
end tell
end timeout
A
sync; sleep 2
rm -rf "/Volumes/$VOL/.fseventsd" "/Volumes/$VOL/.Trashes"
[ -f "/Volumes/$VOL/.DS_Store" ] || { echo "Pencere düzeni kaydedilmedi." >&2; exit 1; }
if grep -raqF -e "$(id -un)" -e "$PWD" "/Volumes/$VOL"; then
  echo "DMG içinde kişisel yol/kullanıcı adı var, durduruldu." >&2; exit 1
fi
hdiutil detach -quiet "/Volumes/$VOL"
hdiutil convert -quiet "$RW" -format UDZO -imagekey zlib-level=9 -o "$OUT"
rm -rf "$N" build/dmg
hdiutil verify -quiet "$OUT" && echo "Hazır: $OUT"
