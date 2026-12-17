#!/usr/bin/env python3
# Réapplique le correctif d'horloge sur darlingserver.
#
# Bug : dans le Darling nightly 20261216, clock_init ne remplit pas
# ticks_per_sec/clock_calend, ce qui provoque un SIGFPE (division par zéro)
# au démarrage des processus Darling.
#
# Correctif : redirige clock_init vers un cavity qui initialise ces variables
# puis saute vers clock_oldinit.
#
# Le script vérifie la signature du binaire avant de patcher et écrit le
# résultat de façon atomique (fichier temporaire + os.replace).
import os
import shutil
import stat
import struct
import sys

DEFAULT = "/opt/darling/bin/darlingserver"
CAVE = 0x4f9200
CLOCK_INIT = 0x1a3ea0
CLOCK_OLDINIT = 0x1aad40
CLOCK_CALEND = 0x6f6f28
TICKS_PER_SEC = 0x6f6f20


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else DEFAULT
    if not os.path.isfile(path):
        sys.exit(f"Fichier introuvable : {path}")
    here = os.path.dirname(os.path.abspath(__file__))
    shellcode = open(os.path.join(here, "shellcode_fixed.bin"), "rb").read()
    data = bytearray(open(path, "rb").read())

    if len(data) < CAVE + len(shellcode):
        sys.exit("darlingserver trop petit ou mauvaise version")

    # Cas idempotent : le correctif est déjà en place.
    if data[CAVE:CAVE + len(shellcode)] == shellcode and data[CLOCK_INIT] == 0xe9:
        rel = struct.unpack_from("<i", data, CLOCK_INIT + 1)[0]
        if CLOCK_INIT + 5 + rel == CAVE:
            print("Correctif d'horloge déjà appliqué.")
            return

    # Vérifie que l'on cible bien le binaire attendu avant de patcher.
    if data[CLOCK_INIT] != 0xe9:
        sys.exit("Opcode inattendu à clock_init : version de darlingserver incompatible")
    rel = struct.unpack_from("<i", data, CLOCK_INIT + 1)[0]
    if CLOCK_INIT + 5 + rel != CLOCK_OLDINIT:
        sys.exit("Cible de clock_init inattendue : version de darlingserver incompatible")
    if any(data[CAVE:CAVE + len(shellcode)]):
        sys.exit("La zone libre du cavity n'est pas vide : version de darlingserver incompatible")
    for off in (CLOCK_CALEND, TICKS_PER_SEC):
        if off + 8 > len(data):
            sys.exit("Offset de variable hors du binaire")

    backup = path + ".orig"
    if not os.path.exists(backup):
        shutil.copy2(path, backup)
        print("Sauvegarde créée :", backup)

    # Redirection de clock_init vers le shellcode du cavity.
    struct.pack_into("<i", data, CLOCK_INIT + 1, CAVE - (CLOCK_INIT + 5))
    data[CAVE:CAVE + len(shellcode)] = shellcode

    # Écriture atomique pour ne pas corrompre un binaire en cours d'exécution.
    st = os.stat(path)
    tmp = f"{path}.tmp-{os.getpid()}"
    try:
        with open(tmp, "wb") as f:
            f.write(data)
        os.chmod(tmp, stat.S_IMODE(st.st_mode))
        try:
            os.chown(tmp, st.st_uid, st.st_gid)
        except PermissionError:
            pass
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)

    print("Correctif d'horloge appliqué à", path)
    print("Redémarrez le serveur Darling (`darling shutdown`) pour l'utiliser.")


if __name__ == "__main__":
    main()
