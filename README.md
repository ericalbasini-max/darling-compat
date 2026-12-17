# darling-lo-compat

Correctifs de compatibilité pour faire tourner **LibreOffice 26.2 pour macOS**
sous **Darling** sur Linux x86_64, avec paquets `.deb` et documentation des
modifications.

Testé sur Linux Mint 22.3 (base Ubuntu 24.04) avec le Darling nightly
`20261216` (commit `c3c9276ce`) installé dans `/opt/darling`.

## Ce que font les paquets

- **`darling-lo-compat`** : correctif d'horloge pour `darlingserver`, shim
  CoreText/AppKit pour LibreOffice, lanceur `libreoffice-darling`, entrée de
  menu et documentation.
- **`libreoffice-darling-app`** : application `LibreOffice.app` x86_64 extraite
  du DMG officiel 26.2.3.2 avec ses liens symboliques internes réparés,
  installée dans `/usr/lib/libreoffice-darling/` et exposée dans
  `/Applications` sous Darling.

## Prérequis

1. Darling installé dans `/opt/darling` (nightly 20261216 recommandé) avec la
   commande `darling` dans le `PATH`.
2. Linux x86_64, `bash`, `python3`.
3. Pour l'interface graphique : un serveur X11 (`DISPLAY=:0` par défaut).

## Installation

Télécharger les deux `.deb` depuis la page Releases puis :

```bash
sudo apt install ./darling-lo-compat_1.0.0-1_all.deb \
                 ./libreoffice-darling-app_26.2.3.2-1_amd64.deb
```

Le `postinst` de `darling-lo-compat` applique automatiquement le correctif
d'horloge à `/opt/darling/bin/darlingserver` s'il reconnaît le binaire attendu
(une sauvegarde `darlingserver.orig` est créée). Si `darlingserver` tourne déjà,
redémarrer le serveur Darling pour qu'il utilise le binaire patché :

```bash
darling shutdown
```

## Utilisation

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

### Fonctionnement du lanceur

`/usr/bin/libreoffice-darling` :

- définit `SAL_SKIA=raster` (le backend Skia/Metal ne fonctionne pas sous
  Darling ; `SAL_DISABLESKIA` est ignoré par LibreOffice sur macOS) ;
- injecte le shim via `DYLD_INSERT_LIBRARIES` ;
- traduit les chemins de fichiers Linux en `/Volumes/SystemRoot/...` pour
  Darling.

## Construction depuis les sources

Dépendances : `clang-18`, `lld` (`ld64.lld-18`), `dpkg-deb`, `python3`, et une
copie de `LibreOffice.app` (ou le paquet `libreoffice-darling-app` déjà
installé dans `/usr/lib/libreoffice-darling/LibreOffice.app`).

```bash
# Construit le shim dans build/
make shim

# Construit les deux paquets .deb dans dist/
make debs

# Construit les paquets + SHA256SUMS + notes dans dist/
make release
```

Variables utiles : `LO_APP=/chemin/LibreOffice.app`, `MAINTAINER="Nom <email>"`,
`COMPAT_VERSION`, `LO_VERSION`, `REVISION`.

## Captures d'écran

Centre de démarrage de LibreOffice sous Darling :

![Centre de démarrage](docs/screenshot-startcenter.png)

Document Writer ouvert sous Darling : `docs/demo-darling.odt` :

![Writer sous Darling](docs/screenshot-writer.png)

## Contenu du dépôt

- `src/lo-shim.m`, `src/build-shim.sh` : shim CoreText/AppKit et sa compilation.
- `src/libreoffice-darling` : lanceur.
- `src/clockpatch/` : assembly du patch horloge, shellcode et script de
  réapplication (`apply-clock-patch.py`).
- `desktop/libreoffice-darling.desktop` : entrée de menu.
- `scripts/build-deb.sh`, `scripts/build-release.sh` : construction des `.deb`.
- `MODIFICATIONS.md` : notes détaillées des modifications et de leur analyse.
- `docs/` : captures d'écran et document ODT de démonstration.
- `NOTICE.md` : licences des composants tiers.

## Désinstallation

```bash
sudo apt remove libreoffice-darling-app darling-lo-compat
```

Pour restaurer le `darlingserver` d'origine après suppression :

```bash
sudo cp -a /opt/darling/bin/darlingserver.orig /opt/darling/bin/darlingserver
darling shutdown
```

## Limites connues

- Testé avec le nightly Darling 20261216 ; les offsets du patch binaire de
  `darlingserver` peuvent changer avec une autre version (le script refuse de
  patcher un binaire non reconnu).
- L'accélération graphique Metal/Skia n'est pas disponible : rendu logiciel
  (`SAL_SKIA=raster`) uniquement.
- Messages bénins au lancement : `-[NSBox displayRectIgnoringOpacity:inContext:]
  unimplemented`, `X11 selection ... CLIPBOARD`,
  `FreeType font face Noto Color Emoji is not scalable`.
- La boîte de dialogue « Welcome to LibreOffice! » apparaît au premier
  lancement dans un profil vierge ; elle peut être fermée par sa croix.
- Les applications macOS autres que LibreOffice ne sont pas modifiées par ce
  dépôt ; le shim n'est injecté que par le lanceur LibreOffice.

## English summary

Compatibility fixes to run macOS LibreOffice 26.2 under Darling on Linux
x86_64: a darlingserver clock-initialization binary patch, a small Objective-C
interposition shim for CoreText/AppKit, a wrapper forcing `SAL_SKIA=raster`,
and `.deb` packages including the pre-extracted LibreOffice.app bundle.
See `MODIFICATIONS.md` for technical details.

## Licence

Code, scripts et documentation de ce dépôt : MIT (voir `LICENSE`).
Voir `NOTICE.md` pour Darling, LibreOffice et les composants tiers.
