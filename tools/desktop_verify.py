"""Check a Mac or Windows release archive of The Three Lanterns.

Usage:
    python3 -I tools/desktop_verify.py mac ARCHIVE --template MACOS_ZIP
        --version X.Y.Z
    python3 -I tools/desktop_verify.py windows ARCHIVE --template WINDOWS_EXE
        --version X.Y.Z

ARCHIVE is a ZIP that tools/desktop-build.sh made. --template is the Godot
export template that the build used. The script compares the game icon with
the icon in the template, so a build that kept Godot's default icon fails.

The script reads the archive without unpacking it or running anything, and
prints one PASS or FAIL line for each check. It exits with status 1 if any
check fails. It needs only the Python standard library, so the macOS system
Python 3.9 can run it. It cannot check a code signature or start the game:
tools/desktop-build.sh does that with codesign and a headless launch.

Both archives must hold one folder, "The Three Lanterns", with the game and
"How to play.txt" and nothing else. The game data (the Godot PCK) must hold
the compiled project and no file from tests/.
"""

import argparse
import plistlib
import struct
import sys
import zipfile
from typing import Dict, List, Optional, Tuple

APP_NAME = "The Three Lanterns"
FOLDER = APP_NAME + "/"
README = FOLDER + "How to play.txt"
BUNDLE_ID = "com.threelanterns.game"
ENGINE_VERSION = (4, 7, 2)

Result = Tuple[bool, str, str]

# --- Godot PCK ----------------------------------------------------------------

PCK_MAGIC = b"GDPC"
# Bit 0 of the PCK flags marks an encrypted file directory.
PCK_DIR_ENCRYPTED = 1


class PckInfo:
    """The header and file list of a Godot PCK."""

    def __init__(self, format_version: int, engine: Tuple[int, int, int], paths: List[str]):
        self.format_version = format_version
        self.engine = engine
        self.paths = paths


def parse_pck(data: bytes) -> PckInfo:
    """Read the file directory of a Godot 4.7 PCK (format 3 or 4).

    `data` starts at the PCK magic. Raises ValueError if the data is not a
    PCK, if the directory is encrypted, or if the directory runs past the end.
    Paths are relative to res:// without the prefix, as Godot stores them.
    """
    if data[:4] != PCK_MAGIC:
        raise ValueError("no GDPC magic")
    fmt, major, minor, patch, flags, _file_base, dir_offset = struct.unpack_from("<IIIIIQQ", data, 4)
    if fmt < 3:
        raise ValueError(f"PCK format {fmt} is older than Godot 4.4")
    if flags & PCK_DIR_ENCRYPTED:
        raise ValueError("the PCK directory is encrypted")
    try:
        (count,) = struct.unpack_from("<I", data, dir_offset)
        pos = dir_offset + 4
        paths = []
        for _ in range(count):
            (length,) = struct.unpack_from("<I", data, pos)
            pos += 4
            raw = data[pos : pos + length]
            if len(raw) != length:
                raise ValueError("path runs past the end")
            paths.append(raw.rstrip(b"\0").decode("utf-8"))
            # offset (8), size (8), MD5 (16) and flags (4) follow each path.
            pos += length + 36
            if pos > len(data):
                raise ValueError("entry runs past the end")
    except struct.error as exc:
        raise ValueError(f"truncated directory: {exc}") from None
    return PckInfo(fmt, (major, minor, patch), paths)


def embedded_pck(exe: bytes) -> bytes:
    """Return the PCK that Godot appended to an executable.

    Godot ends such a file with the PCK size (8 bytes, little-endian) and the
    magic GDPC. The PCK itself ends just before those 12 bytes. Raises
    ValueError if the executable has no embedded PCK.
    """
    if len(exe) < 12 or exe[-4:] != PCK_MAGIC:
        raise ValueError("no embedded PCK trailer")
    (size,) = struct.unpack_from("<Q", exe, len(exe) - 12)
    start = len(exe) - 12 - size
    if start < 0 or exe[start : start + 4] != PCK_MAGIC:
        raise ValueError("embedded PCK size does not point at a PCK header")
    return exe[start : len(exe) - 12]


