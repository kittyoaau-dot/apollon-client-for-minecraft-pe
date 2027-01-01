# Perfect WindCharge — 1.26.71.1 implementation notes

## Intended behavior

When enabled, automatically press the player's jump input on the simulation tick that a player-thrown wind charge bursts at the player's feet. The goal is to combine the vanilla wind-charge impulse with the jump impulse. This is not a fixed-delay-after-throw feature: projectile travel and collision timing must determine the trigger.

## Verified gameplay facts

- Player-fired Bedrock wind charges use the `wind_charge_projectile` entity; the Bedrock entity identifier is documented with numeric runtime type ID 143 in the published entity data.
- The player-fired wind-charge burst uses a 2.4-block effect sphere and its explosion component applies knockback scaling, negates fall damage, and creates the wind-burst effect.
- Bedrock's 1.21.20 changelog records that a player-fired wind charge aimed straight down launches the player about six blocks, and that player-fired wind-charge speed was increased by 50%.
- Community/add-on demonstrations report that jumping while the burst occurs can increase the launch height. That is a behavior to validate in the target client, not an assumed exact value.

## Target reverse-engineering reference

- Minecraft Bedrock: **1.26.71.1**
- Architecture: **Android ARM64**
- IDA database release: https://github.com/1503Dev/minecraft-ida-database/releases/tag/1.26.71.1
- Database assets: `1.26.71.1_arm64.so.i64` and `1.26.71.1_arm64.so.asm.7z`

## Required native trace before implementation

1. Resolve the player-fired projectile spawn path and confirm the runtime entity identifier in this exact build.
2. Resolve projectile movement/collision and the wind-charge burst dispatch path.
3. Resolve the local-player jump input path and determine whether it is sampled before or during the burst update.
4. Hook the narrowest verified collision/burst or input point so jump is asserted on the same simulation tick. Avoid polling with an arbitrary timer.
5. Add ownership filtering so breeze-fired projectiles, dispensers, and other players' projectiles do not trigger the local player's jump.
6. Add a short re-arm/cooldown state so one burst produces one jump edge, then test grounded, airborne, latency, and missed-throw cases.

## Safety / compatibility status

The current repository's `offsets.h` contains legacy offsets with no verified 1.26.71.1 mapping. `compatibility.h` therefore deliberately keeps native hook installation disabled. Do not flip the gate or add guessed offsets. A feature toggle without a verified hook would be inert and is intentionally not exposed in the GUI yet.
