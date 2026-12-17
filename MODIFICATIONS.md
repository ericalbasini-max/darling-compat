# Notes de modification

Ce document décrit les problèmes rencontrés avec Darling sur Linux Mint 22.3
x86_64, l'analyse de leurs causes et les correctifs **globaux** appliqués pour
faire fonctionner des applications macOS (LibreOffice, VLC, VirtualBox, etc.).
Le Darling patché est appelé **Darling Compat**.

Environnement de référence :

- Linux Mint 22.3, noyau `7.0.0-44-generic`, x86_64
- Darling nightly `20261216`, commit `c3c9276ce`, installé dans `/opt/darling`
- LibreOffice 26.2.3.2 pour macOS x86_64 (commit
  `70e089b17412e4cb7773e41413306b17a2328c34`)
- VLC 3.0.24 Intel x86_64
- VirtualBox 6.1.16 pour macOS x86_64

## 1. SIGFPE au démarrage de `darlingserver` (horloge)

### Symptôme

Tout lancement d'un processus Darling (`darling shell ...`) échouait
immédiatement avec un `SIGFPE` dans `darlingserver`.

### Analyse

Dans le binaire `/opt/darling/bin/darlingserver` du nightly 20261216, la
fonction `clock_init` (adresse `0x1a3ea0`) ne remplit pas les variables
globales `ticks_per_sec` (`0x6f6f20`) et `clock_calend` (`0x6f6f28`). Les
fonctions `clock_config()` et `clock_initialize_calendar()` attendues ne sont
pas présentes dans ce binaire. Les valeurs restent nulles et une division par
zéro se produit lors de l'initialisation de l'horloge.

### Correctif

- Redirection de `clock_init` (`0x1a3ea0`, opcode `e9`) vers un emplacement
  libre (« cavity ») à `0x4f9200`.
- Le shellcode placé dans le cavity :
  - remplit `clock_calend` (12 quadwords) et fixe `ticks_per_sec` à
    `1 000 000 000` (1 ns par tick) ;
  - fixe `tick_scale_x` à `0x44b82fa08` ;
  - récupère l'heure réelle et monotone avec `clock_gettime` (PLT `0x989f0`) ;
  - initialise les champs de `clock_calend` (offset, bintime, boottime,
    basesleep) ;
  - saute vers `clock_oldinit` (`0x1aad40`), cible d'origine du `jmp` de
    `clock_init`.
- Écriture atomique du binaire patché (fichier temporaire + `os.replace`) et
  sauvegarde automatique dans `/opt/darling/bin/darlingserver.orig`.

Empreintes SHA-256 :

- `darlingserver.orig` :
  `1cc7fbc95f35411cb708c94638a305f5031e0e0a23d89872f7cc5f40d4c6a432`
- `darlingserver` patché :
  `304de969646f35076728d79eb4614dd83cfe938d5814bd0a513132a54458ec11`

Fichiers : `src/clockpatch/fix.s`, `src/clockpatch/shellcode_fixed.bin`,
`src/clockpatch/apply-clock-patch.py`. Le script vérifie l'opcode et la cible
de `clock_init` ainsi que la vacuité du cavity ; il refuse de patcher une
version incompatible du binaire. Le `postinst` du paquet `darling-compat`
l'applique automatiquement.

Vérification : après redémarrage de `darlingserver`, `ticks_per_sec =
0x3b9aca00`, `sw_vers` renvoie macOS 26.4, `soffice --version` renvoie
`LibreOffice 26.2.3.2` avec le code de sortie 0.

## 2. Symboles réseau manquants dans `SystemConfiguration` (VirtualBox, etc.)

### Symptôme

Au lancement de `VBoxSVC` / `VBoxManage` (VirtualBox 6.1.16) :

```
dyld: Symbol not found: _SCNetworkInterfaceGetLocalizedDisplayName
  Referenced from: .../VirtualBox.app/Contents/MacOS/VBoxSVC
  Expected in: /System/Library/Frameworks/SystemConfiguration.framework/Versions/A/SystemConfiguration
```

### Analyse

