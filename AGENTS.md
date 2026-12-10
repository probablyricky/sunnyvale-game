# Golden Hour (sunnyvale-game)

Godot 4 driving + walking technical slice streaming real OpenStreetMap data of Sunnyvale, CA into runtime geometry. GDScript only, Godot 4.4.1+ standard (non-.NET).

## Commands
- `python3 -m unittest discover -s tests -v` — importer regression tests (pure Python stdlib)
- `godot --headless --path . --editor --import --quit` — import check
- `godot --headless --path . --fixed-fps 60 --script tests/smoke.gd` — physics smoke test
- `godot --headless --path . --fixed-fps 60 --script tests/motion.gd` — locomotion regressions
- Godot binary on Devin VMs: `/home/ubuntu/.local/share/godot-tools/Godot_v4.4.1-stable_linux.x86_64`
- Reject SCRIPT ERROR/ERROR lines in output even when exit code is 0

## Conventions
- Map data is bundled in `assets/map/` — do NOT fetch OSM for setup or tests
- `scripts/` GDScript logic, `scenes/` scene assemblies, `tools/` Python OSM importer
- OSM data is ODbL 1.0 licensed — see ATTRIBUTION.md
