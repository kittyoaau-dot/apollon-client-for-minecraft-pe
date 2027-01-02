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

.method public static native onTouch(FFI)Z
.end method
""", encoding="utf-8")



def inject_touch_dispatch(activity_file: Path) -> None:
    source = activity_file.read_text(encoding="utf-8")
    if "Lcom/apollon/Bootstrap;->onTouch(FFI)Z" in source:
        print("Touch dispatch already injected; leaving MainActivity unchanged.")
        return
    if "dispatchTouchEvent(Landroid/view/MotionEvent;)Z" in source:
        raise RuntimeError("MainActivity already declares dispatchTouchEvent; integrate the callback manually")
    import re
    match = re.search(r"^\.super\s+(L[^;]+;)", source, re.M)
    if not match:
        raise RuntimeError("MainActivity superclass declaration was not found")
    superclass = match.group(1)
    method = (
        "\n.method public dispatchTouchEvent(Landroid/view/MotionEvent;)Z\n"
        "    .locals 4\n"
        "    move-object v0, p1\n"
        "    invoke-virtual {v0}, Landroid/view/MotionEvent;->getX()F\n"
        "    move-result v1\n"
        "    invoke-virtual {v0}, Landroid/view/MotionEvent;->getY()F\n"
        "    move-result v2\n"
        "    invoke-virtual {v0}, Landroid/view/MotionEvent;->getActionMasked()I\n"
        "    move-result v3\n"
        "    invoke-static {v1, v2, v3}, Lcom/apollon/Bootstrap;->onTouch(FFI)Z\n"
        "    move-result v0\n"
        "    if-eqz v0, :dispatch_to_game\n"
        "    const/4 v0, 0x1\n"
        "    return v0\n"
        ":dispatch_to_game\n"
        "    invoke-super {p0, p1}, " + superclass + "->dispatchTouchEvent(Landroid/view/MotionEvent;)Z\n"
        "    move-result v0\n"
        "    return v0\n"
        ".end method\n"
    )
    activity_file.write_text(source.rstrip() + method, encoding="utf-8")
    print("Injected in-game touch dispatch into " + str(activity_file))

def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apktool-dir", required=True, type=Path,
                        help="Decoded Minecraft APK directory (apktool d output)")
    parser.add_argument("--native-lib", required=True, type=Path,
                        help="Built libReverseSigma.so for ARM64")
    parser.add_argument("--abi", default="arm64-v8a", choices=("arm64-v8a",))
    parser.add_argument("--client-smali-dir", required=True, type=Path,
                        help="Decoded Apollon APK smali directory containing platform classes")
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
        client_classes = args.client_smali_dir / "com" / "mojang" / "minecraftpe" / "platforms"
        if not client_classes.is_dir():
            raise RuntimeError(f"Apollon platform classes not found under {client_classes}")
        destination_classes = smali_root / "com" / "mojang" / "minecraftpe" / "platforms"
        if destination_classes.exists():
            shutil.rmtree(destination_classes)
        shutil.copytree(client_classes, destination_classes)
        inject_loader(activity, smali_root)
        source = activity_file.read_text(encoding="utf-8")
        call = "invoke-static {p0}, Lcom/mojang/minecraftpe/platforms/Platform1;->initialize(Landroid/content/Context;)V"
        if call not in source:
            marker = "invoke-static {}, Lcom/apollon/Bootstrap;->load()V"
            source = source.replace(marker, marker + "\n    " + call, 1)
            activity_file.write_text(source, encoding="utf-8")
    except RuntimeError as exc:
        parser.error(str(exc))

    destination = root / "lib" / args.abi / "libReverseSigma.so"
    destination.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(args.native_lib, destination)
    print(f"Copied native payload to {destination}")
    print("Apollon UI classes and native payload packaged in Minecraft process. libminecraftpe.so was not replaced.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
