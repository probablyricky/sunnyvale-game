#!/usr/bin/env python3
"""Fetch an OSM extract and emit metre-based Godot chunk data. Street names are kept
as road labels; shop, brand and other business names are never exported. Stdlib only."""
import argparse
import datetime as dt
import hashlib
import json
import math
from pathlib import Path
import re
import time
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_BBOX = (37.3640, -122.0475, 37.3910, -122.0135)
ENDPOINTS = ("https://overpass.kumi.systems/api/interpreter", "https://overpass-api.de/api/interpreter", "https://overpass.private.coffee/api/interpreter")
WIDTHS = {"motorway": 18, "motorway_link": 7, "trunk": 16, "trunk_link": 7, "primary": 15, "secondary": 13, "tertiary": 11, "residential": 8, "unclassified": 8, "living_street": 6, "service": 5, "pedestrian": 7}


def project(lat, lon, origin):
    return [(lon - origin[1]) * 111320 * math.cos(math.radians(origin[0])), -(lat - origin[0]) * 111320]


def number(value, fallback):
    match = re.match(r"^\s*(\d+(?:\.\d+)?)", str(value))
    return float(match[1]) if match else fallback


def split_segment(a, b, tile):
    """Clip exactly at every grid crossing; long roads never vanish with their midpoint."""
    cuts = {0.0, 1.0}
    for axis in (0, 1):
        low, high = sorted((a[axis], b[axis]))
        delta = b[axis] - a[axis]
        if abs(delta) > 1e-8:
            for grid in range(math.floor(low / tile) + 1, math.ceil(high / tile)):
                t = (grid * tile - a[axis]) / delta
                if 0 < t < 1:
                    cuts.add(t)
    ts = sorted(cuts)
    for start, end in zip(ts, ts[1:]):
        p = [a[i] + (b[i] - a[i]) * start for i in (0, 1)]
        q = [a[i] + (b[i] - a[i]) * end for i in (0, 1)]
        if math.dist(p, q) > .05:
            key = tuple(math.floor((p[i] + q[i]) / 2 / tile) for i in (0, 1))
            yield key, p, q, start * math.dist(a, b)


def clip_segment(a, b, bounds):
    lo, hi = 0.0, 1.0
    for axis in (0, 1):
        delta = b[axis] - a[axis]
        if abs(delta) < 1e-10:
            if not bounds[axis] <= a[axis] <= bounds[axis + 2]:
                return None
            continue
        p, q = sorted(((bounds[axis] - a[axis]) / delta, (bounds[axis + 2] - a[axis]) / delta))
        lo, hi = max(lo, p), min(hi, q)
        if hi <= lo:
            return None
    return ([a[i] + (b[i] - a[i]) * lo for i in (0, 1)], [a[i] + (b[i] - a[i]) * hi for i in (0, 1)])


def join_rings(parts):
    remaining = [list(p) for p in parts if len(p) > 1]
    rings = []
    while remaining:
        ring = remaining.pop()
        while ring[0] != ring[-1]:
            for index, part in enumerate(remaining):
                if ring[-1] in (part[0], part[-1]):
                    if part[-1] == ring[-1]:
                        part.reverse()
                    ring.extend(part[1:])
                    remaining.pop(index)
                    break
            else:
                break
        if ring[0] == ring[-1]:
            rings.append(ring)
    return rings


