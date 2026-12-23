class_name ChunkBuilder
extends Node2D

const PX_PER_METER := 68.0
const GROUND_BASE_Y := 690.0

# Biome definitions (cycle endlessly with escalating intensity)
const BIOMES := [
	{
		"name": "Viridian Gloam",
		"sky_top": Color(0.035, 0.03, 0.11, 1.0),
		"sky_mid": Color(0.12, 0.08, 0.28, 1.0),
		"sky_hor": Color(0.26, 0.17, 0.46, 1.0),
		"accent": Color(0.32, 1.35, 1.45, 1.0),
		"rock_dark": Color(0.065, 0.055, 0.125, 1.0),
		"rock_mid": Color(0.13, 0.105, 0.23, 1.0),
		"turf_body": Color(0.12, 0.34, 0.38, 1.0),
		"turf_rim": Color(0.42, 1.75, 1.65, 1.0),
		"flora_primary": Color(0.35, 1.65, 1.55, 0.92),
		"flora_secondary": Color(0.88, 0.46, 1.35, 0.88),
	},
	{
		"name": "Sunken Prism Caverns",
		"sky_top": Color(0.02, 0.045, 0.12, 1.0),
		"sky_mid": Color(0.05, 0.14, 0.30, 1.0),
		"sky_hor": Color(0.11, 0.32, 0.52, 1.0),
		"accent": Color(0.42, 1.55, 2.15, 1.0),
		"rock_dark": Color(0.045, 0.075, 0.14, 1.0),
		"rock_mid": Color(0.09, 0.16, 0.28, 1.0),
		"turf_body": Color(0.12, 0.36, 0.52, 1.0),
		"turf_rim": Color(0.55, 1.85, 2.35, 1.0),
		"flora_primary": Color(0.52, 1.85, 2.35, 0.92),
		"flora_secondary": Color(0.42, 2.05, 1.45, 0.88),
	},
	{
		"name": "Emberglass Citadel",
		"sky_top": Color(0.07, 0.025, 0.08, 1.0),
		"sky_mid": Color(0.22, 0.07, 0.18, 1.0),
		"sky_hor": Color(0.48, 0.20, 0.24, 1.0),
		"accent": Color(2.05, 1.15, 0.42, 1.0),
		"rock_dark": Color(0.09, 0.05, 0.09, 1.0),
		"rock_mid": Color(0.19, 0.10, 0.16, 1.0),
		"turf_body": Color(0.38, 0.20, 0.18, 1.0),
		"turf_rim": Color(2.15, 1.28, 0.45, 1.0),
		"flora_primary": Color(2.15, 1.35, 0.45, 0.92),
		"flora_secondary": Color(1.75, 0.45, 0.78, 0.88),
	},
	{
		"name": "Astral Meridian",
		"sky_top": Color(0.025, 0.02, 0.09, 1.0),
		"sky_mid": Color(0.10, 0.09, 0.28, 1.0),
		"sky_hor": Color(0.24, 0.26, 0.54, 1.0),
		"accent": Color(1.45, 1.65, 2.35, 1.0),
		"rock_dark": Color(0.05, 0.05, 0.12, 1.0),
		"rock_mid": Color(0.12, 0.13, 0.26, 1.0),
		"turf_body": Color(0.22, 0.28, 0.48, 1.0),
		"turf_rim": Color(1.65, 1.95, 2.45, 1.0),
		"flora_primary": Color(1.45, 2.05, 2.45, 0.92),
		"flora_secondary": Color(2.15, 1.65, 0.68, 0.88),
	},
]

var decks: Array[Dictionary] = []
var monoliths: Array[Dictionary] = []
var low_arches: Array[Dictionary] = []
var air_hazards: Array[Dictionary] = []
var updrafts: Array[Dictionary] = []
var motes: Array[Dictionary] = []
var shrines: Array[Dictionary] = []
var hint_signs: Array[Dictionary] = []
var pb_banner: Dictionary = {}

var next_spawn_x: float = 0.0
var last_end_y: float = GROUND_BASE_Y
var chunk_index: int = 0
var run_start_x: float = 420.0
var time_sec: float = 0.0
var show_hints: bool = false

var _rng := RandomNumberGenerator.new()
var _updraft_shader: Shader
var _white_tex: ImageTexture
var _orb_tex: ImageTexture
var _star_tex: ImageTexture
var _beam_nodes: Array[Dictionary] = []
var _pb_spawned: bool = false


func _ready() -> void:
	_updraft_shader = load("res://shaders/waterfall_beam.gdshader")
	_white_tex = ProceduralTextures.get_white_texture()
	_orb_tex = ProceduralTextures.get_soft_orb_texture(64)
	_star_tex = ProceduralTextures.get_star_flare_texture(64)


func reset_world(seed_val: int = 0) -> void:
	if seed_val == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_val

	decks.clear()
	monoliths.clear()
	low_arches.clear()
	air_hazards.clear()
	updrafts.clear()
	motes.clear()
	shrines.clear()
	hint_signs.clear()
	pb_banner = {}
	_pb_spawned = false

	for bn in _beam_nodes:
		if is_instance_valid(bn["node"]):
			(bn["node"] as Node).queue_free()
	_beam_nodes.clear()

	chunk_index = 0
	last_end_y = GROUND_BASE_Y
	next_spawn_x = -500.0

	# Opening Overlook Platform (Title + immediate launchpad)
	_add_spline_deck([
		Vector2(-500.0, GROUND_BASE_Y),
		Vector2(420.0, GROUND_BASE_Y),
		Vector2(980.0, GROUND_BASE_Y - 8.0),
		Vector2(1420.0, GROUND_BASE_Y - 18.0),
	], 0, 560.0, false)
	next_spawn_x = 1420.0
	last_end_y = GROUND_BASE_Y - 18.0

	while next_spawn_x < 4800.0:
		_generate_next_chunk()
	queue_redraw()


func get_distance_m(world_x: float) -> float:
	return maxf(0.0, (world_x - run_start_x) / PX_PER_METER)


func get_biome_index_at_x(world_x: float) -> int:
	var dist_m := get_distance_m(world_x)
	return int(floor(dist_m / 350.0))


func get_biome_dict_at_x(world_x: float) -> Dictionary:
	var idx := get_biome_index_at_x(world_x) % BIOMES.size()
	return BIOMES[idx]


