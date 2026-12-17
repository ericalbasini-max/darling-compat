# Journal des modifications

## 2.0.0 — 2026-12-17

Passage en correctif **global** multi-applications et renommage du projet en
**Darling Compat** (dépôt et paquet `darling-compat`, qui remplace
`darling-lo-compat`).

### Ajouts

- Wrapper `SystemConfiguration` (`src/sc-compat.c`,
  `src/build-sc-wrapper.sh`) réexportant le framework d'origine et ajoutant
  les quatre symboles réseau manquants
  (`SCNetworkInterfaceGetLocalizedDisplayName`, `SCNetworkServiceGetName`,
  `SCNetworkSetCopyCurrent`, `SCNetworkSetCopyServices`).
  `src/apply-sc-compat.py` installe/restaure le correctif dans le rootfs
  Darling de façon idempotente (sauvegarde + patch `LC_ID_DYLIB` par tranche
  Mach-O). Corrige `VBoxSVC`/`VBoxManage` de VirtualBox 6.1.16 sans shim.
- Shim global renommé `libdarling-compat.dylib` (`src/darling-compat.m`,
  `/usr/lib/darling-compat/`) : en plus des correctifs CoreText et
  `-[NSWindow setDepthLimit:]`, ajout de
  `O2Context_builtin_FT (DarlingCompat) -captureBitmapInRect:` qui encode la
  capture en PNG via Onyx2D/ImageIO et évite l'exception de
  `-[NSBitmapImageRep initWithFocusedViewRect:]` (applications Qt).
- Lanceur générique `darling-compat` pour lancer toute application `.app` ou
  binaire macOS avec le shim global et la traduction des chemins Linux.
- `postinst` de `darling-compat` : application automatique du patch d'horloge
  et du wrapper `SystemConfiguration` ; `prerm` restaure
  `SystemConfiguration`.

### Modifications

- Paquet `darling-compat` (`Conflicts`/`Replaces`/`Provides:
  darling-lo-compat`) ; `libreoffice-darling-app` dépend de `darling-compat`
  (>= 2.0.0-1).
- Documentation (`README.md`, `MODIFICATIONS.md`, `NOTICE.md`) repositionnée
  sur un correctif global (LibreOffice, VLC, VirtualBox/CLI, Qt).
- `Makefile` et `scripts/build-deb.sh` mis à jour pour construire le shim, le
  wrapper et les deux paquets.

### Vérifié

- `sw_vers` → macOS 26.4 ; shim global chargé sans régression pour
  `/usr/bin/true` et VLC `--version`.
- `captureBitmapInRect:` (shim global) → PNG valide (88 octets, `89504e47`).
- Installation/restauration/idempotence de `apply-sc-compat.py` sur rootfs de
  test ; `VBoxSVC` démarre et reste actif sans shim après redémarrage de
  Darling.
- LibreOffice 26.2.3.2 (GUI, headless, ODT → PDF) et VLC 3.0.24 (GUI, audio,
  vidéo, transcodage OGG) : non-régression.

### Limites connues

- Le GUI VirtualBox 6.1.16 plante encore dans CoreFoundation/AppKit
  (`objc_msgSend` sur un `NSArray` corrompu) après environ 7 s.

## 1.0.0 — 2026-12-17

Première version publique (projet initialement nommé `darling-lo-compat`,
orienté LibreOffice).

### Ajouts

- Correctif d'horloge pour `darlingserver` du Darling nightly 20261216 :
  redirection de `clock_init` vers un shellcode initialisant `ticks_per_sec`
  et `clock_calend` (évite le SIGFPE au démarrage des processus Darling).
- Shim pour LibreOffice :
  - valeurs par défaut pour `kCTFontEnabledAttribute` et
    `kCTFontFormatAttribute` dans `CTFontDescriptorCopyAttribute` ;
  - neutralisation de `-[NSWindow setDepthLimit:]`.
- Lanceur `libreoffice-darling` : force `SAL_SKIA=raster`, injecte le shim et
  traduit les chemins Linux en `/Volumes/SystemRoot/...`.
- Entrée de menu « LibreOffice (Darling) ».
- Paquet `.deb` `darling-lo-compat` et paquet `.deb`
  `libreoffice-darling-app` (application macOS pré-extraite).
- Notes détaillées dans `MODIFICATIONS.md` et documentation dans `README.md`.

### Vérifié

- `libreoffice-darling --version` → LibreOffice 26.2.3.2.
- Conversion headless ODT → PDF.
- Centre de démarrage graphique et ouverture d'un document ODT dans Writer.
