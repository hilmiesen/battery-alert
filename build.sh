#!/bin/bash
# build/Battery Alert.app üretir ve sürümü artırır: ./build.sh [yama|ozellik|ana|X.Y.Z] [--onayli]
#  ./build.sh test  → testleri çalıştırır.
set -euo pipefail
cd "$(dirname "$0")"
F=(-swift-version 5 -parse-as-library -target arm64-apple-macos14.0)
mkdir -p build
# Bazı CLT kurulumlarında eski sürümden kalan module.modulemap, bridging.modulemap ile
# çakışır. Sistem dosyasına dokunmadan yalnızca bu derlemede boş gösterilir.
S=/Library/Developer/CommandLineTools/usr/include/swift
O=()
if [ -f "$S/module.modulemap" ] && [ -f "$S/bridging.modulemap" ]; then
  : > build/bos.modulemap
  cat > build/overlay.yaml <<Y
{"version":0,"roots":[{"type":"directory","name":"$S","contents":[
 {"type":"file","name":"module.modulemap","external-contents":"$PWD/build/bos.modulemap"}]}]}
Y
  O=(-vfsoverlay "$PWD/build/overlay.yaml" -Xcc -ivfsoverlay -Xcc "$PWD/build/overlay.yaml")
fi
F+=(${O[@]+"${O[@]}"})
if [ "${1:-}" = test ]; then
  swiftc "${F[@]}" -D TEST Sources/*.swift Tests/Test.swift -o build/test
  exec build/test build/ayarlar.png
fi
V=$(./surum.sh "$(plutil -extract CFBundleShortVersionString raw Info.plist)" "$@")
N=$(($(plutil -extract CFBundleVersion raw Info.plist) + 1))
APP="build/Battery Alert.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O "${F[@]}" Sources/*.swift -o "$APP/Contents/MacOS/BatteryAlert"
cp Info.plist "$APP/Contents/"
plutil -replace CFBundleShortVersionString -string "$V" "$APP/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$N" "$APP/Contents/Info.plist"
swiftc "${F[@]:3}" make_icon.swift -o build/make_icon
build/make_icon build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"
# Yalnızca derleme başarılıysa yeni sürümü kaynağa yaz.
cp "$APP/Contents/Info.plist" Info.plist
echo "Hazır: $APP — sürüm $V"