def check_pck(data: bytes, label: str) -> List[Result]:
    """Check that a PCK holds the compiled game for Godot 4.7.2 and no tests."""
    try:
        info = parse_pck(data)
    except ValueError as exc:
        return [(False, f"{label} game data", str(exc))]
    results = [
        (
            info.engine == ENGINE_VERSION,
            f"{label} engine version",
            ".".join(map(str, info.engine)),
        ),
        ("project.binary" in info.paths, f"{label} project settings", f"{len(info.paths)} files"),
        (
            any(p.endswith(".gdc") for p in info.paths),
            f"{label} compiled scripts",
            f"{sum(p.endswith('.gdc') for p in info.paths)} .gdc files",
        ),
    ]
    tests = [p for p in info.paths if p.startswith("tests/")]
    results.append((not tests, f"{label} excludes tests/", ", ".join(tests[:5]) or "none found"))
    return results


# --- ZIP layout -----------------------------------------------------------------


def check_layout(zf: zipfile.ZipFile, expected_files: List[str], allowed_prefix: str) -> List[Result]:
    """Check ZIP integrity and that it holds only the expected files.

    A path is allowed if it is in `expected_files`, or if it starts with
    `allowed_prefix` (the .app bundle). Folders are ignored.
    """
    results: List[Result] = []
    bad = zf.testzip()
    results.append((bad is None, "ZIP integrity", f"first bad member: {bad}" if bad else "all CRCs match"))
    names = [n for n in zf.namelist() if not n.endswith("/")]
    unsafe = [n for n in names if n.startswith("/") or ".." in n.split("/") or "\\" in n]
    results.append((not unsafe, "ZIP paths", ", ".join(unsafe[:3]) or "relative, no '..'"))
    junk = [n for n in names if "__MACOSX" in n or n.endswith(".DS_Store")]
    results.append((not junk, "no Finder metadata", ", ".join(junk[:3]) or "none"))
    missing = [n for n in expected_files if n not in names]
    results.append((not missing, "expected files", ", ".join(missing) or ", ".join(expected_files)))
    extra = [n for n in names if n not in expected_files and not (allowed_prefix and n.startswith(allowed_prefix))]
    results.append((not extra, "no extra files", ", ".join(extra[:5]) or "none"))
    return results


def check_readme(text: bytes, crlf: bool, version: str) -> List[Result]:
    """Check the player instructions: line endings and the version number."""
    if crlf:
        ok = b"\r\n" in text and b"\n" not in text.replace(b"\r\n", b"")
        endings = (ok, "instructions line endings", "CRLF for Notepad" if ok else "not all CRLF")
    else:
        ok = b"\r" not in text
        endings = (ok, "instructions line endings", "LF" if ok else "has CR")
    return [endings, (version.encode() in text, "instructions version", version)]


# --- Mach-O -------------------------------------------------------------------

FAT_MAGIC = 0xCAFEBABE
CPU_TYPES = {0x01000007: "x86_64", 0x0100000C: "arm64"}


def fat_architectures(head: bytes) -> List[str]:
    """Return the architectures of a universal (fat) Mach-O header.

    Returns an empty list if `head` is not a fat binary. Only the first few
    hundred bytes are needed.
    """
    if len(head) < 8 or struct.unpack_from(">I", head)[0] != FAT_MAGIC:
        return []
    (count,) = struct.unpack_from(">I", head, 4)
    archs = []
    for i in range(count):
        (cpu,) = struct.unpack_from(">I", head, 8 + 20 * i)
        archs.append(CPU_TYPES.get(cpu, hex(cpu)))
    return archs


