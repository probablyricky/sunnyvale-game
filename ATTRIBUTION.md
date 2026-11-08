# Map data / licensing

© [OpenStreetMap contributors](https://www.openstreetmap.org/copyright).
OpenStreetMap data is available under the [Open Database License (ODbL) 1.0](https://opendatacommons.org/licenses/odbl/1-0/).

The derived geographic database in `assets/map/` is distributed under ODbL 1.0.
Its local-metre road coordinates and building footprints are derived from OSM;
generated geometry is a produced work. Preserve this notice and visible OSM
attribution when redistributing. Changes to a publicly used/distributed derivative
database must satisfy ODbL's share-alike requirements. See the linked license.

`assets/map/manifest.json` records the bounds, source endpoint, source timestamp,
import time, and source JSON digest. No business names, brands, addresses, signs,
or logos are exported into the runtime database. OSM feature IDs are retained
for provenance, deterministic styling, and debugging, not displayed as names.

All meshes, vehicle/character models, trees, and HUD are procedural or Godot
primitives. There are no downloaded art assets, textures, fonts, or audio.
The fallback font supplied by Godot is used without bundling another font.

Project source code is MIT licensed (see LICENSE); that does **not** relicense
the OSM-derived database. Windows exports include Godot engine code, which is
MIT licensed; see https://godotengine.org/license/ and the engine's third-party
notices at https://github.com/godotengine/godot/blob/4.4.1-stable/COPYRIGHT.txt.