func update_streaming(delta: float, player_x: float) -> void:
	time_sec += delta
	while next_spawn_x < player_x + 3400.0:
		_generate_next_chunk()

	# Cull objects well behind camera
	var cull_x := player_x - 1900.0
	while decks.size() > 0 and float(decks[0]["max_x"]) < cull_x:
		decks.pop_front()
	while monoliths.size() > 0 and float(monoliths[0]["x"]) + 120.0 < cull_x:
		monoliths.pop_front()
	while low_arches.size() > 0 and float(low_arches[0]["x1"]) < cull_x:
		low_arches.pop_front()
	while air_hazards.size() > 0 and float(air_hazards[0]["pos"].x) + 120.0 < cull_x:
		air_hazards.pop_front()
	while updrafts.size() > 0 and float(updrafts[0]["rect"].end.x) < cull_x:
		updrafts.pop_front()
	while motes.size() > 0 and float(motes[0]["pos"].x) < cull_x:
		motes.pop_front()
	while shrines.size() > 0 and float(shrines[0]["pos"].x) + 200.0 < cull_x:
		shrines.pop_front()
	while hint_signs.size() > 0 and float(hint_signs[0]["pos"].x) + 300.0 < cull_x:
		hint_signs.pop_front()

	var bi := _beam_nodes.size() - 1
	while bi >= 0:
		if float(_beam_nodes[bi]["max_x"]) < cull_x:
			if is_instance_valid(_beam_nodes[bi]["node"]):
				(_beam_nodes[bi]["node"] as Node).queue_free()
			_beam_nodes.remove_at(bi)
		bi -= 1

	# Animate oscillating eclipse hazards
	for ah in air_hazards:
		if float(ah["amp"]) > 0.5:
			var base_p: Vector2 = ah["base_pos"]
			ah["pos"] = base_p + Vector2(0.0, sin(time_sec * float(ah["freq"]) + float(ah["phase"])) * float(ah["amp"]))

	# Update collapsing crystal bridges
	for d in decks:
		if bool(d["crystal_triggered"]) and not bool(d["collapsed"]):
			d["collapse_timer"] = float(d["collapse_timer"]) - delta
			if float(d["collapse_timer"]) <= 0.0:
				d["collapsed"] = true

	queue_redraw()


# Exact multi-tier surface query: finds highest valid deck crossed or stood upon
func query_ground(prev_foot: Vector2, next_foot: Vector2, grounded_prev: bool) -> Dictionary:
	var best := {"hit": false, "y": 99999.0, "slope": 0.0, "deck": {}}
	var snap_margin := 26.0 if grounded_prev else 14.0

	for d in decks:
		if bool(d["collapsed"]):
			continue
		if next_foot.x < float(d["min_x"]) or next_foot.x > float(d["max_x"]):
			continue
		var sample := _eval_deck_at(d, next_foot.x)
		var surf_y: float = sample["y"]
		var prev_sample := _eval_deck_at(d, clampf(prev_foot.x, float(d["min_x"]), float(d["max_x"])))
		var prev_surf_y: float = prev_sample["y"]

		# Valid landing/tracking if previously above (within tolerance) and now at/below + snap_margin
		var was_above := prev_foot.y <= prev_surf_y + 22.0
		var close_enough := next_foot.y >= surf_y - snap_margin and next_foot.y <= surf_y + 52.0
		var crossed := prev_foot.y <= prev_surf_y + 16.0 and next_foot.y >= surf_y - (snap_margin if grounded_prev else 3.0)

		if (grounded_prev and was_above and close_enough) or (not grounded_prev and crossed):
			if surf_y < float(best["y"]):
				best["hit"] = true
				best["y"] = surf_y
				best["slope"] = sample["slope"]
				best["deck"] = d

	return best


func get_highest_surface_y_near(world_x: float) -> float:
	var best_y := 99999.0
	for d in decks:
		if bool(d["collapsed"]):
			continue
		if world_x >= float(d["min_x"]) and world_x <= float(d["max_x"]):
			var s := _eval_deck_at(d, world_x)
			best_y = minf(best_y, float(s["y"]))
	return best_y


func find_rescue_ledge(from_x: float) -> Vector2:
	for d in decks:
		if bool(d["collapsed"]):
			continue
		if float(d["max_x"]) > from_x + 220.0:
			var rx := clampf(maxf(from_x + 140.0, float(d["min_x"]) + 90.0), float(d["min_x"]) + 60.0, float(d["max_x"]) - 90.0)
			var s := _eval_deck_at(d, rx)
			return Vector2(rx, float(s["y"]) - 12.0)
	return Vector2(from_x + 240.0, GROUND_BASE_Y - 40.0)


func _eval_deck_at(d: Dictionary, x: float) -> Dictionary:
	var pts: PackedVector2Array = d["pts"]
	var n := pts.size()
	if x <= pts[0].x:
		var sl0 := atan2(pts[1].y - pts[0].y, maxf(1.0, pts[1].x - pts[0].x))
		return {"y": pts[0].y, "slope": sl0}
	if x >= pts[n - 1].x:
		var sl1 := atan2(pts[n - 1].y - pts[n - 2].y, maxf(1.0, pts[n - 1].x - pts[n - 2].x))
		return {"y": pts[n - 1].y, "slope": sl1}

	# Binary search on monotonic x spline samples
	var lo := 0
	var hi := n - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if pts[mid].x <= x:
			lo = mid
		else:
			hi = mid

	var p0 := pts[lo]
	var p1 := pts[hi]
	var dx := maxf(0.001, p1.x - p0.x)
	var t := clampf((x - p0.x) / dx, 0.0, 1.0)
	return {
		"y": lerpf(p0.y, p1.y, t),
		"slope": atan2(p1.y - p0.y, dx),
	}


func _generate_next_chunk() -> void:
	var dist_m := get_distance_m(next_spawn_x)
	var biome_num := int(floor(dist_m / 350.0))
	var biome_idx := biome_num % BIOMES.size()
	var local_m := fmod(dist_m, 350.0)

	# Check Personal Best physical marker
	if not _pb_spawned and SaveManager.best_distance_m >= 25.0:
		var pb_x := run_start_x + SaveManager.best_distance_m * PX_PER_METER
		if pb_x >= next_spawn_x - 200.0 and pb_x <= next_spawn_x + 1600.0:
			pb_banner = {
				"x": pb_x,
				"dist_m": SaveManager.best_distance_m,
				"passed": false,
			}
			_pb_spawned = true

	# Onboarding Phase (first 235m on every run: brisk, super fun, teaches by play!)
	if chunk_index == 0:
		_build_onboarding_leap_slide(biome_idx)
	elif chunk_index == 1:
		_build_onboarding_zephyr_updraft(biome_idx)
	elif chunk_index == 2:
		_build_onboarding_bastion_slope_smash(biome_idx)
	elif local_m >= 285.0 and dist_m >= 285.0:
		_build_sanctuary_vista(biome_idx, biome_num + 1)
	else:
		# Pick dynamic setpiece weighted by intensity so pacing flows between action & choice
		var difficulty := clampf((dist_m - 180.0) / 950.0, 0.0, 1.0)
		var roll := _rng.randi_range(0, 5)
		match roll:
			0:
				_build_slope_smash_alley(biome_idx, difficulty)
			1:
				_build_split_canopy_viaduct(biome_idx, difficulty)
			2:
				_build_updraft_canyon_weave(biome_idx, difficulty)
			3:
				_build_briar_sprint_gauntlet(biome_idx, difficulty)
			4:
				_build_crystal_cascade_run(biome_idx, difficulty)
			_:
				_build_chimera_tri_combo(biome_idx, difficulty)

	chunk_index += 1


