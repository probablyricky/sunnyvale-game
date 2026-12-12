# GOLDEN HOUR

*Made by Ricky and Devin*
### Sunnyvale, California · Godot 4 driving + walking technical slice

Real OpenStreetMap streets and building footprints, rendered as a quiet,
cel-shaded neighborhood. One person, one teal car, no missions or distractions.
The primary goal is proving geographic data → streamed Godot geometry →
walking/driving physics, not a content-complete open-world game.

## Screenshots

| On foot downtown | Driving the teal car |
| --- | --- |
| ![Walking beside the car on a real mapped Sunnyvale street](docs/screenshots/on-foot.png) | ![Driving through the cel-shaded downtown slice at 47 km/h](docs/screenshots/driving.png) |

## Play immediately

1. Download/extract this project and install **Godot 4.4.1 or newer, standard
   (non-.NET) edition**. The project uses GDScript only.
2. In Godot's Project Manager, choose **Import**, select `project.godot`, and open it.
3. Press **F5**. The bundled downtown OSM extract is included: no API key,
   Python installation, add-on, network request, or map import is needed to play.
4. You start beside the teal car on an actual mapped street near downtown.
   Walk around or press **E** to drive. The HUD minimap shows the same real roads.

If using an exported Windows build, extract the entire archive and double-click
`GoldenHour.exe`. It is an unsigned x86-64 desktop build; no console wrapper is
shipped. Windows may show the normal unsigned-download warning. OpenGL 3.3-capable
graphics are required by Godot's Compatibility renderer.

## Controls

| Input | On foot | Driving |
| --- | --- | --- |
| W / S | Forward / backward relative to camera | Accelerate / brake, then reverse |
| A / D | Strafe relative to camera | Steer |
| Mouse | Orbit third-person camera | Orbit chase camera (recenters while moving) |
| Shift | Jog | — |
| E | Enter nearby stopped car | Exit stopped car if there is room |
| Space | — | Rear-wheel handbrake |
| R | Return you and the car to the starting street | Recover/reset the car |
| Escape | Release/capture cursor | Release/capture cursor |
| Left click | Capture cursor | Capture cursor |

E works within 4.5 m of the car. Exit is blocked above 1.5 m/s and checks for a
clear capsule on the left, right, or behind the vehicle. Recover if overturned
or stuck. Releasing the cursor disables movement/throttle and applies the car's
parking brake; it does not freeze the simulation. There is no jumping in this slice.

## Refresh or resize the OSM map

Python **3.10+**, standard library only. From the project directory:

```sh
python tools/import_osm.py
```

On systems where Python is named `python3`, use `python3` instead. The importer
first queries public **Overpass API** mirrors for highway ways, building ways,
building relations, and their nodes. It uses timeouts, detects error responses,
and tries alternate mirrors. If all default mirrors fail, a small-area fallback
uses the official OSM map API in sequential subtiles to respect its node cap.
An explicitly supplied `--endpoint` never silently switches services.

```sh
# Explicit configurable south west north east bounding box (~3 km downtown)
python tools/import_osm.py --bbox 37.3640 -122.0475 37.3910 -122.0135 --tile-size 250

# Alternate Overpass instance (use a trusted URL)
python tools/import_osm.py --endpoint https://overpass.kumi.systems/api/interpreter

# Small-area OSM API fallback directly, when Overpass is unavailable
python tools/import_osm.py --osm-api

# Reproduce offline from the cache produced by either fetch path
python tools/import_osm.py --input tools/cache/sunnyvale.osm.json
```

The default bounds surround downtown Sunnyvale and the Murphy Avenue area,
approximately 3.0 km north/south × 3.0 km east/west. No invented grid substitutes
for missing OSM data. The bundled import's actual source, counts, origin,
timestamp, digest, and extent are in `assets/map/manifest.json`. Public Overpass
servers are shared infrastructure: retain the cache and avoid repeated fetches.
Use `--input` with an external extract for city-scale iteration; the official
map API fallback intentionally refuses large areas. Run imports with the game
stopped; the importer replaces the generated chunk directory.

### Pipeline and coordinate convention

1. Fetch OSM JSON (or convert official OSM XML fallback to the same structure).
2. Use a local equirectangular metre projection centered on the bounding box:
   Godot **+X east, -Z north, +Y up**. This approximation is suitable for a 3 km
   slice, not survey work or an entire region.
3. Filter drivable highway categories, infer widths from OSM width/lanes or
   category defaults, clip roads to the extent, and split every segment at
   250 m tile boundaries. Private-access roads and area-highways are excluded.
