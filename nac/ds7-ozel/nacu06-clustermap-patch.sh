#!/bin/sh
# ============================================================================
# DS 7 CIROCCO (480p) - nacu06-clustermap 0x0808 pencere boyutu yamasi
# Orijinal 366x260 (0x016e x 0x0104) degerini 344x344 (0x0158 x 0x0158) yapar;
# boylece Ozel gosterge panelindeki (WINDOW) ust elmas haritasi tam ortalanir.
# ============================================================================
set -eu
TARGET=${1:-/opt/nac-unchained/features/06-aa-cluster-map/nacu06-clustermap}
ORIG_SHA=28223b2fba314e936c330f4558b6e893154f16978975258a5461778a7aa4f841
PATCH_SHA=ffc28550c069a8aa1a9714525e887f1d4df6ba738d3f36f5cefc43099ad0db14

[ -f "$TARGET" ] || { echo "Bulunamadi: $TARGET" >&2; exit 1; }
cur=$(sha256sum "$TARGET" | awk '{print $1}')

if [ "$cur" = "$PATCH_SHA" ]; then
    echo "nacu06-clustermap zaten DS7 344x344 yamali"
    exit 0
fi

if [ "$cur" != "$ORIG_SHA" ]; then
    echo "HATA: beklenmeyen nacu06-clustermap SHA256 ($cur)" >&2
    exit 1
fi

[ -f "${TARGET}.orig" ] || cp -p "$TARGET" "${TARGET}.orig"
TMP="${TARGET}.ds7tmp"
cp -p "$TARGET" "$TMP"
printf '\130' | dd bs=1 seek=107444 1<>"$TMP" 2>/dev/null
printf '\130' | dd bs=1 seek=107448 1<>"$TMP" 2>/dev/null
new=$(sha256sum "$TMP" | awk '{print $1}')
if [ "$new" != "$PATCH_SHA" ]; then
    rm -f "$TMP"
    echo "HATA: yama sonrasi SHA256 uyusmadi ($new)" >&2
    exit 1
fi
mv -f "$TMP" "$TARGET"
chmod 755 "$TARGET"
echo "nacu06-clustermap DS7 344x344 yamasi uygulandi ($new)"
