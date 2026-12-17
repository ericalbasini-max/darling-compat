#!/bin/bash
# Construit les paquets .deb darling-lo-compat et libreoffice-darling-app.
#
# Variables d'environnement utiles :
#   LO_APP=/chemin/LibreOffice.app   application macOS à empaqueter
#   MAINTAINER="Nom <email>"         mainteneur dans le champ control
#   COMPAT_VERSION=1.0.0             version du paquet de correctifs
#   LO_VERSION=26.2.3.2              version de LibreOffice
#   REVISION=1                       révision Debian
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="${DIST:-$ROOT/dist}"
WORK="${WORK:-$ROOT/build/deb}"
COMPAT_VERSION="${COMPAT_VERSION:-1.0.0}"
LO_VERSION="${LO_VERSION:-26.2.3.2}"
REVISION="${REVISION:-1}"
MAINTAINER="${MAINTAINER:-Eric <ericalbasini-max@users.noreply.github.com>}"
LO_APP="${LO_APP:-/usr/lib/libreoffice-darling/LibreOffice.app}"
SHIM="$ROOT/build/libdarling-lo-compat.dylib"

mkdir -p "$DIST" "$WORK"

# 1. Construit le shim à partir des sources.
bash "$ROOT/src/build-shim.sh" "$SHIM"

# 2. Paquet darling-lo-compat (correctifs, lanceur, shim, documentation).
stage="$WORK/compat"
rm -rf "$stage"
install -d "$stage/DEBIAN" \
    "$stage/usr/bin" \
    "$stage/usr/lib/darling-lo-compat" \
    "$stage/usr/share/applications" \
    "$stage/usr/share/doc/darling-lo-compat"

install -m 755 "$ROOT/src/libreoffice-darling" "$stage/usr/bin/libreoffice-darling"
install -m 644 "$SHIM" "$stage/usr/lib/darling-lo-compat/libdarling-lo-compat.dylib"
install -m 755 "$ROOT/src/clockpatch/apply-clock-patch.py" "$stage/usr/lib/darling-lo-compat/apply-clock-patch.py"
install -m 644 "$ROOT/src/clockpatch/fix.s" "$stage/usr/lib/darling-lo-compat/fix.s"
install -m 644 "$ROOT/src/clockpatch/shellcode_fixed.bin" "$stage/usr/lib/darling-lo-compat/shellcode_fixed.bin"
install -m 644 "$ROOT/src/lo-shim.m" "$stage/usr/lib/darling-lo-compat/lo-shim.m"
install -m 755 "$ROOT/src/build-shim.sh" "$stage/usr/lib/darling-lo-compat/build-shim.sh"
install -m 644 "$ROOT/desktop/libreoffice-darling.desktop" "$stage/usr/share/applications/libreoffice-darling.desktop"

for doc in README.md MODIFICATIONS.md CHANGELOG.md NOTICE.md; do
    install -m 644 "$ROOT/$doc" "$stage/usr/share/doc/darling-lo-compat/$doc"
done
install -m 644 "$ROOT/LICENSE" "$stage/usr/share/doc/darling-lo-compat/copyright"

cat > "$stage/DEBIAN/control" <<EOF
Package: darling-lo-compat
Version: ${COMPAT_VERSION}-${REVISION}
Section: otherosfs
Priority: optional
Architecture: all
Depends: bash, python3
Maintainer: ${MAINTAINER}
Installed-Size: $(du -sk --exclude=DEBIAN "$stage" | cut -f1)
Description: correctifs de compatibilité pour Darling et LibreOffice macOS
 Fournit un shim CoreText/AppKit, un correctif d'horloge pour
 darlingserver, le lanceur libreoffice-darling, une entrée de menu et la
 documentation des modifications. Nécessite une installation de Darling
 (nightly 20261216 testée) dans /opt/darling et l'application
 libreoffice-darling-app pour l'interface graphique.
EOF

cat > "$stage/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e

if [ -x /opt/darling/bin/darlingserver ]; then
    python3 /usr/lib/darling-lo-compat/apply-clock-patch.py /opt/darling/bin/darlingserver || \
        echo "Avertissement : impossible d'appliquer le correctif d'horloge à darlingserver." >&2
