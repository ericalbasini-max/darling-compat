#!/bin/bash
# Reconstruit le shim de compatibilité LibreOffice pour Darling.
# Usage : build-shim.sh [fichier de sortie]
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
OUT="${1:-$ROOT/build/libdarling-lo-compat.dylib}"
DARLING_ROOT="${DARLING_ROOT:-/opt/darling/libexec/darling}"
CLANG="${CLANG:-clang-18}"

if [ ! -d "$DARLING_ROOT/System/Library/Frameworks" ]; then
    echo "Erreur : rootfs Darling introuvable dans $DARLING_ROOT" >&2
    exit 1
fi

mkdir -p "$(dirname "$OUT")"

"$CLANG" -target x86_64-apple-macosx11.0 \
    -fobjc-runtime=macosx-10.15 -fPIC -dynamiclib -nostdlib \
    -Wl,-syslibroot,"$DARLING_ROOT" \
    -framework AppKit -framework CoreText -framework CoreFoundation \
    -Wl,-undefined,dynamic_lookup -fuse-ld=lld \
    -o "$OUT" "$HERE/lo-shim.m"

echo "Shim construit : $OUT"
