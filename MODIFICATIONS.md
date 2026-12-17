# Notes de modification

Ce document décrit les problèmes rencontrés avec Darling et LibreOffice pour
macOS sur Linux Mint 22.3 x86_64, l'analyse de leurs causes et les correctifs
appliqués.

Environnement de référence :

- Linux Mint 22.3, noyau `7.0.0-44-generic`, x86_64
- Darling nightly `20261216`, commit `c3c9276ce`, installé dans `/opt/darling`
- LibreOffice 26.2.3.2 pour macOS x86_64 (commit
  `70e089b17412e4cb7773e41413306b17a2328c34`)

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
version incompatible du binaire.

Vérification : après redémarrage de `darlingserver`, `ticks_per_sec =
0x3b9aca00`, `soffice --version` renvoie `LibreOffice 26.2.3.2` avec le code de
sortie 0.

## 2. Crash CoreText dans `CFNumberGetValue` (shim `lo-shim.m`)

### Symptôme

Après avoir contourné le premier crash graphique
(`-[NSWindow setDepthLimit:]`), LibreOffice plantait avec un `SIGSEGV` dans
`_CFNumberGetValue` de CoreFoundation, avec `rdi = NULL`.

### Analyse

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

### Correctif

Shim Objective-C `src/lo-shim.m` compilé en `libdarling-lo-compat.dylib` et
injecté par `DYLD_INSERT_LIBRARIES` (l'interposition `__DATA,__interpose`
fonctionne sous mldr) :

1. Interposition de `CTFontDescriptorCopyAttribute` : si la valeur renvoyée
   est NULL et que l'attribut demandé est :
   - `kCTFontEnabledAttribute` → renvoie `kCFBooleanTrue` (les polices
     installées sont considérées comme activées) ;
   - `kCTFontFormatAttribute` → renvoie un `CFNumber` entier valant `2`
     (`kCTFontFormatOpenTypeTrueType`).
2. Catégorie `NSWindow (LOCompat)` fournissant `-setDepthLimit:` sans effet
   (Cocotron ne l'implémente pas et lève une exception « unimplemented »).

Compilation (voir `src/build-shim.sh`) :

```bash
clang-18 -target x86_64-apple-macosx11.0 -fobjc-runtime=macosx-10.15 \
  -fPIC -dynamiclib -nostdlib \
  -Wl,-syslibroot,/opt/darling/libexec/darling \
  -framework AppKit -framework CoreText -framework CoreFoundation \
  -Wl,-undefined,dynamic_lookup -fuse-ld=lld \
  -o libdarling-lo-compat.dylib src/lo-shim.m
```

Le shim n'est chargé que par le lanceur `libreoffice-darling`, il n'affecte
pas les autres applications Darling.

## 3. Crash Skia/Metal dans l'interface graphique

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

La variable `SAL_DISABLESKIA` est explicitement ignorée sur macOS (message
« macOS/win requires Skia, so ignoring SAL_DISABLESKIA » dans
`SkiaHelper.cxx`). En revanche, `SAL_SKIA=raster` force le rendu logiciel
Skia sans Metal.

### Correctif

Le lanceur exporte `SAL_SKIA=raster` par défaut (l'utilisateur peut le
surcharger). Résultat : le centre de démarrage et l'ouverture de documents
ODT dans Writer fonctionnent en rendu logiciel.

## 4. Application LibreOffice et lanceur

- Le DMG officiel `LibreOffice_26.2.3_MacOS_x86-64.dmg` a été extrait pour
  obtenir `LibreOffice.app`. Deux liens symboliques internes ont été recréés :
  - `Contents/MacOS/urelibs -> ../Frameworks` ;
  - `Contents/Frameworks/LibreOfficePython.framework/Versions/3.12/lib/libpython3.12.dylib -> ../LibreOfficePython`.
- L'application est empaquetée dans `/usr/lib/libreoffice-darling/LibreOffice.app`
  par le paquet `libreoffice-darling-app`. Le `postinst` crée le lien
  `/opt/darling/libexec/darling/Applications/LibreOffice.app` vers
  `/Volumes/SystemRoot/usr/lib/libreoffice-darling/LibreOffice.app` pour la
  rendre visible dans `/Applications` sous Darling.
- Le lanceur `/usr/bin/libreoffice-darling` :
  - force `SAL_SKIA=raster` et ajoute le shim à `DYLD_INSERT_LIBRARIES` ;
  - traduit les chemins de fichiers Linux en `/Volumes/SystemRoot/...` pour
    Darling (y compris les arguments séparés ou de la forme `--option=/chemin`) ;
  - utilise `/usr/lib/libreoffice-darling/LibreOffice.app` s'il est présent,
    sinon `/Applications/LibreOffice.app` sous Darling.

## 5. Vérifications effectuées

- `libreoffice-darling --version` → `LibreOffice 26.2.3.2` (code 0).
- Conversion headless ODT → PDF via
  `libreoffice-darling --headless --convert-to pdf --outdir ... fichier.odt` :
  PDF produit, code 0.
- Lancement graphique : fenêtre du centre de démarrage entièrement rendue ;
  ouverture d'un document ODT dans Writer, texte et mise en page affichés ;
  fermeture de la boîte « Welcome to LibreOffice! » fonctionnelle.
- Test avec des chemins contenant des espaces : OK.

## 6. Limites et messages bénins

- Messages au lancement : `-[NSBox displayRectIgnoringOpacity:inContext:]
  unimplemented`, `X11 selection: the owner of CLIPBOARD answered one target
  with the type of another`, `FreeType font face Noto Color Emoji is not
  scalable`. Ils n'empêchent pas le fonctionnement.
- Le correctif binaire de `darlingserver` dépend des offsets du nightly
  20261216 ; en cas de mise à jour de Darling, le script refusera de patcher
  un binaire différent.
- Le rendu graphique est logiciel (pas de Metal).
- Seules les fonctions testées (édition/affichage Writer, conversion PDF) ont
  été validées ; les autres modules de LibreOffice n'ont pas été testés
  exhaustivement.
