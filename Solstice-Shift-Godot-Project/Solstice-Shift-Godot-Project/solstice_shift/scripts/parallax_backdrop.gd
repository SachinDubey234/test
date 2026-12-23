class_name ParallaxBackdrop
extends Node2D

var sky_sprite: Sprite2D
var sky_mat: ShaderMaterial

var current_biome_colors: Dictionary = {}
var scroll_x: float = 0.0
var cam_pos: Vector2 = Vector2(960.0, 540.0)
var time_sec: float = 0.0

var _orb_tex: ImageTexture
var _white_tex: ImageTexture
var _fg_layer: Node2D


class ForegroundFraming extends Node2D:
	var backdrop: ParallaxBackdrop
	func _draw() -> void:
		if backdrop != null:
			backdrop.draw_foreground_framing(self)


func _ready() -> void:
	light_mask = 0
	_orb_tex = ProceduralTextures.get_soft_orb_texture(64)
	_white_tex = ProceduralTextures.get_white_texture()

	var b0: Dictionary = ChunkBuilder.BIOMES[0]
	current_biome_colors = {
		"sky_top": b0["sky_top"],
		"sky_mid": b0["sky_mid"],
		"sky_hor": b0["sky_hor"],
		"accent": b0["accent"],
	}

	sky_sprite = Sprite2D.new()
	sky_sprite.texture = _white_tex
	sky_sprite.centered = true
	sky_sprite.scale = Vector2(2600.0 / 4.0, 1500.0 / 4.0)
	sky_sprite.z_index = -20
	sky_sprite.light_mask = 0

	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky_atmosphere.gdshader")
	sky_sprite.material = sky_mat
	add_child(sky_sprite)

	_fg_layer = ForegroundFraming.new()
	(_fg_layer as ForegroundFraming).backdrop = self
	_fg_layer.z_index = 18
	_fg_layer.light_mask = 0
	add_child(_fg_layer)


func update_backdrop(delta: float, camera_center: Vector2, target_biome: Dictionary) -> void:
	time_sec += delta
	cam_pos = camera_center
	scroll_x = camera_center.x
	sky_sprite.position = camera_center

	var blend := clampf(delta * 1.6, 0.0, 1.0)
	for k in ["sky_top", "sky_mid", "sky_hor", "accent"]:
		var cur_c: Color = current_biome_colors[k]
		var dst_c: Color = target_biome[k]
		current_biome_colors[k] = cur_c.lerp(dst_c, blend)

	sky_mat.set_shader_parameter("top_color", current_biome_colors["sky_top"])
	sky_mat.set_shader_parameter("mid_color", current_biome_colors["sky_mid"])
	sky_mat.set_shader_parameter("horizon_color", current_biome_colors["sky_hor"])
	sky_mat.set_shader_parameter("accent_glow", current_biome_colors["accent"])
	sky_mat.set_shader_parameter("scroll_x", scroll_x)
	sky_mat.set_shader_parameter("time_sec", time_sec)
	sky_mat.set_shader_parameter("godray_intensity", 0.25 if SaveManager.high_luminance else 0.12)

	queue_redraw()
	_fg_layer.queue_redraw()


func _hash1(n: float) -> float:
	return fposmod(sin(n * 127.1 + 311.7) * 43758.5453, 1.0)


func _clamp_ldr(c: Color, mult: float = 1.0) -> Color:
	return Color(minf(c.r * mult, 1.15), minf(c.g * mult, 1.15), minf(c.b * mult, 1.15), c.a)


