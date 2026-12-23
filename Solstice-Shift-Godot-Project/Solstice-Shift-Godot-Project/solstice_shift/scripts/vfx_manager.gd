class_name VFXManager
extends Node2D

var _sparks: Array[Dictionary] = []
var _shards: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _fireflies: Array[Dictionary] = []
var _callouts: Array[Dictionary] = []
var _ghosts: Array[Dictionary] = []

var _rng := RandomNumberGenerator.new()
var _orb_tex: ImageTexture
var _star_tex: ImageTexture


func _ready() -> void:
	_rng.randomize()
	_orb_tex = ProceduralTextures.get_soft_orb_texture(64)
	_star_tex = ProceduralTextures.get_star_flare_texture(64)
	_init_fireflies(Vector2(960.0, 540.0))


func clear_transient() -> void:
	_sparks.clear()
	_shards.clear()
	_rings.clear()
	_callouts.clear()
	_ghosts.clear()
	queue_redraw()


func _init_fireflies(center: Vector2) -> void:
	_fireflies.clear()
	for i in range(56):
		_fireflies.append({
			"pos": center + Vector2(_rng.randf_range(-1200.0, 1400.0), _rng.randf_range(-620.0, 560.0)),
			"phase": _rng.randf() * TAU,
			"speed": _rng.randf_range(16.0, 44.0),
			"size": _rng.randf_range(4.0, 13.0),
			"tint": _rng.randf(),
		})


func spawn_spark(pos: Vector2, vel: Vector2, col: Color, size: float = 6.0, life: float = 0.42, gravity: float = 340.0, star: bool = false) -> void:
	if _sparks.size() > 420:
		_sparks.pop_front()
	_sparks.append({
		"pos": pos,
		"vel": vel,
		"col": col,
		"size": size,
		"life": life,
		"max_life": life,
		"grav": gravity,
		"star": star,
	})


func spawn_ring(pos: Vector2, col: Color, start_r: float = 16.0, end_r: float = 145.0, width: float = 7.0, life: float = 0.28) -> void:
	_rings.append({
		"pos": pos,
		"col": col,
		"start_r": start_r,
		"end_r": end_r,
		"width": width,
		"life": life,
		"max_life": life,
	})


func spawn_ghost(pos: Vector2, poly: PackedVector2Array, col: Color, rot: float = 0.0, scale_v: Vector2 = Vector2.ONE, life: float = 0.18) -> void:
	if _ghosts.size() > 28:
		_ghosts.pop_front()
	_ghosts.append({
		"pos": pos,
		"poly": poly,
		"col": col,
		"rot": rot,
		"scale": scale_v,
		"life": life,
		"max_life": life,
	})


func spawn_morph_burst(pos: Vector2, player_vel: Vector2, form_col: Color) -> void:
	spawn_ring(pos, Color(form_col.r * 1.35, form_col.g * 1.35, form_col.b * 1.35, 0.95), 14.0, 135.0, 8.5, 0.24)
	spawn_ring(pos, Color(2.2, 2.1, 1.8, 0.75), 8.0, 82.0, 4.5, 0.18)
	for i in range(20):
		var ang := (TAU * float(i) / 20.0) + _rng.randf_range(-0.14, 0.14)
		var spd := _rng.randf_range(120.0, 360.0)
		var v := Vector2(cos(ang), sin(ang)) * spd + player_vel * 0.35
		spawn_spark(pos, v, form_col, _rng.randf_range(7.0, 14.0), _rng.randf_range(0.24, 0.45), 180.0, i % 2 == 0)


