class_name PlayerRenderer
extends Node2D

enum Form { STRIDER = 0, ZEPHYR = 1, BASTION = 2 }

const CHAR_SCALE := 1.28

var current_form: int = Form.STRIDER
var gallop_phase: float = 0.0
var flap_phase: float = 0.0
var roll_angle: float = 0.0
var idle_time: float = 0.0
var updraft_blend: float = 0.0

var is_grounded: bool = true
var is_sliding: bool = false
var is_diving: bool = false
var in_updraft: bool = false
var aegis_active: bool = false
var invuln_timer: float = 0.0

var body_pitch: float = 0.0
var morph_flash: float = 0.0
var squash_vec: Vector2 = Vector2.ONE
var speed_ratio: float = 0.0

var ribbon: VerletRibbon
var aura_light: PointLight2D

var _back_canvas: _BackAuraCanvas
var _glow_group: CanvasGroup
var _glow_mat: ShaderMaterial
var _creature_canvas: _CreatureBodyCanvas
var _overlay_canvas: _FrontOverlayCanvas
var _orb_tex: ImageTexture
var _star_tex: ImageTexture

var _aura_motes: Array[Dictionary] = []


func _ready() -> void:
	light_mask = 0
	_orb_tex = ProceduralTextures.get_soft_orb_texture(64)
	_star_tex = ProceduralTextures.get_star_flare_texture(64)

	for i in range(10):
		_aura_motes.append({
			"phase": float(i) * 0.628,
			"rad": 26.0 + float(i % 4) * 11.0,
			"y_off": -28.0 + float((i % 5) - 2) * 10.0,
			"size": 2.4 + float(i % 3) * 1.1,
		})

	# 1. Soft atmospheric ground-contact pool & ambient luminescence behind character
	_back_canvas = _BackAuraCanvas.new()
	_back_canvas.r = self
	_back_canvas.z_index = -3
	_back_canvas.light_mask = 0
	add_child(_back_canvas)

	# 2. Flowing Twin-Tailed Silk Scarf (Verlet cloth)
	ribbon = VerletRibbon.new()
	ribbon.z_index = 1
	ribbon.base_width = 6.2
	ribbon.segment_length = 5.4
	ribbon.light_mask = 0
	add_child(ribbon)

	# 3. Contour-Hugging HDR Luminescent Character Group
	_glow_group = CanvasGroup.new()
	_glow_group.z_index = 0
	_glow_group.light_mask = 0
	_glow_group.fit_margin = 112.0
	_glow_group.clear_margin = 112.0
	_glow_mat = ShaderMaterial.new()
	_glow_mat.shader = load("res://shaders/character_glow.gdshader")
	_glow_group.material = _glow_mat
	add_child(_glow_group)

	_creature_canvas = _CreatureBodyCanvas.new()
	_creature_canvas.r = self
	_creature_canvas.light_mask = 0
	_glow_group.add_child(_creature_canvas)

	# 4. Crisp Front Scarf Drapes (Luna Moth Spread Ribbons) & Aegis Ward
	_overlay_canvas = _FrontOverlayCanvas.new()
	_overlay_canvas.r = self
	_overlay_canvas.z_index = 2
	_overlay_canvas.light_mask = 0
	add_child(_overlay_canvas)

	# 5. World-illuminating PointLight2D
	aura_light = PointLight2D.new()
	aura_light.position = Vector2(0.0, -30.0)
	aura_light.texture = ProceduralTextures.get_radial_light_texture(256)
	aura_light.texture_scale = 3.8
	aura_light.energy = 1.12
	aura_light.color = Color(0.62, 0.95, 1.0)
	aura_light.blend_mode = Light2D.BLEND_MODE_ADD
	aura_light.range_item_cull_mask = 1
	add_child(aura_light)


func trigger_morph_visual(new_form: int) -> void:
	current_form = new_form
	morph_flash = 1.0
	squash_vec = Vector2(1.26, 0.78) if new_form != Form.ZEPHYR else Vector2(0.86, 1.22)


func trigger_squash(sx: float, sy: float) -> void:
	squash_vec = Vector2(sx, sy)


func get_neck_world_anchor() -> Vector2:
	var local_off := Vector2(15.0, -35.5) * CHAR_SCALE
	if current_form == Form.STRIDER:
		# Anchored at top-nape of collar so scarf billows UP above Fox's back (leaving Crescent Moon visible!)
		local_off = (Vector2(18.0, -23.5) if is_sliding else Vector2(15.0, -35.5)) * CHAR_SCALE
	elif current_form == Form.ZEPHYR:
		var side_anchor := Vector2(11.0, -35.0) * CHAR_SCALE
		var spread_anchor := Vector2(0.0, -37.0) * CHAR_SCALE
		local_off = side_anchor.lerp(spread_anchor, updraft_blend)
	elif current_form == Form.BASTION:
		local_off = Vector2(-10.0, -43.5) * CHAR_SCALE
	return to_global(local_off.rotated(body_pitch * (0.35 if current_form == Form.BASTION else 1.0)))


func get_scarf_colors() -> Array[Color]:
	var aspect := SaveManager.get_active_aspect()
	var c_core: Color = aspect["ribbon_core"]
	var c_tail: Color = aspect["ribbon_tail"]
	# Rich velvety painted tones (capped < 0.94 so scarf stays deep crimson without blooming white!)
	var sc_core := Color(clampf(c_core.r, 0.0, 0.90), clampf(c_core.g, 0.0, 0.90), clampf(c_core.b, 0.0, 0.90), 1.0)
	var sc_tail := Color(clampf(c_tail.r, 0.0, 0.78), clampf(c_tail.g, 0.0, 0.78), clampf(c_tail.b, 0.0, 0.78), 1.0)
	return [sc_core, sc_tail]


