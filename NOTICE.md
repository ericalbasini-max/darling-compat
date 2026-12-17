# Avis tiers

Ce dépôt contient des correctifs, scripts et de la documentation originaux
sous licence MIT (voir `LICENSE`). Il permet d'utiliser des logiciels tiers
qui conservent leurs propres licences :

- **Darling** (https://github.com/darlinghq/darling) : sous GNU GPL 3.0.
  Ce dépôt ne redistribue pas Darling ; il fournit un patch binaire optionnel
  pour le `darlingserver` du nightly 20261216 et un shim dynamique.
- **LibreOffice** (https://www.libreoffice.org/) : principalement sous
  Mozilla Public License 2.0 (certains composants sous LGPL). Le paquet
  `libreoffice-darling-app` redistribue l'application macOS x86-64 extraite
  du DMG officiel LibreOffice 26.2.3.2 en conservant ses fichiers
  `LICENSE`, `LICENSE.html` et `NOTICE` dans
  `/usr/share/doc/libreoffice-darling-app/`. Le code source est disponible
  sur https://git.libreoffice.org/core et les archives officielles sur
  https://download.libreoffice.org/.
- **Cocotron / AppKit de Darling** : composants internes de Darling, sous
  leurs licences respectives (voir le dépôt Darling).

Les marques citées appartiennent à leurs propriétaires respectifs.
