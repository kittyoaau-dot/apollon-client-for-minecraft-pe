#pragma once

// Apollon 26.70 compatibility gate.
//
// The offsets in offsets.h have no recorded Minecraft build identifier and
// have not been validated against 26.70. Never enable the legacy hook table
// merely because libminecraftpe.so exists: the library name is stable across
// releases and does not identify its ABI or code layout.
namespace ApollonCompat {

constexpr char kTargetMinecraftVersion[] = "26.70";

// Set this to true only after validating every enabled offset/signature
// against the exact ARM64 libminecraftpe.so build being targeted.
constexpr bool kLegacyOffsetsVerifiedForTarget = false;

inline bool CanInstallLegacyNativeHooks() noexcept {
    return kLegacyOffsetsVerifiedForTarget;
}

} // namespace ApollonCompat
