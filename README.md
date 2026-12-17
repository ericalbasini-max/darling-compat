# darling-compat — Darling Compat

Correctifs **globaux** de compatibilité pour faire tourner des applications
macOS sous **Darling** sur Linux x86_64, avec paquets `.deb`, lanceur générique
et documentation des modifications.

Le Darling patché est appelé **Darling Compat** (dépôt et paquet
`darling-compat`) pour le distinguer de Darling upstream et de l'ancien paquet
`darling-lo-compat` qui ne concernait que LibreOffice. Les correctifs
s'appliquent à **toutes les applications macOS** : LibreOffice, VLC,
VirtualBox (partiellement), applications Qt, etc.

Testé sur Linux Mint 22.3 (base Ubuntu 24.04) avec le Darling nightly
`20261216` (commit `c3c9276ce`) installé dans `/opt/darling`.

## Correctifs fournis

- **Correctif d'horloge pour `darlingserver`** : initialise `ticks_per_sec` et
  `clock_calend` (évite le `SIGFPE` au démarrage de tout processus Darling).
- **Wrapper `SystemConfiguration`** : ajoute quatre symboles réseau absents de
  Darling (`SCNetworkInterfaceGetLocalizedDisplayName`,
  `SCNetworkServiceGetName`, `SCNetworkSetCopyCurrent`,
  `SCNetworkSetCopyServices`) via un wrapper qui réexporte le framework
  d'origine. Corrige notamment `VBoxSVC` et `VBoxManage`.
- **Shim global `libdarling-compat.dylib`** (injecté par `darling-compat` ou
  `libreoffice-darling` via `DYLD_INSERT_LIBRARIES`) :
  - valeurs par défaut pour `kCTFontEnabledAttribute` et
    `kCTFontFormatAttribute` dans `CTFontDescriptorCopyAttribute`
    (CoreText) ;
  - neutralisation de `-[NSWindow setDepthLimit:]` (AppKit/Cocotron) ;
  - implémentation de `-captureBitmapInRect:` pour `O2Context_builtin_FT`
    (Onyx2D), qui évite le crash des applications Qt dans
    `-[NSBitmapImageRep initWithFocusedViewRect:]`.
- **Lanceur générique `darling-compat`** : lance n'importe quelle application
  `.app` ou binaire macOS avec le shim global et traduit les chemins Linux en
  `/Volumes/SystemRoot/...`.
- **Lanceur `libreoffice-darling`** et entrée de menu pour LibreOffice
  (`SAL_SKIA=raster` forcé, shim global injecté, chemins traduits).
- **Paquet optionnel `libreoffice-darling-app`** : application LibreOffice
  26.2.3.2 x86_64 pré-extraite.

## Applications vérifiées

| Application | Résultat |
|---|---|
| **LibreOffice 26.2.3.2** | GUI (centre de démarrage, Writer), headless, conversion ODT → PDF |
| **VLC 3.0.24 Intel x86_64** | `--version`, 467 modules, GUI, lecture audio GUI (`auhal`), lecture vidéo MJPEG, lecture audio headless, transcodage WAV → OGG Vorbis |
| **VirtualBox 6.1.16** | `VBoxSVC` démarre et tourne, `VBoxManage` fonctionne (`list hostinfo`, `createvm`, `list vms`, `showvminfo`, `list systemproperties`). Interface graphique non validée (plantage résiduel AppKit/CoreFoundation dans le sélecteur de VM) ; les kexts et l'exécution de VM restent hors de portée de Darling. |

## Prérequis

1. Darling installé dans `/opt/darling` (nightly 20261216 recommandé) avec la
   commande `darling` dans le `PATH`.
2. Linux x86_64, `bash`, `python3`.
3. Pour l'interface graphique : un serveur X11 (`DISPLAY=:0` par défaut).

## Installation

Télécharger les `.deb` depuis la page Releases puis :

```bash
sudo apt install ./darling-compat_2.0.0-1_all.deb \
                 ./libreoffice-darling-app_26.2.3.2-2_amd64.deb
```

Le paquet `darling-compat` remplace l'ancien `darling-lo-compat`. Son
`postinst` :

- applique automatiquement le correctif d'horloge à
  `/opt/darling/bin/darlingserver` (sauvegarde `darlingserver.orig`) ;
- installe le wrapper `SystemConfiguration` dans le rootfs Darling
  (sauvegarde `/opt/darling/libexec/darling/usr/lib/darling/SystemConfiguration.original`) ;
- affiche un rappel si `darlingserver` tourne déjà.

Après l'installation, redémarrer Darling pour activer les correctifs dans le
rootfs (l'overlay de `darlingserver` peut conserver d'anciennes copies) :

```bash
darling shutdown
```

La commande suivante relancera automatiquement Darling avec les correctifs.

## Utilisation

### Lanceur générique (toute application macOS)

```bash
# Application .app (chemin Linux ou chemin Darling)
darling-compat /chemin/vers/VLC.app ~/Vidéos/film.mkv
darling-compat /Applications/VLC.app --version

# Binaire macOS
darling-compat /chemin/vers/Application.app/Contents/MacOS/Application [options]

# Shell Darling avec le shim global
darling-compat shell sw_vers
```

Les arguments qui sont des chemins Linux existants sont traduits en
`/Volumes/SystemRoot/...`. Définir `DARLING_COMPAT_NO_SHIM=1` pour lancer sans
le shim. Les correctifs d'horloge et `SystemConfiguration` sont installés dans
Darling et s'appliquent à **tous** les processus, même lancés sans
`darling-compat` ; le shim CoreText/AppKit/Onyx2D est injecté par le lanceur
(un processus ne peut pas hériter du shim sans `DYLD_INSERT_LIBRARIES`).

