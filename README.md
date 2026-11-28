# After the Dead

**A third-person 3D action RPG prototype built with Godot, GDScript and Blender.**

Developed by **Muhammed Shahal** as a personal game-development project. The prototype combines player movement and combat, enemy encounters, character progression, equipment and mobile controls.

## Character preview

<img src="docs/previews/hero-blender-preview.png" alt="Blender character iteration preview" width="420">

This is an existing Blender render of a character iteration, not a gameplay screenshot. The repository includes the game-facing GLB character, rigged Blender sources and VRoid source assets.

## Implemented systems

- Camera-relative movement, running, jumping and third-person camera control.
- Sword attack combos, dodge movement, timed skills and an unlockable magic attack.
- Enemy chasing, melee/ranged behaviour, attack warnings and boss encounters.
- Health, damage feedback, experience and level-up upgrades.
- Inventory and equipment with stat modifiers.
- Local save/load for character progress, gear and companion state.
- Companion following, automatic targeting and attacks.
- Touch joystick, camera input and action buttons alongside keyboard controls.
- Character model/animation integration: Idle, Run and SwordAttack.
- Optional Supabase account flow and unique character-name reservation.

The implemented level flow focuses on the Beemo and Gate Captain encounters. This is a prototype, not a completed commercial game.

## Open the project

The project declares Godot **4.7** and was prepared with **Godot 4.7.2**. Use the matching editor version for the closest reproduction.

1. Download or clone this repository.
2. In Godot Project Manager, choose **Import** and select the root **project.godot**.
3. Allow Godot to import the textures and GLB models.
4. Run the project with **F5**.
5. Continue past the title screen. In an editor/debug run, choose **OFFLINE PREVIEW — NAME NOT RESERVED ONLINE**.
6. Enter a demonstration character name, continue to the character hall and choose a level.

The supplied GLB models are used at runtime. Automatic Blender-file import is disabled in this shareable copy, so Blender is needed only to edit the included model sources.

### Controls

| Action | Keyboard / input |
| --- | --- |
| Move | W, A, S, D or on-screen joystick |
| Run | Shift |
| Jump | Space |
| Sword attack | J or Attack touch button |
| Dodge | K or Dodge touch button |
| Skill | L or Skill touch button |
| Blue magic, once unlocked | O or Magic touch button |
| Camera | On-screen drag/look area |
| Inventory and pause | In-game menus |

## Optional online accounts

Offline preview is the simplest way to review the prototype and does not contact an account service.

For online accounts:

1. Follow [ACCOUNT_SETUP.md](ACCOUNT_SETUP.md) to create your own Supabase project and apply [supabase/schema.sql](supabase/schema.sql).
2. Copy the example configuration:

~~~powershell
Copy-Item account_backend.example.cfg account_backend.cfg
~~~

3. Enter your project URL and client publishable/anon key in the local file.
4. Keep server-side or service-role secrets out of the game client.

The local account configuration is ignored by Git. Online account creation, email verification and character-name reservation require a configured service. Character progress and inventory are saved locally; cross-device progression sync is not implemented.

The offline preview button is a debug/editor feature. A release build requires the configured account flow.

## Main files

| File | Responsibility |
| --- | --- |
| project.godot / Main.tscn | Project configuration and main scene |
| cyrus.gd | Player movement, combat, damage and progression |
| enemy.gd | Enemy behaviour, attacks and boss visuals |
| game_manager.gd | Menus, encounters, inventory, rewards and local saves |
| mobile_controls.gd | Touch joystick, camera gestures and action buttons |
| companion.gd | Companion following, attacks and experience |
| projectile.gd | Projectile movement and hit detection |
| account_service.gd | Optional Supabase account requests |
| assets/ | Models, textures, artwork, shaders and Blender sources |

## My contribution

I built the prototype, including gameplay scripts, scene integration, combat and progression systems, user interface and mobile controls. The project includes my Blender/VRoid character workflow, rigging and animation integration.

Model-source files and authoring scripts are included so the asset work can be reviewed alongside the GDScript.

## Android builds

Earlier Android debug APKs exist in the original project archive. They are not included in this source repository and may predate the latest scripts. They have not been verified on a physical phone during portfolio preparation.

To make a new Android build, configure the Android export tools/templates in Godot and export to the ignored build directory. Keep signing files and passwords local.

## Portfolio preparation and verification

This copy keeps gameplay code and source assets, while excluding generated caches, original account configuration, signing material, model backup files and large exported installers. The main scene uses its explicit resource path for a fresh import, and Blender authoring scripts use paths relative to this checkout.

See [docs/verification.md](docs/verification.md) for the checks performed and their limits.

## Asset credits

The VRoid/VRM character is titled **The Reborn**, credited to **After the Dead**. Its original metadata requires credit. See [CREDITS.md](CREDITS.md) and the preserved [avatar license metadata](docs/avatar-license-metadata.json).

Original asset terms and notices remain applicable. No new licence is applied to third-party material by this repository.

