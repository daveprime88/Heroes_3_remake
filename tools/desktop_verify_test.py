"""Unit tests for tools/desktop_verify.py.

Run with the macOS system Python, from any folder:
    /usr/bin/python3 -I tools/desktop_verify_test.py

The tests build small synthetic files in memory: a Godot PCK in the layout
that Godot 4.7.2 writes, a PE file with a resource section, a universal
Mach-O header, and the two release ZIPs. They need no Godot, no export
template and no real archive.
"""

import io
import os
import plistlib
import struct
import sys
import unittest
import zipfile
from typing import Dict, List, Optional

# -I leaves the script folder off sys.path, so add it to import the module.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import desktop_verify as dv  # noqa: E402

GAME_FILES = ["project.binary", "ui/main.gdc", "ui/main.gd.remap", ".godot/uid_cache.bin"]


def make_pck(paths: List[str], engine=(4, 7, 2), fmt: int = 4, flags: int = 2) -> bytes:
    """Build a PCK with empty files, laid out as Godot 4.7.2 writes it."""
    header_size = 0x70
    directory = struct.pack("<I", len(paths))
    for path in paths:
        raw = path.encode()
        raw += b"\0" * (-len(raw) % 4)
        directory += struct.pack("<I", len(raw)) + raw + struct.pack("<QQ", 0, 0) + b"\0" * 16 + struct.pack("<I", 0)
    head = b"GDPC" + struct.pack("<IIIIIQQ", fmt, *engine, flags, header_size, header_size)
    return head + b"\0" * (header_size - len(head)) + directory


def embed(exe: bytes, pck: bytes) -> bytes:
    """Append a PCK to an executable the way Godot embeds it."""
    return exe + pck + struct.pack("<Q", len(pck)) + b"GDPC"


def make_pe(resources: Dict[int, List[bytes]], machine: int = 0x8664, subsystem: int = 2) -> bytes:
    """Build a minimal PE32+ file with one .rsrc section.

    The resource tree has two directory levels (type, then numeric ID) and a
    data entry for each resource.
    """
    pe_offset = 0x40
    opt_size = 240
    section_table = pe_offset + 24 + opt_size
    raw_ptr = 0x200
    va = 0x1000

    # Lay out the tree: root, one directory per type, then data entries, then data.
    types = sorted(resources)
    root_size = 16 + 8 * len(types)
    type_dirs = []
    offset = root_size
    for t in types:
        type_dirs.append(offset)
        offset += 16 + 8 * len(resources[t])
    entries_start = offset
    count = sum(len(v) for v in resources.values())
    data_start = entries_start + 16 * count
    rsrc = bytearray(data_start)
    struct.pack_into("<HH", rsrc, 12, 0, len(types))
    data_blob = b""
    entry_index = 0
    for i, t in enumerate(types):
        struct.pack_into("<II", rsrc, 16 + 8 * i, t, 0x80000000 | type_dirs[i])
        struct.pack_into("<HH", rsrc, type_dirs[i] + 12, 0, len(resources[t]))
        for k, blob in enumerate(resources[t]):
            entry = entries_start + 16 * entry_index
            struct.pack_into("<II", rsrc, type_dirs[i] + 16 + 8 * k, k + 1, entry)
            struct.pack_into("<II", rsrc, entry, va + data_start + len(data_blob), len(blob))
            data_blob += blob
            entry_index += 1
    rsrc += data_blob

    head = bytearray(raw_ptr)
    head[0:2] = b"MZ"
    struct.pack_into("<I", head, 0x3C, pe_offset)
    head[pe_offset : pe_offset + 4] = b"PE\0\0"
    struct.pack_into("<HH", head, pe_offset + 4, machine, 1)
    struct.pack_into("<H", head, pe_offset + 20, opt_size)
    struct.pack_into("<H", head, pe_offset + 24, 0x20B)
    struct.pack_into("<H", head, pe_offset + 24 + 68, subsystem)
    struct.pack_into("<8sIIII", head, section_table, b".rsrc", len(rsrc), va, len(rsrc), raw_ptr)
    return bytes(head) + bytes(rsrc)


