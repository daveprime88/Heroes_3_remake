"""Check that a signed APK of The Three Lanterns is fit to sideload.

Usage:
    python3 -I tools/android_verify.py APK --build-tools DIR
        [--package NAME] [--version-code N]
        [--cert-sha256-file FILE] [--allow-permission NAME ...]

The script reads the APK with the Android SDK build-tools (apksigner,
zipalign and aapt2) and prints one PASS or FAIL line for each check. It exits
with status 1 if any check fails. It needs only the Python standard library,
so the macOS system Python 3.9 can run it.

The checks cover the needs of the target phones (Pixel 6a and Galaxy A55 5G):
one release signer that matches the pinned certificate, APK Signature Scheme
v2 or v3, 16 KB alignment of native libraries, arm64-v8a code only, a
minimum SDK that both phones meet, the expected target SDK, no unexpected
permissions, no debuggable flag, a launcher entry and a landscape activity.
"""

import argparse
import os
import re
import subprocess
import sys
import zipfile
from typing import Dict, List, Optional

ANDROID_NS = "http://schemas.android.com/apk/res/android:"

# android:screenOrientation values that keep the game in landscape:
# 0 landscape, 6 sensorLandscape, 11 userLandscape. Godot 4.7 writes 11 for
# the project setting "Sensor Landscape".
LANDSCAPE_ORIENTATIONS = {"0": "landscape", "6": "sensorLandscape", "11": "userLandscape"}

# The Pixel 6a launched with Android 12L (API 32) and the Galaxy A55 5G with
# Android 14 (API 34). An APK with a higher minimum SDK may not install.
DEFAULT_MAX_MIN_SDK = 32
DEFAULT_TARGET_SDK = 36
EXPECTED_ABIS = {"arm64-v8a"}


class Element:
    """One element of the manifest tree that `aapt2 dump xmltree` prints."""

    def __init__(self, name: str, depth: int):
        self.name = name
        self.depth = depth
        self.attrs: Dict[str, str] = {}
        self.children: List["Element"] = []

    def iter(self, name: str):
        """Yield this element and each descendant with the given tag name."""
        if self.name == name:
            yield self
        for child in self.children:
            yield from child.iter(name)

    def android(self, attr: str) -> Optional[str]:
        """Return the value of the android: attribute `attr`, or None."""
        return self.attrs.get(ANDROID_NS + attr)


_ELEMENT = re.compile(r"^(\s*)E: (\S+)")
_ATTR = re.compile(r'^(\s*)A: ([^=(]+)(?:\(0x[0-9a-f]+\))?=(?:"((?:[^"\\]|\\.)*)"|(\S+))')


def parse_xmltree(text: str) -> Element:
    """Parse the output of `aapt2 dump xmltree` into a tree of Elements.

    aapt2 shows nesting only by indentation, so each element attaches to the
    nearest open element with a smaller indent. Quoted values lose their
    quotes. Other values, such as 11, true or @0x7f0b0008, stay as printed.
    """
    root = Element("#root", -1)
    stack = [root]
    for line in text.splitlines():
        m = _ELEMENT.match(line)
        if m:
            depth = len(m.group(1))
            while stack[-1].depth >= depth:
                stack.pop()
            el = Element(m.group(2), depth)
            stack[-1].children.append(el)
            stack.append(el)
            continue
        m = _ATTR.match(line)
        if m and len(stack) > 1:
            value = m.group(3) if m.group(3) is not None else m.group(4)
            stack[-1].attrs[m.group(2)] = value
    return root


class ManifestFacts:
    """The manifest values that the release checks use."""

    def __init__(self, root: Element):
        manifest = next(root.iter("manifest"))
        self.package = manifest.attrs.get("package")
        self.version_code = manifest.android("versionCode")
        uses_sdk = next(manifest.iter("uses-sdk"), None)
        self.min_sdk = uses_sdk.android("minSdkVersion") if uses_sdk else None
        self.target_sdk = uses_sdk.android("targetSdkVersion") if uses_sdk else None
        self.permissions = sorted(
            p.android("name") or "" for p in manifest.iter("uses-permission")
        )
        app = next(manifest.iter("application"))
        self.debuggable = app.android("debuggable") == "true"
        activities = {a.android("name"): a for a in app.iter("activity")}
        self.launchers = []
        for kind in ("activity", "activity-alias"):
            for el in app.iter(kind):
                if _is_launcher(el):
                    target = el.android("targetActivity") or el.android("name")
                    self.launchers.append((el.android("name"), activities.get(target)))


def _is_launcher(el: Element) -> bool:
    """Return True if `el` has an intent filter for MAIN and LAUNCHER."""
    for f in el.iter("intent-filter"):
        actions = {a.android("name") for a in f.iter("action")}
        categories = {c.android("name") for c in f.iter("category")}
        if "android.intent.action.MAIN" in actions and "android.intent.category.LAUNCHER" in categories:
            return True
    return False


class SignatureFacts:
    """The values that `apksigner verify --verbose --print-certs` reports."""

    def __init__(self, text: str, returncode: int):
        self.verifies = returncode == 0 and re.search(r"^Verifies$", text, re.M) is not None
        self.schemes = {
            m.group(1): m.group(2) == "true"
            for m in re.finditer(r"^Verified using (v[\d.]+) scheme .*: (true|false)$", text, re.M)
        }
        signers = re.search(r"^Number of signers: (\d+)$", text, re.M)
        self.signer_count = int(signers.group(1)) if signers else 0
        self.cert_sha256 = re.findall(r"^Signer #\d+ certificate SHA-256 digest: ([0-9a-f]+)$", text, re.M)