def convert(raw, bbox, tile=250):
    origin = [(bbox[0] + bbox[2]) / 2, (bbox[1] + bbox[3]) / 2]
    nw, se = project(bbox[2], bbox[1], origin), project(bbox[0], bbox[3], origin)
    bounds = [nw[0], nw[1], se[0], se[1]]
    nodes = {e["id"]: project(e["lat"], e["lon"], origin) for e in raw["elements"] if e["type"] == "node"}
    ways = {e["id"]: e for e in raw["elements"] if e["type"] == "way"}
    chunks, map_roads, candidates, all_labels = {}, [], [], []
    road_count, building_count = 0, 0

    def chunk(key):
        return chunks.setdefault(key, {"roads": [], "buildings": [], "labels": []})

    for way in ways.values():
        tags = way.get("tags", {})
        kind = tags.get("highway")
        if kind not in WIDTHS or tags.get("area") == "yes" or tags.get("access") == "private":
            continue
        width = min(28, max(3, number(tags.get("width"), max(WIDTHS[kind], number(tags.get("lanes"), 0) * 3.2))))
        points = [nodes[n] for n in way["nodes"] if n in nodes]
        offset = 0.0
        longest = None
        for a, b in zip(points, points[1:]):
            clipped = clip_segment(a, b, bounds)
            if not clipped:
                continue
            p, q = clipped
            map_roads.append([p, q, width])
            if longest is None or math.dist(p, q) > math.dist(*longest):
                longest = (p, q)
            if kind in ("residential", "tertiary", "secondary", "unclassified") and math.dist(p, q) > 12:
                candidates.append((math.dist([(p[0] + q[0]) / 2, (p[1] + q[1]) / 2], [0, 0]), p, q))
            for key, u, v, phase in split_segment(p, q, tile):
                chunk(key)["roads"].append({"a": u, "b": v, "width": width, "mark": kind not in ("service", "pedestrian", "living_street"), "phase": phase + offset})
            offset += math.dist(p, q)
        road_count += 1
        name = tags.get("name")
        if name and kind not in ("service", "footway", "path", "cycleway") and longest and math.dist(*longest) >= 30:
            p, q = longest
            mid = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
            if all(label["text"] != name or math.dist(label["at"], mid) > 120 for label in all_labels):
                label = {"text": name, "at": [round(mid[0], 2), round(mid[1], 2)], "angle": round(math.atan2(q[1] - p[1], q[0] - p[0]), 4), "width": width}
                all_labels.append(label)
                chunk(tuple(math.floor(c / tile) for c in mid))["labels"].append(label)

    relation_members = set()
    footprints = []
    for rel in raw["elements"]:
        if rel["type"] != "relation" or not rel.get("tags", {}).get("building"):
            continue
        outer = [m["ref"] for m in rel.get("members", []) if m["type"] == "way" and m.get("role", "outer") in ("", "outer") and m["ref"] in ways]
        rings = join_rings([ways[w]["nodes"] for w in outer])
        if rings:
            relation_members.update(outer)
            footprints.extend((rel["id"], ring, rel["tags"]) for ring in rings)
    footprints.extend((w["id"], w["nodes"], w["tags"]) for w in ways.values() if w.get("tags", {}).get("building") not in (None, "no") and w["id"] not in relation_members and w["nodes"][0] == w["nodes"][-1])
    for osm_id, refs, tags in footprints:
        if any(n not in nodes for n in refs):
            continue
        polygon = [nodes[n] for n in refs[:-1]]
        # Remove consecutive duplicate points before Godot's concave triangulation.
        polygon = [p for i, p in enumerate(polygon) if p != polygon[i - 1]]
        if len(polygon) < 3:
            continue
        center = [sum(p[i] for p in polygon) / len(polygon) for i in (0, 1)]
        if not bounds[0] <= center[0] <= bounds[2] or not bounds[1] <= center[1] <= bounds[3]:
            continue
        height = min(65, max(3, number(tags.get("height"), number(tags.get("building:levels"), 2) * 3.2)))
        chunk(tuple(math.floor(c / tile) for c in center))["buildings"].append({"id": osm_id, "points": polygon, "height": height, "style": osm_id % 6})
        building_count += 1
    if not candidates:
        raise ValueError("No suitable drivable spawn road in extract")
    _, a, b = min(candidates)
    direction = [b[i] - a[i] for i in (0, 1)]
    length = math.hypot(*direction)
    direction = [v / length for v in direction]
    # Start in the right lane, aligned with a real OSM road, not a guessed coordinate.
    spawn = [(a[0] + b[0]) / 2 - direction[1] * 1.8, (a[1] + b[1]) / 2 + direction[0] * 1.8]
    manifest = {"format": 1, "origin_lat_lon": origin, "bbox": bbox, "bounds": bounds, "tile_size": tile, "chunks": [f"{x}_{z}" for x, z in sorted(chunks)], "spawn": spawn, "heading": math.atan2(direction[0], direction[1]), "roads": map_roads, "stats": {"road_ways": road_count, "buildings": building_count, "chunks": len(chunks)}, "attribution": "© OpenStreetMap contributors · ODbL 1.0 · https://www.openstreetmap.org/copyright"}
    return manifest, chunks


def fetch(bbox, endpoint=None):
    box = ",".join(map(str, bbox))
    query = f'[out:json][timeout:30];(way["highway"]({box});way["building"]({box});relation["building"]({box}););(._;>;);out body;'
    errors = []
    for url in ([endpoint] if endpoint else ENDPOINTS):
        request = urllib.request.Request(url + "?" + urllib.parse.urlencode({"data": query}), headers={"User-Agent": "SunnyvaleGodotSlice/1.0 (educational OSM import)", "Accept": "application/json"})
        try:
            print(f"Fetching {url}", flush=True)
            with urllib.request.urlopen(request, timeout=45) as response:
                payload = response.read()
            raw = json.loads(payload)
            if raw.get("remark") or not raw.get("elements"):
                raise ValueError(raw.get("remark", "Empty Overpass response"))
            return raw, url
        except (OSError, ValueError) as exc:
            errors.append(f"{url}: {exc}")
            print(errors[-1], flush=True)
            time.sleep(1)
    if endpoint:
        raise RuntimeError("Custom Overpass endpoint failed.\n" + "\n".join(errors))
    print("Overpass unavailable; trying the official OSM map API for this small extract.", flush=True)
    return fetch_map_api(bbox)