### LibreOffice

```bash
# Interface graphique (centre de démarrage ou fichier)
libreoffice-darling
libreoffice-darling ~/Documents/mon-document.odt

# Version
libreoffice-darling --version

# Conversion headless
libreoffice-darling --headless --convert-to pdf --outdir ~/Documents \
    ~/Documents/mon-document.odt
```

Le lanceur est aussi disponible dans le menu des applications sous le nom
**LibreOffice (Darling)**.

## Construction depuis les sources

Dépendances : `clang-18`, `lld` (`ld64.lld-18`), `dpkg-deb`, `python3`, une
installation de Darling dans `/opt/darling` (pour le framework
`SystemConfiguration` d'origine), et une copie de `LibreOffice.app` pour le
paquet d'application.

```bash
# Construit le shim global et le wrapper SystemConfiguration dans build/
make

# Construit les paquets .deb dans dist/
make debs

# Construit les paquets + SHA256SUMS + notes dans dist/
make release
```

Variables utiles : `LO_APP=/chemin/LibreOffice.app`, `MAINTAINER="Nom <email>"`,
`COMPAT_VERSION`, `LO_VERSION`, `COMPAT_REVISION`, `APP_REVISION`.

## Captures d'écran

Centre de démarrage de LibreOffice sous Darling :

![Centre de démarrage](docs/screenshot-startcenter.png)

Document Writer ouvert sous Darling : `docs/demo-darling.odt` :

![Writer sous Darling](docs/screenshot-writer.png)

## Contenu du dépôt

- `src/darling-compat.m`, `src/build-shim.sh` : shim global (CoreText, AppKit,
  Onyx2D) et sa compilation.
- `src/darling-compat` : lanceur générique pour applications macOS.
- `src/sc-compat.c`, `src/build-sc-wrapper.sh`, `src/apply-sc-compat.py` :
  wrapper `SystemConfiguration` et installation/restauration dans Darling.
- `src/libreoffice-darling` : lanceur LibreOffice.
- `src/clockpatch/` : assembly du patch horloge, shellcode et script de
  réapplication (`apply-clock-patch.py`).
- `desktop/libreoffice-darling.desktop` : entrée de menu.
- `scripts/build-deb.sh`, `scripts/build-release.sh` : construction des `.deb`.
- `MODIFICATIONS.md` : notes détaillées des modifications et de leur analyse.
- `docs/` : captures d'écran et document ODT de démonstration.
- `NOTICE.md` : licences des composants tiers.

## Désinstallation et restauration

```bash
sudo apt remove libreoffice-darling-app darling-compat
```

Le `prerm` de `darling-compat` restaure le framework `SystemConfiguration`
d'origine. Pour restaurer aussi `darlingserver` :

```bash
sudo cp -a /opt/darling/bin/darlingserver.orig /opt/darling/bin/darlingserver
darling shutdown
```

## Limites connues

- Testé avec le nightly Darling 20261216 ; les offsets du patch binaire de
  `darlingserver` peuvent changer avec une autre version (le script refuse de
  patcher un binaire non reconnu).
- Le wrapper `SystemConfiguration` fourni est compilé pour x86_64.
- L'interface graphique de VirtualBox 6.1.16 plante encore dans le sélecteur de
  VM (objet libéré/corrompu dans CoreFoundation/AppKit lors de la construction
  d'un `NSArray`) ; `VBoxSVC`/`VBoxManage` fonctionnent. Les kexts VirtualBox
  et l'exécution d'une VM ne sont pas pris en charge par Darling.
- VLC 3.0.24 : le transcodage audio WAV → OGG Vorbis fonctionne ; le
  transcodage vidéo H.264 → MP4 et FLAC `mux=raw` n'ont pas été validés.
- L'accélération graphique Metal/Skia n'est pas disponible : rendu logiciel
  (`SAL_SKIA=raster`) uniquement pour LibreOffice.
- Messages bénins : `PDF unimplemented: ... SMask not implemented`,
  `IOSurface: no DMA-BUF for a GPU API...`, `X11 selection ... CLIPBOARD`,
  `-[NSBox displayRectIgnoringOpacity:inContext:] unimplemented`,
  `FreeType font face Noto Color Emoji is not scalable`.
- Les applications macOS autres que celles listées ne sont pas testées
  exhaustivement ; le shim peut être injecté avec `darling-compat` ou étendu
  si nécessaire.

## English summary

Global compatibility fixes to run macOS applications under Darling on Linux
x86_64. This is **not limited to LibreOffice**: it includes a darlingserver
clock-initialization patch, a SystemConfiguration wrapper adding four missing
network symbols (used by VirtualBox), and a global CoreText/AppKit/Onyx2D shim
injectable through the `darling-compat` launcher. Verified with LibreOffice
26.2.3.2, VLC 3.0.24 (GUI, audio, video, OGG transcoding) and VirtualBox
6.1.16 (`VBoxSVC`/`VBoxManage`; GUI still crashes in AppKit/CoreFoundation).
A LibreOffice app bundle package is provided optionally. See
`MODIFICATIONS.md` for technical details.

## Licence

Code, scripts et documentation de ce dépôt : MIT (voir `LICENSE`).
Voir `NOTICE.md` pour Darling, LibreOffice et les composants tiers.
