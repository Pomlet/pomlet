"""Replaces identical copies of a file in a tree with relative links to one of them.

Usage: dedup-links.py DIR. The copy whose path sorts first stays; files smaller than a page stay as they are.
"""
import hashlib
import os
import sys

root = sys.argv[1]
groups = {}
for directory, _, files in os.walk(root):
    for name in files:
        path = os.path.join(directory, name)
        if not os.path.islink(path) and os.path.getsize(path) >= 4096:
            groups.setdefault(os.path.getsize(path), []).append(path)

for paths in groups.values():
    if len(paths) < 2:
        continue
    kept = {}
    for path in sorted(paths):
        with open(path, 'rb') as file:
            digest = hashlib.file_digest(file, 'sha256').digest()
        if digest not in kept:
            kept[digest] = path
            continue
        os.remove(path)
        os.symlink(os.path.relpath(kept[digest], os.path.dirname(path)), path)
