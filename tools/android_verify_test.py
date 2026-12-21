"""Unit tests for tools/android_verify.py.

Run with the macOS system Python, from any folder:
    /usr/bin/python3 -I tools/android_verify_test.py

The tests use trimmed copies of real aapt2 and apksigner output from a Godot
4.7.2 export, so they need no Android SDK and no APK.
"""

import os
import sys
import tempfile
import unittest
import zipfile

# -I leaves the script folder off sys.path, so add it to import the module.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import android_verify as av  # noqa: E402

NS = "http://schemas.android.com/apk/res/android"

MANIFEST = f"""N: android={NS} (line=2)
  E: manifest (line=2)
    A: {NS}:versionCode(0x0101021b)=7
    A: package="com.threelanterns.game" (Raw: "com.threelanterns.game")
      E: uses-sdk (line=8)
        A: {NS}:minSdkVersion(0x0101020c)=24
        A: {NS}:targetSdkVersion(0x01010270)=36
      E: application (line=22)
        A: {NS}:allowBackup(0x01010280)=false
          E: activity (line=36)
            A: {NS}:name(0x01010003)="com.godot.game.GodotApp" (Raw: "com.godot.game.GodotApp")
            A: {NS}:screenOrientation(0x0101001e)=11
          E: activity-alias (line=48)
            A: {NS}:name(0x01010003)="com.godot.game.GodotAppLauncher" (Raw: "com.godot.game.GodotAppLauncher")
            A: {NS}:targetActivity(0x01010202)="com.godot.game.GodotApp" (Raw: "com.godot.game.GodotApp")
              E: intent-filter (line=52)
                  E: action (line=53)
                    A: {NS}:name(0x01010003)="android.intent.action.MAIN" (Raw: "android.intent.action.MAIN")
                  E: category (line=56)
                    A: {NS}:name(0x01010003)="android.intent.category.LAUNCHER" (Raw: "android.intent.category.LAUNCHER")
          E: activity (line=65)
            A: {NS}:name(0x01010003)="org.godotengine.godot.utils.ProcessPhoenix" (Raw: "org.godotengine.godot.utils.ProcessPhoenix")
      E: uses-feature (line=0)
        A: {NS}:name(0x01010003)="android.hardware.vulkan.level" (Raw: "android.hardware.vulkan.level")
"""

CERT = "cb2305b10ee3c3f5d4c2eeb5be90c9251b9034cc3e0010be6984dfa563eca973"

SIGNER = f"""Verifies
Verified using v1 scheme (JAR signing): false
Verified using v2 scheme (APK Signature Scheme v2): true
Verified using v3 scheme (APK Signature Scheme v3): true
Verified using v3.1 scheme (APK Signature Scheme v3.1): false
Number of signers: 1
Signer #1 certificate DN: CN=The Three Lanterns
Signer #1 certificate SHA-256 digest: {CERT}
"""

GOOD_ABIS = {"arm64-v8a": ["libc++_shared.so", "libgodot_android.so"]}


def run_checks(manifest_text=MANIFEST, signer_text=SIGNER, signer_rc=0, abis=None, aligned=True, **kw):
    """Run evaluate() on the given tool output and return {check name: passed}."""
    options = dict(package="com.threelanterns.game", version_code="7", pinned_cert=CERT, allowed_permissions=[])
    options.update(kw)
    results = av.evaluate(
        av.ManifestFacts(av.parse_xmltree(manifest_text)),
        av.SignatureFacts(signer_text, signer_rc),
        GOOD_ABIS if abis is None else abis,
        aligned,
        **options,
    )
    return {name: ok for ok, name, _ in results}


class ParseXmltreeTest(unittest.TestCase):
    def test_nests_elements_by_indent_and_unquotes_values(self):
        """Elements attach to the nearest shallower element, and quoted values lose their quotes."""
        root = av.parse_xmltree(MANIFEST)
        manifest = next(root.iter("manifest"))
        self.assertEqual(manifest.attrs["package"], "com.threelanterns.game")
        app = next(manifest.iter("application"))
        self.assertEqual([c.name for c in app.children], ["activity", "activity-alias", "activity"])
        self.assertEqual(next(app.iter("activity")).android("screenOrientation"), "11")

    def test_element_after_deeper_subtree_returns_to_parent(self):
        """uses-feature after the application block is a child of manifest, not of application."""
        manifest = next(av.parse_xmltree(MANIFEST).iter("manifest"))
        self.assertIn("uses-feature", [c.name for c in manifest.children])