4. Join relation outer rings, retain closed building footprints, assign height
   from OSM height/levels (with conservative defaults), and strip **all names,
   business tags, brands, addresses, and signage**. The exporter uses an explicit
   allowlist of geometry fields; feature IDs only seed generic colors.
5. Write `manifest.json` and `chunks/X_Z.json`. These are Godot-readable geometry
   inputs, not glTF: `map_chunk.gd` generates **ArrayMesh/SurfaceTool meshes
   directly** at runtime, including roofs triangulated with `Geometry2D` and
   static building collision. No Blender or third-party packages are required.

Roads have asphalt surfaces, shoulders, white edge lines, and dashed center
markings. The art direction uses a custom three-band lighting shader with cool
shadows and warm highlights, plus screen-space-width inverted-hull ink outlines.
Buildings retain their real footprints; the character has rounded, articulated
limbs with a distance-matched two-bone IK walk/jog cycle, and the generic car has a chamfered body,
raked glazing, pillars, and wheel rims instead of stacked boxes. Everything is
procedural primitives/meshes only. No real businesses are named.

## Architecture

```text
project.godot           Godot 4, Compatibility renderer, 60 Hz physics
scenes/world.tscn      Main scene; world script assembles procedural nodes
scenes/stubs/          Inactive future-system scenes
scripts/world.gd       Explicit OnFoot / Driving state machine, camera, interaction
scripts/player.gd      CharacterBody3D, camera-relative WASD, capsule collision
scripts/character_rig.gd  Human-proportioned geometry, foot plants, two-bone IK, gait
scripts/car.gd         VehicleBody3D + 4 VehicleWheel3D raycast wheels
scripts/chunk_streamer.gd  Tile load/unload scheduling
scripts/map_chunk.gd   Road/building mesh batches, static collision, tree MultiMeshes
scripts/hud.gd         Speed, interaction, actual-road minimap, controls, OSM credit
assets/map/            Bundled ODbL derived geographic database
assets/shaders/        Cel-lighting and inverted-hull outline shaders
tools/import_osm.py    Configurable network/offline import; no dependencies
tests/                Importer regressions and engine physics smoke test
export_presets.cfg    Windows x86-64 export preset, embedded data, no console wrapper
```

The streamer loads a **5 × 5 tile neighborhood** (500+ m ahead), nearest first,
one tile per rendered frame; the spawn tile is built immediately. Tiles outside
a 3-tile radius are freed, giving hysteresis and a bounded **7 × 7** residency
window. Building ownership is by footprint centroid, so a building is generated
once rather than duplicated at tile seams. The small manifest/minimap stays
resident; full per-tile data and meshes are released on unload. A shared flat
ground collider covers the extract so newly queued tiles never expose a hole.
The extract perimeter has simple visible barriers; this is not an endless map.

### Walking and driving feel

Walking is a brisk **1.8 m/s**, with Shift blending into a **4.5 m/s jog**. Cadence
uses actual displacement after collision, not requested input: pushing a wall
does not play a treadmill animation. Feet hold world-space contact points during
stance; two-bone leg IK bends the knees, heel/toe roll keeps the contact grounded,
and shaped shoes roll around their actual heel/toe contacts. Swing recovery is
low (7.5 cm walking, 16 cm jogging), rather than a high-knee march. Stopping finishes a short settling step instead
of sliding both shoes to idle. The rig has adult-scale head/body proportions,
fixed-length arm swing with aligned wrists, independent chest/pelvis counter-rotation,
support-side weight shift, spring-damped acceleration lean with slight follow-through,
a head that leads into turns, slow stride-to-stride variation, and a relaxed
contrapposto idle (weight on one leg, the other foot forward and turned out) with
breathing and a slow weight shift. Elbows flex as the arms swing forward, so hands stay below chest height.
Landing anticipation and swing-leg reach limits avoid forcing the pelvis into a
crouch during turns. Interrupted steps retain their progress; a minimum swing
time prevents fast foot teleports during brief taps or reversals. This is procedural animation, not motion
capture or an imported character asset. Recovery and vehicle exit replant the feet.