func _build_onboarding_leap_slide(biome_idx: int) -> void:
	var x0 := next_spawn_x
	var y0 := clampf(last_end_y, 580.0, 720.0)

	# Scenic gap leap -> smooth landing -> low crimson briar arch (Slide or Bastion!)
	var gap := 215.0
	_spawn_mote_arc(Vector2(x0 - 30.0, y0 - 38.0), Vector2(x0 + gap + 40.0, y0 - 48.0), 68.0, 5)
	if not SaveManager.tutorial_completed:
		hint_signs.append({"pos": Vector2(x0 - 90.0, y0 - 125.0), "text": "[SPACE / W] LEAP ACROSS CHASMS", "col": Color(0.55, 2.0, 2.2)})

	var x1 := x0 + gap
	var y1 := y0 - 14.0
	var deck := _add_spline_deck([
		Vector2(x1, y1),
		Vector2(x1 + 380.0, y1 - 6.0),
		Vector2(x1 + 880.0, y1 + 12.0),
		Vector2(x1 + 1320.0, y1 + 4.0),
	], biome_idx, 560.0, false)

	var arch_x0 := x1 + 520.0
	var arch_x1 := x1 + 780.0
	_add_low_arch(deck, arch_x0, arch_x1)
	_spawn_mote_line(deck, arch_x0 - 40.0, arch_x1 + 40.0, 22.0, 5)
	if not SaveManager.tutorial_completed:
		hint_signs.append({"pos": Vector2(arch_x0 - 80.0, y1 - 135.0), "text": "[S / DOWN] SLIDE LOW  or  [3] PANGOLIN", "col": Color(2.2, 0.85, 1.15)})

	next_spawn_x = x1 + 1320.0
	last_end_y = y1 + 4.0


func _build_onboarding_zephyr_updraft(biome_idx: int) -> void:
	var x0 := next_spawn_x
	var y0 := last_end_y

	# Wide scenic thermal canyon with Emerald Updraft lifting up to elevated cliff
	var chasm_w := 560.0
	var target_y := clampf(y0 - 115.0, 470.0, 650.0)
	_add_updraft(Rect2(x0 + 140.0, target_y - 210.0, 250.0, 740.0))
	_spawn_mote_arc(Vector2(x0 + 50.0, y0 - 45.0), Vector2(x0 + chasm_w + 30.0, target_y - 45.0), 95.0, 7)
	hint_signs.append({
		"pos": Vector2(x0 + 40.0, y0 - 145.0),
		"text": "[2 / K] LUNA MOTH — GLIDE & RIDE UPDRAFTS",
		"col": Color(0.45, 2.15, 1.75),
	})

	var x1 := x0 + chasm_w
	var deck := _add_spline_deck([
		Vector2(x1, target_y),
		Vector2(x1 + 360.0, target_y - 12.0),
		Vector2(x1 + 760.0, target_y + 18.0),
	], biome_idx, 620.0, false)
	_spawn_mote_line(deck, x1 + 120.0, x1 + 600.0, 34.0, 5)

	next_spawn_x = x1 + 760.0
	last_end_y = target_y + 18.0


func _build_onboarding_bastion_slope_smash(biome_idx: int) -> void:
	var x0 := next_spawn_x
	var y0 := last_end_y
	var y_bottom := clampf(y0 + 165.0, 620.0, 770.0)

	# Thrilling steep golden downhill slope into two Fractured Monoliths!
	var deck := _add_spline_deck([
		Vector2(x0 - 20.0, y0),
		Vector2(x0 + 240.0, y0 + 55.0),
		Vector2(x0 + 620.0, y_bottom - 10.0),
		Vector2(x0 + 1140.0, y_bottom),
		Vector2(x0 + 1540.0, y_bottom - 28.0),
	], biome_idx, 580.0, false)

	hint_signs.append({
		"pos": Vector2(x0 + 180.0, y0 - 115.0),
		"text": "[3 / L] PANGOLIN — BOOST SLOPES & SHATTER WALLS!",
		"col": Color(2.4, 1.65, 0.45),
	})
	_spawn_mote_line(deck, x0 + 120.0, x0 + 580.0, 28.0, 6)
	_add_monolith_on_deck(deck, x0 + 780.0, 128.0)
	_add_monolith_on_deck(deck, x0 + 1160.0, 134.0)

	next_spawn_x = x0 + 1540.0
	last_end_y = y_bottom - 28.0


func _build_slope_smash_alley(biome_idx: int, diff: float) -> void:
	var x0 := next_spawn_x + 190.0
	var y0 := clampf(last_end_y - 35.0, 500.0, 640.0)
	var y_low := clampf(y0 + 175.0, 650.0, 780.0)

	_spawn_mote_arc(Vector2(next_spawn_x - 20.0, last_end_y - 40.0), Vector2(x0 + 30.0, y0 - 36.0), 65.0, 4)

	var deck := _add_spline_deck([
		Vector2(x0, y0),
		Vector2(x0 + 380.0, y0 + 95.0),
		Vector2(x0 + 760.0, y_low),
		Vector2(x0 + 1360.0, y_low + 8.0),
		Vector2(x0 + 1720.0, y_low - 46.0), # Launch lip at end!
	], biome_idx, 560.0, false)

	_spawn_mote_line(deck, x0 + 80.0, x0 + 620.0, 26.0, 6)
	_add_monolith_on_deck(deck, x0 + 820.0, 132.0)
	if diff > 0.15:
		_add_monolith_on_deck(deck, x0 + 1180.0, 138.0)
	if diff > 0.55:
		_add_low_arch(deck, x0 + 1340.0, x0 + 1540.0)

	next_spawn_x = x0 + 1720.0
	last_end_y = y_low - 46.0