func spawn_monolith_shatter(rect_center: Vector2, half_extents: Vector2, impact_speed: float, accent_col: Color) -> void:
	spawn_ring(rect_center, Color(2.5, 1.65, 0.45, 0.95), 24.0, 230.0, 11.0, 0.34)
	# 26 jagged obsidian + molten gold Voronoi-style shards
	for i in range(26):
		var spawn_p := rect_center + Vector2(
			_rng.randf_range(-half_extents.x, half_extents.x),
			_rng.randf_range(-half_extents.y, half_extents.y)
		)
		var forward := clampf(impact_speed * _rng.randf_range(0.45, 1.15), 280.0, 1150.0)
		var vy := _rng.randf_range(-540.0, -90.0)
		var radius := _rng.randf_range(9.0, 24.0)
		var pts := PackedVector2Array()
		var sides := _rng.randi_range(4, 6)
		for s in range(sides):
			var a := TAU * float(s) / float(sides) + _rng.randf_range(-0.25, 0.25)
			pts.append(Vector2(cos(a), sin(a)) * radius * _rng.randf_range(0.65, 1.25))
		_shards.append({
			"pos": spawn_p,
			"vel": Vector2(forward, vy),
			"rot": _rng.randf() * TAU,
			"ang_vel": _rng.randf_range(-14.0, 14.0),
			"pts": pts,
			"edge_col": accent_col,
			"life": _rng.randf_range(0.55, 0.95),
			"max_life": 0.95,
		})
	# Incandescent ember shower
	for i in range(34):
		var sp := rect_center + Vector2(_rng.randf_range(-half_extents.x, half_extents.x), _rng.randf_range(-half_extents.y, half_extents.y))
		var sv := Vector2(_rng.randf_range(160.0, 960.0), _rng.randf_range(-520.0, 140.0))
		spawn_spark(sp, sv, Color(2.6, 1.55, 0.35, 1.0), _rng.randf_range(6.0, 15.0), _rng.randf_range(0.35, 0.72), 680.0, i % 3 == 0)


func spawn_callout(pos: Vector2, text: String, col: Color, scale_mult: float = 1.0) -> void:
	if _callouts.size() > 8:
		_callouts.pop_front()
	_callouts.append({
		"pos": pos,
		"vel": Vector2(0.0, -78.0),
		"text": text,
		"col": col,
		"scale": scale_mult,
		"life": 1.05,
		"max_life": 1.05,
	})


func step_vfx(delta: float, cam_center: Vector2, biome_accent: Color) -> void:
	# Ambient fireflies wrap seamlessly around camera
	for f in _fireflies:
		f["phase"] = float(f["phase"]) + delta * 1.9
		var ph: float = f["phase"]
		var spd: float = f["speed"]
		var p: Vector2 = f["pos"] + Vector2(cos(ph * 0.7) * spd * 0.5, sin(ph) * spd) * delta
		if p.x < cam_center.x - 1350.0:
			p.x += 2700.0
			p.y = cam_center.y + _rng.randf_range(-580.0, 520.0)
		elif p.x > cam_center.x + 1350.0:
			p.x -= 2700.0
		f["pos"] = p
		f["biome_col"] = biome_accent

	var i := _sparks.size() - 1
	while i >= 0:
		var s := _sparks[i]
		s["life"] = float(s["life"]) - delta
		if float(s["life"]) <= 0.0:
			_sparks.remove_at(i)
		else:
			var v: Vector2 = s["vel"]
			v.y += float(s["grav"]) * delta
			v *= (1.0 - 1.4 * delta)
			s["vel"] = v
			s["pos"] = (s["pos"] as Vector2) + v * delta
		i -= 1

	i = _shards.size() - 1
	while i >= 0:
		var sh := _shards[i]
		sh["life"] = float(sh["life"]) - delta
		if float(sh["life"]) <= 0.0:
			_shards.remove_at(i)
		else:
			var sv: Vector2 = sh["vel"]
			sv.y += 1180.0 * delta
			sh["vel"] = sv
			sh["pos"] = (sh["pos"] as Vector2) + sv * delta
			sh["rot"] = float(sh["rot"]) + float(sh["ang_vel"]) * delta
		i -= 1

	i = _rings.size() - 1
	while i >= 0:
		var r := _rings[i]
		r["life"] = float(r["life"]) - delta
		if float(r["life"]) <= 0.0:
			_rings.remove_at(i)
		i -= 1

	i = _ghosts.size() - 1
	while i >= 0:
		var g := _ghosts[i]
		g["life"] = float(g["life"]) - delta
		if float(g["life"]) <= 0.0:
			_ghosts.remove_at(i)
		i -= 1

	i = _callouts.size() - 1
	while i >= 0:
		var c := _callouts[i]
		c["life"] = float(c["life"]) - delta
		if float(c["life"]) <= 0.0:
			_callouts.remove_at(i)
		else:
			var cv: Vector2 = c["vel"]
			cv *= (1.0 - 2.6 * delta)
			c["vel"] = cv
			c["pos"] = (c["pos"] as Vector2) + cv * delta
		i -= 1

	queue_redraw()


