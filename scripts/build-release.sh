#!/bin/bash
# Construit les paquets et prépare les fichiers à joindre à une release GitHub.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="${DIST:-$ROOT/dist}"

bash "$ROOT/scripts/build-deb.sh"

cp "$ROOT/README.md" "$ROOT/MODIFICATIONS.md" "$ROOT/CHANGELOG.md" "$ROOT/NOTICE.md" "$DIST/"
(
    cd "$DIST"
    sha256sum ./*.deb ./*.md > SHA256SUMS
)
echo "Release prête dans $DIST :"
ls -lh "$DIST"
