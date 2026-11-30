"""Joins Darling's components into one install prefix in the Nix store.

Usage: join-root.py OUT HOST ROOT...

HOST is copied (its programs find Darling's root next to their own resolved path). Each ROOT holds files of
Darling's system root (libexec/darling); the first ROOT that has a path wins. Files become links to their
component; a component's own symlinks are recreated by value, so relative ones such as var -> private/var
resolve inside the joined root, where the user's prefix overlays it, not inside a read-only component.
Guests resolve absolute links inside their root, so the root's /nix leads to the host's through
/Volumes/SystemRoot.
"""
import os
import shutil
import sys

out, host, roots = sys.argv[1], sys.argv[2], sys.argv[3:]
shutil.copytree(host, out, symlinks=True)
for directory, _, _ in os.walk(out):
    os.chmod(directory, 0o755)
libexec = os.path.join(out, 'libexec/darling')
os.makedirs(libexec, exist_ok=True)

for root in roots:
    for directory, subdirectories, files in os.walk(root):
        relative = os.path.relpath(directory, root)
        target = os.path.normpath(os.path.join(libexec, relative))
        if os.path.islink(target) or not os.path.isdir(target):
            if os.path.lexists(target):
                subdirectories.clear()
                continue
            os.mkdir(target)

        for name in files + [name for name in subdirectories if os.path.islink(os.path.join(directory, name))]:
            source = os.path.join(directory, name)
            destination = os.path.join(target, name)
            if os.path.lexists(destination):
                continue
            os.symlink(os.readlink(source) if os.path.islink(source) else source, destination)

top = os.environ['NIX_STORE'].strip('/').split('/')[0]
if not os.path.lexists(os.path.join(libexec, top)):
    os.symlink('/Volumes/SystemRoot/' + top, os.path.join(libexec, top))