The car has progressive AWD throttle, smoothed steering whose lock is capped by
steady-state lateral load (a held turn at ~45 km/h carves roughly a 29 m arc), and
four-wheel service braking. Holding S first brakes, then selects reverse only
below 2 km/h after a short hold; W does the same when returning to drive. The HUD
reports the selected gear. Reverse is capped near 25 km/h, forward torque tapers
with speed, and releasing the accelerator coasts with rolling resistance.
Space locks the rear wheels and eases their grip; releasing it progressively
restores grip. Damped suspension, axle anti-roll forces, and ground-only lateral
stability assistance give some weight transfer without making the hatchback easy
to roll. Reset clears pedal/steering/gear state. The chase camera maintains a
level horizon, smooths suspension motion, looks slightly ahead, and gently widens
at speed. A swept camera volume checks both the desired orbit and its smoothed
position, so interpolation cannot carry the near plane into a wall. When a wall
would force an extreme close-up, the camera rises over the same shoulder and looks
down rather than auto-orbiting, so camera-relative WASD keeps its meaning. It only
rises as far as that actually buys room (an eave can't collapse it into the body),
and with the player's back to a wall the focus slides off the wall so the camera
can look down over the shoulder.
The on-foot probe also includes the car rather than passing through it.
Physics interpolation smooths the character
and car between 60 Hz updates, with an independently updated interpolated-target
camera. This is arcade physics, not a simulation.

## Windows export

In Godot, install the **export templates matching your exact editor version**
via **Editor → Manage Export Templates**. Choose **Project → Export → Windows
Desktop → Export Project**. Create `builds/windows/` when prompted. The preset
embeds the PCK and explicitly includes the generated JSON map files; it disables
the console wrapper. It uses Godot's stock Windows template with no plug-ins.

Equivalent terminal command when Godot is on PATH (create the directory first):

```sh
godot --headless --path . --export-release "Windows Desktop" builds/windows/GoldenHour.exe
```

Ship `README.md`, `ATTRIBUTION.md`, `LICENSE`, Godot's engine `COPYRIGHT.txt`, and
any exported dependencies beside the executable. The included Windows preset
is primary; the project itself also runs in the Linux/macOS Godot editor.

## Checks

```sh
python -m unittest discover -s tests -v
godot --headless --path . --editor --import --quit
godot --headless --path . --fixed-fps 60 --script tests/smoke.gd
godot --headless --path . --fixed-fps 60 --script tests/motion.gd
```

The engine test instantiates the actual world and checks map data, tile loading,
grounded walking, suspension contacts, entering, acceleration, handbrake,
exiting, remote tile unloading/reloading, and recovery. It returns nonzero on
failure. The importer tests projection, clipping, negative tile coordinates,
long-segment splitting, ring stitching, geometry allowlisting, and bundled data.
The isolated motion/handling test checks foot-lock drift, alternating cadence,
knee loading and limb lengths, floor clearance, walking/jogging/stopping/reversal,
relaxed idle, rapid taps/restarts and 180-degree turns, pelvis/shoe continuity,
chest counter-rotation, collision-blocked gait, torque ramp, coasting, four-wheel braking,
gear changes, steering take-up/recentering, corner stability, and handbrake grip.
CI also rejects script errors explicitly, since Godot can log a runtime script
error without returning a failing exit code. World checks also exercise camera
obstruction recovery and collision-safe orbit interpolation. These checks do not establish
subjective game feel or substitute for Windows graphics/driver playtesting.

For a deterministic rendered animation study (not an interactive playtest):

```sh
godot --path . --resolution 960x640 --fixed-fps 60 --write-movie gait.avi --script tools/preview_gait.gd -- --loop
```

## Deliberate limitations / later work

- **Flat geography**: OSM supplies plan-view geometry. Terrain/elevation is not
  imported. Bridges/tunnels/freeway layers collapse onto the ground; this slice
  is intended for surface streets near downtown, not accurate freeway navigation.
- Roads are overlapping strips, not authored intersection topology; lane markings
  can overlap at junctions. Shoulders are visual, without raised curb collision.
  No lane rules, signals, one-way enforcement, rail geometry, or road furniture.
- Building courtyards (multipolygon inner rings) are filled. Incomplete/nonclosed
  footprints are skipped. No interiors, doors, navigation mesh, or precise façade
  reconstruction. Very large footprints need spatially split collision for city scale.
- Mesh generation and static collision creation are main-thread, one tile/frame.
  This bounds work but can still hitch on unusually dense tiles. Full-city scale
  should bake tile resources offline, use threaded loading, and add LOD/HLOD.
- **Inactive TODO scenes/scripts**: missions, NPCs, traffic AI, economy,
  persistence, and optional Steam/GodotSteam integration. They are not instantiated
  in the world. No accounts, saves, network/multiplayer, telemetry, or plugins.
- No audio or imported art. The vehicle and character are intentionally stylized.
- Windows export is unsigned. This is a prototype, not a signed installer.

## Attribution

Visible HUD credit and [ATTRIBUTION.md](ATTRIBUTION.md): **© OpenStreetMap
contributors**, geographic database under **ODbL 1.0**. Source code is **MIT**;
this does not relicense the OSM-derived data. There are no downloaded copyrighted
art assets, real business names, logos, or branded vehicles.

## Support

This is a free project. If it made your day a little better, you can leave an optional tip on [Ko-fi](https://ko-fi.com/probablyricky).