class ManifestFactsTest(unittest.TestCase):
    def test_launcher_alias_resolves_to_target_activity(self):
        """A MAIN/LAUNCHER activity-alias reports the activity named by targetActivity."""
        facts = av.ManifestFacts(av.parse_xmltree(MANIFEST))
        self.assertEqual(len(facts.launchers), 1)
        name, activity = facts.launchers[0]
        self.assertEqual(name, "com.godot.game.GodotAppLauncher")
        self.assertEqual(activity.android("name"), "com.godot.game.GodotApp")

    def test_reads_sdk_versions_and_no_permissions(self):
        """The facts carry the SDK levels as strings and an empty permission list."""
        facts = av.ManifestFacts(av.parse_xmltree(MANIFEST))
        self.assertEqual((facts.min_sdk, facts.target_sdk, facts.permissions), ("24", "36", []))
        self.assertFalse(facts.debuggable)


class EvaluateTest(unittest.TestCase):
    def test_release_build_passes_every_check(self):
        """Output that matches a correct release APK passes all checks."""
        self.assertTrue(all(run_checks().values()), run_checks())

    def test_debuggable_build_fails(self):
        """android:debuggable=true fails the release check."""
        text = MANIFEST.replace(
            f"A: {NS}:allowBackup(0x01010280)=false",
            f"A: {NS}:debuggable(0x0101000f)=true",
        )
        self.assertFalse(run_checks(manifest_text=text)["not debuggable"])

    def test_unlisted_permission_fails_and_allowlist_accepts_it(self):
        """A requested permission fails unless --allow-permission names it."""
        text = MANIFEST.replace(
            "      E: application",
            f'      E: uses-permission (line=9)\n        A: {NS}:name(0x01010003)="android.permission.INTERNET"\n      E: application',
        )
        self.assertFalse(run_checks(manifest_text=text)["no unexpected permissions"])
        allowed = run_checks(manifest_text=text, allowed_permissions=["android.permission.INTERNET"])
        self.assertTrue(allowed["no unexpected permissions"])

    def test_portrait_launch_activity_fails(self):
        """screenOrientation 1 (portrait) fails the landscape check."""
        text = MANIFEST.replace("screenOrientation(0x0101001e)=11", "screenOrientation(0x0101001e)=1")
        self.assertFalse(run_checks(manifest_text=text)["launch activity is landscape"])

    def test_extra_abi_fails(self):
        """An x86_64 library folder beside arm64-v8a fails the ABI check."""
        abis = dict(GOOD_ABIS, x86_64=["libgodot_android.so"])
        self.assertFalse(run_checks(abis=abis)["arm64-v8a native code only"])

    def test_other_signing_key_fails(self):
        """A certificate that differs from the pinned digest fails, because Android would refuse the update."""
        self.assertFalse(run_checks(pinned_cert="0" * 64)["release certificate"])

    def test_failed_apksigner_run_fails(self):
        """A non-zero apksigner exit fails the signature check even if the text looks good."""
        self.assertFalse(run_checks(signer_rc=1)["signature verifies"])

    def test_v1_only_signature_fails(self):
        """A JAR-only (v1) signature fails, because targetSdk 30 and later needs v2 or newer."""
        text = SIGNER.replace("v2): true", "v2): false").replace("v3): true", "v3): false")
        self.assertFalse(run_checks(signer_text=text)["signature scheme v2 or v3"])

    def test_unaligned_apk_fails(self):
        """A failed zipalign check fails the alignment check."""
        self.assertFalse(run_checks(aligned=False)["16 KB zip alignment"])

    def test_wrong_version_code_and_high_min_sdk_fail(self):
        """A version code that differs from the preset, or a minimum SDK above the limit, fails."""
        results = run_checks(version_code="8", max_min_sdk=23)
        self.assertFalse(results["version code"])
        self.assertFalse(results["minimum SDK fits both phones"])


class HelpersTest(unittest.TestCase):
    def test_pinned_cert_skips_comments(self):
        """read_pinned_cert() returns the first line that is not a comment, in lower case."""
        with tempfile.NamedTemporaryFile("w", suffix=".sha256", delete=False) as f:
            f.write("# comment\n\n" + CERT.upper() + "\n")
        try:
            self.assertEqual(av.read_pinned_cert(f.name), CERT)
        finally:
            os.unlink(f.name)

    def test_native_abis_lists_lib_folders(self):
        """native_abis() groups .so files by their lib/<abi>/ folder and ignores other paths."""
        with tempfile.TemporaryDirectory() as d:
            apk = os.path.join(d, "t.apk")
            with zipfile.ZipFile(apk, "w") as z:
                z.writestr("lib/arm64-v8a/libgodot_android.so", b"")
                z.writestr("assets/lib/notes.txt", b"")
                z.writestr("classes.dex", b"")
            self.assertEqual(av.native_abis(apk), {"arm64-v8a": ["libgodot_android.so"]})


if __name__ == "__main__":
    unittest.main()