def read_pinned_cert(path: str) -> str:
    """Return the first non-comment line of the pinned certificate file."""
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line and not line.startswith("#"):
                return line.lower()
    raise ValueError(f"No certificate digest in {path}")


def native_abis(apk: str) -> Dict[str, List[str]]:
    """Map each ABI folder under lib/ in the APK to its .so file names."""
    abis: Dict[str, List[str]] = {}
    with zipfile.ZipFile(apk) as z:
        for name in z.namelist():
            parts = name.split("/")
            if len(parts) == 3 and parts[0] == "lib" and parts[2]:
                abis.setdefault(parts[1], []).append(parts[2])
    return abis


def evaluate(
    manifest: ManifestFacts,
    signature: SignatureFacts,
    abis: Dict[str, List[str]],
    aligned: bool,
    *,
    package: Optional[str],
    version_code: Optional[str],
    pinned_cert: Optional[str],
    allowed_permissions: List[str],
    max_min_sdk: int = DEFAULT_MAX_MIN_SDK,
    target_sdk: int = DEFAULT_TARGET_SDK,
) -> List[tuple]:
    """Return (passed, check name, detail) for every release check."""
    results = []

    def check(ok: bool, name: str, detail: str) -> None:
        results.append((bool(ok), name, detail))

    check(signature.verifies, "signature verifies", "apksigner verify")
    check(
        signature.schemes.get("v2") or signature.schemes.get("v3"),
        "signature scheme v2 or v3",
        ", ".join(f"{k}={v}" for k, v in sorted(signature.schemes.items())),
    )
    check(signature.signer_count == 1, "one signer", f"{signature.signer_count} signers")
    if pinned_cert:
        check(
            signature.cert_sha256 == [pinned_cert],
            "release certificate",
            f"got {signature.cert_sha256}, pinned {pinned_cert}",
        )
    check(aligned, "16 KB zip alignment", "zipalign -c -P 16 4")
    check(
        set(abis) == EXPECTED_ABIS and "libgodot_android.so" in abis.get("arm64-v8a", []),
        "arm64-v8a native code only",
        f"lib/ folders: {sorted(abis)}",
    )
    if package:
        check(manifest.package == package, "package name", f"{manifest.package}")
    if version_code:
        check(manifest.version_code == str(version_code), "version code", f"{manifest.version_code}")
    check(
        manifest.min_sdk is not None and int(manifest.min_sdk) <= max_min_sdk,
        "minimum SDK fits both phones",
        f"minSdkVersion {manifest.min_sdk}, limit {max_min_sdk}",
    )
    check(
        manifest.target_sdk == str(target_sdk),
        "target SDK",
        f"targetSdkVersion {manifest.target_sdk}, expected {target_sdk}",
    )
    unexpected = [p for p in manifest.permissions if p not in allowed_permissions]
    check(not unexpected, "no unexpected permissions", f"requested {manifest.permissions or 'none'}")
    check(not manifest.debuggable, "not debuggable", f"debuggable={manifest.debuggable}")
    check(len(manifest.launchers) == 1, "one launcher entry", f"{[n for n, _ in manifest.launchers]}")
    for name, activity in manifest.launchers:
        orientation = activity.android("screenOrientation") if activity is not None else None
        check(
            orientation in LANDSCAPE_ORIENTATIONS,
            "launch activity is landscape",
            f"{name} -> {activity.android('name') if activity is not None else None}, "
            f"screenOrientation {orientation} ({LANDSCAPE_ORIENTATIONS.get(orientation, 'not landscape')})",
        )
    return results


def _run(cmd: List[str]) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, capture_output=True, text=True)


def main(argv: Optional[List[str]] = None) -> int:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("apk")
    p.add_argument("--build-tools", required=True, help="Android SDK build-tools folder")
    p.add_argument("--package")
    p.add_argument("--version-code")
    p.add_argument("--cert-sha256-file")
    p.add_argument("--allow-permission", action="append", default=[])
    p.add_argument("--max-min-sdk", type=int, default=DEFAULT_MAX_MIN_SDK)
    p.add_argument("--target-sdk", type=int, default=DEFAULT_TARGET_SDK)
    args = p.parse_args(argv)

    tools = args.build_tools
    signer = _run([os.path.join(tools, "apksigner"), "verify", "--verbose", "--print-certs", args.apk])
    align = _run([os.path.join(tools, "zipalign"), "-c", "-P", "16", "4", args.apk])
    tree = _run([os.path.join(tools, "aapt2"), "dump", "xmltree", "--file", "AndroidManifest.xml", args.apk])
    if tree.returncode != 0:
        print(f"FAIL  read manifest: {tree.stderr.strip()}")
        return 1

    results = evaluate(
        ManifestFacts(parse_xmltree(tree.stdout)),
        SignatureFacts(signer.stdout, signer.returncode),
        native_abis(args.apk),
        align.returncode == 0,
        package=args.package,
        version_code=args.version_code,
        pinned_cert=read_pinned_cert(args.cert_sha256_file) if args.cert_sha256_file else None,
        allowed_permissions=args.allow_permission,
        max_min_sdk=args.max_min_sdk,
        target_sdk=args.target_sdk,
    )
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