Le framework `SystemConfiguration` de Darling ne fournit pas quatre symboles
présents sur macOS et référencés par VirtualBox (et d'autres applications) :

- `SCNetworkInterfaceGetLocalizedDisplayName`
- `SCNetworkServiceGetName`
- `SCNetworkSetCopyCurrent`
- `SCNetworkSetCopyServices`

### Correctif

Le framework est remplacé par un **wrapper** (`src/sc-compat.c`, compilé en
`SystemConfiguration.compat.dylib`) qui :

- réexporte le framework d'origine via `LC_REEXPORT_DYLIB` ;
- ajoute les quatre symboles manquants (nom localisé de l'interface réseau à
  partir du nom BSD ou « Wi-Fi »/« Ethernet », nom de service, ensemble
  courant, liste vide de services) ;
- porte le même `LC_ID_DYLIB` que le framework pour que les binaires
  continuent de le charger au même chemin.

L'original est sauvegardé dans
`/opt/darling/libexec/darling/usr/lib/darling/SystemConfiguration.original`,
et une copie avec `LC_ID_DYLIB` patché en
`/usr/lib/darling/SystemConfiguration.darling-orig` est utilisée pour le
réexport. `src/apply-sc-compat.py` installe le wrapper de façon idempotente
(sauvegarde, patch `LC_ID_DYLIB` de chaque tranche Mach-O universelle par
script Python car `install_name_tool` échoue sur `LC_SEGMENT_SPLIT_INFO`) et
sait restaurer l'original (`--restore`, appelé par le `prerm`).

Si le framework installé diffère de la sauvegarde (par exemple après une mise
à jour de Darling), le script refuse de l'écraser et demande de supprimer la
sauvegarde pour réappliquer le correctif sur la nouvelle version.

Le shim global n'a plus besoin de fournir ces symboles, et
`DYLD_FORCE_FLAT_NAMESPACE=1` n'est plus nécessaire (il provoquait en outre un
SIGSEGV du GUI VirtualBox).

Vérification : `VBoxSVC` démarre sans shim et tourne, `VBoxManage list
hostinfo`, `createvm`, `list vms`, `showvminfo`, `list systemproperties`
renvoient 0.

## 3. Shim global `libdarling-compat.dylib`

Le shim `src/darling-compat.m` est compilé en `libdarling-compat.dylib`
(`src/build-shim.sh`), installé dans `/usr/lib/darling-compat/` et injecté
via `DYLD_INSERT_LIBRARIES` par les lanceurs `darling-compat` et
`libreoffice-darling` (pas besoin de `DYLD_FORCE_FLAT_NAMESPACE`).

### 3.1 CoreText : `CTFontDescriptorCopyAttribute`

Dans `libvclplug_osxlo.dylib`, la fonction
`DevFontFromCTFontDescriptor(__CTFontDescriptorImpl const*, bool)`
(adresse `0x356c0`) appelle `CTFontDescriptorCopyAttribute(descriptor,
kCTFontEnabledAttribute)` à `0x357bd`, puis passe le résultat directement à
`CFNumberGetValue(..., kCFNumberIntType, ...)` à `0x357ce` sans vérifier
qu'il est non nul.

Or, dans le CoreText de Darling (`darling-cocotron`,
`CoreText/CTFontDescriptor.m`), `CTFontDescriptorCopyAttribute` ne gère pas
`kCTFontEnabledAttribute` et renvoie `nil`. Il ne gère pas non plus
`kCTFontFormatAttribute`, utilisé ensuite par LibreOffice (vérification du
format de police).

Interposition `__DATA,__interpose` : si la valeur renvoyée est NULL et que
l'attribut demandé est :

- `kCTFontEnabledAttribute` → renvoie `kCFBooleanTrue` (les polices
  installées sont considérées comme activées) ;
- `kCTFontFormatAttribute` → renvoie un `CFNumber` entier valant `2`
  (`kCTFontFormatOpenTypeTrueType`).

### 3.2 AppKit : `-[NSWindow setDepthLimit:]`

Cocotron (AppKit de Darling) n'implémente pas `-setDepthLimit:` ; certaines
applications l'appellent au démarrage de l'interface graphique et reçoivent
une exception « unimplemented ». Le shim ajoute une catégorie
`NSWindow (DarlingCompat)` fournissant `-setDepthLimit:` sans effet.

### 3.3 Onyx2D : `-[O2Context_builtin_FT captureBitmapInRect:]`

`-[NSBitmapImageRep initWithFocusedViewRect:]` appelle
`-captureBitmapInRect:` sur le contexte graphique ; la méthode abstraite de
`O2Context` n'est pas implémentée pour `O2Context_builtin_FT`, ce qui lève une
`NSException` et fait planter les applications Qt (VirtualBox GUI, etc.).

Le shim fournit la catégorie `O2Context_builtin_FT (DarlingCompat)` : elle
crée l'image de la surface (`O2SurfaceCreateImage`), en extrait le rectangle
(`CGImageCreateWithImageInRect`), encode en PNG via ImageIO
(`CGImageDestinationCreateWithData` / `CGImageDestinationAddImage` /
`CGImageDestinationFinalize`) et renvoie le `NSData` autoreleased.

Vérifié avec un programme de test : rendu d'un rectangle rouge dans un
`CGBitmapContext` puis `captureBitmapInRect:` → PNG valide de 88 octets
(signature `89 50 4e 47`), code de sortie 0.

## 4. Crash Skia/Metal dans l'interface graphique de LibreOffice

### Symptôme

Le lancement graphique de LibreOffice plantait dans
`libskialo.dylib` (`MetalWindowContext::checkDestroyShared` à `0x4a2060`,
instruction `0x4a208b`), avec un pointeur nul dans la structure partagée
Skia/Metal.

### Analyse