def fetch_map_api(bbox):
    s, w, n, e = bbox
    if (n - s) * (e - w) > 0.0025:
        raise ValueError("OSM map API fallback is restricted to small extracts. Use Overpass or --input for a larger area.")
    # Dense city extracts exceed the map API's 50k-node response cap. Small,
    # sequential requests stay within that cap without hammering the service.
    rows, cols = math.ceil((n - s) / .009), math.ceil((e - w) / .009)
    merged = {}
    for row in range(rows):
        for col in range(cols):
            south, north = s + (n - s) * row / rows, s + (n - s) * (row + 1) / rows
            west, east = w + (e - w) * col / cols, w + (e - w) * (col + 1) / cols
            url = f"https://api.openstreetmap.org/api/0.6/map?bbox={west:.7f},{south:.7f},{east:.7f},{north:.7f}"
            print(f"Fetching OSM tile {row * cols + col + 1}/{rows * cols}", flush=True)
            request = urllib.request.Request(url, headers={"User-Agent": "SunnyvaleGodotSlice/1.0"})
            for attempt in range(3):
                try:
                    with urllib.request.urlopen(request, timeout=60) as response:
                        root = ET.fromstring(response.read())
                    break
                except (OSError, ET.ParseError):
                    if attempt == 2:
                        raise
                    time.sleep(2)
            for element in parse_map_xml(root):
                merged[(element["type"], element["id"])] = element
    return {"elements": list(merged.values()), "osm3s": {"timestamp_osm_base": dt.datetime.now(dt.timezone.utc).isoformat()}}, "https://api.openstreetmap.org/api/0.6/map (tiled)"


def parse_map_xml(root):
    for child in root:
        if child.tag not in ("node", "way", "relation"):
            continue
        element = {"type": child.tag, "id": int(child.attrib["id"])}
        if child.tag == "node":
            element.update(lat=float(child.attrib["lat"]), lon=float(child.attrib["lon"]))
        elif child.tag == "way":
            element["nodes"] = [int(nd.attrib["ref"]) for nd in child.findall("nd")]
        else:
            element["members"] = [{"type": m.attrib["type"], "ref": int(m.attrib["ref"]), "role": m.attrib.get("role", "")} for m in child.findall("member")]
        element["tags"] = {tag.attrib["k"]: tag.attrib["v"] for tag in child.findall("tag")}
        yield element


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bbox", type=float, nargs=4, default=DEFAULT_BBOX, metavar=("SOUTH", "WEST", "NORTH", "EAST"))
    parser.add_argument("--tile-size", type=int, default=250)
    parser.add_argument("--input", type=Path, help="Offline Overpass JSON instead of network fetch")
    parser.add_argument("--endpoint", help="Alternate trusted Overpass interpreter URL")
    parser.add_argument("--osm-api", action="store_true", help="Use the official small-area map API fallback directly")
    parser.add_argument("--output", type=Path, default=ROOT / "assets/map")
    parser.add_argument("--cache", type=Path, default=ROOT / "tools/cache/sunnyvale.osm.json")
    args = parser.parse_args()
    s, w, n, e = args.bbox
    if not (-90 <= s < n <= 90 and -180 <= w < e <= 180) or args.tile_size < 50:
        parser.error("Expected valid south west north east bbox and tile-size >= 50 metres")
    if args.input:
        raw, source = json.loads(args.input.read_text()), "offline Overpass JSON"
    else:
        raw, source = fetch_map_api(args.bbox) if args.osm_api else fetch(args.bbox, args.endpoint)
        args.cache.parent.mkdir(parents=True, exist_ok=True)
        args.cache.write_text(json.dumps(raw))
    manifest, chunks = convert(raw, args.bbox, args.tile_size)
    manifest["source"] = {"endpoint": source, "osm_base_timestamp": raw.get("osm3s", {}).get("timestamp_osm_base", "unknown"), "imported_utc": dt.datetime.now(dt.timezone.utc).isoformat(), "sha256": hashlib.sha256(json.dumps(raw, sort_keys=True).encode()).hexdigest()}
    chunk_dir = args.output / "chunks"
    chunk_dir.mkdir(parents=True, exist_ok=True)
    for old in chunk_dir.glob("*.json"):
        old.unlink()
    for (x, z), chunk_data in chunks.items():
        (chunk_dir / f"{x}_{z}.json").write_text(json.dumps(chunk_data, separators=(",", ":")))
    (args.output / "manifest.json").write_text(json.dumps(manifest, separators=(",", ":")))
    print(json.dumps(manifest["stats"], indent=2))
    print(f"Wrote {args.output}. Street names exported as labels; no business names or tags.")


if __name__ == "__main__":
    main()