def evaluate_mac(zf: zipfile.ZipFile, template_icon: bytes, version: str) -> List[Result]:
    """Run every check on the Mac archive."""
    app = f"{FOLDER}{APP_NAME}.app/Contents/"
    binary = f"{app}MacOS/{APP_NAME}"
    pck = f"{app}Resources/{APP_NAME}.pck"
    plist = f"{app}Info.plist"
    icon = f"{app}Resources/icon.icns"
    results = check_layout(zf, [README, binary, pck, plist, icon], FOLDER + APP_NAME + ".app/")
    names = set(zf.namelist())
    if binary in names:
        # The upper 16 bits of external_attr hold the Unix mode that unzip
        # and Finder restore. Without the execute bit macOS cannot launch it.
        mode = zf.getinfo(binary).external_attr >> 16
        results.append((bool(mode & 0o111), "Mac binary is executable", oct(mode & 0o777)))
        with zf.open(binary) as f:
            archs = fat_architectures(f.read(512))
        results.append(
            (set(archs) == {"arm64", "x86_64"}, "Mac binary architectures", ", ".join(archs) or "not universal")
        )
    if plist in names:
        info = plistlib.loads(zf.read(plist))
        results.append((info.get("CFBundleIdentifier") == BUNDLE_ID, "bundle identifier", str(info.get("CFBundleIdentifier"))))
        results.append((info.get("CFBundleExecutable") == APP_NAME, "bundle executable", str(info.get("CFBundleExecutable"))))
        results.append(
            (info.get("CFBundleShortVersionString") == version, "bundle version", str(info.get("CFBundleShortVersionString")))
        )
    if icon in names:
        results.append((zf.read(icon) != template_icon, "game icon", "differs from the Godot template icon"))
    if pck in names:
        results.extend(check_pck(zf.read(pck), "Mac"))
    if README in names:
        results.extend(check_readme(zf.read(README), crlf=False, version=version))
    return results


# --- Windows PE -------------------------------------------------------------------

RT_ICON = 3
RT_GROUP_ICON = 14
RT_VERSION = 16
IMAGE_FILE_MACHINE_AMD64 = 0x8664
PE32_PLUS = 0x20B
SUBSYSTEM_WINDOWS_GUI = 2


class PeInfo:
    """The header fields and resources of a PE file that the checks need."""

    def __init__(self, machine: int, magic: int, subsystem: int, resources: Dict[int, List[bytes]]):
        self.machine = machine
        self.magic = magic
        self.subsystem = subsystem
        self.resources = resources


def parse_pe(data: bytes) -> PeInfo:
    """Read the machine, subsystem and resources of a PE file.

    `resources` maps each numeric resource type to the data of every
    resource of that type, in directory order. Raises ValueError if the file
    is not a PE file.
    """
    if data[:2] != b"MZ":
        raise ValueError("no MZ header")
    (pe,) = struct.unpack_from("<I", data, 0x3C)
    if data[pe : pe + 4] != b"PE\0\0":
        raise ValueError("no PE signature")
    machine, sections = struct.unpack_from("<HH", data, pe + 4)
    (opt_size,) = struct.unpack_from("<H", data, pe + 20)
    opt = pe + 24
    (magic,) = struct.unpack_from("<H", data, opt)
    (subsystem,) = struct.unpack_from("<H", data, opt + 68)
    table = []
    for i in range(sections):
        name, _vsize, va, raw_size, raw_ptr = struct.unpack_from("<8sIIII", data, opt + opt_size + 40 * i)
        table.append((name.rstrip(b"\0"), va, raw_size, raw_ptr))
    resources: Dict[int, List[bytes]] = {}
    rsrc = [s for s in table if s[0] == b".rsrc"]
    if rsrc:
        _, va, raw_size, raw_ptr = rsrc[0]

        def rva_to_offset(rva: int) -> int:
            return rva - va + raw_ptr

        def entries(offset: int) -> List[Tuple[int, int]]:
            named, ids = struct.unpack_from("<HH", data, raw_ptr + offset + 12)
            out = []
            for k in range(named + ids):
                ident, target = struct.unpack_from("<II", data, raw_ptr + offset + 16 + 8 * k)
                out.append((ident, target))
            return out

        def leaves(target: int) -> List[bytes]:
            # The high bit marks a subdirectory. A leaf points at a data
            # entry whose first field is an RVA, not a section offset.
            if target & 0x80000000:
                found = []
                for _, sub in entries(target & 0x7FFFFFFF):
                    found.extend(leaves(sub))
                return found
            data_rva, size = struct.unpack_from("<II", data, raw_ptr + target)
            start = rva_to_offset(data_rva)
            return [data[start : start + size]]

        for ident, target in entries(0):
            if not ident & 0x80000000:
                resources[ident] = leaves(target)
    return PeInfo(machine, magic, subsystem, resources)