LibreOffice sur macOS utilise obligatoirement Skia ; le chemin par défaut est
le backend Metal (`MetalWindowContext_mac`). Sous Darling, Metal n'est pas
opérationnel : la création du `GrDirectContext` Metal échoue et laisse un
membre nul dans `fGlobalShared`, puis le nettoyage déréférence ce membre nul.

La variable `SAL_DISABLESKIA` est explicitement ignorée sur macOS. En revanche,
`SAL_SKIA=raster` force le rendu logiciel Skia sans Metal.

### Correctif

Le lanceur `libreoffice-darling` exporte `SAL_SKIA=raster` par défaut
(l'utilisateur peut le surcharger). Le centre de démarrage et l'ouverture de
documents ODT dans Writer fonctionnent en rendu logiciel.

## 5. Application LibreOffice et lanceurs

- Le DMG officiel `LibreOffice_26.2.3_MacOS_x86-64.dmg` a été extrait pour
  obtenir `LibreOffice.app`. Deux liens symboliques internes ont été recréés :
  - `Contents/MacOS/urelibs -> ../Frameworks` ;
  - `Contents/Frameworks/LibreOfficePython.framework/Versions/3.12/lib/libpython3.12.dylib -> ../LibreOfficePython`.
- L'application est empaquetée dans `/usr/lib/libreoffice-darling/LibreOffice.app`
  par le paquet `libreoffice-darling-app`. Le `postinst` crée le lien
  `/opt/darling/libexec/darling/Applications/LibreOffice.app` vers
  `/Volumes/SystemRoot/usr/lib/libreoffice-darling/LibreOffice.app`.
- Le lanceur `/usr/bin/libreoffice-darling` force `SAL_SKIA=raster`, injecte
  le shim global et traduit les chemins Linux en `/Volumes/SystemRoot/...`.
- Le lanceur générique `/usr/bin/darling-compat` lance toute application `.app`
  ou tout binaire macOS avec le shim global ; il lit `CFBundleExecutable` dans
  `Info.plist`, traduit les chemins Linux (y compris `--option=/chemin`) et
  propose un mode `darling-compat shell`.

## 6. Vérifications effectuées

### LibreOffice 26.2.3.2

- `libreoffice-darling --version` → `LibreOffice 26.2.3.2` (code 0).
- Conversion headless ODT → PDF : PDF produit, code 0.
- Interface graphique : centre de démarrage entièrement rendu, ouverture d'un
  document ODT dans Writer, fermeture de la boîte « Welcome to LibreOffice! ».
- Chemins contenant des espaces : OK.

### VLC 3.0.24 Intel x86_64

- `--version`, chargement de 467 modules.
- Interface graphique, lecture audio via la sortie `auhal`, lecture vidéo
  MJPEG AVI, lecture audio headless, transcodage WAV → OGG Vorbis.
- Preuves dans `/home/eric/Téléchargements/tests-darling-vlc/`
  (`RESUME-TESTS.txt`, captures).

### VirtualBox 6.1.16

- `VBoxSVC` démarre sans shim et reste actif ; `VBoxManage list hostinfo`,
  `createvm`, `list vms`, `showvminfo`, `list systemproperties` renvoient 0.
- L'interface graphique Qt démarre (`selectorwindow.log`, Qt 5.6.3) mais
  plante encore vers 7 s en SIGSEGV dans `_objc_msgSend` (CoreFoundation,
  `+[__NSArrayI __new:::]`), sur un objet `NSArray` libéré/corrompu (isa
  invalide). Ce plantage est indépendant du shim `captureBitmapInRect:` et
  constitue une lacune résiduelle de Darling (AppKit/CoreFoundation).
- Les kexts VirtualBox et l'exécution d'une VM ne sont pas pris en charge par
  Darling.

## 7. Limites et messages bénins

- Messages au lancement : `-[NSBox displayRectIgnoringOpacity:inContext:]
  unimplemented`, `X11 selection: the owner of CLIPBOARD answered one target
  with the type of another`, `FreeType font face Noto Color Emoji is not
  scalable`, `PDF unimplemented: ... SMask not implemented`, `IOSurface: no
  DMA-BUF for a GPU API`. Ils n'empêchent pas le fonctionnement.
- Le correctif binaire de `darlingserver` dépend des offsets du nightly
  20261216 ; en cas de mise à jour de Darling, le script refusera de patcher
  un binaire différent.
- Le wrapper `SystemConfiguration` est compilé pour x86_64 uniquement.
- Le rendu graphique Metal/Skia n'est pas disponible (rendu logiciel pour
  LibreOffice).
- Après installation ou mise à jour du rootfs, redémarrer Darling
  (`darling shutdown`) : l'overlay de `darlingserver` peut conserver
  d'anciennes copies des fichiers remplacés.
- Le shim `libdarling-compat.dylib` n'est injecté que par les lanceurs
  `darling-compat`/`libreoffice-darling` ; un lancement direct via
  `darling shell` sans `DYLD_INSERT_LIBRARIES` n'en bénéficie pas.
- Seules les applications listées ont été testées ; les autres applications
  macOS peuvent nécessiter des correctifs supplémentaires.