func _build_split_canopy_viaduct(biome_idx: int, diff: float) -> void:
	# Multi-route choice!
	# HIGH ROUTE: Updraft + High Sky-Viaduct packed with Lumen Motes + Aerial Weave
	# LOW ROUTE: Fast cavern trench with Fractured Monolith + Briar Slide
	var x0 := next_spawn_x + 210.0
	var y_mid := clampf(last_end_y, 580.0, 710.0)
	var y_low := clampf(y_mid + 85.0, 660.0, 785.0)
	var y_high := y_low - 265.0

	_add_updraft(Rect2(next_spawn_x + 40.0, y_high - 120.0, 190.0, 560.0))

	# Low cavern deck
	var low_deck := _add_spline_deck([
		Vector2(x0, y_low),
		Vector2(x0 + 480.0, y_low + 18.0),
		Vector2(x0 + 1050.0, y_low - 8.0),
		Vector2(x0 + 1560.0, y_mid),
	], biome_idx, 520.0, false)
	_add_monolith_on_deck(low_deck, x0 + 440.0, 128.0)
	_add_low_arch(low_deck, x0 + 860.0, x0 + 1120.0)
	_spawn_mote_line(low_deck, x0 + 580.0, x0 + 1100.0, 24.0, 5)

	# High sky-bridge deck (thinner floating stone/crystal viaduct!)
	var high_deck := _add_spline_deck([
		Vector2(x0 + 120.0, y_high),
		Vector2(x0 + 560.0, y_high - 18.0),
		Vector2(x0 + 1060.0, y_high + 10.0),
	], biome_idx, 68.0, diff > 0.45)
	_spawn_mote_line(high_deck, x0 + 180.0, x0 + 1000.0, 38.0, 9, true)
	if diff > 0.25:
		_add_air_hazard(Vector2(x0 + 620.0, y_high - 98.0), 26.0, 18.0, 2.4)

	next_spawn_x = x0 + 1560.0
	last_end_y = y_mid


func _build_updraft_canyon_weave(biome_idx: int, diff: float) -> void:
	var x0 := next_spawn_x
	var y0 := last_end_y
	var canyon_w := 820.0 + diff * 180.0
	var y1 := clampf(y0 - 65.0, 520.0, 690.0)

	# Two thermal geysers across a majestic abyssal chasm with thorn clusters framing the flight lane
	_add_updraft(Rect2(x0 + 150.0, y1 - 240.0, 210.0, 760.0))
	_add_updraft(Rect2(x0 + canyon_w * 0.56, y1 - 250.0, 220.0, 760.0))

	var mid_x := x0 + canyon_w * 0.44
	var lane_y := lerpf(y0, y1, 0.5) - 95.0
	# Frame above and below the optimal glide arc so weaving feels thrilling & readable
	_add_air_hazard(Vector2(mid_x, lane_y - 115.0), 30.0, 16.0 if diff > 0.3 else 0.0, 2.1)
	if diff > 0.2:
		_add_air_hazard(Vector2(mid_x + 150.0, lane_y + 115.0), 28.0, 14.0, 2.5)

	_spawn_mote_arc(Vector2(x0 + 60.0, y0 - 55.0), Vector2(x0 + canyon_w - 40.0, y1 - 55.0), 110.0, 8, true)

	var x1 := x0 + canyon_w
	var land_deck := _add_spline_deck([
		Vector2(x1, y1),
		Vector2(x1 + 420.0, y1 + 24.0),
		Vector2(x1 + 880.0, y1 + 10.0),
	], biome_idx, 580.0, false)
	if diff > 0.35:
		_add_monolith_on_deck(land_deck, x1 + 520.0, 128.0)

	next_spawn_x = x1 + 880.0
	last_end_y = y1 + 10.0


func _build_briar_sprint_gauntlet(biome_idx: int, diff: float) -> void:
	var x0 := next_spawn_x + 185.0
	var y0 := clampf(last_end_y + 20.0, 560.0, 720.0)

	var deck1 := _add_spline_deck([
		Vector2(x0, y0),
		Vector2(x0 + 420.0, y0 - 16.0),
		Vector2(x0 + 840.0, y0 - 8.0),
	], biome_idx, 540.0, false)
	_add_low_arch(deck1, x0 + 260.0, x0 + 520.0)
	_spawn_mote_line(deck1, x0 + 220.0, x0 + 560.0, 20.0, 5)

	var gap := 235.0 + diff * 45.0
	var x2 := x0 + 840.0 + gap
	var y2 := clampf(y0 - 28.0, 540.0, 710.0)
	_spawn_mote_arc(Vector2(x0 + 810.0, y0 - 44.0), Vector2(x2 + 30.0, y2 - 44.0), 78.0, 5)

	var deck2 := _add_spline_deck([
		Vector2(x2, y2),
		Vector2(x2 + 460.0, y2 + 42.0),
		Vector2(x2 + 980.0, y2 + 34.0),
	], biome_idx, 540.0, false)
	_add_monolith_on_deck(deck2, x2 + 560.0, 130.0)

	next_spawn_x = x2 + 980.0
	last_end_y = y2 + 34.0


func _build_crystal_cascade_run(biome_idx: int, diff: float) -> void:
	# Shimmering fragile crystal span over a glowing lower canyon!
	# Sprint/glide across high OR Meteor-Slam through crystal to smash bonus monoliths below!
	var x0 := next_spawn_x + 195.0
	var y_high := clampf(last_end_y - 30.0, 520.0, 640.0)
	var y_low := y_high + 175.0

	var crystal_deck := _add_spline_deck([
		Vector2(x0, y_high),
		Vector2(x0 + 360.0, y_high + 6.0),
		Vector2(x0 + 720.0, y_high - 4.0),
	], biome_idx, 54.0, true)
	_spawn_mote_line(crystal_deck, x0 + 90.0, x0 + 650.0, 36.0, 6)

	var lower_deck := _add_spline_deck([
		Vector2(x0 - 40.0, y_low),
		Vector2(x0 + 540.0, y_low + 26.0),
		Vector2(x0 + 1180.0, y_low - 14.0),
		Vector2(x0 + 1580.0, y_high + 40.0),
	], biome_idx, 520.0, false)
	_add_monolith_on_deck(lower_deck, x0 + 620.0, 126.0)
	if diff > 0.3:
		_add_monolith_on_deck(lower_deck, x0 + 960.0, 126.0)
	_add_updraft(Rect2(x0 + 1240.0, y_high - 120.0, 180.0, 420.0))

	next_spawn_x = x0 + 1580.0
	last_end_y = y_high + 40.0


func _build_chimera_tri_combo(biome_idx: int, diff: float) -> void:
	# Signature speedrunner showcase: Slope Smash -> Cliff Lip Updraft Glide -> Slide Landing!
	var x0 := next_spawn_x + 175.0
	var y0 := clampf(last_end_y - 25.0, 520.0, 650.0)
	var y_dip := y0 + 135.0

	var ramp_deck := _add_spline_deck([
		Vector2(x0, y0),
		Vector2(x0 + 360.0, y_dip),
		Vector2(x0 + 820.0, y_dip - 16.0),
	], biome_idx, 560.0, false)
	_add_monolith_on_deck(ramp_deck, x0 + 540.0, 132.0)

	var chasm := 480.0 + diff * 110.0
	_add_updraft(Rect2(x0 + 820.0 + chasm * 0.36, y_dip - 260.0, 200.0, 680.0))
	if diff > 0.25:
		_add_air_hazard(Vector2(x0 + 820.0 + chasm * 0.62, y_dip - 165.0), 27.0, 15.0, 2.6)
	_spawn_mote_arc(Vector2(x0 + 800.0, y_dip - 55.0), Vector2(x0 + 820.0 + chasm, y0 - 45.0), 95.0, 7, true)

	var x2 := x0 + 820.0 + chasm
	var land_deck := _add_spline_deck([
		Vector2(x2, y0),
		Vector2(x2 + 460.0, y0 + 8.0),
		Vector2(x2 + 920.0, y0 - 6.0),
	], biome_idx, 560.0, false)
	_add_low_arch(land_deck, x2 + 320.0, x2 + 570.0)

	next_spawn_x = x2 + 920.0
	last_end_y = y0 - 6.0


