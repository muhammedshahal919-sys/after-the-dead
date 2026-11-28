# Verification

Existing evidence:

- Main scene, seven core gameplay scripts and required runtime assets are present.
- Both game-facing GLB characters contain skeletal skin data and Idle, Run and SwordAttack animations.
- Original Android debug APK archives passed ZIP integrity checks. This does not establish device compatibility or successful gameplay.
- Online Supabase configuration is excluded and a blank example is provided.

## Local runtime checks

Godot 4.7.2 completed a fresh headless editor import with exit code 0 and no GDScript parse errors. The restricted verification environment emitted one editor-settings safe-save message; no security settings were changed.

A separate headless runtime check passed all of the following:

1. Main scene and player loaded.
2. Offline level started and spawned an enemy.
3. Sword attack reduced enemy health.
4. Dodge action started its movement timer.
5. XP increased the player level and an upgrade could be selected.
6. A local player profile was saved.
7. The touch input interface was available.

The checks used an isolated local user-data folder and did not create an online account or contact Supabase. They are focused smoke checks, not a complete gameplay or performance test suite.

Visual rendering on target hardware, physical-phone gameplay, touch responsiveness on a device, online account configuration and current Android exports remain unverified. The README image is an existing Blender preview rather than a runtime screenshot.

