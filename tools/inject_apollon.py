#!/usr/bin/env python3
"""Inject Apollon's native payload into a decoded Minecraft Bedrock APK tree.

This does not modify libminecraftpe.so. It adds libReverseSigma.so to the APK
and loads it from Minecraft's own MainActivity, so JNI_OnLoad runs in the game
process. Use only with an APK you are authorized to modify.
"""
from __future__ import annotations

import argparse
import shutil
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

TARGET_PACKAGE = "com.mojang.minecraftpe"
TARGET_DESCRIPTOR = "Lcom/mojang/minecraftpe/MainActivity;"


def find_main_activity(smali_roots: list[Path]) -> tuple[Path, Path]:
    matches: list[tuple[Path, Path]] = []
    for root in smali_roots:
        if not root.is_dir():
            continue
        for path in root.rglob("MainActivity.smali"):
            try:
                source = path.read_text(encoding="utf-8")
            except UnicodeDecodeError:
                continue
            if TARGET_DESCRIPTOR in source:
                matches.append((root, path))
    if len(matches) != 1:
        raise RuntimeError(
            f"Expected exactly one {TARGET_DESCRIPTOR} in smali*, found {len(matches)}"
        )
    return matches[0]


def inject_loader(activity_file: Path, smali_root: Path) -> None:
    source = activity_file.read_text(encoding="utf-8")
    marker = "invoke-static {}, Lcom/apollon/Bootstrap;->load()V"
    if marker not in source:
        signature_pos = source.find("onCreate(Landroid/os/Bundle;)V")
        if signature_pos < 0:
            raise RuntimeError("MainActivity.onCreate(Bundle) was not found")
        method_start = source.rfind(".method", 0, signature_pos)
        if method_start < 0:
            raise RuntimeError("Could not locate the onCreate method declaration")
        method_end = source.find(".end method", method_start)
        if method_end < 0:
            raise RuntimeError("Could not determine the end of MainActivity.onCreate")
        method = source[method_start:method_end]
        super_pos = method.find("invoke-super")
        if super_pos < 0:
            raise RuntimeError("onCreate has no invoke-super call; refusing unsafe insertion")
        line_end = method.find("\n", super_pos)
        if line_end < 0:
            raise RuntimeError("Malformed invoke-super line in onCreate")
        method = method[:line_end + 1] + "    " + marker + "\n" + method[line_end + 1:]
        source = source[:method_start] + method + source[method_end:]
        activity_file.write_text(source, encoding="utf-8")
        print(f"Injected loader call into {activity_file}")
    else:
        print("Bootstrap call already present; leaving MainActivity unchanged.")

    bootstrap = smali_root / "com" / "apollon" / "Bootstrap.smali"
    bootstrap.parent.mkdir(parents=True, exist_ok=True)
    bootstrap.write_text(""".class public final Lcom/apollon/Bootstrap;
.super Ljava/lang/Object;

.method public static load()V
    .locals 1
    const-string v0, "ReverseSigma"
    invoke-static {v0}, Ljava/lang/System;->loadLibrary(Ljava/lang/String;)V
    return-void
.end method
""", encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apktool-dir", required=True, type=Path,
                        help="Decoded Minecraft APK directory (apktool d output)")
    parser.add_argument("--native-lib", required=True, type=Path,
                        help="Built libReverseSigma.so for ARM64")
    parser.add_argument("--abi", default="arm64-v8a", choices=("arm64-v8a",))
    args = parser.parse_args()

    root = args.apktool_dir.resolve()
    manifest = root / "AndroidManifest.xml"
    if not manifest.is_file():
        parser.error(f"{manifest} is missing; pass an apktool-decoded APK directory")
    if not args.native_lib.is_file() or args.native_lib.name != "libReverseSigma.so":
        parser.error("--native-lib must point to an existing libReverseSigma.so")

    try:
        xml_root = ET.parse(manifest).getroot()
    except ET.ParseError as exc:
        parser.error(f"Invalid AndroidManifest.xml: {exc}")
    package = xml_root.attrib.get("package")
    if package != TARGET_PACKAGE:
        parser.error(f"Expected package {TARGET_PACKAGE}, got {package!r}")

    smali_roots = sorted(p for p in root.glob("smali*") if p.is_dir())
    try:
        smali_root, activity = find_main_activity(smali_roots)
        inject_loader(activity, smali_root)
    except RuntimeError as exc:
        parser.error(str(exc))

    destination = root / "lib" / args.abi / "libReverseSigma.so"
    destination.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(args.native_lib, destination)
    print(f"Copied native payload to {destination}")
    print("Next: apktool b, zipalign, and sign the rebuilt APK. libminecraftpe.so was not replaced.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