else
    echo "Note : Darling n'a pas été détecté dans /opt/darling ; le correctif d'horloge sera à appliquer manuellement." >&2
fi

if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q /usr/share/applications || true
fi
exit 0
EOF
chmod 755 "$stage/DEBIAN/postinst"

compat_deb="$DIST/darling-lo-compat_${COMPAT_VERSION}-${REVISION}_all.deb"
dpkg-deb --root-owner-group -Zxz -z6 --build "$stage" "$compat_deb"
echo "Paquet construit : $compat_deb"

# 3. Paquet libreoffice-darling-app (application macOS pré-extraite).
if [ "${SKIP_APP:-0}" = "1" ]; then
    echo "SKIP_APP=1 : paquet libreoffice-darling-app ignoré."
    exit 0
fi

if [ ! -d "$LO_APP/Contents/MacOS" ]; then
    echo "Application LibreOffice introuvable : $LO_APP" >&2
    echo "Définissez LO_APP=/chemin/vers/LibreOffice.app" >&2
    exit 1
fi

stage_app="$WORK/app"
rm -rf "$stage_app"
install -d "$stage_app/DEBIAN" \
    "$stage_app/usr/lib/libreoffice-darling" \
    "$stage_app/usr/share/doc/libreoffice-darling-app"
cp -a "$LO_APP" "$stage_app/usr/lib/libreoffice-darling/LibreOffice.app"

install -m 644 "$ROOT/README.md" "$stage_app/usr/share/doc/libreoffice-darling-app/README.md"
install -m 644 "$ROOT/MODIFICATIONS.md" "$stage_app/usr/share/doc/libreoffice-darling-app/MODIFICATIONS.md"
install -m 644 "$ROOT/NOTICE.md" "$stage_app/usr/share/doc/libreoffice-darling-app/NOTICE.md"
install -m 644 "$ROOT/LICENSE" "$stage_app/usr/share/doc/libreoffice-darling-app/copyright"
for f in LICENSE LICENSE.html NOTICE; do
    if [ -f "$LO_APP/Contents/Resources/$f" ]; then
        install -m 644 "$LO_APP/Contents/Resources/$f" "$stage_app/usr/share/doc/libreoffice-darling-app/LibreOffice-$f"
    fi
done

cat > "$stage_app/DEBIAN/control" <<EOF
Package: libreoffice-darling-app
Version: ${LO_VERSION}-${REVISION}
Section: office
Priority: optional
Architecture: amd64
Depends: darling-lo-compat (>= ${COMPAT_VERSION}-${REVISION})
Maintainer: ${MAINTAINER}
Installed-Size: $(du -sk --exclude=DEBIAN "$stage_app" | cut -f1)
Description: LibreOffice 26.2 pour macOS, prêt à être lancé sous Darling
 Application LibreOffice x86_64 extraite du DMG officiel, avec les liens
 symboliques internes réparés, installée dans
 /usr/lib/libreoffice-darling/LibreOffice.app et exposée dans /Applications
 sous Darling. Utiliser le lanceur libreoffice-darling.
EOF

cat > "$stage_app/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e

if [ -d /opt/darling/libexec/darling/Applications ]; then
    ln -sfn /Volumes/SystemRoot/usr/lib/libreoffice-darling/LibreOffice.app \
        /opt/darling/libexec/darling/Applications/LibreOffice.app
fi
exit 0
EOF
chmod 755 "$stage_app/DEBIAN/postinst"

cat > "$stage_app/DEBIAN/prerm" <<'EOF'
#!/bin/sh
set -e

if [ "$1" = "remove" ] || [ "$1" = "upgrade" ]; then
    link=/opt/darling/libexec/darling/Applications/LibreOffice.app
    if [ -L "$link" ] && [ "$(readlink "$link")" = "/Volumes/SystemRoot/usr/lib/libreoffice-darling/LibreOffice.app" ]; then
        rm -f "$link"
    fi
fi
exit 0
EOF
chmod 755 "$stage_app/DEBIAN/prerm"

app_deb="$DIST/libreoffice-darling-app_${LO_VERSION}-${REVISION}_amd64.deb"
dpkg-deb --root-owner-group -Zxz -z6 --build "$stage_app" "$app_deb"
echo "Paquet construit : $app_deb"