func update_visuals(delta: float, vel: Vector2, slope_angle: float, surge_ratio: float) -> void:
	idle_time += delta
	morph_flash = move_toward(morph_flash, 0.0, delta * 6.8)
	squash_vec = squash_vec.lerp(Vector2.ONE, clampf(delta * 14.0, 0.0, 1.0))

	var scarf_cols := get_scarf_colors()
	ribbon.core_color = scarf_cols[0]
	ribbon.tail_color = scarf_cols[1]
	ribbon.surge_boost = surge_ratio

	speed_ratio = clampf((vel.x - 420.0) / 680.0, 0.0, 1.0)

	var target_updraft_blend := 1.0 if (current_form == Form.ZEPHYR and in_updraft and not is_diving) else 0.0
	updraft_blend = move_toward(updraft_blend, target_updraft_blend, delta * 5.6)

	var target_glow_col := Color(0.60, 0.95, 1.0, 1.0)
	var lum_mult := 1.0 if SaveManager.high_luminance else 0.52
	var glow_int := 1.95
	var glow_rad := 32.0

	if current_form == Form.STRIDER:
		ribbon.z_index = 1
		ribbon.lift_bias = -65.0 if is_sliding else -185.0
		if is_grounded:
			if vel.x > 40.0:
				gallop_phase += vel.x * delta * 0.0215
			else:
				gallop_phase += delta * 1.6
			body_pitch = lerp_angle(body_pitch, slope_angle, clampf(delta * 16.0, 0.0, 1.0))
		else:
			gallop_phase += delta * 4.2
			var air_angle := clampf(atan2(vel.y * 0.50, maxf(vel.x, 340.0)), -0.42, 0.46)
			body_pitch = lerp_angle(body_pitch, air_angle, clampf(delta * 11.0, 0.0, 1.0))
		target_glow_col = Color(0.60, 0.95, 1.0, 1.0)
		glow_int = 1.92 + surge_ratio * 0.45 + morph_flash * 1.45
		glow_rad = 31.0 + surge_ratio * 6.0 + morph_flash * 12.0
		aura_light.energy = (1.10 + surge_ratio * 0.35 + morph_flash * 0.9) * lum_mult

	elif current_form == Form.ZEPHYR:
		ribbon.z_index = 1
		ribbon.lift_bias = -45.0
		var flap_rate := 8.8 if in_updraft else (6.4 if vel.y >= -40.0 else 12.2)
		flap_phase += delta * flap_rate
		var side_pitch := clampf(atan2(vel.y * 0.50, maxf(vel.x, 320.0)), -0.42, 0.50)
		var target_p := lerpf(side_pitch, 0.0, updraft_blend * 0.90)
		body_pitch = lerp_angle(body_pitch, target_p, clampf(delta * 12.0, 0.0, 1.0))
		target_glow_col = Color(0.42, 1.0, 0.84, 1.0)
		glow_int = 2.18 + updraft_blend * 0.35 + surge_ratio * 0.48 + morph_flash * 1.45
		glow_rad = 35.0 + updraft_blend * 5.0 + surge_ratio * 6.0 + morph_flash * 12.0
		aura_light.energy = (1.25 + updraft_blend * 0.25 + surge_ratio * 0.35 + morph_flash * 0.95) * lum_mult

	elif current_form == Form.BASTION:
		ribbon.z_index = -1
		ribbon.lift_bias = -85.0
		roll_angle += (maxf(vel.x, 220.0) * delta) / (24.5 * CHAR_SCALE)
		body_pitch = lerp_angle(body_pitch, slope_angle * 0.55, clampf(delta * 12.0, 0.0, 1.0))
		target_glow_col = Color(1.0, 0.76, 0.34, 1.0)
		glow_int = 1.95 + speed_ratio * 0.55 + surge_ratio * 0.45 + morph_flash * 1.45
		glow_rad = 31.0 + speed_ratio * 7.0 + morph_flash * 12.0
		aura_light.energy = (1.18 + speed_ratio * 0.40 + morph_flash * 1.0) * lum_mult

	aura_light.color = aura_light.color.lerp(target_glow_col, clampf(delta * 8.5, 0.0, 1.0))

	var invuln_alpha := 1.0
	if invuln_timer > 0.0:
		invuln_alpha = 0.52 + 0.48 * sin(idle_time * 38.0)

	var stream_fade := 1.0
	if current_form == Form.ZEPHYR:
		stream_fade = clampf(1.0 - (updraft_blend - 0.12) / 0.42, 0.0, 1.0)
	ribbon.alpha_scale = invuln_alpha * stream_fade
	ribbon.step_ribbon(delta, get_neck_world_anchor(), vel)

	_glow_mat.set_shader_parameter("glow_color", aura_light.color)
	_glow_mat.set_shader_parameter("glow_intensity", glow_int * lum_mult)
	_glow_mat.set_shader_parameter("glow_radius_px", glow_rad)
	_glow_mat.set_shader_parameter("flash_mix", clampf(pow(morph_flash, 1.35), 0.0, 1.0))
	_glow_mat.set_shader_parameter("group_alpha", invuln_alpha)

	_back_canvas.queue_redraw()
	_creature_canvas.queue_redraw()
	_overlay_canvas.queue_redraw()


# ==============================================================================
# LAYER 1: BACK ATMOSPHERIC LUMINESCENCE & GROUND CONTACT GLOW
# ==============================================================================
class _BackAuraCanvas extends Node2D:
	var r: PlayerRenderer

	func _draw() -> void:
		if r == null:
			return
		var alpha_mod := 1.0 if r.invuln_timer <= 0.0 else (0.52 + 0.48 * sin(r.idle_time * 38.0))
		var lum := 1.0 if SaveManager.high_luminance else 0.55
		var gc := r.aura_light.color

		# Wide soft atmospheric luminescence behind creature silhouette
		var back_col := Color(gc.r * 1.25, gc.g * 1.25, gc.b * 1.25, 0.28 * alpha_mod * lum)
		draw_texture_rect(r._orb_tex, Rect2(Vector2(-88.0, -104.0), Vector2(176.0, 138.0)), false, back_col)

		# Ground-contact luminescence pool under paws / rolling Pangolin scales
		if r.is_grounded:
			var pool_w := 118.0 if r.current_form == PlayerRenderer.Form.STRIDER else 96.0
			var pool_col := Color(gc.r * 1.5, gc.g * 1.5, gc.b * 1.5, (0.38 + r.speed_ratio * 0.20) * alpha_mod * lum)
			draw_texture_rect(r._orb_tex, Rect2(Vector2(-pool_w * 0.5, -14.0), Vector2(pool_w, 26.0)), false, pool_col)

		# Floating bioluminescent firefly motes drifting around & behind the character
		for i in range(r._aura_motes.size()):
			var m: Dictionary = r._aura_motes[i]
			var t := r.idle_time * 2.1 + float(m["phase"])
			var drift_x := cos(t * 1.15) * float(m["rad"]) - r.speed_ratio * 26.0 * fmod(t * 0.35, 1.0)
			var drift_y := float(m["y_off"]) + sin(t * 1.6) * 13.0
			var twinkle := 0.45 + 0.55 * sin(t * 3.1)
			var sz := float(m["size"]) * (0.8 + 0.35 * twinkle)
			var mc := Color(gc.r * 1.65, gc.g * 1.65, gc.b * 1.65, 0.60 * twinkle * alpha_mod * lum)
			draw_texture_rect(r._star_tex, Rect2(Vector2(drift_x - sz * 2.0, drift_y - sz * 2.0), Vector2(sz * 4.0, sz * 4.0)), false, mc)


