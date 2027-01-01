# In-process Minecraft APK integration (26.70 experiment)

The separate com.mojang.minecraftpe.platforms overlay is not the integration
target. The intended deployment is a rebuilt copy of the user's Minecraft APK
with Apollon's native payload loaded by Minecraft's own MainActivity.

## Current integration path

1. Build libReverseSigma.so for arm64-v8a from this repository's NDK source.
2. Decode an authorized Minecraft APK with apktool.
3. Run:
   python3 tools/inject_apollon.py --apktool-dir <decoded-dir> --native-lib <path>/libReverseSigma.so --abi arm64-v8a
4. Rebuild with apktool, align with zipalign, and sign with apksigner.
5. Install the rebuilt package. A different signing key may require uninstalling
   the original package first; back up worlds and data before doing that.

The injector has regression tests covering package validation, bootstrap injection, native-library packaging, and repeat execution. It locates the declaration of onCreate(Bundle) before editing, without changing the method's register count. The injector verifies the package name and exact
Lcom/mojang/minecraftpe/MainActivity; smali descriptor. It adds a bootstrap
class and a call after the superclass onCreate, then copies the native library
into the APK's ARM64 native-library directory. Android loads the library in
Minecraft's process, so JNI_OnLoad runs there. It does not replace or patch
libminecraftpe.so.

## Important 26.70 limitation

This is process integration, not proof of feature compatibility. The legacy
offset table in app/src/main/jni/offsets.h is not validated for 26.70, and
compatibility.h deliberately keeps native hooks disabled. Do not enable legacy
hooks until the exact installed 26.70 ARM64 binary has been analyzed. The
injector alone cannot make old offsets valid.

The current ImGui Java surface (Platform1/Platform2) is the old standalone
overlay UI. The in-process injector does not launch those Activities or create
an overlay. An in-game menu still needs a render/input integration against
Minecraft's own render and input lifecycle; that is a separate porting step
and must not be represented as completed.

## Build and signing

The injector prepares the decoded APK tree. Use local Android build tools for
apktool b, zipalign, and apksigner. This repository does not include Mojang's
APK, signing keys, or a modified game binary. Keep the original APK and back
up worlds before installing a re-signed package.