func _bezier3(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, steps: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var u := 1.0 - t
		var p := u * u * u * p0 + 3.0 * u * u * t * p1 + 3.0 * u * t * t * p2 + t * t * t * p3
		pts.append(p)
	return pts


func _draw() -> void:
	var raw_accent: Color = current_biome_colors["accent"]
	var accent := _clamp_ldr(raw_accent, 0.75)
	var hor: Color = current_biome_colors["sky_hor"]
	var mid: Color = current_biome_colors["sky_mid"]

	# ==========================================================================
	# LAYER 1 (0.09x parallax): Atmospheric Horizon Ridges & Ancient Astral Rings
	# ==========================================================================
	# Linear HDR atmospheric perspective: far ridges sit softly in luminous horizon haze!
	var l1_col := hor.lerp(Color(0.28, 0.24, 0.52, 1.0), 0.35)
	l1_col.a = 0.76
	_draw_repeating_band(0.09, 880.0, func(cell_id: int, base_x: float) -> void:
		var h1 := _hash1(float(cell_id) * 1.7)
		var h2 := _hash1(float(cell_id) * 3.9 + 1.2)
		var y_base := cam_pos.y + 420.0
		var p_h := 350.0 + h1 * 175.0
		var ridge := PackedVector2Array([
			Vector2(base_x - 80.0, y_base + 220.0),
			Vector2(base_x + 40.0, y_base - p_h * 0.42),
			Vector2(base_x + 195.0, y_base - p_h * 0.78),
			Vector2(base_x + 350.0, y_base - p_h),
			Vector2(base_x + 520.0, y_base - p_h * (0.68 + h2 * 0.22)),
			Vector2(base_x + 710.0, y_base - p_h * 0.44),
			Vector2(base_x + 940.0, y_base + 220.0),
		])
		draw_colored_polygon(ridge, l1_col)

		if cell_id % 2 == 0:
			var ring_c := hor.lerp(accent, 0.42)
			ring_c.a = 0.28
			var rc := Vector2(base_x + 360.0, y_base - p_h * 0.66)
			draw_arc(rc, 142.0, PI * 1.06, PI * 1.94, 36, ring_c, 9.5, true)
			draw_arc(rc, 120.0, PI * 1.14, PI * 1.86, 28, ring_c * Color(1, 1, 1, 0.6), 3.0, true)
	)

	# ==========================================================================
	# LAYER 2 (0.20x parallax): Velvety Terraced Canyon Bluffs & Soft Cascades
	# ==========================================================================
	var l2_col := mid.lerp(hor, 0.52)
	l2_col.a = 0.88
	var l2_rim := hor.lerp(accent, 0.55)
	l2_rim.a = 0.52
	_draw_repeating_band(0.20, 760.0, func(cell_id: int, base_x: float) -> void:
		var h := _hash1(float(cell_id) * 3.1 + 9.0)
		var top_y := cam_pos.y - 55.0 - h * 125.0
		var bot_y := cam_pos.y + 620.0

		var bluff := PackedVector2Array([
			Vector2(base_x + 10.0, bot_y),
			Vector2(base_x + 58.0, top_y + 135.0),
			Vector2(base_x + 115.0, top_y + 42.0),
			Vector2(base_x + 205.0, top_y + 6.0),
			Vector2(base_x + 345.0, top_y),
			Vector2(base_x + 455.0, top_y + 28.0),
			Vector2(base_x + 525.0, top_y + 115.0),
			Vector2(base_x + 590.0, bot_y),
		])
		draw_colored_polygon(bluff, l2_col)
		draw_polyline(PackedVector2Array([bluff[2], bluff[3], bluff[4], bluff[5]]), l2_rim, 2.6, true)

		# Lush distant fern silhouettes on bluff crest
		for f_i in range(5):
			var fx := base_x + 145.0 + float(f_i) * 64.0
			var fy := top_y + 6.0 + float(f_i % 2) * 6.0
			draw_colored_polygon(PackedVector2Array([
				Vector2(fx - 18.0, fy + 8.0),
				Vector2(fx - 6.0, fy - 12.0),
				Vector2(fx + 8.0, fy - 10.0),
				Vector2(fx + 18.0, fy + 8.0),
			]), l2_col.lightened(0.08))

		# Feathered misty waterfall
		if cell_id % 2 == 0:
			var wf_cx := base_x + 280.0
			var wf_w := 34.0 + h * 18.0
			var wf_h := bot_y - top_y - 40.0
			draw_texture_rect(_orb_tex, Rect2(Vector2(wf_cx - wf_w * 1.4, top_y - 10.0), Vector2(wf_w * 2.8, wf_h)), false, Color(accent.r, accent.g, accent.b, 0.18))
			draw_texture_rect(_orb_tex, Rect2(Vector2(wf_cx - wf_w * 0.55, top_y), Vector2(wf_w * 1.1, wf_h)), false, Color(accent.r * 1.15, accent.g * 1.2, accent.b * 1.25, 0.28))
			for s in range(4):
				var sy := fposmod(time_sec * (165.0 + float(s) * 38.0) + float(s) * 130.0, wf_h - 90.0)
				var sx := wf_cx + (float(s) - 1.5) * (wf_w * 0.22)
				draw_line(Vector2(sx, top_y + 18.0 + sy), Vector2(sx, top_y + 72.0 + sy), Color(accent.r * 1.25, accent.g * 1.3, accent.b * 1.35, 0.36), 2.2, true)
			draw_texture_rect(_orb_tex, Rect2(Vector2(wf_cx - 95.0, cam_pos.y + 95.0), Vector2(190.0, 155.0)), false, Color(accent.r, accent.g, accent.b, 0.22))
	)

	# ==========================================================================
	# LAYER 3 (0.36x parallax): Curved Ancient World-Trees & Sweeping Bezier Boughs
	# ==========================================================================
	var l3_col := mid.lerp(hor, 0.18).darkened(0.18)
	l3_col.a = 0.94
	var l3_bark_hi := hor.lerp(accent, 0.35)
	l3_bark_hi.a = 0.45
	_draw_repeating_band(0.36, 700.0, func(cell_id: int, base_x: float) -> void:
		var h := _hash1(float(cell_id) * 5.7 + 2.3)
		var top_ceil := cam_pos.y - 585.0
		var bot_floor := cam_pos.y + 620.0
		var tx := base_x + 175.0 + h * 150.0
		var bend := (h - 0.5) * 72.0

		var left_edge := PackedVector2Array([
			Vector2(tx - 94.0, bot_floor),
			Vector2(tx - 46.0 + bend * 0.3, cam_pos.y + 140.0),
			Vector2(tx - 32.0 + bend * 0.6, cam_pos.y - 70.0),
			Vector2(tx - 54.0 + bend, cam_pos.y - 290.0),
			Vector2(tx - 140.0 + bend, top_ceil),
		])
		var right_edge := PackedVector2Array([
			Vector2(tx + 148.0 + bend, top_ceil),
			Vector2(tx + 58.0 + bend, cam_pos.y - 280.0),
			Vector2(tx + 34.0 + bend * 0.6, cam_pos.y - 60.0),
			Vector2(tx + 52.0 + bend * 0.3, cam_pos.y + 150.0),
			Vector2(tx + 104.0, bot_floor),
		])
		var trunk_poly := PackedVector2Array()
		trunk_poly.append_array(left_edge)
		trunk_poly.append_array(right_edge)
		draw_colored_polygon(trunk_poly, l3_col)
		draw_polyline(right_edge, l3_bark_hi, 2.4, true)

		# Smooth 14-point Cubic Bezier Botanical Bough (100% organic curve, zero geometric corners!)
		var bp0 := Vector2(tx + 28.0 + bend, cam_pos.y - 295.0)
		var bp1 := Vector2(tx + 155.0 + bend * 0.5, cam_pos.y - 455.0)
		var bp2 := Vector2(tx + 335.0, cam_pos.y - 465.0)
		var bp3 := Vector2(tx + 490.0, cam_pos.y - 315.0)
		var bough_curve := _bezier3(bp0, bp1, bp2, bp3, 14)
		draw_polyline(bough_curve, l3_col, 24.0, true)
		draw_polyline(bough_curve, l3_bark_hi * Color(1, 1, 1, 0.45), 3.0, true)

		# Hanging Wisteria / Lantern Blossom Clusters draped gracefully along the Bezier bough!
		for v in range(6):
			var sample_idx := 2 + v * 2
			var anchor := bough_curve[mini(sample_idx, bough_curve.size() - 1)] + Vector2(0.0, 8.0)
			var vlen := 46.0 + _hash1(float(cell_id * 13 + v)) * 64.0
			var sway := sin(time_sec * 1.8 + anchor.x * 0.014) * 9.0
			var stem_c := hor.lerp(accent, 0.55)
			stem_c.a = 0.45
			draw_line(anchor, anchor + Vector2(sway, vlen), stem_c, 2.0, true)
			for b in range(4):
				var bt := float(b + 1) / 4.0
				var bp := anchor + Vector2(sway * bt + sin(float(b) * 2.1) * 3.5, vlen * bt)
				var r_blos := 6.0 - float(b) * 1.1
				draw_circle(bp, r_blos, Color(accent.r * 1.15, accent.g * 1.05, accent.b * 1.25, 0.58))
			draw_texture_rect(_orb_tex, Rect2(anchor + Vector2(sway * 0.5 - 24.0, vlen * 0.25), Vector2(48.0, vlen * 0.9)), false, Color(accent.r, accent.g, accent.b, 0.15))

		# Layered glowing bioluminescent shelf-fungi on tree waist
		for m_i in range(2):
			var my := cam_pos.y - 20.0 + float(m_i) * 125.0 - h * 45.0
			var side := -1.0 if m_i == 0 else 1.0
			var mx := tx + bend * 0.45 + side * 38.0
			var shelf_c := Color(accent.r * 0.95, accent.g * 1.1, accent.b * 1.15, 0.62)
			draw_colored_polygon(PackedVector2Array([
				Vector2(mx - 36.0, my + 6.0),
				Vector2(mx - 18.0, my - 9.0),
				Vector2(mx + 18.0, my - 9.0),
				Vector2(mx + 36.0, my + 6.0),
			]), shelf_c)
			draw_line(Vector2(mx - 28.0, my + 6.0), Vector2(mx + 28.0, my + 6.0), Color(accent.r * 1.35, accent.g * 1.35, accent.b * 1.35, 0.75), 2.0, true)
			draw_texture_rect(_orb_tex, Rect2(Vector2(mx - 54.0, my - 34.0), Vector2(108.0, 68.0)), false, Color(accent.r, accent.g, accent.b, 0.16))
	)

	# ==========================================================================
	# LAYER 4 (0.54x parallax): Luminous Valley Mist Cushion (makes play-plane pop!)
	# ==========================================================================
	var mist_col := hor.lerp(accent, 0.35)
	mist_col.a = 0.24
	for m in range(6):
		var mx := cam_pos.x - 1200.0 + fposmod(-scroll_x * 0.54 + float(m) * 480.0, 2880.0)
		var my := cam_pos.y + 150.0 + sin(time_sec * 0.75 + float(m) * 1.3) * 24.0
		draw_texture_rect(_orb_tex, Rect2(Vector2(mx - 440.0, my - 175.0), Vector2(880.0, 350.0)), false, mist_col)


func draw_foreground_framing(canvas: CanvasItem) -> void:
	var step := 1040.0
	var parallax_x := scroll_x * 1.26
	var first_cell := int(floor((parallax_x - 1250.0) / step))
	var dark_sil := Color(0.02, 0.015, 0.048, 0.86)

	for c in range(first_cell, first_cell + 4):
		var sx := cam_pos.x + (float(c) * step - parallax_x)
		var h := _hash1(float(c) * 7.3)
		var by := cam_pos.y + 560.0
		canvas.draw_colored_polygon(PackedVector2Array([
			Vector2(sx - 95.0, by),
			Vector2(sx + 35.0, by - 82.0 - h * 38.0),
			Vector2(sx + 175.0, by - 36.0),
			Vector2(sx + 295.0, by),
		]), dark_sil)


func _draw_repeating_band(parallax_factor: float, cell_width: float, draw_cell: Callable) -> void:
	var px := scroll_x * parallax_factor
	var first_id := int(floor((px - 1400.0) / cell_width))
	var last_id := int(ceil((px + 1400.0) / cell_width))
	for cid in range(first_id, last_id + 1):
		var world_x := cam_pos.x + (float(cid) * cell_width - px)
		draw_cell.call(cid, world_x)