# ==============================================================================
# LAYER 2: EXACT HAND-PAINTED REFERENCE CREATURES (INSIDE LUMINESCENT CANVASGROUP)
# ==============================================================================
class _CreatureBodyCanvas extends Node2D:
	var r: PlayerRenderer

	func _draw() -> void:
		if r == null:
			return
		var scarf_cols := r.get_scarf_colors()
		var collar_main := scarf_cols[0]
		var collar_dark := scarf_cols[1]
		var sc := r.squash_vec * PlayerRenderer.CHAR_SCALE

		if r.current_form == PlayerRenderer.Form.STRIDER:
			draw_set_transform(Vector2(0.0, -23.0 * PlayerRenderer.CHAR_SCALE), r.body_pitch, sc)
			_draw_spirit_fox(collar_main, collar_dark)
		elif r.current_form == PlayerRenderer.Form.ZEPHYR:
			draw_set_transform(Vector2(0.0, -26.0 * PlayerRenderer.CHAR_SCALE), r.body_pitch, sc)
			_draw_luna_moth(collar_main, collar_dark)
		else:
			draw_set_transform(Vector2(0.0, -24.5 * PlayerRenderer.CHAR_SCALE), r.body_pitch * 0.35, sc)
			_draw_coiled_pangolin()

		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _safe_tri(a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc: Color) -> void:
		if absf((b - a).cross(c - a)) > 0.04:
			draw_polygon(PackedVector2Array([a, b, c]), PackedColorArray([ca, cb, cc]))

	func _safe_quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
		_safe_tri(a, b, c, ca, cb, cc)
		_safe_tri(a, c, d, ca, cc, cd)

	func _draw_crescent_moon(center: Vector2, rad: float, rot: float, fill_col: Color, rim_col: Color) -> void:
		var steps := 12
		var max_a := 2.06
		var c_in := Vector2(0.42 * rad, 0.0)
		var horn_ref := Vector2(cos(PI - max_a), sin(PI - max_a)) * rad
		var r_in := horn_ref.distance_to(c_in)
		var max_in_a := atan2(horn_ref.y - c_in.y, horn_ref.x - c_in.x)

		var out_pts := PackedVector2Array()
		var in_pts := PackedVector2Array()
		out_pts.resize(steps + 1)
		in_pts.resize(steps + 1)

		for i in range(steps + 1):
			var t := float(i) / float(steps)
			var a_out := PI + lerpf(-max_a, max_a, t)
			var p_o := Vector2(cos(a_out), sin(a_out)) * rad
			var span_in := PI - absf(max_in_a)
			var ang_i := PI + lerpf(-span_in, span_in, t)
			var p_i := c_in + Vector2(cos(ang_i), sin(ang_i)) * r_in
			if i == 0 or i == steps:
				p_i = p_o
			out_pts[i] = center + p_o.rotated(rot)
			in_pts[i] = center + p_i.rotated(rot)

		for i in range(steps):
			_safe_quad(out_pts[i], in_pts[i], in_pts[i + 1], out_pts[i + 1], fill_col, fill_col.lightened(0.12), fill_col.lightened(0.12), fill_col)

		draw_polyline(out_pts, rim_col, 1.25, true)
		draw_polyline(in_pts, rim_col, 1.15, true)

	# --------------------------------------------------------------------------
	# FORM 0: WHITE SPIRIT FOX (Exact match to ref1 Panels 1-3 & ref2 Panel 6)
	# --------------------------------------------------------------------------
	func _draw_fox_foreleg(shoulder: Vector2, paw: Vector2, coat: Color, paw_col: Color, ink: Color, w: float) -> void:
		var l1 := 12.0
		var l2 := 12.5
		var diff := paw - shoulder
		var dist := clampf(diff.length(), 3.0, (l1 + l2) * 0.98)
		var dir := diff / maxf(diff.length(), 0.001)
		var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
		var elbow := shoulder + dir.rotated(acos(cos_a) * 0.85) * l1
		var n1 := Vector2(-(elbow - shoulder).y, (elbow - shoulder).x).normalized()
		var n2 := Vector2(-(paw - elbow).y, (paw - elbow).x).normalized()

		var s_l := shoulder + n1 * (w * 1.15)
		var s_r := shoulder - n1 * (w * 0.95)
		var e_l := elbow + n1 * (w * 0.68)
		var e_r := elbow - n1 * (w * 0.62)
		var p_l := paw + n2 * (w * 0.46)
		var p_r := paw - n2 * (w * 0.46)

		_safe_quad(s_l, s_r, e_r, e_l, coat, coat.darkened(0.10), coat.darkened(0.10), coat)
		_safe_quad(e_l, e_r, p_r, p_l, coat, coat.darkened(0.10), paw_col, paw_col)
		var toe := paw + Vector2(3.8, 0.4)
		_safe_tri(p_l, p_r, toe, paw_col, paw_col, paw_col)
		draw_polyline(PackedVector2Array([s_l, e_l, p_l, toe, p_r, e_r]), ink, 1.4, true)

	func _draw_fox_hindleg(hip: Vector2, paw: Vector2, coat: Color, shade: Color, paw_col: Color, ink: Color, w: float) -> void:
		var diff := paw - hip
		var dist := clampf(diff.length(), 4.0, 25.5)
		var dir := diff / maxf(diff.length(), 0.001)
		var stifle := hip + dir.rotated(-0.46) * (dist * 0.46)
		var hock := hip.lerp(paw, 0.66) + dir.rotated(1.15) * 4.8

		var n_thigh := Vector2(-(stifle - hip).y, (stifle - hip).x).normalized()
		var h_back := hip - n_thigh * (w * 1.45)
		var h_front := hip + n_thigh * (w * 1.25)
		var st_front := stifle + Vector2(w * 0.85, 0.0)
		var hk_back := hock + Vector2(-w * 0.72, -0.5)
		var hk_front := hock + Vector2(w * 0.58, 0.5)
		var pw_back := paw + Vector2(-w * 0.46, 0.0)
		var pw_front := paw + Vector2(w * 0.50, 0.0)
		var toe := paw + Vector2(4.0, 0.4)

		_safe_quad(h_back, h_front, st_front, hk_back, shade, coat, coat, shade)
		_safe_tri(st_front, hk_front, hk_back, coat, coat, shade)
		_safe_quad(hk_back, hk_front, pw_front, pw_back, shade, coat, paw_col, paw_col)
		_safe_tri(pw_back, pw_front, toe, paw_col, paw_col, paw_col)
		draw_polyline(PackedVector2Array([h_back, hk_back, pw_back, toe, pw_front, hk_front, st_front]), ink, 1.4, true)

	func _draw_spirit_fox(collar_main: Color, collar_dark: Color) -> void:
		var coat_light := Color(0.91, 0.885, 0.87, 1.0)
		var coat_snow := Color(0.95, 0.945, 0.94, 1.0)
		var coat_shade := Color(0.68, 0.60, 0.68, 1.0)
		var far_coat := Color(0.51, 0.43, 0.54, 1.0)
		var ear_black := Color(0.07, 0.05, 0.11, 1.0)
		var paw_dark := Color(0.13, 0.09, 0.18, 1.0)
		var ink := Color(0.13, 0.09, 0.19, 0.96)
		var moon_gold := Color(0.94, 0.72, 0.18, 1.0)
		var moon_rim := Color(0.62, 0.40, 0.10, 0.94)

		var running := r.speed_ratio > 0.02 or not r.is_grounded
		var crouch_y := 8.5 if r.is_sliding else 0.0
		var spine_flex := sin(r.gallop_phase) * (3.2 if (running and r.is_grounded and not r.is_sliding) else 0.5)
		var breathe := sin(r.idle_time * 3.0) * (0.9 if not running else 0.0)

		# 1. Iconic Huge Bushy Spirit Fox Tail (14-station velvety curve + backward fur flicks + snowy zigzag tip!)
		var tail_root := Vector2(-20.0, -3.5 + crouch_y + spine_flex * 0.35)
		var twave := sin(r.gallop_phase * 1.05 - 0.7) * (5.6 if running else 1.8)
		var tail_lift := 0.5 if r.is_sliding else (-8.0 if not running else -5.0)
		var t_steps := 14
		var t_top := PackedVector2Array()
		var t_mid := PackedVector2Array()
		var t_bot := PackedVector2Array()
		t_top.resize(t_steps + 1)
		t_mid.resize(t_steps + 1)
		t_bot.resize(t_steps + 1)

		for i in range(t_steps + 1):
			var s := float(i) / float(t_steps)
			var curve_y := tail_lift * sin(s * PI * 0.88) + twave * pow(s, 1.35)
			var spine_p := tail_root + Vector2(-56.0 * s, curve_y)
			# Smooth lush brush envelope swelling mid-tail and tapering to a pointed furry tip
			var brush_env := sin(pow(s, 0.68) * PI)
			var w_up := 2.4 + 12.6 * brush_env
			var w_dn := 2.2 + 10.8 * brush_env
			if i == t_steps:
				w_up = 0.3
				w_dn = 0.3
			# Subtle organic fur tuft ripples along upper & lower brush
			var flick_u := 1.6 if (i == 6 or i == 9) else 0.0
			var flick_d := 1.8 if (i == 5 or i == 8) else 0.0
			var zig_x := -4.2 if (i == 8) else (2.8 if i == 9 else 0.0)
			t_top[i] = spine_p + Vector2(-flick_u * 1.2, -w_up - flick_u * 0.7)
			t_bot[i] = spine_p + Vector2(-flick_d * 1.1, w_dn + flick_d * 0.7)
			t_mid[i] = spine_p + Vector2(zig_x, 1.5 * (1.0 - s))

		for i in range(t_steps):
			var is_white_tip := (i >= 8)
			var next_white := (i + 1 >= 8)
			var cu0 := coat_snow if is_white_tip else coat_light
			var cu1 := coat_snow if next_white else coat_light
			var cl0 := coat_snow if is_white_tip else coat_shade
			var cl1 := coat_snow if next_white else coat_shade
			_safe_quad(t_top[i], t_mid[i], t_mid[i + 1], t_top[i + 1], cu0, cu0, cu1, cu1)
			_safe_quad(t_mid[i], t_bot[i], t_bot[i + 1], t_mid[i + 1], cl0, cl0.darkened(0.08), cl1.darkened(0.08), cl1)

		draw_polyline(t_top, ink, 1.55, true)
		draw_polyline(t_bot, ink, 1.55, true)

		# 2. Far-Side Articulated Fox Legs
		var foot_hb: Vector2
		var foot_fb: Vector2
		var foot_hn: Vector2
		var foot_fn: Vector2

		if r.is_sliding:
			foot_hb = Vector2(-36.0, 21.0)
			foot_hn = Vector2(-31.0, 22.5)
			foot_fb = Vector2(35.0, 20.5)
			foot_fn = Vector2(40.0, 22.0)
		elif not r.is_grounded:
			foot_hb = Vector2(-35.0, 17.0)
			foot_hn = Vector2(-29.0, 20.0)
			foot_fb = Vector2(28.0, 11.0)
			foot_fn = Vector2(33.0, 8.5)
		elif not running:
			foot_hb = Vector2(-21.5, 23.0)
			foot_hn = Vector2(-16.0, 23.0)
			foot_fb = Vector2(10.5, 23.0)
			foot_fn = Vector2(14.5, 23.0)
		else:
			var stride_x := 20.5
			var lift_y := 12.5
			var ph_hn := r.gallop_phase
			var ph_hb := r.gallop_phase + 0.65
			var ph_fn := r.gallop_phase + PI + 0.25
			var ph_fb := r.gallop_phase + PI + 0.90
			foot_hb = Vector2(-18.0 + cos(ph_hb) * stride_x, 23.0 + minf(0.0, sin(ph_hb) * lift_y))
			foot_hn = Vector2(-16.0 + cos(ph_hn) * stride_x, 23.0 + minf(0.0, sin(ph_hn) * lift_y))
			foot_fb = Vector2(14.0 + cos(ph_fb) * stride_x, 23.0 + minf(0.0, sin(ph_fb) * lift_y))
			foot_fn = Vector2(16.0 + cos(ph_fn) * stride_x, 23.0 + minf(0.0, sin(ph_fn) * lift_y))

		_draw_fox_hindleg(Vector2(-16.5, 1.5 + crouch_y), foot_hb, far_coat, far_coat.darkened(0.14), paw_dark, ink, 3.6)
		_draw_fox_foreleg(Vector2(12.5, 1.0 + crouch_y), foot_fb, far_coat, paw_dark, ink, 3.1)

		# 3. Sculpted Spirit Fox Torso + Taupe-Lavender Underbelly
		var p_rump := Vector2(-22.0, -3.5 + crouch_y + spine_flex * 0.3)
		var p_back := Vector2(-5.0, -9.8 + crouch_y - spine_flex * 0.55 + breathe * 0.4)
		var p_withers := Vector2(12.0, -10.8 + crouch_y - spine_flex * 0.35 + breathe * 0.5)
		var p_neck_top := Vector2(20.0, -13.2 + crouch_y * 0.85)
		var p_chest := Vector2(21.5, 1.5 + crouch_y * 0.75 + breathe * 0.4)
		var p_brisket := Vector2(11.0, 5.8 + crouch_y * 0.75)
		var p_waist := Vector2(-5.5, 3.2 + crouch_y * 0.75 - spine_flex * 0.25)
		var p_groin := Vector2(-17.5, 4.8 + crouch_y * 0.75)

		var spine_hub := Vector2(-1.0, -2.5 + crouch_y)
		var torso_ring: Array[Vector2] = [p_rump, p_back, p_withers, p_neck_top, p_chest, p_brisket, p_waist, p_groin]
		for i in range(torso_ring.size()):
			var a: Vector2 = torso_ring[i]
			var b: Vector2 = torso_ring[(i + 1) % torso_ring.size()]
			var ca := coat_shade if (i >= 4 and i <= 6) else coat_light
			var cb := coat_shade if (((i + 1) % torso_ring.size()) >= 4 and ((i + 1) % torso_ring.size()) <= 6) else coat_light
			_safe_tri(spine_hub, a, b, coat_light, ca, cb)

		_safe_quad(p_groin, p_waist, Vector2(-4.0, 0.2 + crouch_y), Vector2(-16.0, 1.2 + crouch_y), coat_shade, coat_shade, coat_light, coat_shade)
		_safe_quad(p_waist, p_brisket, Vector2(12.0, 0.8 + crouch_y), Vector2(-4.0, 0.2 + crouch_y), coat_shade, coat_shade, coat_light, coat_light)
		_safe_tri(p_brisket, p_chest, Vector2(15.0, -1.5 + crouch_y), coat_shade, coat_shade, coat_light)

		draw_polyline(PackedVector2Array([p_rump, p_back, p_withers, p_neck_top]), ink, 1.6, true)
		draw_polyline(PackedVector2Array([p_chest, p_brisket, p_waist, p_groin]), ink, 1.5, true)

		# 4. Near-Side Articulated Fox Legs + Bold Shoulder Golden Crescent Moon!
		_draw_fox_hindleg(Vector2(-15.0, 2.0 + crouch_y), foot_hn, coat_light, coat_shade, paw_dark, ink, 4.0)
		_draw_fox_foreleg(Vector2(14.0, 1.8 + crouch_y), foot_fn, coat_light, paw_dark, ink, 3.4)
		draw_circle(Vector2(-15.0, 1.0 + crouch_y), 4.6, coat_light)
		draw_circle(Vector2(13.8, 0.5 + crouch_y), 4.2, coat_light)

		_draw_crescent_moon(Vector2(8.2, -2.6 + crouch_y), 5.6, -0.45, moon_gold, moon_rim)

		# 5. Snug Crimson Scarf Collar around Neck
		var c0 := Vector2(13.0, -11.5 + crouch_y * 0.85)
		var c1 := Vector2(17.8, -12.8 + crouch_y * 0.85)
		var c2 := Vector2(23.2, -0.2 + crouch_y * 0.75)
		var c3 := Vector2(18.5, 2.6 + crouch_y * 0.75)
		_safe_quad(c0, c1, c2, c3, collar_main.lightened(0.08), collar_main, collar_dark, collar_dark)
		draw_polyline(PackedVector2Array([c0, c1, c2, c3, c0]), Color(0.16, 0.04, 0.10, 0.95), 1.4, true)

		# 6. Sculpted Fox Head, Pointed Muzzle, Cheek Fluff & Iconic Black-Tipped Ears
		var head_pos := Vector2(24.5, -13.8 + crouch_y * 0.82 + breathe * 0.6)
		if r.is_sliding:
			head_pos = Vector2(29.0, -5.0)
		elif running:
			head_pos += Vector2(2.2, 1.2)

		var ear_back_tilt := -4.5 if r.is_sliding else (-1.8 if running else 0.0)

		# Far Fox Ear (bold black upper tip!)
		var fe_l := head_pos + Vector2(0.5, -5.8)
		var fe_r := head_pos + Vector2(5.5, -4.5)
		var fe_tip := head_pos + Vector2(3.8 + ear_back_tilt * 0.7, -22.0 - ear_back_tilt * 0.3)
		var fe_m0 := fe_l.lerp(fe_tip, 0.44)
		var fe_m1 := fe_r.lerp(fe_tip, 0.44)
		_safe_quad(fe_l, fe_r, fe_m1, fe_m0, coat_shade, coat_shade, coat_shade, coat_shade)
		_safe_tri(fe_m0, fe_m1, fe_tip, ear_black, ear_black, ear_black)
		draw_polyline(PackedVector2Array([fe_l, fe_tip, fe_r]), ink, 1.45, true)

		# Fox Cranium & Pointed Muzzle
		var h_hub := head_pos + Vector2(2.0, -1.0)
		var h_nape := head_pos + Vector2(-6.8, -4.5)
		var h_crown := head_pos + Vector2(1.5, -7.2)
		var h_brow := head_pos + Vector2(8.2, -4.8)
		var h_bridge := head_pos + Vector2(13.5, -1.6)
		var h_nose := head_pos + Vector2(19.2, 1.2)
		var h_lip := head_pos + Vector2(12.2, 3.8)
		var h_jaw := head_pos + Vector2(3.5, 4.8)
		var h_cheek1 := head_pos + Vector2(-3.8, 5.6)
		var h_cheek2 := head_pos + Vector2(-6.8, 2.8)

		var head_pts: Array[Vector2] = [h_nape, h_crown, h_brow, h_bridge, h_nose, h_lip, h_jaw, h_cheek1, h_cheek2]
		for i in range(head_pts.size()):
			var a: Vector2 = head_pts[i]
			var b: Vector2 = head_pts[(i + 1) % head_pts.size()]
			var ca := coat_shade if (i >= 5 and i <= 7) else (coat_snow if i == 3 else coat_light)
			var cb := coat_shade if (((i + 1) % head_pts.size()) >= 5 and ((i + 1) % head_pts.size()) <= 7) else coat_light
			_safe_tri(h_hub, a, b, coat_light, ca, cb)

		draw_polyline(PackedVector2Array([h_crown, h_brow, h_bridge, h_nose, h_lip, h_jaw, h_cheek1]), ink, 1.5, true)
		draw_circle(h_nose + Vector2(-0.6, -0.1), 1.9, ear_black)

		# Slanted dark fox eye + brow + catchlight
		var eye_c := head_pos + Vector2(6.8, -1.8)
		_safe_quad(
			eye_c + Vector2(-2.6, -0.8),
			eye_c + Vector2(0.5, -1.6),
			eye_c + Vector2(2.7, 0.5),
			eye_c + Vector2(-0.4, 1.2),
			ear_black, ear_black, ear_black, ear_black
		)
		draw_line(eye_c + Vector2(-3.1, -1.4), eye_c + Vector2(3.0, 0.2), ear_black, 1.4, true)
		draw_circle(eye_c + Vector2(0.6, -0.5), 0.72, coat_snow)

		# Near Tall Triangular Fox Ear (Cream base + Inner Fluff + Bold Jet-Black Tip!)
		var ne_l := head_pos + Vector2(-5.8, -3.5)
		var ne_r := head_pos + Vector2(0.6, -5.8)
		var ne_tip := head_pos + Vector2(-5.2 + ear_back_tilt, -23.0 - ear_back_tilt * 0.35)
		var ne_m0 := ne_l.lerp(ne_tip, 0.45)
		var ne_m1 := ne_r.lerp(ne_tip, 0.45)
		_safe_quad(ne_l, ne_r, ne_m1, ne_m0, coat_light, coat_light, coat_light, coat_light)
		_safe_tri(ne_m0, ne_m1, ne_tip, ear_black, ear_black, ear_black)
		_safe_tri(
			ne_l.lerp(ne_r, 0.30) + Vector2(0.4, -0.5),
			ne_r.lerp(ne_l, 0.18) + Vector2(-0.2, -0.4),
			ne_l.lerp(ne_tip, 0.58) + Vector2(1.4, 0.8),
			coat_shade, coat_shade, coat_shade.lightened(0.14)
		)
		draw_polyline(PackedVector2Array([ne_l, ne_tip, ne_r]), ink, 1.5, true)

	# --------------------------------------------------------------------------
	# FORM 1: LUMINOUS LUNA MOTH (Smooth dual-pose: ref1 Side-Glide <-> ref2 Spread Soar!)
	# --------------------------------------------------------------------------
	func _draw_moth_eyespot(center: Vector2, rx: float, ry: float, rot: float) -> void:
		var cream := Color(0.93, 0.90, 0.74, 0.98)
		var ochre := Color(0.78, 0.54, 0.22, 0.98)
		var dark_p := Color(0.11, 0.09, 0.18, 0.98)
		var rose := Color(0.66, 0.32, 0.46, 0.95)
		var pts_outer := PackedVector2Array()
		var pts_inner := PackedVector2Array()
		for i in range(12):
			var a := TAU * float(i) / 12.0
			pts_outer.append(center + Vector2(cos(a) * rx, sin(a) * ry).rotated(rot))
			pts_inner.append(center + Vector2(cos(a) * rx * 0.60, sin(a) * ry * 0.60).rotated(rot))
		for i in range(12):
			var ni := (i + 1) % 12
			_safe_tri(center, pts_outer[i], pts_outer[ni], ochre, cream, cream)
			_safe_tri(center, pts_inner[i], pts_inner[ni], dark_p, dark_p if i < 6 else rose, dark_p if ni < 6 else rose)
		pts_outer.append(pts_outer[0])
		draw_polyline(pts_outer, Color(0.22, 0.36, 0.38, 0.85), 1.0, true)
		draw_arc(center, minf(rx, ry) * 0.42, rot - 0.9, rot + 0.9, 8, Color(0.96, 0.96, 0.96, 0.95), 1.2, true)

	func _draw_feathery_antenna(base: Vector2, tip: Vector2, curve_perp: float, col: Color, shaft_col: Color) -> void:
		var dir := tip - base
		var perp := Vector2(-dir.y, dir.x).normalized()
		var steps := 7
		var left_p := PackedVector2Array()
		var right_p := PackedVector2Array()
		var spine_p := PackedVector2Array()
		for i in range(steps + 1):
			var t := float(i) / float(steps)
			var sp := base.lerp(tip, t) + perp * (sin(t * PI) * curve_perp)
			var w := sin(pow(t, 0.7) * PI) * 3.6
			spine_p.append(sp)
			left_p.append(sp + perp * w)
			right_p.append(sp - perp * w * 0.85)
		for i in range(steps):
			_safe_quad(left_p[i], right_p[i], right_p[i + 1], left_p[i + 1], col.lightened(0.10), col.darkened(0.10), col.darkened(0.10), col.lightened(0.10))
		draw_polyline(spine_p, shaft_col, 1.3, true)

	func _draw_swallowtail_streamer(root_l: Vector2, root_r: Vector2, mid: Vector2, tip: Vector2, mint: Color, cream_edge: Color, vein_col: Color) -> void:
		var dir := (tip - mid).normalized()
		if dir.length_squared() < 0.001:
			dir = Vector2.DOWN
		var perp := Vector2(-dir.y, dir.x)
		# Slender tapering ribbon waist flaring into a delicate pointed Actias luna leaf paddle!
		var neck_l := root_l.lerp(mid, 0.65) + perp * 1.35
		var neck_r := root_r.lerp(mid, 0.65) - perp * 1.35
		var pad_c := mid.lerp(tip, 0.58)
		var pad_l := pad_c + perp * 3.6
		var pad_r := pad_c - perp * 3.1

		_safe_quad(root_l, root_r, neck_r, neck_l, mint, mint, mint.darkened(0.06), mint)
		_safe_quad(neck_l, neck_r, pad_r, pad_l, mint, mint.darkened(0.06), cream_edge, mint.lightened(0.12))
		_safe_tri(pad_l, pad_r, tip, mint.lightened(0.14), cream_edge, cream_edge)
		draw_polyline(PackedVector2Array([neck_r, pad_r, tip]), cream_edge, 1.4, true)
		draw_polyline(PackedVector2Array([neck_l, pad_l, tip]), Color(0.22, 0.48, 0.46, 0.72), 1.1, true)
		draw_polyline(PackedVector2Array([(root_l + root_r) * 0.5, (neck_l + neck_r) * 0.5, pad_c, tip]), vein_col, 1.0, true)

	func _draw_luna_forewing(hub: Vector2, pts: Array[Vector2], root_col: Color, mid_col: Color, rim_col: Color, costal_col: Color, vein_col: Color, eye_pos: Vector2, eye_rot: float) -> void:
		for i in range(pts.size() - 1):
			var p0 := pts[i]
			var p1 := pts[i + 1]
			var c0 := mid_col if (i == 0 or i == pts.size() - 1) else rim_col
			var c1 := mid_col if (i + 1 == pts.size() - 1) else rim_col
			_safe_tri(hub, p0, p1, root_col, c0, c1)

		for i in range(1, pts.size() - 1):
			draw_line(hub.lerp(pts[i], 0.14), pts[i].lerp(hub, 0.05), vein_col, 1.15, true)

		var outer_chain := PackedVector2Array()
		for i in range(1, pts.size()):
			outer_chain.append(pts[i])
		draw_polyline(outer_chain, Color(0.88, 0.96, 0.91, 0.98), 1.9, true)
		draw_polyline(outer_chain, Color(0.22, 0.46, 0.45, 0.70), 1.0, true)

		# Bold Plum-Rose Costal Leading Edge Bar (classic Actias luna signature!)
		draw_polyline(PackedVector2Array([hub, pts[0], pts[1], pts[2]]), costal_col, 3.4, true)
		draw_polyline(PackedVector2Array([hub, pts[0], pts[1]]), costal_col.lightened(0.20), 1.2, true)

		_draw_moth_eyespot(eye_pos, 4.8, 3.5, eye_rot)

	func _draw_luna_moth(collar_main: Color, collar_dark: Color) -> void:
		var b := r.updraft_blend * r.updraft_blend * (3.0 - 2.0 * r.updraft_blend)
		var flap := sin(r.flap_phase)
		var dive_tuck := 0.52 if r.is_diving else 1.0

		# Rich non-blooming seafoam-aqua & emerald tones so veins, mauve bar & eyespots read crisply!
		var wing_root := Color(0.35, 0.74, 0.69, 0.97)
		var wing_aqua := Color(0.49, 0.85, 0.79, 0.97)
		var wing_far := Color(0.30, 0.66, 0.63, 0.94)
		var wing_rim := Color(0.76, 0.93, 0.87, 0.98)
		var costal_mauve := Color(0.52, 0.25, 0.41, 0.98)
		var vein_col := Color(0.82, 0.95, 0.90, 0.65)
		var tail_mint := Color(0.46, 0.85, 0.73, 0.97)
		var tail_cream := Color(0.82, 0.74, 0.48, 0.96)
		var fluff_white := Color(0.93, 0.93, 0.95, 1.0)
		var fluff_shade := Color(0.75, 0.77, 0.85, 1.0)
		var ant_gold := Color(0.76, 0.66, 0.42, 1.0)
		var ant_shaft := Color(0.45, 0.35, 0.22, 0.95)
		var moon_gold := Color(0.95, 0.74, 0.20, 1.0)
		var body_ink := Color(0.18, 0.14, 0.26, 0.85)

		var wave1 := sin(r.flap_phase * 0.85 - 0.9) * 5.2
		var wave2 := cos(r.flap_phase * 0.85 - 0.4) * 4.2

		# A. RIGHT / FAR WING & HINDWING
		var r_flap_side := (-16.0 * flap - 6.0) * dive_tuck
		var r_flap_spread := -12.0 * flap
		var r_hub := Vector2(7.0, -7.0).lerp(Vector2(5.5, -11.0), b)

		var rw_side: Array[Vector2] = [
			Vector2(1.0, -25.0 + r_flap_side * 0.45),
			Vector2(-11.0, -42.0 + r_flap_side * 0.85),
			Vector2(-22.0, -41.0 + r_flap_side * 0.85),
			Vector2(-27.0, -27.0 + r_flap_side * 0.60),
			Vector2(-22.0, -12.0 + r_flap_side * 0.35),
			Vector2(-8.0, -2.0),
		]
		var rw_spread: Array[Vector2] = [
			Vector2(30.0, -21.0 + r_flap_spread * 0.45),
			Vector2(58.0, -16.0 + r_flap_spread * 0.88),
			Vector2(68.0, -5.0 + r_flap_spread),
			Vector2(60.0, 6.0 + r_flap_spread * 0.82),
			Vector2(44.0, 13.0 + r_flap_spread * 0.58),
			Vector2(24.0, 11.0 + r_flap_spread * 0.30),
		]
		var rw_pts: Array[Vector2] = []
		for i in range(6):
			rw_pts.append(rw_side[i].lerp(rw_spread[i], b))

		var rhw_hub := Vector2(-2.0, 2.0).lerp(Vector2(4.0, -3.0), b)
		var rhw_p0 := Vector2(-12.0, 6.0).lerp(Vector2(28.0, 10.0 + r_flap_spread * 0.3), b)
		var rhw_p1 := Vector2(-20.0, 15.0).lerp(Vector2(24.0, 21.0 + r_flap_spread * 0.2), b)
		var rhw_p2 := Vector2(-15.0, 19.0).lerp(Vector2(13.5, 24.0), b)
		var rhw_p3 := Vector2(-11.0, 17.0).lerp(Vector2(9.0, 23.5), b)
		var rhw_p4 := Vector2(-5.0, 9.0).lerp(Vector2(2.0, 15.0), b)
		_safe_tri(rhw_hub, rhw_p0, rhw_p1, wing_far.lerp(wing_root, b), wing_aqua, wing_rim)
		_safe_tri(rhw_hub, rhw_p1, rhw_p2, wing_far.lerp(wing_root, b), wing_rim, tail_mint)
		_safe_tri(rhw_hub, rhw_p2, rhw_p3, wing_far.lerp(wing_root, b), tail_mint, tail_mint)
		_safe_tri(rhw_hub, rhw_p3, rhw_p4, wing_far.lerp(wing_root, b), tail_mint, wing_aqua)
		draw_polyline(PackedVector2Array([rhw_p0, rhw_p1, rhw_p2]), wing_rim, 1.5, true)
		if b > 0.25:
			_draw_moth_eyespot(Vector2(13.5, 13.0), 3.3 * b, 2.6 * b, 0.35)

		var rt_mid := Vector2(-27.0, 29.0 + wave2 * 0.6).lerp(Vector2(11.0 + wave2 * 0.35, 41.0), b)
		var rt_tip := Vector2(-42.0, 44.0 + wave2).lerp(Vector2(12.5 + wave2 * 0.6, 61.0), b)
		_draw_swallowtail_streamer(rhw_p2, rhw_p3, rt_mid, rt_tip, tail_mint.darkened(0.08 * (1.0 - b)), tail_cream, vein_col)

		var r_eye := Vector2(-10.0, -25.0 + r_flap_side * 0.55).lerp(Vector2(36.0, -6.0 + r_flap_spread * 0.6), b)
		_draw_luna_forewing(
			r_hub, rw_pts,
			wing_far.lerp(wing_root, b),
			wing_far.lerp(wing_aqua, b),
			wing_rim, costal_mauve, vein_col,
			r_eye, lerpf(-0.6, 0.35, b)
		)

		# B. LEFT HINDWING + LEFT SWALLOWTAIL STREAMER
		var l_flap_side := (-22.0 * flap - 4.0) * dive_tuck
		var l_flap_spread := -12.0 * flap

		var lhw_hub := Vector2(1.0, 0.0).lerp(Vector2(-4.0, -3.0), b)
		var lhw_p0 := Vector2(-24.0, 3.0 + l_flap_side * 0.25).lerp(Vector2(-28.0, 10.0 + l_flap_spread * 0.3), b)
		var lhw_p1 := Vector2(-27.0, 13.0 + l_flap_side * 0.15).lerp(Vector2(-24.0, 21.0 + l_flap_spread * 0.2), b)
		var lhw_p2 := Vector2(-21.0, 18.0).lerp(Vector2(-13.5, 24.0), b)
		var lhw_p3 := Vector2(-16.5, 17.0).lerp(Vector2(-9.0, 23.5), b)
		var lhw_p4 := Vector2(-6.0, 10.0).lerp(Vector2(-2.0, 15.0), b)
		_safe_tri(lhw_hub, lhw_p0, lhw_p1, wing_root, wing_aqua, wing_rim)
		_safe_tri(lhw_hub, lhw_p1, lhw_p2, wing_root, wing_rim, tail_mint)
		_safe_tri(lhw_hub, lhw_p2, lhw_p3, wing_root, tail_mint, tail_mint)
		_safe_tri(lhw_hub, lhw_p3, lhw_p4, wing_root, tail_mint, wing_aqua)
		draw_polyline(PackedVector2Array([lhw_p0, lhw_p1, lhw_p2]), wing_rim, 1.6, true)
		_draw_moth_eyespot(Vector2(-14.5, 8.5).lerp(Vector2(-13.5, 13.0), b), 3.3, 2.6, -0.35)

		var lt_mid := Vector2(-37.0, 25.0 + wave1 * 0.6).lerp(Vector2(-11.0 + wave1 * 0.35, 41.0), b)
		var lt_tip := Vector2(-56.0, 35.0 + wave1).lerp(Vector2(-12.5 + wave1 * 0.6, 61.0), b)
		_draw_swallowtail_streamer(lhw_p2, lhw_p3, lt_mid, lt_tip, tail_mint, tail_cream, vein_col)

		# C. SNOWY FLUFFY MOTH ABDOMEN, THORAX, HEAD, ANTENNAE & GOLDEN MOON
		var l_hub := Vector2(4.5, -6.5).lerp(Vector2(-5.5, -11.0), b)
		var lw_side: Array[Vector2] = [
			Vector2(-6.0, -26.0 + l_flap_side * 0.55),
			Vector2(-25.0, -45.0 + l_flap_side),
			Vector2(-37.0, -41.0 + l_flap_side * 0.95),
			Vector2(-40.0, -24.0 + l_flap_side * 0.68),
			Vector2(-33.0, -8.0 + l_flap_side * 0.42),
			Vector2(-16.0, 2.0 + l_flap_side * 0.20),
		]
		var lw_spread: Array[Vector2] = [
			Vector2(-30.0, -21.0 + l_flap_spread * 0.45),
			Vector2(-58.0, -16.0 + l_flap_spread * 0.88),
			Vector2(-68.0, -5.0 + l_flap_spread),
			Vector2(-60.0, 6.0 + l_flap_spread * 0.82),
			Vector2(-44.0, 13.0 + l_flap_spread * 0.58),
			Vector2(-24.0, 11.0 + l_flap_spread * 0.30),
		]
		var lw_pts: Array[Vector2] = []
		for i in range(6):
			lw_pts.append(lw_side[i].lerp(lw_spread[i], b))
		var l_eye := Vector2(-21.5, -25.0 + l_flap_side * 0.65).lerp(Vector2(-36.0, -6.0 + l_flap_spread * 0.6), b)

		if b > 0.45:
			_draw_luna_forewing(l_hub, lw_pts, wing_root, wing_aqua, wing_rim, costal_mauve, vein_col, l_eye, lerpf(-0.45, -0.35, b))

		var abd_tip := Vector2(-13.0, 14.5).lerp(Vector2(0.0, 18.5), b)
		var thx_c := Vector2(7.5, -3.5).lerp(Vector2(0.0, -5.5), b)
		var body_dir := (thx_c - abd_tip).normalized()
		var body_perp := Vector2(-body_dir.y, body_dir.x)

		var b_l0 := thx_c + body_perp * 6.8
		var b_r0 := thx_c - body_perp * 6.8
		var b_l1 := thx_c.lerp(abd_tip, 0.52) + body_perp * 5.6
		var b_r1 := thx_c.lerp(abd_tip, 0.52) - body_perp * 5.6
		_safe_quad(b_l0, b_r0, b_r1, b_l1, fluff_white, fluff_shade, fluff_shade, fluff_white)
		_safe_tri(b_l1, b_r1, abd_tip, fluff_white, fluff_shade, fluff_shade)
		draw_polyline(PackedVector2Array([b_l0, b_l1, abd_tip, b_r1, b_r0]), body_ink, 1.2, true)
		draw_circle(thx_c, 7.2, fluff_white)

		var head_c := Vector2(15.2, -12.8).lerp(Vector2(0.5, -18.5), b)
		var ant1_base := head_c + Vector2(-1.5, -4.2).lerp(Vector2(-2.5, -3.8), b)
		var ant1_tip := head_c + Vector2(-8.5, -21.0).lerp(Vector2(-16.0, -16.0), b)
		var ant2_base := head_c + Vector2(2.2, -3.8).lerp(Vector2(2.2, -4.2), b)
		var ant2_tip := head_c + Vector2(6.8, -19.0).lerp(Vector2(4.5, -20.0), b)
		_draw_feathery_antenna(ant1_base, ant1_tip, 1.9, ant_gold, ant_shaft)
		_draw_feathery_antenna(ant2_base, ant2_tip, -1.7, ant_gold, ant_shaft)

		draw_circle(head_c, 5.8, fluff_white)
		_safe_tri(head_c + Vector2(3.5, -2.5), head_c + Vector2(7.6, 0.2), head_c + Vector2(2.8, 2.5), fluff_white, fluff_white, fluff_shade)
		draw_circle(head_c + Vector2(3.0, -0.6), 1.75, Color(0.08, 0.06, 0.14, 1.0))
		draw_circle(head_c + Vector2(3.4, -1.0), 0.55, Color.WHITE)

		var neck_c := head_c.lerp(thx_c, 0.44)
		var col_perp := body_perp * 7.4
		_safe_quad(
			neck_c + col_perp - body_dir * 2.3,
			neck_c + col_perp + body_dir * 2.5,
			neck_c - col_perp + body_dir * 2.5,
			neck_c - col_perp - body_dir * 2.3,
			collar_main.lightened(0.08), collar_main, collar_dark, collar_dark
		)
		var moon_pos := Vector2(12.2, -2.8).lerp(Vector2(0.2, -6.2), b)
		_draw_crescent_moon(moon_pos, 4.9, lerpf(-0.95, -PI * 0.5, b), moon_gold, Color(0.62, 0.40, 0.10, 0.94))

		if b <= 0.45:
			_draw_luna_forewing(l_hub, lw_pts, wing_root, wing_aqua, wing_rim, costal_mauve, vein_col, l_eye, lerpf(-0.45, -0.35, b))

	# --------------------------------------------------------------------------
	# FORM 2: COILED ARMORED PANGOLIN (Exact match to ref1 Panels 5-6 & ref2 Panels 1, 5)
	# --------------------------------------------------------------------------
	func _pangolin_scale_color(pos_norm: Vector2) -> Color:
		# Exact ref1 Panels 5-6 & ref2 Panels 1, 5 palette:
		# Upper-right dorsal crown = sunlit cream-ivory; mid-flank = dusty lavender-violet; lower-back = rich plum-violet!
		var sun_dot := clampf((pos_norm.x * 0.44 - pos_norm.y * 0.90 + 0.82) / 1.82, 0.0, 1.0)
		var shadow_violet := Color(0.38, 0.31, 0.53, 1.0)
		var mid_lavender := Color(0.58, 0.49, 0.71, 1.0)
		var crown_ivory := Color(0.94, 0.89, 0.77, 1.0)
		if sun_dot < 0.56:
			return shadow_violet.lerp(mid_lavender, sun_dot / 0.56)
		return mid_lavender.lerp(crown_ivory, (sun_dot - 0.56) / 0.44)

	func _draw_pointed_scale(center: Vector2, dir: Vector2, length: float, half_w: float, col: Color, ink: Color) -> void:
		var n := Vector2(-dir.y, dir.x)
		var p_base := center - dir * (length * 0.48)
		var p_l := center + n * half_w - dir * (length * 0.10)
		var p_m1 := center + n * (half_w * 0.52) + dir * (length * 0.34)
		var p_tip := center + dir * (length * 0.62)
		var p_m2 := center - n * (half_w * 0.52) + dir * (length * 0.34)
		var p_r := center - n * half_w - dir * (length * 0.10)
		var hi := col.lightened(0.11)
		var sh := col.darkened(0.14)
		# Plump curved artichoke/pangolin scale (4 convex fan triangles from p_base!)
		_safe_tri(p_base, p_l, p_m1, col, hi, hi)
		_safe_tri(p_base, p_m1, p_tip, col, hi, hi)
		_safe_tri(p_base, p_tip, p_m2, col, hi, col)
		_safe_tri(p_base, p_m2, p_r, col, col, sh)
		draw_polyline(PackedVector2Array([p_l, p_m1, p_tip, p_m2, p_r]), ink, 1.45, true)

	func _draw_coiled_pangolin() -> void:
		var R := 24.5
		var ink := Color(0.15, 0.10, 0.23, 0.96)
		var moon_gold := Color(0.95, 0.75, 0.19, 1.0)
		var moon_rim := Color(0.56, 0.36, 0.09, 0.95)

		var bob := Vector2(cos(r.roll_angle * 2.0) * 0.65, sin(r.roll_angle * 2.0) * 0.85)

		# 1. Shaded Base Armor Sphere
		var segs := 24
		for i in range(segs):
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			var d0 := Vector2(cos(a0), sin(a0))
			var d1 := Vector2(cos(a1), sin(a1))
			_safe_tri(bob, bob + d0 * (R * 0.96), bob + d1 * (R * 0.96), _pangolin_scale_color(Vector2.ZERO), _pangolin_scale_color(d0), _pangolin_scale_color(d1))

		# 2. Rolling Outer Perimeter of Overlapping Tangential Pangolin Scales (plump & rounded, not cog-spiky!)
		var rim_count := 16
		var step_a := TAU / float(rim_count)
		var phase_off := fmod(r.roll_angle, step_a)
		for i in range(rim_count):
			var ang := -PI + float(i) * step_a + phase_off
			var wrapped := wrapf(ang, -PI, PI)
			if wrapped > 0.04 and wrapped < 0.74:
				continue
			var radial := Vector2(cos(wrapped), sin(wrapped))
			var tangent := Vector2(-radial.y, radial.x)
			var scale_dir := (radial * 0.34 + tangent * 0.94).normalized()
			var sc_col := _pangolin_scale_color(radial)
			_draw_pointed_scale(bob + radial * (R * 0.84), scale_dir, 12.2, 6.2, sc_col, ink)

		# 3. Tucked Pangolin Snout & Fierce Slanted Dark Eye on Front-Right
		var face_c := bob + Vector2(12.8, 6.2)
		var snout_light := Color(0.84, 0.78, 0.86, 1.0)
		var snout_shade := Color(0.59, 0.51, 0.69, 1.0)
		_safe_quad(
			face_c + Vector2(-6.0, -7.0),
			face_c + Vector2(8.2, -3.5),
			face_c + Vector2(4.8, 8.8),
			face_c + Vector2(-6.5, 7.5),
			snout_light, snout_light, snout_shade, snout_shade
		)
		draw_polyline(PackedVector2Array([face_c + Vector2(8.2, -3.5), face_c + Vector2(4.8, 8.8), face_c + Vector2(-4.5, 8.2)]), ink, 1.5, true)

		var eye_p := face_c + Vector2(0.2, -0.4)
		_safe_quad(
			eye_p + Vector2(-3.3, -3.5),
			eye_p + Vector2(2.7, -1.2),
			eye_p + Vector2(2.1, 3.9),
			eye_p + Vector2(-2.9, 1.8),
			Color(0.07, 0.05, 0.12, 1.0),
			Color(0.07, 0.05, 0.12, 1.0),
			Color(0.14, 0.08, 0.22, 1.0),
			Color(0.07, 0.05, 0.12, 1.0)
		)
		draw_circle(eye_p + Vector2(0.5, -1.1), 1.05, Color.WHITE)
		draw_circle(face_c + Vector2(3.8, 5.2), 1.0, Color(0.12, 0.08, 0.19, 0.92))

		# 4. Dense Brick-Laid Concentric Artichoke Scales + Overhanging Ivory Brow Scales
		var ring1_angles: Array[float] = [-2.92, -2.46, -2.00, -1.54, -1.08, -0.64, -0.24, 0.08, 2.52, 2.02, 1.52, 1.06]
		for idx in range(ring1_angles.size()):
			var a: float = ring1_angles[idx] + sin(r.roll_angle * 2.0 + float(idx)) * 0.03
			var rad_v := Vector2(cos(a), sin(a))
			var tan_v := Vector2(-rad_v.y, rad_v.x)
			var s_dir := (rad_v * 0.28 + tan_v * 0.96).normalized()
			if a > -0.68 and a < 0.22:
				s_dir = Vector2(0.52, 0.85).normalized()
			_draw_pointed_scale(bob + rad_v * (R * 0.64), s_dir, 12.6, 6.4, _pangolin_scale_color(rad_v * 0.86), ink)

		var ring2_angles: Array[float] = [-2.70, -2.02, -1.34, -0.68, 2.28, 1.58, 0.88]
		for idx in range(ring2_angles.size()):
			var a: float = ring2_angles[idx] + cos(r.roll_angle * 2.0 + float(idx)) * 0.03
			var rad_v := Vector2(cos(a), sin(a))
			var tan_v := Vector2(-rad_v.y, rad_v.x)
			var s_dir := (rad_v * 0.22 + tan_v * 0.98).normalized()
			_draw_pointed_scale(bob + rad_v * (R * 0.36), s_dir, 12.8, 6.6, _pangolin_scale_color(rad_v * 0.58), ink)

		# Central overlapping cheek/shoulder plate + Bold Embossed Golden Crescent Moon!
		_draw_pointed_scale(bob + Vector2(-2.2, -1.2), Vector2(0.84, 0.54).normalized(), 13.5, 7.0, _pangolin_scale_color(Vector2(-0.1, -0.1)), ink)
		_draw_crescent_moon(bob + Vector2(0.8, -1.2), 6.3, -0.22, moon_gold, moon_rim)


