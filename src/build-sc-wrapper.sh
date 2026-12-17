#!/bin/bash
# Construit le wrapper SystemConfiguration.compat.dylib pour Darling.
# Le wrapper réexporte le framework SystemConfiguration d'origine (avec un
# install_name distinct) et ajoute les 4 symboles réseau absents.
# Usage : build-sc-wrapper.sh [fichier de sortie]
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
OUT="${1:-$ROOT/build/SystemConfiguration.compat.dylib}"
DARLING_ROOT="${DARLING_ROOT:-/opt/darling/libexec/darling}"
CLANG="${CLANG:-clang-18}"

SC_FRAMEWORK="$DARLING_ROOT/System/Library/Frameworks/SystemConfiguration.framework/Versions/A/SystemConfiguration"
SC_ORIG_SYS="$DARLING_ROOT/usr/lib/darling/SystemConfiguration.darling-orig"
SC_ORIG_BAK="$DARLING_ROOT/usr/lib/darling/SystemConfiguration.original"
WORK="$ROOT/build/sc-wrapper"

if [ ! -f "$SC_FRAMEWORK" ]; then
    echo "Erreur : framework SystemConfiguration introuvable dans $DARLING_ROOT" >&2
    exit 1
fi

mkdir -p "$WORK" "$(dirname "$OUT")"
local_orig="$WORK/SystemConfiguration.darling-orig"

# Détermine le binaire d'origine (non wrapper) à utiliser comme base de réexport.
if [ -f "$SC_ORIG_BAK" ]; then
    base="$SC_ORIG_BAK"
elif [ -f "$SC_ORIG_SYS" ]; then
    base="$SC_ORIG_SYS"
elif grep -aq 'DARLING_SC_COMPAT_WRAPPER_V1' "$SC_FRAMEWORK"; then
    echo "Erreur : le framework installé est déjà le wrapper et aucune sauvegarde n'est disponible." >&2
    exit 1
else
    base="$SC_FRAMEWORK"
fi

# Le wrapper doit réexporter une copie dont l'install_name est distinct.
python3 - "$base" "$local_orig" <<'PY'
import struct, sys

src, dst = sys.argv[1], sys.argv[2]
new_id = b'/usr/lib/darling/SystemConfiguration.darling-orig\x00'
data = bytearray(open(src, 'rb').read())

magic = struct.unpack('>I', data[:4])[0]
if magic == 0xcafebabe:
    nfat = struct.unpack('>I', data[4:8])[0]
    slices = []
    for i in range(nfat):
        _, _, offset, size, _ = struct.unpack('>IIIII', data[8 + i * 20:8 + (i + 1) * 20])
        slices.append((offset, size))
elif magic == 0xcafebabf:
    nfat = struct.unpack('>I', data[4:8])[0]
    slices = []
    for i in range(nfat):
        _, _, offset, size, _ = struct.unpack('>IIQQ', data[8 + i * 32:8 + (i + 1) * 32])
        slices.append((offset, size))
else:
    slices = [(0, len(data))]

patched = 0
for off, _ in slices:
    m = struct.unpack('<I', data[off:off + 4])[0]
    if m == 0xfeedfacf:
        endian, is64 = '<', True
    elif m == 0xfeedface:
        endian, is64 = '<', False
    elif struct.unpack('>I', data[off:off + 4])[0] == 0xfeedfacf:
        endian, is64 = '>', True
    elif struct.unpack('>I', data[off:off + 4])[0] == 0xfeedface:
        endian, is64 = '>', False
    else:
        raise SystemExit('format Mach-O non reconnu')
    hdr_size = 32 if is64 else 28
    ncmds = struct.unpack(endian + 'I', data[off + 16:off + 20])[0]
    pos = off + hdr_size
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack(endian + 'II', data[pos:pos + 8])
        if cmd == 0x0d:  # LC_ID_DYLIB
            name_off = struct.unpack(endian + 'I', data[pos + 8:pos + 12])[0]
            s = pos + name_off
            old_len = cmdsize - name_off
            current = bytes(data[s:s + old_len]).split(b'\x00', 1)[0]
            if current == b'/usr/lib/darling/SystemConfiguration.darling-orig':
                patched += 1
                continue
            if len(new_id) > old_len:
                raise SystemExit('nom trop long pour LC_ID_DYLIB')
            data[s:s + old_len] = new_id + b'\x00' * (old_len - len(new_id))
            patched += 1
        pos += cmdsize
if patched == 0:
    raise SystemExit('LC_ID_DYLIB introuvable')
open(dst, 'wb').write(data)
PY

"$CLANG" -target x86_64-apple-macosx11.0 -fPIC -dynamiclib -nostdlib \
    -Wl,-syslibroot,"$DARLING_ROOT" \
    -Wl,-install_name,/System/Library/Frameworks/SystemConfiguration.framework/Versions/A/SystemConfiguration \
    -Wl,-compatibility_version,1.0.0 -Wl,-current_version,0.0.0 \
    -Wl,-reexport_library,"$local_orig" \
    -Wl,-undefined,dynamic_lookup -fuse-ld=lld \
    -o "$OUT" "$HERE/sc-compat.c"

echo "Wrapper SystemConfiguration construit : $OUT"
