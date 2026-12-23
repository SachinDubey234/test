class_name VerletRibbon
extends Node2D

var segment_count: int = 20
var segment_length: float = 5.0
var base_width: float = 5.8
var visible_stream: bool = true
var alpha_scale: float = 1.0
var lift_bias: float = -155.0

var _points: PackedVector2Array = PackedVector2Array()
var _prev_points: PackedVector2Array = PackedVector2Array()
var _time: float = 0.0
var _initialized: bool = false

var core_color: Color = Color(0.88, 0.14, 0.18, 1.0)
var tail_color: Color = Color(0.60, 0.07, 0.13, 1.0)
var surge_boost: float = 0.0


func _ready() -> void:
	light_mask = 0


func reset_at(world_anchor: Vector2) -> void:
	_points.resize(segment_count)
	_prev_points.resize(segment_count)
	for i in range(segment_count):
		var t := float(i) / float(segment_count - 1)
		var arch_y := -sin(t * PI * 0.82) * 18.0 - float(i) * 0.5
		var p := world_anchor + Vector2(-float(i) * segment_length, arch_y)
		_points[i] = p
		_prev_points[i] = p
	_initialized = true
	queue_redraw()


func step_ribbon(delta: float, world_anchor: Vector2, player_vel: Vector2) -> void:
	if not _initialized:
		reset_at(world_anchor)
		return

	_time += delta
	var dt := clampf(delta, 0.001, 0.033)
	_points[0] = world_anchor
	_prev_points[0] = world_anchor

	var speed := player_vel.length()
	var wind_x := -maxf(270.0, speed * 0.48)
	for i in range(1, segment_count):
		var cur := _points[i]
		var vel := (cur - _prev_points[i]) * 0.84
		_prev_points[i] = cur
		# Arches gracefully UP above the Spirit Fox's back in a silk S-wave (leaving back & crescent moon clear!)
		var t := float(i) / float(segment_count - 1)
		var wave := sin(_time * (8.2 + surge_boost * 3.2) - float(i) * 0.52) * (16.0 + float(i) * 1.8)
		var arch_lift := lift_bias * (1.0 - t * 0.85)
		var ext := Vector2(wind_x, arch_lift + wave) * dt * 0.48
		_points[i] = cur + vel + ext

	for _iter in range(6):
		_points[0] = world_anchor
		for i in range(segment_count - 1):
			var a := _points[i]
			var b := _points[i + 1]
			var diff := b - a
			var d := diff.length()
			if d > 0.0001:
				var err := (d - segment_length) / d
				if i == 0:
					_points[i + 1] = b - diff * err
				else:
					_points[i] = a + diff * (err * 0.32)
					_points[i + 1] = b - diff * (err * 0.68)
			else:
				_points[i + 1] = a + Vector2(-segment_length, 0.0)

	queue_redraw()


func _draw() -> void:
	if not _initialized or not visible_stream or alpha_scale <= 0.01 or _points.size() < 4:
		return

	var inv_xform := global_transform.affine_inverse()
	var main_pts := PackedVector2Array()
	main_pts.resize(segment_count)
	for i in range(segment_count):
		main_pts[i] = inv_xform * _points[i]

	# Twin-tail silk scarf: secondary shorter ribbon diverges slightly above/behind main ribbon!
	var root := main_pts[0]
	var sub_count := 15
	var sub_pts := PackedVector2Array()
	sub_pts.resize(sub_count)
	for i in range(sub_count):
		var t := float(i) / float(sub_count - 1)
		var wave_off := sin(_time * 9.6 - float(i) * 0.65 + 1.4) * (5.5 * t)
		sub_pts[i] = root + (main_pts[i] - root) * 0.78 + Vector2(-3.0 * t, -7.5 * sin(t * PI * 0.85) + wave_off)

	var c_sub_top := tail_color.darkened(0.08)
	var c_sub_bot := tail_color.darkened(0.26)
	var c_main_top := core_color
	var c_main_bot := tail_color
	c_sub_top.a *= alpha_scale
	c_sub_bot.a *= alpha_scale
	c_main_top.a *= alpha_scale
	c_main_bot.a *= alpha_scale

	_draw_silk_tail(sub_pts, base_width * 0.74, c_sub_top, c_sub_bot)
	_draw_silk_tail(main_pts, base_width, c_main_top, c_main_bot)


func _draw_silk_tail(pts: PackedVector2Array, width_max: float, col_top: Color, col_bot: Color) -> void:
	var n := pts.size()
	var left_side := PackedVector2Array()
	var right_side := PackedVector2Array()
	left_side.resize(n)
	right_side.resize(n)

	for i in range(n):
		var t := float(i) / float(n - 1)
		var dir: Vector2
		if i == 0:
			dir = (pts[1] - pts[0]).normalized()
		elif i == n - 1:
			dir = (pts[i] - pts[i - 1]).normalized()
		else:
			dir = (pts[i + 1] - pts[i - 1]).normalized()
		if dir.length_squared() < 0.001:
			dir = Vector2.LEFT
		var normal := Vector2(-dir.y, dir.x)
		var profile := sin(pow(t, 0.62) * PI * 0.96) * (1.0 - t * 0.35)
		var w := maxf(0.9, width_max * (0.34 + 0.78 * profile))
		left_side[i] = pts[i] + normal * w
		right_side[i] = pts[i] - normal * w

	var outline_col := Color(0.16, 0.04, 0.10, 0.90 * col_top.a)
	var hi_col := col_top.lightened(0.16)
	hi_col.a = col_top.a

	for i in range(n - 1):
		var l0 := left_side[i]
		var r0 := right_side[i]
		var l1 := left_side[i + 1]
		var r1 := right_side[i + 1]
		var t0 := float(i) / float(n - 1)
		var t1 := float(i + 1) / float(n - 1)
		var ct0 := col_top.lerp(col_bot, t0 * 0.55)
		var cb0 := col_bot.darkened(t0 * 0.15)
		var ct1 := col_top.lerp(col_bot, t1 * 0.55)
		var cb1 := col_bot.darkened(t1 * 0.15)

		if absf((r0 - l0).cross(r1 - l0)) > 0.02:
			draw_polygon(PackedVector2Array([l0, r0, r1]), PackedColorArray([ct0, cb0, cb1]))
		if absf((r1 - l0).cross(l1 - l0)) > 0.02:
			draw_polygon(PackedVector2Array([l0, r1, l1]), PackedColorArray([ct0, cb1, ct1]))

	draw_polyline(left_side, hi_col, 1.3, true)
	draw_polyline(left_side, outline_col, 1.1, true)
	draw_polyline(right_side, outline_col, 1.15, true)