func _build_sanctuary_vista(biome_idx: int, next_biome_num: int) -> void:
	# Moment to breathe, celebrate biome completion, heal +1 Spirit Flame, and soak in vista!
	var x0 := next_spawn_x + 170.0
	var y0 := clampf(last_end_y, 580.0, 680.0)
	var next_b_idx := next_biome_num % BIOMES.size()

	var deck := _add_spline_deck([
		Vector2(x0, y0),
		Vector2(x0 + 480.0, y0 - 22.0),
		Vector2(x0 + 1060.0, y0 - 22.0),
		Vector2(x0 + 1560.0, y0 - 8.0),
	], next_b_idx, 580.0, false)

	var shrine_x := x0 + 760.0
	var sy := float(_eval_deck_at(deck, shrine_x)["y"])
	shrines.append({
		"pos": Vector2(shrine_x, sy),
		"biome_name": BIOMES[next_b_idx]["name"],
		"biome_num": next_biome_num + 1,
		"activated": false,
	})
	_spawn_mote_line(deck, x0 + 220.0, x0 + 1320.0, 42.0, 10, true)

	next_spawn_x = x0 + 1560.0
	last_end_y = y0 - 8.0


func _add_spline_deck(ctrl_pts: Array, biome_idx: int, thickness: float, is_crystal: bool) -> Dictionary:
	# Catmull-Rom smooth subdivision for buttery slope physics and crisp HD curves
	var fine_pts := PackedVector2Array()
	var n := ctrl_pts.size()
	for i in range(n - 1):
		var p0: Vector2 = ctrl_pts[maxi(0, i - 1)]
		var p1: Vector2 = ctrl_pts[i]
		var p2: Vector2 = ctrl_pts[i + 1]
		var p3: Vector2 = ctrl_pts[mini(n - 1, i + 2)]
		var seg_len := p1.distance_to(p2)
		var steps := maxi(4, int(ceil(seg_len / 28.0)))
		for s in range(steps):
			if i > 0 and s == 0:
				continue
			var t := float(s) / float(steps)
			var t2 := t * t
			var t3 := t2 * t
			var q := 0.5 * (
				(2.0 * p1) +
				(-p0 + p2) * t +
				(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
				(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
			)
			# Ensure strictly monotonic X
			if fine_pts.size() > 0 and q.x <= fine_pts[fine_pts.size() - 1].x + 1.0:
				q.x = fine_pts[fine_pts.size() - 1].x + 1.0
			fine_pts.append(q)
	var last_p: Vector2 = ctrl_pts[n - 1]
	if fine_pts.size() == 0 or last_p.x > fine_pts[fine_pts.size() - 1].x + 1.0:
		fine_pts.append(last_p)

	# Generate decorative flora & glowing mushroom/crystal props along the surface
	var props: Array[Dictionary] = []
	if not is_crystal:
		var px := fine_pts[0].x + 55.0
		while px < fine_pts[fine_pts.size() - 1].x - 55.0:
			if _rng.randf() < 0.62:
				props.append({
					"x": px,
					"kind": _rng.randi_range(0, 2),
					"scale": _rng.randf_range(0.75, 1.35),
					"phase": _rng.randf() * TAU,
				})
			px += _rng.randf_range(75.0, 155.0)

	var deck := {
		"pts": fine_pts,
		"min_x": fine_pts[0].x,
		"max_x": fine_pts[fine_pts.size() - 1].x,
		"biome_idx": biome_idx,
		"thickness": thickness,
		"is_crystal": is_crystal,
		"crystal_triggered": false,
		"collapse_timer": 0.42,
		"collapsed": false,
		"props": props,
	}
	for p in props:
		var s := _eval_deck_at(deck, float(p["x"]))
		p["y"] = s["y"]
		p["slope"] = s["slope"]

	decks.append(deck)
	return deck


func _add_monolith_on_deck(deck: Dictionary, x: float, height: float) -> void:
	var s := _eval_deck_at(deck, x)
	var cracks: Array[PackedVector2Array] = []
	var half_w := 30.0
	# Pre-generate glowing magma/crystal fracture veins inside monolith
	for c in range(5):
		var y_start := -height * _rng.randf_range(0.15, 0.88)
		var line := PackedVector2Array([
			Vector2(-half_w + 4.0, y_start),
			Vector2(_rng.randf_range(-10.0, 8.0), y_start + _rng.randf_range(-18.0, 18.0)),
			Vector2(half_w - 4.0, y_start + _rng.randf_range(-22.0, 22.0)),
		])
		cracks.append(line)

	monoliths.append({
		"x": x,
		"y": float(s["y"]),
		"half_w": half_w,
		"height": height,
		"cracks": cracks,
		"broken": false,
	})


func _add_low_arch(deck: Dictionary, x0: float, x1: float) -> void:
	var samples := PackedVector2Array()
	var steps := 10
	for i in range(steps + 1):
		var sx := lerpf(x0, x1, float(i) / float(steps))
		var sy := float(_eval_deck_at(deck, sx)["y"])
		# Clearance = 36px (Strider standing = 50px hits; Slide = 25px or Bastion = 30px passes cleanly!)
		samples.append(Vector2(sx, sy - 36.0))
	low_arches.append({
		"x0": x0,
		"x1": x1,
		"under_pts": samples,
		"active": true,
	})


func _add_air_hazard(pos: Vector2, radius: float, amp: float = 0.0, freq: float = 2.2) -> void:
	air_hazards.append({
		"base_pos": pos,
		"pos": pos,
		"radius": radius,
		"amp": amp,
		"freq": freq,
		"phase": _rng.randf() * TAU,
		"active": true,
		"grazed": false,
	})


func _add_updraft(rect: Rect2) -> void:
	updrafts.append({"rect": rect})
	var sprite := Sprite2D.new()
	sprite.texture = _white_tex
	sprite.centered = false
	sprite.position = rect.position
	sprite.scale = rect.size / 4.0
	sprite.z_index = -1

	var mat := ShaderMaterial.new()
	mat.shader = _updraft_shader
	mat.set_shader_parameter("core_color", Color(0.38, 1.85, 1.55, 0.58))
	mat.set_shader_parameter("edge_color", Color(0.16, 0.72, 1.15, 0.28))
	mat.set_shader_parameter("flow_speed", 2.65)
	mat.set_shader_parameter("density", 0.92)
	sprite.material = mat
	add_child(sprite)
	_beam_nodes.append({"node": sprite, "max_x": rect.end.x})


func _spawn_mote_line(deck: Dictionary, x0: float, x1: float, hover_h: float, count: int, high_value: bool = false) -> void:
	for i in range(count):
		var t := float(i) / float(maxi(1, count - 1))
		var mx := lerpf(x0, x1, t)
		var my := float(_eval_deck_at(deck, mx)["y"]) - hover_h
		motes.append({
			"pos": Vector2(mx, my),
			"collected": false,
			"gold": high_value and (i == count / 2),
			"phase": float(i) * 0.6,
		})


func _spawn_mote_arc(p0: Vector2, p1: Vector2, arc_height: float, count: int, gold_apex: bool = false) -> void:
	for i in range(count):
		var t := float(i) / float(maxi(1, count - 1))
		var pos := p0.lerp(p1, t)
		pos.y -= sin(t * PI) * arc_height
		motes.append({
			"pos": pos,
			"collected": false,
			"gold": gold_apex and (i == count / 2),
			"phase": float(i) * 0.55,
		})


func _draw() -> void:
	var cam := get_viewport().get_camera_2d()
	var view_min_x := -99999.0
	var view_max_x := 99999.0
	if cam != null:
		var cx := cam.get_screen_center_position().x
		view_min_x = cx - 1250.0
		view_max_x = cx + 1350.0

	# 1. Draw Terrain Decks (rock strata + glowing flora + HDR bioluminescent rim)
	for d in decks:
		if bool(d["collapsed"]):
			continue
		if float(d["max_x"]) < view_min_x or float(d["min_x"]) > view_max_x:
			continue
		_draw_deck(d)

	# 2. Draw Sanctuary Shrines
	for sh in shrines:
		var sp: Vector2 = sh["pos"]
		if sp.x < view_min_x - 200.0 or sp.x > view_max_x + 200.0:
			continue
		_draw_shrine(sh)

	# 3. Draw Personal Best Banner if visible
	if not pb_banner.is_empty():
		var pbx: float = pb_banner["x"]
		if pbx >= view_min_x - 150.0 and pbx <= view_max_x + 150.0:
			_draw_pb_banner(pb_banner)

	# 4. Draw Fractured Monoliths
	for m in monoliths:
		if bool(m["broken"]):
			continue
		var mx: float = m["x"]
		if mx < view_min_x - 120.0 or mx > view_max_x + 120.0:
			continue
		_draw_monolith(m)

	# 5. Draw Low Crimson Briar Arches
	for la in low_arches:
		if not bool(la["active"]):
			continue
		if float(la["x1"]) < view_min_x or float(la["x0"]) > view_max_x:
			continue
		_draw_low_arch(la)

	# 6. Draw Aerial Eclipse Thorn Clusters
	for ah in air_hazards:
		if not bool(ah["active"]):
			continue
		var ap: Vector2 = ah["pos"]
		if ap.x < view_min_x - 120.0 or ap.x > view_max_x + 120.0:
			continue
		_draw_air_hazard(ah)

	# 7. Draw Lumen Motes & Resonance Rings
	for mo in motes:
		if bool(mo["collected"]):
			continue
		var mp: Vector2 = mo["pos"]
		if mp.x < view_min_x - 80.0 or mp.x > view_max_x + 80.0:
			continue
		_draw_mote(mo)

	# 8. Draw Diegetic Onboarding Glyphs (only during active run!)
	if show_hints:
		var font := ThemeDB.fallback_font
		for hs in hint_signs:
			var hp: Vector2 = hs["pos"]
			if hp.x < view_min_x - 350.0 or hp.x > view_max_x + 350.0:
				continue
			var bob := sin(time_sec * 2.8 + hp.x * 0.01) * 5.0
			var txt: String = hs["text"]
			var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 18)
			var rect := Rect2(hp.x - ts.x * 0.5 - 16.0, hp.y + bob - ts.y - 8.0, ts.x + 32.0, ts.y + 18.0)
			draw_rect(rect, Color(0.035, 0.03, 0.09, 0.86), true)
			var hc: Color = hs["col"]
			draw_rect(rect, Color(minf(hc.r, 1.3), minf(hc.g, 1.3), minf(hc.b, 1.3), 0.78), false, 1.8)
			draw_string(font, Vector2(hp.x - ts.x * 0.5, hp.y + bob - 4.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(minf(hc.r, 1.5), minf(hc.g, 1.5), minf(hc.b, 1.5), 0.98))


func _draw_deck(d: Dictionary) -> void:
	var pts: PackedVector2Array = d["pts"]
	var n := pts.size()
	if n < 2:
		return

	var biome: Dictionary = BIOMES[int(d["biome_idx"]) % BIOMES.size()]
	var thick: float = d["thickness"]
	var is_crystal: bool = d["is_crystal"]

	if is_crystal:
		var shake := Vector2(0.0, sin(time_sec * 48.0) * 3.0) if bool(d["crystal_triggered"]) else Vector2.ZERO
		var c_poly := PackedVector2Array()
		for i in range(n):
			c_poly.append(pts[i] + shake)
		for i in range(n - 1, -1, -1):
			var jag := 12.0 * sin(float(i) * 1.9)
			c_poly.append(pts[i] + Vector2(0.0, thick + jag) + shake)
		draw_colored_polygon(c_poly, Color(0.24, 0.78, 1.15, 0.58))
		var top_line := PackedVector2Array()
		for i in range(n):
			top_line.append(pts[i] + shake)
		draw_polyline(top_line, Color(0.85, 2.15, 2.55, 0.96), 4.0, true)
		return

	# Deep cliff body polygon
	var cliff_poly := PackedVector2Array()
	for i in range(n):
		cliff_poly.append(pts[i])
	for i in range(n - 1, -1, -1):
		var bevel := 0.0
		if thick < 140.0:
			bevel = 14.0 * sin(float(i) * 1.4)
		cliff_poly.append(pts[i] + Vector2(0.0, thick + bevel))
	draw_colored_polygon(cliff_poly, biome["rock_dark"])

	# Upper sculpted rock shelf band + mid rock tier (rich geological depth!)
	var mid_h := minf(155.0, thick * 0.82)
	var mid_poly := PackedVector2Array()
	for i in range(n):
		mid_poly.append(pts[i] + Vector2(0.0, 8.0))
	for i in range(n - 1, -1, -1):
		var wave2 := sin(pts[i].x * 0.016 + 1.4) * 18.0
		mid_poly.append(pts[i] + Vector2(0.0, mid_h + wave2))
	var rock_mid_c: Color = biome["rock_mid"]
	draw_colored_polygon(mid_poly, rock_mid_c)

	var shelf_h := minf(64.0, thick * 0.55)
	var shelf_poly := PackedVector2Array()
	for i in range(n):
		shelf_poly.append(pts[i] + Vector2(0.0, 5.0))
	for i in range(n - 1, -1, -1):
		var wave := sin(pts[i].x * 0.028) * 11.0
		shelf_poly.append(pts[i] + Vector2(0.0, shelf_h + wave))
	draw_colored_polygon(shelf_poly, rock_mid_c.lightened(0.11))

	# Twisted organic root lattices & branching mineral filaments (no straight ruler ticks!)
	var rib_col: Color = rock_mid_c.lerp(biome["turf_body"], 0.48)
	var vein_col: Color = biome["turf_rim"]
	vein_col.a = 0.22
	for i in range(2, n - 2, 3):
		var p_top := pts[i] + Vector2(0.0, 9.0)
		var jitter := sin(pts[i].x * 0.037) * 14.0
		var p_mid := pts[i] + Vector2(-18.0 + jitter, minf(48.0, thick * 0.42))
		var p_bot := pts[i] + Vector2(-38.0 - jitter * 0.6, minf(125.0, thick * 0.78))
		draw_polyline(PackedVector2Array([p_top, p_mid, p_bot]), rib_col, 3.0, true)
		if i % 9 == 0:
			var p_branch := p_mid + Vector2(22.0, 26.0)
			draw_polyline(PackedVector2Array([p_top + Vector2(8.0, 6.0), p_mid, p_branch]), vein_col, 1.8, true)

	# Overhanging root tendrils on cliff lips
	var lip_col: Color = rock_mid_c.lightened(0.06)
	for edge_idx in [0, n - 1]:
		var ep := pts[edge_idx]
		var dir_s := 1.0 if edge_idx == 0 else -1.0
		draw_polyline(PackedVector2Array([
			ep + Vector2(dir_s * 6.0, 12.0),
			ep + Vector2(-dir_s * 10.0, 54.0),
			ep + Vector2(-dir_s * 4.0, 96.0),
		]), lip_col, 4.0, true)

	# Bioluminescent surface props (glowing mushrooms, crystal clusters, swaying ferns)
	var f_col1: Color = biome["flora_primary"]
	var f_col2: Color = biome["flora_secondary"]
	for pr in d["props"]:
		var px: float = pr["x"]
		var py: float = pr["y"]
		var sc: float = pr["scale"]
		var sway := sin(time_sec * 2.6 + float(pr["phase"])) * 4.0 * sc
		var kind := int(pr["kind"])
		if kind == 0:
			# Glowing twin bioluminescent mushroom caps
			draw_line(Vector2(px, py), Vector2(px + sway * 0.4, py - 18.0 * sc), Color(0.55, 0.72, 0.88, 0.85), 2.5 * sc)
			var cap_p := Vector2(px + sway * 0.4, py - 18.0 * sc)
			draw_colored_polygon(PackedVector2Array([
				cap_p + Vector2(-13.0 * sc, 2.0),
				cap_p + Vector2(-6.0 * sc, -7.0 * sc),
				cap_p + Vector2(6.0 * sc, -7.0 * sc),
				cap_p + Vector2(13.0 * sc, 2.0),
			]), f_col1)
			draw_texture_rect(_orb_tex, Rect2(cap_p - Vector2(18.0 * sc, 18.0 * sc), Vector2(36.0 * sc, 36.0 * sc)), false, Color(f_col1.r, f_col1.g, f_col1.b, 0.22))
		elif kind == 1:
			# Crystalline spire cluster
			draw_colored_polygon(PackedVector2Array([
				Vector2(px - 6.0 * sc, py),
				Vector2(px - 2.0 * sc, py - 24.0 * sc),
				Vector2(px + 5.0 * sc, py),
			]), f_col2)
			draw_colored_polygon(PackedVector2Array([
				Vector2(px + 2.0 * sc, py),
				Vector2(px + 9.0 * sc, py - 16.0 * sc),
				Vector2(px + 12.0 * sc, py),
			]), f_col1)
		else:
			# Luminous swaying grass/fern tuft
			for b in range(-2, 3):
				var bx := px + float(b) * 5.0 * sc
				draw_line(Vector2(bx, py), Vector2(bx + float(b) * 4.0 + sway, py - (13.0 + float(2 - absi(b)) * 4.0) * sc), f_col1, 2.0, true)

	# Lush turf lip + razor-sharp HDR bioluminescent walkable rim
	var turf_poly := PackedVector2Array()
	for i in range(n):
		turf_poly.append(pts[i] + Vector2(0.0, -2.0))
	for i in range(n - 1, -1, -1):
		turf_poly.append(pts[i] + Vector2(0.0, 9.0))
	draw_colored_polygon(turf_poly, biome["turf_body"])
	draw_polyline(pts, biome["turf_rim"], 3.2, true)


func _draw_monolith(m: Dictionary) -> void:
	var x: float = m["x"]
	var y: float = m["y"]
	var hw: float = m["half_w"]
	var h: float = m["height"]
	var pulse := 0.82 + 0.18 * sin(time_sec * 5.5 + x * 0.02)

	# Soft amber HDR aura behind monolith
	var glow_c := Color(2.2, 1.25, 0.28, 0.30 * pulse)
	draw_texture_rect(_orb_tex, Rect2(Vector2(x - hw * 2.6, y - h - 28.0), Vector2(hw * 5.2, h + 56.0)), false, glow_c)

	# Tapered jagged basalt slab
	var poly := PackedVector2Array([
		Vector2(x - hw - 5.0, y + 6.0),
		Vector2(x - hw + 3.0, y - h * 0.88),
		Vector2(x - 8.0, y - h),
		Vector2(x + 14.0, y - h * 0.94),
		Vector2(x + hw - 2.0, y - h * 0.78),
		Vector2(x + hw + 5.0, y + 6.0),
	])
	draw_colored_polygon(poly, Color(0.11, 0.08, 0.15, 1.0))
	draw_polyline(poly, Color(2.15 * pulse, 1.25 * pulse, 0.35, 0.92), 2.5, true)

	# Incandescent molten fracture veins (tells player immediately: SHATTERABLE!)
	var magma_c := Color(2.65 * pulse, 1.62 * pulse, 0.38, 0.98)
	draw_set_transform(Vector2(x, y), 0.0, Vector2.ONE)
	for cr in m["cracks"]:
		draw_polyline(cr, magma_c, 2.8, true)
	# Central glowing diamond core emblem
	var core_y := -h * 0.5
	draw_colored_polygon(PackedVector2Array([
		Vector2(0.0, core_y - 13.0),
		Vector2(11.0, core_y),
		Vector2(0.0, core_y + 13.0),
		Vector2(-11.0, core_y),
	]), magma_c)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_low_arch(la: Dictionary) -> void:
	var under: PackedVector2Array = la["under_pts"]
	var n := under.size()
	if n < 2:
		return

	# Grounded briar side-roots anchoring arch to terrain + menacing spiked thorn crown!
	var p_start := under[0]
	var p_end := under[n - 1]
	var briar_dark := Color(0.15, 0.05, 0.11, 0.98)
	var briar_rim := Color(0.45, 0.12, 0.26, 0.95)
	draw_colored_polygon(PackedVector2Array([
		p_start + Vector2(-24.0, 38.0),
		p_start + Vector2(-16.0, -48.0),
		p_start + Vector2(18.0, -8.0),
		p_start + Vector2(8.0, 38.0),
	]), briar_dark)
	draw_colored_polygon(PackedVector2Array([
		p_end + Vector2(-8.0, 38.0),
		p_end + Vector2(-18.0, -8.0),
		p_end + Vector2(16.0, -48.0),
		p_end + Vector2(24.0, 38.0),
	]), briar_dark)

	var canopy := PackedVector2Array()
	for i in range(n):
		canopy.append(under[i])
	for i in range(n - 1, -1, -1):
		var t := float(i) / float(n - 1)
		var arch_lift := 48.0 + sin(t * PI) * 38.0
		canopy.append(under[i] + Vector2(0.0, -arch_lift))
	draw_colored_polygon(canopy, briar_dark)
	draw_polyline(canopy, briar_rim, 2.2, true)

	# Outer dorsal crimson spikes + glowing underside warning thorns!
	var crimson_hdr := Color(2.25, 0.34, 0.58, 0.96)
	draw_polyline(under, crimson_hdr, 3.0, true)
	for i in range(1, n - 1):
		var p := under[i]
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-6.5, -1.0),
			p + Vector2(0.0, 9.5),
			p + Vector2(6.5, -1.0),
		]), crimson_hdr)
		if i % 2 == 1:
			var t := float(i) / float(n - 1)
			var top_p := p + Vector2(0.0, -(48.0 + sin(t * PI) * 38.0))
			draw_colored_polygon(PackedVector2Array([
				top_p + Vector2(-8.0, 4.0),
				top_p + Vector2(-2.0, -18.0),
				top_p + Vector2(8.0, 4.0),
			]), Color(1.65, 0.25, 0.45, 0.92))


