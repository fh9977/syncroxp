# The Syncro Experience · Syncro XP

A 4,920 m Alpine time trial in a rear-engined van. Drive the blue **The O.G.** with its 1.9 TDI or the green **Jagdwagen** with its 1.6 TD JX. Pick a line through the mud and rocks, decide when to engage four-wheel drive and try to beat the best time after damage and recovery penalties.

[Driver’s manual](user-manual.md) · [Vehicle maths](maths.md) · [Van models](models/README.md) · [Android builds](android/README.md)

![The Syncro Experience 1.34 main menu with the blue van, the Alpine Hill Climb and an example race record](docs/main-menu.png)

## Run v1.34

Use **Godot 4.5.1** (standard edition), **Python 3.10+** and Git. Python uses the standard library. From a terminal with Godot on the path, run

```sh
git clone https://github.com/fh9977/syncroxp.git
cd syncroxp
python3 tools/prepare.py
godot --path game
```

To work in the editor, run the preparation step first and then import [game/project.godot](game/project.godot). Press **F5**. On a desktop, mouse input emulates a single touch. Use the [keyboard controls](user-manual.md#keyboard-shortcuts) when a manoeuvre requires two inputs. Android supports simultaneous touch, pressure on compatible screens and gyroscope input.

**First drive.** Open **Tutorial** for Seb’s guided lesson. Try **Practice → Village Run** to learn the first 300 m. **Start Race** runs the full course. Use **Garage** to choose or tune a van and **Simulator** to measure it without affecting your race.

## Repository layout

| Path | What lives here |
| --- | --- |
| [game/](game/) | Godot project root. Paths beginning with `res://` resolve here. Contains all 50 editable GDScript files, shaders, scenes and native resources. |
| [game/valley/](game/valley/) | Mountain scenery, route geometry, surface textures and terrain shaders. [arch/](game/arch/), [event/](game/event/), [flora/](game/flora/), [materials/](game/materials/) and [rocks/](game/rocks/) supply buildings, signs, vegetation, surfaces and obstacles. |
| [game/van/](game/van/) | Packed vehicles and textures consumed by the game. Import maps preserve the original resource paths. |
| [game/hud/](game/hud/) and [game/sound/](game/sound/) | Instruments, fonts, controls, workshop and vehicle sounds. |
| [models/](models/) | Two standalone, textured glTF 2.0 exports for inspection or editing in Blender. |
| [assets/](assets/) | Large binary inputs stored in parts with original sizes and SHA-256 checksums in [manifest.json](assets/manifest.json). |
| [tools/](tools/) | Restore assets, stage Android game data, encode project settings and run tests. |
| [android/](android/) | Android packaging, signing instructions and checks for the 1.34 launcher. |
| [tests/](tests/) | Headless Godot integration and physics tests. |
| [docs/](docs/) | Menu image. The [manual](user-manual.md) and [equation reference](maths.md) live in the repository root. |
| [game/licenses/](game/licenses/) | Asset provenance, font, Godot and third-party notices. |

`main` contains the initial public version, **1.34.0**. Build products, generated caches, local credentials and player data stay outside version control. The source tree uses the released game's processed textures, packed scenes, fonts and audio. It retains the v1.34 gameplay scripts and restores editable source for 13 modules previously shipped as compiled GDScript. The two entry scenes and project settings are stored as text. Some assets are only available in runtime form.

## How the game fits together

### Boot, menus and race loop

1. [Pass.tscn](game/Pass.tscn) creates an Alpine root. [pass.gd](game/pass.gd) sets up the road, village, van, lights, horizon, camera and driving interface. Most of the scene graph is created in code at run time.
2. [cockpit.gd](game/cockpit.gd) owns menus, touch zones, keyboard input, the HUD, options and session changes. It loads the fleet and applies the active profile. [route_map.gd](game/route_map.gd) supplies the displayed route and split stations.
3. [ride.gd](game/ride.gd) consumes steering and pedal input at the physics tick. [motor.gd](game/motor.gd) solves torque, boost, clutch, gears, tyre contact, VC and differential behaviour, fuel and heat. [suspension.gd](game/suspension.gd) resolves wheel positions, load and underbody contact. [engine_audio.gd](game/engine_audio.gd) follows the engine state.
4. [road.gd](game/road.gd) and [hazards.gd](game/hazards.gd) provide the route, surface and obstacle queries. [village.gd](game/village.gd), [valley.gd](game/valley.gd) and [props.gd](game/props.gd) construct the visible world. The road extends beyond the timed finish to allow the arrival sequence.
5. [damage.gd](game/damage.gd) records wear on eight components. [race_guide.gd](game/race_guide.gd) decides when Seb should intervene. [view_rig.gd](game/view_rig.gd) manages camera movement. [report.gd](game/report.gd) displays current and peak damage, driving time and penalties.
6. At the timing line, [race_book.gd](game/race_book.gd) keeps each fastest split and finish with the van name, separately for each difficulty and practice course. [arrival.gd](game/arrival.gd) then drives the van into the parking area without changing its finish time.

### Garage and rolling road

[spec.gd](game/spec.gd) defines factory specifications, limits and conversions. [fleet.gd](game/fleet.gd) loads and saves profiles and checks imported GLBs. [garage.gd](game/garage.gd) manages edits, [garage_view.gd](game/garage_view.gd) draws the controls and [coachwork.gd](game/coachwork.gd) assembles the shell and wheels.

The factory models are [The O.G. in blue](models/the-og-blue.glb) and [Jagdwagen in green](models/jagdwagen-green.glb). The historic internal name `van/Jagdwagen.glb` resolves to the **blue** scene. The green van uses `van/Green.scn`. Editing an exported GLB in `models/` leaves the built-in profile unchanged. See the [model notes](models/README.md) for coordinate conventions and reimport.

[simulator.gd](game/simulator.gd) copies a profile into an independent motor. [dyno_run.gd](game/dyno_run.gd) runs the standing sprint, quarter mile, rolling pulls and top speed. [dyno_hill.gd](game/dyno_hill.gd) measures hill starts and moving limits on fixed grades. [dyno_bay.gd](game/dyno_bay.gd) animates the rollers and [dyno_panel.gd](game/dyno_panel.gd) draws the charts, results and comparisons. The power curve is calculated directly from the profile.

### Tutorial

[Werk17.tscn](game/Werk17.tscn) is the separate training circuit. [werk_session.gd](game/werk_session.gd) coordinates the control tour in [werk_briefing.gd](game/werk_briefing.gd) and the driving lesson in [werk_guide.gd](game/werk_guide.gd). The lesson has its own road and scripted teaching conditions. Use race or practice mode to assess normal vehicle behaviour.

### Local saves

Godot stores player data in `user://`. The project retains the earlier Linux save folder name, `Syncro Sprint`. Back up the whole directory before moving vehicles between devices.

| File | Contents |
| --- | --- |
| `syncro.cfg` | Preferences, difficulty and race and practice records |
| `bay03/garage.json` | Custom profiles and active van selection |
| `bay03/*.glb` | Geometry associated with imported vans |
| `bay03/roller_results_v1.dat` | Saved Simulator runs with the specification used at test time |

## Build and verify

[Prepare](tools/prepare.py) restores the large resources offline and checks them against the manifest. It refuses to overwrite different local files. To update one of these resources, also update its stored parts and manifest so a fresh checkout gets the change.

The game runs in Godot without an APK. For an Android development build, use a local copy of the original 1.34 APK for the launcher and follow the [Android guide](android/README.md). The package uses the 1.34 application ID and version code 37. A development key cannot update a build signed by the original publisher. Keep the signing directory private.

Run all ten suites, or just the tests for the area you are changing. Set `GODOT` to the executable path if the command is not named `godot`.

```sh
python3 tools/test.py
python3 tools/test.py handling damage scoring hill
```

Each suite launches a new headless engine with a temporary garage. The tests cover starting sounds, menus, custom vehicles, steering, the VC, hill limits, Simulator runs, tutorial progression, damage, split timing, recovery and the finish sequence. A normal launch also loads scenery that the focused tests skip. Check graphics, sound and multi-touch on a physical device before distributing a new build.

## Credits

The project includes [asset credits](game/licenses/Assets.txt), the [Godot licence](game/licenses/Godot.txt), [third-party notices](game/licenses/ThirdParty.txt) and the [Barlow Condensed licence](game/licenses/BarlowCondensed.txt). No new project-wide licence has been added.
