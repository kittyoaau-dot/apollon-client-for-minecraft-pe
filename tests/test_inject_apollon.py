import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
INJECTOR = REPO / "tools" / "inject_apollon.py"


class InjectorTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name) / "decoded"
        self.smali = self.root / "smali"
        activity = self.smali / "com" / "mojang" / "minecraftpe" / "MainActivity.smali"
        activity.parent.mkdir(parents=True)
        activity.write_text(
            ".class public Lcom/mojang/minecraftpe/MainActivity;\n"
            ".super Landroid/app/Activity;\n\n"
            ".method protected onCreate(Landroid/os/Bundle;)V\n"
            "    .locals 1\n"
            "    invoke-super {p0, p1}, Landroid/app/Activity;->onCreate(Landroid/os/Bundle;)V\n"
            "    return-void\n.end method\n", encoding="utf-8")
        (self.root / "AndroidManifest.xml").write_text(
            '<manifest xmlns:android="http://schemas.android.com/apk/res/android" '
            'package="com.mojang.minecraftpe"><application /></manifest>', encoding="utf-8")
        self.native = Path(self.temp.name) / "libReverseSigma.so"
        self.native.write_bytes(b"test-native-payload")
        self.client = Path(self.temp.name) / "client-smali"
        platform = self.client / "com" / "mojang" / "minecraftpe" / "platforms"
        platform.mkdir(parents=True)
        (platform / "Platform1.smali").write_text(".class public Lcom/mojang/minecraftpe/platforms/Platform1;\n", encoding="utf-8")

    def tearDown(self):
        self.temp.cleanup()

    def run_injector(self, expected=0):
        result = subprocess.run(
            [sys.executable, str(INJECTOR), "--apktool-dir", str(self.root),
             "--native-lib", str(self.native), "--client-smali-dir", str(self.client)],
            text=True, capture_output=True)
        self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
        return result

    def test_injects_real_client_entrypoint_and_native_library(self):
        self.run_injector()
        activity = (self.smali / "com/mojang/minecraftpe/MainActivity.smali").read_text()
        self.assertIn("Lcom/apollon/Bootstrap;->load()V", activity)
        self.assertIn("Platform1;->initialize(Landroid/content/Context;)V", activity)
        copied = self.smali / "com/mojang/minecraftpe/platforms/Platform1.smali"
        self.assertTrue(copied.is_file())
        packaged = self.root / "lib/arm64-v8a/libReverseSigma.so"
        self.assertEqual(packaged.read_bytes(), self.native.read_bytes())

    def test_is_idempotent(self):
        self.run_injector()
        self.run_injector()
        activity = (self.smali / "com/mojang/minecraftpe/MainActivity.smali").read_text()
        self.assertEqual(activity.count("Lcom/apollon/Bootstrap;->load()V"), 1)
        self.assertEqual(activity.count("Platform1;->initialize(Landroid/content/Context;)V"), 1)

    def test_rejects_wrong_package(self):
        (self.root / "AndroidManifest.xml").write_text('<manifest package="example.wrong"><application /></manifest>')
        self.run_injector(expected=2)


if __name__ == "__main__":
    unittest.main()
