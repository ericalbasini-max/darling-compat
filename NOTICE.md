# Avis tiers

Ce dépôt (projet **Darling Compat**, paquet `darling-compat`, anciennement
`darling-lo-compat`) contient des correctifs, scripts et de la documentation
originaux sous licence MIT (voir `LICENSE`). Il permet d'utiliser des
logiciels tiers qui conservent leurs propres licences :

- **Darling** (https://github.com/darlinghq/darling) : sous GNU GPL 3.0.
  Ce dépôt ne redistribue pas Darling ; il fournit un patch binaire optionnel
  pour le `darlingserver` du nightly 20261216, un wrapper `SystemConfiguration`
  et un shim dynamique global.
- **LibreOffice** (https://www.libreoffice.org/) : principalement sous
  Mozilla Public License 2.0 (certains composants sous LGPL). Le paquet
  `libreoffice-darling-app` redistribue l'application macOS x86-64 extraite
  du DMG officiel LibreOffice 26.2.3.2 en conservant ses fichiers
  `LICENSE`, `LICENSE.html` et `NOTICE` dans
  `/usr/share/doc/libreoffice-darling-app/`. Le code source est disponible
  sur https://git.libreoffice.org/core et les archives officielles sur
  https://download.libreoffice.org/.
- **VLC** (https://www.videolan.org/) : sous GNU GPL 2.0 ou ultérieure. Ce
  dépôt ne redistribue pas VLC ; il est utilisé pour les tests de
  compatibilité.
- **VirtualBox** (https://www.virtualbox.org/) : sous GNU GPL 2.0 (parties
  sous licence propriétaire Oracle). Ce dépôt ne redistribue pas VirtualBox ;
  il est utilisé pour les tests de compatibilité.
- **Cocotron / AppKit de Darling** : composants internes de Darling, sous
  leurs licences respectives (voir le dépôt Darling).

Les marques citées appartiennent à leurs propriétaires respectifs.