func _draw_air_hazard(ah: Dictionary) -> void:
	var p: Vector2 = ah["pos"]
	var r: float = ah["radius"]
	var spin := time_sec * 1.6 + float(ah["phase"])
	var crimson_glow := Color(2.4, 0.35, 0.65, 0.34)
	draw_texture_rect(_orb_tex, Rect2(p - Vector2(r * 2.2, r * 2.2), Vector2(r * 4.4, r * 4.4)), false, crimson_glow)

	# Spiked eclipse thorn rosette (distinct spiked silhouette for colorblind clarity!)
	var spikes := 8
	var pts := PackedVector2Array()
	for i in range(spikes * 2):
		var a := spin + TAU * float(i) / float(spikes * 2)
		var rad := (r + 6.0) if (i % 2 == 0) else (r * 0.56)
		pts.append(p + Vector2(cos(a), sin(a)) * rad)
	draw_colored_polygon(pts, Color(0.18, 0.04, 0.11, 0.98))
	pts.append(pts[0])
	draw_polyline(pts, Color(2.45, 0.42, 0.68, 0.96), 2.2, true)
	draw_circle(p, r * 0.28, Color(2.6, 0.85, 1.05, 0.95))


func _draw_mote(mo: Dictionary) -> void:
	var p: Vector2 = mo["pos"] + Vector2(0.0, sin(time_sec * 4.2 + float(mo["phase"])) * 5.0)
	var is_gold: bool = mo["gold"]
	var col := Color(2.5, 1.95, 0.55, 0.95) if is_gold else Color(0.65, 2.15, 2.45, 0.92)
	var sz := 22.0 if is_gold else 14.0
	if is_gold:
		draw_arc(p, 18.0, time_sec * 2.5, time_sec * 2.5 + TAU * 0.8, 24, col, 2.2, true)
	draw_texture_rect(_star_tex, Rect2(p - Vector2(sz, sz), Vector2(sz * 2.0, sz * 2.0)), false, col)


