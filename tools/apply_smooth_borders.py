"""In-place geometry-only border smoother & resampler for world.json, world_atlas.png, and provinces.bin.

Preserves 100% of all enriched economic/population/resource/diplomacy/scenario metadata in
assets/data/world.json while replacing only polygon & hole geometries with watertight,
sub-pixel C1 smoothed shared-edge contours.
"""

from __future__ import annotations

import json
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image
from shapely.geometry import Point

Image.MAX_IMAGE_PIXELS = None

TOOLS_DIR = Path(__file__).resolve().parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import atlas_renderer
import border_smoother
import build_provinces
import build_world
from world_spec import OUT_ATLAS, OUT_JSON, OUT_NOTES, locate_game_root, px_to_lonlat


def main() -> None:
    t0 = time.perf_counter()
    src = locate_game_root()
    print(f"[smooth] Source directory: {src}")

    doc = json.loads(OUT_JSON.read_text(encoding="utf-8"))
    regions = doc["regions"]
    rids = [str(r["id"]) for r in regions]
    n_reg = len(rids)

    img = np.asarray(Image.open(src / "map_data" / "provinces.png").convert("RGB"), dtype=np.uint32)
    codes = (img[:, :, 0] << 16) | (img[:, :, 1] << 8) | img[:, :, 2]

    state_meta, _, _, _ = build_world._parse_state_regions(src)
    instances, _ = build_world._build_state_instances(src, state_meta, codes)
    inst_by_rid = {str(inst["id"]): inst for inst in instances}
    missing = [rid for rid in rids if rid not in inst_by_rid]
    if missing:
        raise RuntimeError(f"Missing {len(missing)} region IDs from source: {missing[:5]}")

    lut = np.full(1 << 24, -1, dtype=np.int32)
    for ridx, rid in enumerate(rids):
        for hx in inst_by_rid[rid]["provs"]:
            lut[int(hx)] = ridx
    label_grid = lut[codes]

    geoms, stats = border_smoother.vectorize_smooth_coverage(
        label_grid,
        n_reg,
        px_to_lonlat,
        rdp_pre_px=0.88,
        rdp_post_px=0.22,
        chaikin_cut1=1.85,
        chaikin_cut2=1.05,
        straight_pin_px=16.0,
    )
    print(
        f"[smooth] Vectorized smooth coverage in {time.perf_counter() - t0:.2f}s: "
        f"{stats['chains']} chains (smooth={stats['smooth']}, mild={stats['mild']}, rdp={stats['rdp']}, raw={stats['raw']})"
    )

    coord_count = 0
    nudged_centers = 0
    for ridx, reg in enumerate(regions):
        geom = geoms[ridx]
        exteriors, holes, fallback_center = build_world._extract_rings_and_center(geom)
        if not exteriors:
            raise RuntimeError(f"Empty geometry produced for region {reg['id']}")
        reg["polygons"] = exteriors
        if holes:
            reg["holes"] = holes
        elif "holes" in reg:
            del reg["holes"]
        # Preserve existing label center unless it fell outside the smoothed polygon
        old_c = reg.get("center")
        if old_c and len(old_c) == 2:
            if not geom.buffer(0.002).contains(Point(float(old_c[0]), float(old_c[1]))):
                reg["center"] = fallback_center
                nudged_centers += 1
        else:
            reg["center"] = fallback_center
        coord_count += sum(len(ring) for ring in exteriors) + sum(len(ring) for ring in holes)

    doc["meta"]["coord_count"] = coord_count
    OUT_JSON.write_text(json.dumps(doc, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    build_world._write_world_notes(doc)
    print(
        f"[smooth] Updated {OUT_JSON.name} ({OUT_JSON.stat().st_size / 1048576:.2f} MB) | "
        f"coords={coord_count}, nudged_centers={nudged_centers}"
    )

    # Re-render antialiased 8192x3616 2D parchment atlas aligned pixel-for-pixel with smoothed world.json
    t1 = time.perf_counter()
    atlas_renderer.render_atlas(doc, OUT_ATLAS, source_dir=src)
    print(f"[smooth] Rendered antialiased {OUT_ATLAS.name} ({OUT_ATLAS.stat().st_size / 1048576:.2f} MB) in {time.perf_counter() - t1:.2f}s")

    # Re-compile smooth 40k+ micro-provinces into assets/data/provinces.bin
    t2 = time.perf_counter()
    build_provinces.build_provinces(src)
    print(f"[smooth] Rebuilt provinces.bin in {time.perf_counter() - t2:.2f}s (total {time.perf_counter() - t0:.2f}s)")


if __name__ == "__main__":
    main()