# ==============================================================================
# LAYER 3: FRONT SCARF DRAPES (REF2 MOTH SPREAD RIBBONS) & AEGIS WARD
# ==============================================================================
class _FrontOverlayCanvas extends Node2D:
	var r: PlayerRenderer

	func _safe_tri(a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc: Color) -> void:
		if absf((b - a).cross(c - a)) > 0.04:
			draw_polygon(PackedVector2Array([a, b, c]), PackedColorArray([ca, cb, cc]))

	func _draw_draped_scarf_wing_ribbon(side_sign: float, alpha: float, col_top: Color, col_bot: Color) -> void:
		var wave := sin(r.idle_time * 7.5 + side_sign * 0.8) * 3.2
		var spine: Array[Vector2] = [
			Vector2(side_sign * 3.0, -32.5),
			Vector2(side_sign * 14.0, -24.0),
			Vector2(side_sign * 24.0, -10.5 + wave * 0.4),
			Vector2(side_sign * 36.0, 2.0 + wave * 0.7),
			Vector2(side_sign * 47.0, 12.5 + wave),
		]
		var widths: Array[float] = [3.2, 4.5, 5.6, 6.6, 7.4]
		var top_pts := PackedVector2Array()
		var bot_pts := PackedVector2Array()
		for i in range(spine.size()):
			var p: Vector2 = spine[i]
			var d: Vector2
			if i == 0:
				d = (spine[1] - spine[0]).normalized()
			elif i == spine.size() - 1:
				d = (spine[i] - spine[i - 1]).normalized()
			else:
				d = (spine[i + 1] - spine[i - 1]).normalized()
			var n := Vector2(-d.y, d.x) * side_sign
			top_pts.append(p - n * widths[i])
			bot_pts.append(p + n * widths[i])

		var ct := Color(col_top.r, col_top.g, col_top.b, alpha)
		var cb := Color(col_bot.r, col_bot.g, col_bot.b, alpha)
		for i in range(spine.size() - 1):
			_safe_tri(top_pts[i], bot_pts[i], bot_pts[i + 1], ct, cb, cb)
			_safe_tri(top_pts[i], bot_pts[i + 1], top_pts[i + 1], ct, cb, ct)

		var end_t := top_pts[spine.size() - 1]
		var end_b := bot_pts[spine.size() - 1]
		var end_mid := spine[spine.size() - 1] + Vector2(side_sign * 2.5, 2.5)
		var prong_outer := end_t + Vector2(side_sign * 8.0, 9.0 + wave * 0.3)
		var prong_inner := end_b + Vector2(side_sign * 2.8, 11.0 + wave * 0.3)
		_safe_tri(end_t, end_mid, prong_outer, ct, cb, ct)
		_safe_tri(end_mid, end_b, prong_inner, cb, cb, cb.darkened(0.15))

		var ink := Color(0.16, 0.04, 0.10, 0.92 * alpha)
		draw_polyline(top_pts, ct.lightened(0.16), 1.3, true)
		draw_polyline(top_pts, ink, 1.15, true)
		draw_polyline(bot_pts, ink, 1.15, true)

	func _draw() -> void:
		if r == null:
			return
		var invuln_alpha := 1.0 if r.invuln_timer <= 0.0 else (0.52 + 0.48 * sin(r.idle_time * 38.0))
		var scarf_cols := r.get_scarf_colors()

		if r.current_form == PlayerRenderer.Form.ZEPHYR and r.updraft_blend > 0.18:
			var drape_a := clampf((r.updraft_blend - 0.18) / 0.45, 0.0, 1.0) * invuln_alpha
			draw_set_transform(Vector2.ZERO, r.body_pitch, r.squash_vec * PlayerRenderer.CHAR_SCALE)
			_draw_draped_scarf_wing_ribbon(-1.0, drape_a, scarf_cols[0], scarf_cols[1])
			_draw_draped_scarf_wing_ribbon(1.0, drape_a, scarf_cols[0], scarf_cols[1])
			draw_circle(Vector2(0.0, -32.5), 4.6, Color(scarf_cols[0].r, scarf_cols[0].g, scarf_cols[0].b, drape_a))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		if r.aegis_active:
			var ward_c := Color(1.9, 1.6, 0.55, 0.72 * invuln_alpha)
			draw_arc(Vector2(0.0, -30.0), 52.0, r.idle_time * 3.0, r.idle_time * 3.0 + PI * 1.35, 32, ward_c, 2.6, true)
			draw_arc(Vector2(0.0, -30.0), 52.0, r.idle_time * 3.0 + PI, r.idle_time * 3.0 + PI * 1.65, 20, Color(0.5, 1.75, 1.95, 0.65 * invuln_alpha), 2.0, true)