def evaluate_windows(zf: zipfile.ZipFile, template_exe: bytes, version: str) -> List[Result]:
    """Run every check on the Windows archive."""
    exe_name = f"{FOLDER}{APP_NAME}.exe"
    results = check_layout(zf, [README, exe_name], "")
    if exe_name not in zf.namelist():
        return results
    exe = zf.read(exe_name)
    try:
        pe = parse_pe(exe)
        template = parse_pe(template_exe)
    except (ValueError, struct.error) as exc:
        return results + [(False, "Windows PE header", str(exc))]
    results.append((pe.machine == IMAGE_FILE_MACHINE_AMD64, "Windows machine type", hex(pe.machine)))
    results.append((pe.magic == PE32_PLUS, "Windows 64-bit image", hex(pe.magic)))
    results.append((pe.subsystem == SUBSYSTEM_WINDOWS_GUI, "Windows GUI subsystem", str(pe.subsystem)))
    icons = pe.resources.get(RT_ICON, [])
    has_group = bool(pe.resources.get(RT_GROUP_ICON))
    results.append(
        (
            bool(icons) and has_group and icons != template.resources.get(RT_ICON, []),
            "game icon",
            f"{len(icons)} icon images, differ from the Godot template icon",
        )
    )
    version_data = b"".join(pe.resources.get(RT_VERSION, []))
    for text in (APP_NAME, version + ".0"):
        results.append((text.encode("utf-16-le") in version_data, "Windows version resource", text))
    try:
        results.extend(check_pck(embedded_pck(exe), "Windows"))
    except ValueError as exc:
        results.append((False, "Windows embedded game data", str(exc)))
    if README in zf.namelist():
        results.extend(check_readme(zf.read(README), crlf=True, version=version))
    return results


# --- Command line -------------------------------------------------------------------


def template_mac_icon(template_zip: str) -> bytes:
    """Return icon.icns from the Godot macOS template archive."""
    with zipfile.ZipFile(template_zip) as tz:
        return tz.read("macos_template.app/Contents/Resources/icon.icns")


def main(argv: Optional[List[str]] = None) -> int:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("platform", choices=["mac", "windows"])
    p.add_argument("archive")
    p.add_argument("--template", required=True, help="the Godot export template the build used")
    p.add_argument("--version", required=True, help="the expected game version, X.Y.Z")
    args = p.parse_args(argv)

    with zipfile.ZipFile(args.archive) as zf:
        if args.platform == "mac":
            results = evaluate_mac(zf, template_mac_icon(args.template), args.version)
        else:
            with open(args.template, "rb") as f:
                results = evaluate_windows(zf, f.read(), args.version)
    for ok, name, detail in results:
        print(f"{'PASS' if ok else 'FAIL'}  {name}: {detail}")
    failed = [name for ok, name, _ in results if not ok]
    if failed:
        print(f"{len(failed)} of {len(results)} checks failed.")
        return 1
    print(f"All {len(results)} checks passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