def version_resource(text: List[str]) -> bytes:
    """Stand-in for VS_VERSIONINFO: the checks only search its UTF-16 text."""
    return b"\0\0".join(t.encode("utf-16-le") for t in text)


TEMPLATE_ICON = b"godot-icon"
GAME_ICON = b"lantern-icon"
TEMPLATE_EXE = make_pe({3: [TEMPLATE_ICON], 14: [b"group"], 16: [version_resource(["Godot Engine"])]})


def fat_header(cpus: List[int]) -> bytes:
    head = struct.pack(">II", 0xCAFEBABE, len(cpus))
    for cpu in cpus:
        head += struct.pack(">IIIII", cpu, 0, 0, 0, 0)
    return head


def add(zf: zipfile.ZipFile, name: str, data: bytes, mode: int = 0o644) -> None:
    info = zipfile.ZipInfo(name)
    info.external_attr = mode << 16
    zf.writestr(info, data)


def windows_zip(
    exe: Optional[bytes] = None, readme: bytes = b"Version 0.1.0\r\nPlay\r\n", extra: Optional[str] = None
) -> zipfile.ZipFile:
    if exe is None:
        exe = embed(
            make_pe({3: [GAME_ICON], 14: [b"group"], 16: [version_resource(["The Three Lanterns", "0.1.0.0"])]}),
            make_pck(GAME_FILES),
        )
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as zf:
        add(zf, "The Three Lanterns/The Three Lanterns.exe", exe)
        add(zf, "The Three Lanterns/How to play.txt", readme)
        if extra:
            add(zf, extra, b"x")
    return zipfile.ZipFile(io.BytesIO(buf.getvalue()))


def mac_zip(
    binary_mode: int = 0o755,
    cpus: Optional[List[int]] = None,
    pck: Optional[bytes] = None,
    icon: bytes = GAME_ICON,
    extra: Optional[str] = None,
) -> zipfile.ZipFile:
    app = "The Three Lanterns/The Three Lanterns.app/Contents/"
    plist = plistlib.dumps(
        {
            "CFBundleIdentifier": "com.threelanterns.game",
            "CFBundleExecutable": "The Three Lanterns",
            "CFBundleShortVersionString": "0.1.0",
        }
    )
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as zf:
        add(zf, app + "MacOS/The Three Lanterns", fat_header(cpus or [0x01000007, 0x0100000C]), binary_mode)
        add(zf, app + "Resources/The Three Lanterns.pck", pck if pck is not None else make_pck(GAME_FILES))
        add(zf, app + "Resources/icon.icns", icon)
        add(zf, app + "Info.plist", plist)
        add(zf, app + "_CodeSignature/CodeResources", b"<plist/>")
        add(zf, "The Three Lanterns/How to play.txt", b"Version 0.1.0\nPlay\n")
        if extra:
            add(zf, extra, b"x")
    return zipfile.ZipFile(io.BytesIO(buf.getvalue()))


def failed(results) -> List[str]:
    return [name for ok, name, _ in results if not ok]


class PckTest(unittest.TestCase):
    def test_reads_engine_version_and_paths(self):
        info = dv.parse_pck(make_pck(["project.binary", "a/b.gdc"]))
        self.assertEqual(info.engine, (4, 7, 2))
        self.assertEqual(info.paths, ["project.binary", "a/b.gdc"])

    def test_rejects_data_without_magic_or_with_encrypted_directory(self):
        with self.assertRaisesRegex(ValueError, "magic"):
            dv.parse_pck(b"MZ" + bytes(200))
        with self.assertRaisesRegex(ValueError, "encrypted"):
            dv.parse_pck(make_pck(["project.binary"], flags=3))

    def test_rejects_truncated_directory(self):
        with self.assertRaises(ValueError):
            dv.parse_pck(make_pck(["project.binary", "ui/main.gdc"])[:-10])

    def test_embedded_pck_round_trip_and_missing_trailer(self):
        pck = make_pck(GAME_FILES)
        self.assertEqual(dv.embedded_pck(embed(b"MZ" + bytes(100), pck)), pck)
        with self.assertRaisesRegex(ValueError, "trailer"):
            dv.embedded_pck(b"MZ" + bytes(100))

    def test_check_pck_fails_on_test_scripts_and_other_engine(self):
        self.assertEqual(failed(dv.check_pck(make_pck(GAME_FILES), "Mac")), [])
        self.assertEqual(
            failed(dv.check_pck(make_pck(GAME_FILES + ["tests/run_tests.gdc"]), "Mac")), ["Mac excludes tests/"]
        )
        self.assertEqual(failed(dv.check_pck(make_pck(GAME_FILES, engine=(4, 6, 1)), "Mac")), ["Mac engine version"])


