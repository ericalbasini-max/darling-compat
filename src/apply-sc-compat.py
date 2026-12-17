#!/usr/bin/env python3
"""Installe ou restaure le correctif SystemConfiguration dans un rootfs Darling.

Le wrapper SystemConfiguration.compat.dylib réexporte le framework d'origine et
ajoute quatre symboles réseau absents de Darling (nécessaires à VirtualBox et
à d'autres applications). Le framework d'origine est sauvegardé et une copie
avec un install_name distinct est utilisée pour le réexport.
"""
import argparse
import os
import shutil
import struct
import sys
from pathlib import Path

MARKER = b'DARLING_SC_COMPAT_WRAPPER_V1'
ORIG_ID = '/usr/lib/darling/SystemConfiguration.darling-orig'
FRAMEWORK_REL = 'System/Library/Frameworks/SystemConfiguration.framework/Versions/A/SystemConfiguration'
ORIG_REL = 'usr/lib/darling/SystemConfiguration.darling-orig'
BACKUP_REL = 'usr/lib/darling/SystemConfiguration.original'


def is_wrapper(path):
    try:
        return MARKER in path.read_bytes()
    except OSError:
        return False


def patch_install_name(src, dst, new_id):
    """Copie src vers dst en remplaçant LC_ID_DYLIB par new_id."""
    data = bytearray(Path(src).read_bytes())
    new_bytes = new_id.encode('utf-8') + b'\x00'
    magic = struct.unpack('>I', data[:4])[0]
    if magic == 0xcafebabe:
        nfat = struct.unpack('>I', data[4:8])[0]
        slices = []
        for i in range(nfat):
            _, _, offset, _, _ = struct.unpack('>IIIII', data[8 + i * 20:8 + (i + 1) * 20])
            slices.append(offset)
    elif magic == 0xcafebabf:
        nfat = struct.unpack('>I', data[4:8])[0]
        slices = []
        for i in range(nfat):
            _, _, offset, _, _ = struct.unpack('>IIQQ', data[8 + i * 32:8 + (i + 1) * 32])
            slices.append(offset)
    else:
        slices = [0]

    patched = 0
    for off in slices:
        m = struct.unpack('<I', data[off:off + 4])[0]
        if m == 0xfeedfacf:
            endian, is64 = '<', True
        elif m == 0xfeedface:
            endian, is64 = '<', False
        elif struct.unpack('>I', data[off:off + 4])[0] == 0xfeedfacf:
            endian, is64 = '>', True
        elif struct.unpack('>I', data[off:off + 4])[0] == 0xfeedface:
            endian, is64 = '>', False
        else:
            raise ValueError('format Mach-O non reconnu')
        hdr = 32 if is64 else 28
        ncmds = struct.unpack(endian + 'I', data[off + 16:off + 20])[0]
        pos = off + hdr
        for _ in range(ncmds):
            cmd, cmdsize = struct.unpack(endian + 'II', data[pos:pos + 8])
            if cmd == 0x0d:  # LC_ID_DYLIB
                name_off = struct.unpack(endian + 'I', data[pos + 8:pos + 12])[0]
                s = pos + name_off
                length = cmdsize - name_off
                if len(new_bytes) > length:
                    raise ValueError('nouveau nom trop long pour LC_ID_DYLIB')
                data[s:s + length] = new_bytes + b'\x00' * (length - len(new_bytes))
                patched += 1
            pos += cmdsize
    if patched == 0:
        raise ValueError('LC_ID_DYLIB introuvable')
    dst = Path(dst)
    tmp = dst.with_name(dst.name + '.tmp')
    tmp.write_bytes(data)
    os.chmod(tmp, 0o644)
    os.replace(tmp, dst)


def atomic_install(src, dst):
    tmp = dst.with_name(dst.name + '.tmp')
    shutil.copyfile(src, tmp)
    os.chmod(tmp, 0o644)
    os.replace(tmp, dst)


def ensure_backup(root):
    backup = root / BACKUP_REL
    framework = root / FRAMEWORK_REL
    backup.parent.mkdir(parents=True, exist_ok=True)
    if not backup.exists():
        if is_wrapper(framework):
            raise RuntimeError("le framework est déjà un wrapper mais la sauvegarde d'origine est absente")
        atomic_install(framework, backup)
    elif not is_wrapper(framework):
        # Refuse d'écraser un framework différent de la sauvegarde (par exemple
        # après une mise à jour de Darling) : restaurez la sauvegarde ou
        # supprimez-la pour réappliquer le correctif sur la nouvelle version.
        if backup.read_bytes() != framework.read_bytes():
            raise RuntimeError(
                "le framework SystemConfiguration a changé depuis la sauvegarde "
                f"({backup}) ; supprimez-la pour réappliquer le correctif sur la nouvelle version"
            )
    return backup


def ensure_orig(root):
    backup = ensure_backup(root)
    orig = root / ORIG_REL
    if orig.exists():
        try:
            if ORIG_ID.encode() in orig.read_bytes():
                return orig
        except OSError:
            pass
    patch_install_name(backup, orig, ORIG_ID)
    return orig


def install(root, wrapper):
    if not wrapper.is_file():
        raise RuntimeError(f'wrapper introuvable : {wrapper}')
    framework = root / FRAMEWORK_REL
    if not framework.is_file():
        raise RuntimeError(f'framework SystemConfiguration introuvable dans {root}')
    if is_wrapper(framework):
        # Déjà patché : on s'assure simplement que l'original et le wrapper sont à jour.
        ensure_orig(root)
        atomic_install(wrapper, framework)
        print('SystemConfiguration : correctif déjà installé (mis à jour)')
        return
    ensure_backup(root)
    ensure_orig(root)
    atomic_install(wrapper, framework)
    print('SystemConfiguration : correctif installé')


def restore(root):
    framework = root / FRAMEWORK_REL
    backup = root / BACKUP_REL
    if not is_wrapper(framework):
        print('SystemConfiguration : aucun correctif installé')
        return 0
    if not backup.is_file():
        print('SystemConfiguration : sauvegarde d\'origine introuvable, restauration impossible', file=sys.stderr)
        return 1
    atomic_install(backup, framework)
    print('SystemConfiguration : framework d\'origine restauré')
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--darling-root', default='/opt/darling/libexec/darling')
    parser.add_argument('--wrapper', default='/usr/lib/darling-compat/SystemConfiguration.compat.dylib')
    parser.add_argument('--restore', action='store_true')
    args = parser.parse_args()
    root = Path(args.darling_root)
    try:
        if args.restore:
            return restore(root)
        install(root, Path(args.wrapper))
        return 0
    except (OSError, ValueError, RuntimeError) as error:
        print(f'apply-sc-compat: {error}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    sys.exit(main())