func _draw() -> void:
	# 1. Ambient bioluminescent spores
	for f in _fireflies:
		var p: Vector2 = f["pos"]
		var pulse := 0.45 + 0.55 * sin(float(f["phase"]) * 1.4)
		var base_c: Color = f.get("biome_col", Color(0.4, 1.4, 1.5, 1.0))
		var warm := Color(1.8, 1.45, 0.55, 1.0)
		var c := base_c.lerp(warm, float(f["tint"]) * 0.5)
		c.a = 0.52 * pulse
		var sz: float = float(f["size"]) * (0.85 + 0.3 * pulse)
		draw_texture_rect(_orb_tex, Rect2(p - Vector2(sz, sz), Vector2(sz * 2.0, sz * 2.0)), false, c)

	# 2. Ghost silhouettes
	for g in _ghosts:
		var t := clampf(float(g["life"]) / float(g["max_life"]), 0.0, 1.0)
		var gc: Color = g["col"]
		gc.a *= t * 0.42
		draw_set_transform(g["pos"], float(g["rot"]), g["scale"])
		var poly: PackedVector2Array = g["poly"]
		if poly.size() >= 3:
			draw_colored_polygon(poly, gc)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 3. Shattered monolith rock & magma shards
	for sh in _shards:
		var t := clampf(float(sh["life"]) / float(sh["max_life"]), 0.0, 1.0)
		draw_set_transform(sh["pos"], float(sh["rot"]), Vector2.ONE * (0.65 + 0.35 * t))
		var pts: PackedVector2Array = sh["pts"]
		var body_c := Color(0.11, 0.09, 0.16, t)
		draw_colored_polygon(pts, body_c)
		var closed := pts.duplicate()
		closed.append(pts[0])
		var ec: Color = sh["edge_col"]
		ec.a = t
		draw_polyline(closed, ec, 2.4, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 4. Expanding shockwave rings
	for r in _rings:
		var t := 1.0 - clampf(float(r["life"]) / float(r["max_life"]), 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - t, 3.0)
		var rad := lerpf(float(r["start_r"]), float(r["end_r"]), eased)
		var rc: Color = r["col"]
		rc.a *= (1.0 - t)
		var w := maxf(1.2, float(r["width"]) * (1.0 - t * 0.75))
		draw_arc(r["pos"], rad, 0.0, TAU, 48, rc, w, true)

	# 5. HDR sparks & star flares
	for s in _sparks:
		var t := clampf(float(s["life"]) / float(s["max_life"]), 0.0, 1.0)
		var sc: Color = s["col"]
		sc.a *= t
		var sz := float(s["size"]) * (0.45 + 0.65 * t)
		var tex := _star_tex if bool(s["star"]) else _orb_tex
		var p: Vector2 = s["pos"]
		var v: Vector2 = s["vel"]
		if not bool(s["star"]) and v.length_squared() > 2500.0:
			var tail := p - v.normalized() * minf(v.length() * 0.045, 34.0)
			draw_line(tail, p, sc, maxf(1.8, sz * 0.38), true)
		draw_texture_rect(tex, Rect2(p - Vector2(sz, sz), Vector2(sz * 2.0, sz * 2.0)), false, sc)

	# 6. Floating diegetic callout pills
	var font := ThemeDB.fallback_font
	for c in _callouts:
		var t := clampf(float(c["life"]) / float(c["max_life"]), 0.0, 1.0)
		var alpha := sin(minf((1.0 - t) * 9.0, 1.0) * PI * 0.5) * clampf(t * 2.4, 0.0, 1.0)
		var fsize := int(round(20.0 * float(c["scale"])))
		var txt: String = c["text"]
		var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
		var p: Vector2 = c["pos"]
		var bg_rect := Rect2(p.x - ts.x * 0.5 - 12.0, p.y - ts.y - 6.0, ts.x + 24.0, ts.y + 12.0)
		draw_rect(bg_rect, Color(0.04, 0.03, 0.09, 0.72 * alpha), true)
		var tc: Color = c["col"]
		tc.a = alpha
		draw_rect(bg_rect, Color(tc.r * 0.6, tc.g * 0.6, tc.b * 0.6, 0.55 * alpha), false, 1.5)
		draw_string(font, Vector2(p.x - ts.x * 0.5, p.y - 4.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, tc)
