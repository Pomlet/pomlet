#!/usr/bin/env python3
"""Verify export removal preserves other symbols and fat Mach-O slices."""
import runpy
import struct
import subprocess
import tempfile
import unittest
from pathlib import Path

TOOL = Path(__file__).resolve().parents[2] / 'tools/remove-stub-exports'
API = runpy.run_path(str(TOOL))


def library(trie):
    header = struct.pack('<8I', 0xFEEDFACF, 0x1000007, 3, 6, 1, 48, 0, 0)
    command = struct.pack('<12I', 0x80000022, 48, 0, 0, 0, 0, 0, 0, 0, 0, 80, len(trie))
    return header + command + trie


def exports(data, start=80):
    result = {}

    def visit(offset, name):
        size, terminal = API['uleb'](data, start + offset)
        children = terminal + size
        if size:
            flags, address = API['uleb'](data, terminal)
            result[name] = API['uleb'](data, address)[0]
        cursor = children + 1
        for _ in range(data[children]):
            end = data.index(0, cursor)
            edge = bytes(data[cursor:end]).decode()
            child, cursor = API['uleb'](data, end + 1)
            visit(child, name + edge)

    visit(0, '')
    return result


class ExportRemoval(unittest.TestCase):
    def test_parent_terminal_preserves_children_and_allocation(self):
        trie = b'\0\2a\0\x08b\0\x16' + b'\5\0\x80\x80\x80\1\1x\0\x12' + b'\2\0\3\0' + b'\2\0\4\0'
        original = library(trie)
        data = bytearray(original)
        self.assertEqual(exports(data), {'a': 2097152, 'ax': 3, 'b': 4})
        self.assertEqual(API['remove_exports'](data, 0, {'a'}), {'a'})
        self.assertEqual(exports(data), {'ax': 3, 'b': 4})
        self.assertEqual(len(data), len(original))
        self.assertEqual(data[:80], original[:80])

    def test_shared_terminal_rejected_without_mutation(self):
        data = bytearray(library(b'\0\2a\0\x08b\0\x08\2\0\4\0'))
        original = bytes(data)
        with self.assertRaisesRegex(ValueError, 'shares a node'):
            API['remove_exports'](data, 0, {'a'})
        self.assertEqual(bytes(data), original)

    def test_cli_removes_both_fat_slices(self):
        slice_data = library(b'\0\1a\0\5\2\0\4\0')
        first, second = 48, 48 + len(slice_data)
        fat = struct.pack('>II', 0xCAFEBABE, 2)
        fat += struct.pack('>5I', 0x1000007, 3, first, len(slice_data), 0)
        fat += struct.pack('>5I', 0x100000C, 0, second, len(slice_data), 0)
        fat += slice_data * 2
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'stub.dylib'
            path.write_bytes(fat)
            subprocess.run(['python3', str(TOOL), str(path), 'a'], check=True, capture_output=True)
            changed = path.read_bytes()
        self.assertEqual(len(changed), len(fat))
        self.assertEqual(exports(changed, first + 80), {})
        self.assertEqual(exports(changed, second + 80), {})


if __name__ == '__main__':
    unittest.main()