func _draw_shrine(sh: Dictionary) -> void:
	var p: Vector2 = sh["pos"]
	var act: bool = sh["activated"]
	var glow_c := Color(2.4, 2.0, 0.75, 0.52 if act else 0.34)
	draw_texture_rect(_orb_tex, Rect2(p - Vector2(95.0, 180.0), Vector2(190.0, 200.0)), false, glow_c)
	# Twin elegant stone obelisk arches
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(-32.0, 2.0),
		p + Vector2(-22.0, -125.0),
		p + Vector2(-8.0, -142.0),
		p + Vector2(-12.0, 2.0),
	]), Color(0.16, 0.14, 0.26, 1.0))
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(12.0, 2.0),
		p + Vector2(8.0, -142.0),
		p + Vector2(22.0, -125.0),
		p + Vector2(32.0, 2.0),
	]), Color(0.16, 0.14, 0.26, 1.0))
	var orb_y := -88.0 + sin(time_sec * 3.2) * 6.0
	var core_c := Color(0.65, 2.35, 1.95, 0.98) if act else Color(2.5, 2.05, 0.85, 0.98)
	draw_circle(p + Vector2(0.0, orb_y), 11.0, core_c)
	draw_arc(p + Vector2(0.0, orb_y), 20.0, 0.0, TAU, 28, core_c * Color(1, 1, 1, 0.7), 2.2, true)


func _draw_pb_banner(pb: Dictionary) -> void:
	var x: float = pb["x"]
	var sy := get_highest_surface_y_near(x)
	if sy > 9000.0:
		sy = GROUND_BASE_Y
	var passed: bool = pb["passed"]
	var col := Color(0.55, 2.35, 1.65, 0.95) if passed else Color(2.45, 1.95, 0.55, 0.95)
	draw_line(Vector2(x, sy), Vector2(x, sy - 148.0), col, 3.5, true)
	var flag := PackedVector2Array([
		Vector2(x, sy - 146.0),
		Vector2(x + 76.0, sy - 130.0 + sin(time_sec * 6.0) * 4.0),
		Vector2(x, sy - 112.0),
	])
	draw_colored_polygon(flag, col * Color(1, 1, 1, 0.78))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(x - 42.0, sy - 158.0), "BEST %.0fm" % float(pb["dist_m"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)
