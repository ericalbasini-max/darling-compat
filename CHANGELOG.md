# Journal des modifications

## 1.0.0 — 2026-12-17

Première version publique.

### Ajouts

- Correctif d'horloge pour `darlingserver` du Darling nightly 20261216 :
  redirection de `clock_init` vers un shellcode initialisant `ticks_per_sec`
  et `clock_calend` (évite le SIGFPE au démarrage des processus Darling).
- Shim `libdarling-lo-compat.dylib` pour LibreOffice :
  - valeurs par défaut pour `kCTFontEnabledAttribute` et
    `kCTFontFormatAttribute` dans `CTFontDescriptorCopyAttribute` ;
  - neutralisation de `-[NSWindow setDepthLimit:]`.
- Lanceur `libreoffice-darling` : force `SAL_SKIA=raster`, injecte le shim et
  traduit les chemins Linux en `/Volumes/SystemRoot/...`.
- Entrée de menu « LibreOffice (Darling) ».
- Paquet `.deb` `darling-lo-compat` (correctifs, lanceur, documentation) et
  paquet `.deb` `libreoffice-darling-app` (application macOS pré-extraite).
- Notes détaillées dans `MODIFICATIONS.md` et documentation dans `README.md`.

### Vérifié

- `libreoffice-darling --version` → LibreOffice 26.2.3.2.
- Conversion headless ODT → PDF.
- Centre de démarrage graphique et ouverture d'un document ODT dans Writer.
