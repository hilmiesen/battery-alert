#!/bin/bash
# Yeni sürüm numarasını yazdırır (dosya değiştirmez): surum.sh <mevcut> [yama|ozellik|ana|X.Y.Z] [--onayli]
#   yama (varsayılan): 1.0.1 → 1.0.2   ozellik: 1.0.2 → 1.1.0   ana: 1.1.0 → 2.0.0
#   X.Y.Z: kullanıcının girdiği sürüm (mevcuttan büyük olmalı)
# 1. veya 2. bölüm değişecekse önce kullanıcıya mevcut ve yeni sürüm sorulur; onaydan sonra --onayli eklenir.
set -euo pipefail
IFS=. read -r a b c <<< "$1"
case "${2:-yama}" in
  yama)    v="$a.$b.$((c + 1))" ;;
  ozellik) v="$a.$((b + 1)).0" ;;
  ana)     v="$((a + 1)).0.0" ;;
  *)       v="$2"
           [[ "$v" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || { echo "Geçersiz: $v (yama | ozellik | ana | X.Y.Z)" >&2; exit 1; } ;;
esac
IFS=. read -r x y z <<< "$v"
(( x > a || (x == a && (y > b || (y == b && z > c))) )) || { echo "Yeni sürüm ($v) mevcuttan ($1) büyük olmalı." >&2; exit 1; }
if [ "$x.$y" != "$a.$b" ] && [ "${3:-}" != --onayli ]; then
  echo "Mevcut sürüm: $1, yeni sürüm: $v. Önce kullanıcı onayı gerekir (--onayli)." >&2; exit 1
fi
echo "$v"