class BinaryFormatTest(unittest.TestCase):
    def test_fat_architectures(self):
        self.assertEqual(dv.fat_architectures(fat_header([0x01000007, 0x0100000C])), ["x86_64", "arm64"])
        self.assertEqual(dv.fat_architectures(b"\xcf\xfa\xed\xfe" + bytes(60)), [])

    def test_parse_pe_reads_header_and_resources(self):
        pe = dv.parse_pe(make_pe({3: [b"a", b"bb"], 16: [b"v"]}, subsystem=3))
        self.assertEqual(pe.machine, 0x8664)
        self.assertEqual(pe.subsystem, 3)
        self.assertEqual(pe.resources, {3: [b"a", b"bb"], 16: [b"v"]})


class WindowsArchiveTest(unittest.TestCase):
    def test_release_archive_passes_every_check(self):
        self.assertEqual(failed(dv.evaluate_windows(windows_zip(), TEMPLATE_EXE, "0.1.0")), [])

    def test_default_icon_and_wrong_version_fail(self):
        exe = embed(
            make_pe({3: [TEMPLATE_ICON], 14: [b"group"], 16: [version_resource(["The Three Lanterns", "0.2.0.0"])]}),
            make_pck(GAME_FILES),
        )
        self.assertEqual(
            failed(dv.evaluate_windows(windows_zip(exe), TEMPLATE_EXE, "0.1.0")),
            ["game icon", "Windows version resource"],
        )

    def test_console_build_and_missing_game_data_fail(self):
        exe = make_pe({3: [GAME_ICON], 14: [b"g"], 16: [version_resource(["The Three Lanterns", "0.1.0.0"])]}, subsystem=3)
        self.assertEqual(
            failed(dv.evaluate_windows(windows_zip(exe), TEMPLATE_EXE, "0.1.0")),
            ["Windows GUI subsystem", "Windows embedded game data"],
        )

    def test_extra_file_and_lf_instructions_fail(self):
        zf = windows_zip(readme=b"Version 0.1.0\nPlay\n", extra="The Three Lanterns/debug.log")
        self.assertEqual(
            failed(dv.evaluate_windows(zf, TEMPLATE_EXE, "0.1.0")), ["no extra files", "instructions line endings"]
        )


class MacArchiveTest(unittest.TestCase):
    def test_release_archive_passes_every_check(self):
        self.assertEqual(failed(dv.evaluate_mac(mac_zip(), TEMPLATE_ICON, "0.1.0")), [])

    def test_non_executable_arm64_only_binary_fails(self):
        self.assertEqual(
            failed(dv.evaluate_mac(mac_zip(binary_mode=0o644, cpus=[0x0100000C]), TEMPLATE_ICON, "0.1.0")),
            ["Mac binary is executable", "Mac binary architectures"],
        )

    def test_template_icon_tests_in_pck_and_finder_metadata_fail(self):
        zf = mac_zip(
            icon=TEMPLATE_ICON,
            pck=make_pck(GAME_FILES + ["tests/bot.gdc"]),
            extra="__MACOSX/The Three Lanterns/._How to play.txt",
        )
        self.assertEqual(
            failed(dv.evaluate_mac(zf, TEMPLATE_ICON, "0.1.0")),
            ["no Finder metadata", "no extra files", "game icon", "Mac excludes tests/"],
        )

    def test_unsafe_path_fails(self):
        zf = mac_zip(extra="The Three Lanterns/../../evil")
        self.assertIn("ZIP paths", failed(dv.evaluate_mac(zf, TEMPLATE_ICON, "0.1.0")))


if __name__ == "__main__":
    unittest.main()
