// Shared climate snowline model (Phase 4 consolidation).
// Single source of truth for climate_snow_lat_shift(), previously copy-pasted into
// map_3d_terrain / map_3d_road / map_3d_road_node (function copies) and inlined with
// slight variations in map_3d_building / map_3d_rock / map_3d_foliage(_lod1).
// Intentional unification deltas for the former inline sites: elevation lapse now
// uses elev_lapse(lat) (11..32) instead of a flat 34.0, and south_maritime applies
// everywhere (it was missing from building/rock/foliage copies). Effects are sub-degree
// latitude shifts of the seasonal snowline; verified by tests/capture_3d_seasons.gd.

float climate_snow_lat_shift(float lon, float real_lat, float elev, float hemi_w) {
	float atl_warm = smoothstep(-14.0, -4.0, lon) * (1.0 - smoothstep(8.0, 22.0, lon))
				   * smoothstep(36.0, 46.0, real_lat) * (1.0 - smoothstep(58.0, 68.0, real_lat)) * 9.5;
	float pac_warm = smoothstep(-136.0, -126.0, lon) * (1.0 - smoothstep(-120.0, -112.0, lon))
				   * smoothstep(38.0, 46.0, real_lat) * (1.0 - smoothstep(58.0, 66.0, real_lat)) * 6.5;
	float ea_monsoon = smoothstep(104.0, 118.0, lon) * (1.0 - smoothstep(138.0, 152.0, lon))
					 * smoothstep(28.0, 38.0, real_lat) * (1.0 - smoothstep(54.0, 66.0, real_lat)) * (-6.5);
	float eurasia_cont = smoothstep(24.0, 46.0, lon) * (1.0 - smoothstep(125.0, 145.0, lon))
					   * smoothstep(42.0, 54.0, real_lat) * (-4.5);
	float namer_cont = smoothstep(-112.0, -96.0, lon) * (1.0 - smoothstep(-76.0, -64.0, lon))
					 * smoothstep(37.0, 47.0, real_lat) * (-4.0);
	float sa_monsoon_warm = smoothstep(64.0, 76.0, lon) * (1.0 - smoothstep(108.0, 122.0, lon))
						  * smoothstep(4.0, 14.0, real_lat) * (1.0 - smoothstep(28.0, 35.0, real_lat))
						  * (1.0 - smoothstep(0.18, 0.36, elev)) * 12.0;
	float south_maritime = smoothstep(-32.0, -48.0, real_lat) * 4.5;
	float elev_lapse = mix(11.0, 32.0, smoothstep(37.0, 46.0, abs(real_lat)));
	return (atl_warm + pac_warm + ea_monsoon + eurasia_cont + namer_cont + sa_monsoon_warm + south_maritime) * (0.35 + 0.65 * hemi_w) - elev * elev_lapse;
}
