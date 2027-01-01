#pragma once

// Apollon 1.26.71.1 compatibility gate.
//
// The checked-in offsets are legacy values without a verified 1.26.71.1
// mapping. Never enable native hooks just because libminecraftpe.so exists:
// the library name is stable across releases and does not identify its code
// layout. Keep this fail-closed until the ARM64 database has been inspected
// and every enabled hook/field has been validated for this exact build.
namespace ApollonCompat {

constexpr char kTargetMinecraftVersion[] = "1.26.71.1";
constexpr char kTargetArchitecture[] = "arm64-v8a";
constexpr char kReverseEngineeringDatabase[] =
    "https://github.com/1503Dev/minecraft-ida-database/releases/tag/1.26.71.1";

// Set true only after all enabled offsets, signatures, field layouts, and
// hook prototypes have been validated against the exact target binary.
constexpr bool kLegacyOffsetsVerifiedForTarget = false;

inline bool CanInstallLegacyNativeHooks() noexcept {
    return kLegacyOffsetsVerifiedForTarget;
}

} // namespace ApollonCompat
