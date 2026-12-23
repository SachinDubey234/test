class_name HUDController
extends Control

signal request_start_run()
signal request_restart_run()
signal request_return_title()
signal request_toggle_pause()
signal request_select_form(form_idx: int)

enum UIState { TITLE, RUNNING, PAUSED, SUMMARY }

var ui_state: int = UIState.TITLE
var show_mastery_drawer: bool = false
var show_settings_drawer: bool = false

# Live telemetry fed by GameWorld
var distance_m: float = 0.0
var run_time_sec: float = 0.0
var speed_px: float = 0.0
var health: int = 3
var max_health: int = 3
var aegis_active: bool = false
var active_form: int = 0
var flow_mult: int = 1
var flow_meter: float = 0.0
var score: int = 0
var is_ahead_of_pb: bool = false

# Summary snapshot
var summary_data: Dictionary = {}

# Banner / Toast queue
var banner_text: String = ""
var banner_sub: String = ""
var banner_col: Color = Color.WHITE
var banner_timer: float = 0.0

var _anim_time: float = 0.0
var _form_highlight_x: float = 0.0
var _clickable_rects: Array[Dictionary] = []
var _orb_tex: ImageTexture


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_orb_tex = ProceduralTextures.get_soft_orb_texture(64)
	SaveManager.milestone_unlocked.connect(_on_milestone_unlocked)


func _on_milestone_unlocked(_id: String, title: String, reward_text: String) -> void:
	show_banner("MASTERY UNLOCKED: " + title.to_upper(), reward_text, Color(2.4, 2.0, 0.65))


func show_banner(title: String, subtitle: String, col: Color) -> void:
	banner_text = title
	banner_sub = subtitle
	banner_col = col
	banner_timer = 3.2


func step_hud(delta: float) -> void:
	_anim_time += delta
	if banner_timer > 0.0:
		banner_timer = maxf(0.0, banner_timer - delta)
	_form_highlight_x = lerpf(_form_highlight_x, float(active_form), clampf(delta * 16.0, 0.0, 1.0))
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var mpos: Vector2 = event.position
		for item in _clickable_rects:
			var r: Rect2 = item["rect"]
			if r.has_point(mpos):
				AudioEngine.play_sfx("ui_click")
				var act: String = item["action"]
				_execute_ui_action(act)
				accept_event()
				return


func _execute_ui_action(act: String) -> void:
	match act:
		"play":
			show_mastery_drawer = false
			show_settings_drawer = false
			request_start_run.emit()
		"restart":
			request_restart_run.emit()
		"title":
			request_return_title.emit()
		"resume":
			request_toggle_pause.emit()
		"aspect_prev":
			SaveManager.cycle_aspect(-1)
		"aspect_next":
			SaveManager.cycle_aspect(1)
		"toggle_mastery":
			show_mastery_drawer = not show_mastery_drawer
			if show_mastery_drawer:
				show_settings_drawer = false
		"toggle_settings":
			show_settings_drawer = not show_settings_drawer
			if show_settings_drawer:
				show_mastery_drawer = false
		"opt_shake":
			SaveManager.shake_scale = 0.0 if SaveManager.shake_scale > 0.6 else (0.5 if SaveManager.shake_scale < 0.2 else 1.0)
			SaveManager.save_data()
		"opt_lum":
			SaveManager.high_luminance = not SaveManager.high_luminance
			SaveManager.save_data()
		"opt_speed":
			SaveManager.speed_assist = 0.85 if SaveManager.speed_assist > 0.92 else 1.0
			SaveManager.save_data()
		"opt_vol":
			SaveManager.master_volume = 0.0 if SaveManager.master_volume > 0.8 else (0.5 if SaveManager.master_volume < 0.2 else 0.85)
			AudioEngine.apply_master_volume(SaveManager.master_volume)
			SaveManager.save_data()
		"form_0":
			request_select_form.emit(0)
		"form_1":
			request_select_form.emit(1)
		"form_2":
			request_select_form.emit(2)


func _draw() -> void:
	_clickable_rects.clear()
	var vp := get_viewport_rect().size
	if vp.x < 10.0:
		vp = Vector2(1920.0, 1080.0)

	if ui_state == UIState.TITLE:
		_draw_title_overlook(vp)
	else:
		_draw_active_hud(vp)
		if ui_state == UIState.PAUSED:
			_draw_pause_modal(vp)
		elif ui_state == UIState.SUMMARY:
			_draw_summary_modal(vp)


func _draw_panel_box(rect: Rect2, fill: Color, border: Color, border_w: float = 1.8) -> void:
	draw_rect(rect, fill, true)
	draw_rect(rect, border, false, border_w)


func _draw_centered_text(y: float, cx: float, text: String, size: int, col: Color) -> void:
	var font := ThemeDB.fallback_font
	var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, size)
	draw_string(font, Vector2(cx - ts.x * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _draw_button(rect: Rect2, label: String, accent: Color, action: String, primary: bool = false) -> void:
	var fill := Color(accent.r * 0.16, accent.g * 0.14, accent.b * 0.22, 0.88) if primary else Color(0.05, 0.04, 0.11, 0.82)
	var border := Color(accent.r, accent.g, accent.b, 0.92 if primary else 0.55)
	_draw_panel_box(rect, fill, border, 2.2 if primary else 1.5)
	var font := ThemeDB.fallback_font
	var fsize := 22 if primary else 17
	var ts := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
	draw_string(font, Vector2(rect.get_center().x - ts.x * 0.5, rect.get_center().y + ts.y * 0.28), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, accent if primary else Color(0.92, 0.95, 1.0))
	_clickable_rects.append({"rect": rect, "action": action})


func _draw_title_overlook(vp: Vector2) -> void:
	var cx := vp.x * 0.54
	var top_y := vp.y * 0.24
	var pulse := 0.88 + 0.12 * sin(_anim_time * 3.2)

	# Soft dark glass backdrop behind Title Hero Text so it pops against waterfalls/god-rays!
	var hero_card := Rect2(cx - 295.0, top_y - 62.0, 590.0, 256.0)
	_draw_panel_box(hero_card, Color(0.03, 0.025, 0.085, 0.72), Color(0.55, 1.35, 1.65, 0.42), 1.6)
	draw_texture_rect(_orb_tex, Rect2(Vector2(cx - 320.0, top_y - 95.0), Vector2(640.0, 220.0)), false, Color(0.42, 0.90, 1.25, 0.16))

	_draw_centered_text(top_y, cx, "SOLSTICE SHIFT", 62, Color(1.45, 1.38, 1.18, 0.98))
	draw_line(Vector2(cx - 210.0, top_y + 18.0), Vector2(cx + 210.0, top_y + 18.0), Color(0.55, 1.55, 1.85, 0.75), 2.0, true)
	_draw_centered_text(top_y + 45.0, cx, "LUMINOUS ENDLESS SHAPESHIFTER", 17, Color(0.75, 0.92, 1.05, 0.94))

	# Play CTA + Personal Best
	var play_rect := Rect2(cx - 148.0, top_y + 78.0, 296.0, 56.0)
	_draw_button(play_rect, "PLAY   [ SPACE ]", Color(1.75 * pulse, 1.45 * pulse, 0.62), "play", true)

	if SaveManager.best_distance_m > 0.5:
		_draw_centered_text(top_y + 168.0, cx, "PERSONAL BEST   %.0f m   ·   BEST FLOW x%d" % [SaveManager.best_distance_m, maxi(1, SaveManager.best_combo)], 17, Color(1.45, 1.25, 0.65, 0.96))
	else:
		_draw_centered_text(top_y + 168.0, cx, "SHIFT IN STRIDE TO CARRY MOMENTUM ACROSS THE MERIDIAN", 15, Color(0.82, 0.90, 1.0, 0.92))

	# Aspect Selector + Mastery + Comfort bar
	var aspect := SaveManager.get_active_aspect()
	var bar_y := vp.y - 196.0
	var asp_txt := "ASPECT: %s  (%d/%d)  [A/D]" % [String(aspect["name"]).to_upper(), SaveManager.unlocked_aspects.size(), SaveManager.ASPECTS.size()]
	_draw_button(Rect2(cx - 380.0, bar_y, 330.0, 42.0), asp_txt, aspect["ribbon_core"], "aspect_next", false)
	var unlocked_cnt := SaveManager.unlocked_milestones.size()
	_draw_button(Rect2(cx - 34.0, bar_y, 198.0, 42.0), "MASTERY (%d/8) [M]" % unlocked_cnt, Color(0.65, 1.75, 1.95), "toggle_mastery", false)
	_draw_button(Rect2(cx + 180.0, bar_y, 200.0, 42.0), "COMFORT / AUDIO [O]", Color(0.85, 0.9, 1.1), "toggle_settings", false)

	# Bottom 3-Form Quick Reference Rail (generous width so subtitles never clip!)
	var rail_y := vp.y - 126.0
	var cards := [
		{"key": "[1 / J]", "name": "SPIRIT FOX", "desc": "Fast Sprint · [SPACE] Leap · [S] Slide", "col": Color(0.62, 1.85, 2.15), "f": 0},
		{"key": "[2 / K]", "name": "LUNA MOTH", "desc": "Soaring Glide · Updrafts · [S] Dive", "col": Color(0.48, 1.95, 1.55), "f": 1},
		{"key": "[3 / L]", "name": "PANGOLIN", "desc": "Slope Overdrive · Shatter Monoliths", "col": Color(2.05, 1.48, 0.48), "f": 2},
	]
	var total_w := 1096.0
	var start_x := vp.x * 0.5 - total_w * 0.5
	for i in range(3):
		var c: Dictionary = cards[i]
		var r := Rect2(start_x + float(i) * 372.0, rail_y, 352.0, 82.0)
		_draw_panel_box(r, Color(0.035, 0.03, 0.095, 0.86), c["col"] * Color(1, 1, 1, 0.58), 1.6)
		_draw_form_glyph(r.position + Vector2(36.0, 41.0), int(c["f"]), c["col"], 0.95)
		var font := ThemeDB.fallback_font
		draw_string(font, r.position + Vector2(72.0, 34.0), "%s  %s" % [c["name"], c["key"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, c["col"])
		draw_string(font, r.position + Vector2(72.0, 58.0), String(c["desc"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.85, 0.90, 0.98, 0.92))

	if show_mastery_drawer:
		_draw_mastery_drawer(vp)
	elif show_settings_drawer:
		_draw_settings_drawer(vp)


func _draw_mastery_drawer(vp: Vector2) -> void:
	var r := Rect2(vp.x * 0.5 - 410.0, vp.y * 0.5 - 230.0, 820.0, 420.0)
	_draw_panel_box(r, Color(0.035, 0.03, 0.095, 0.95), Color(0.65, 1.75, 2.05, 0.85), 2.2)
	_draw_centered_text(r.position.y + 42.0, r.get_center().x, "MERIDIAN MASTERY MILESTONES", 26, Color(1.5, 1.9, 2.1))
	var font := ThemeDB.fallback_font
	for i in range(SaveManager.MILESTONE_DEFS.size()):
		var def: Dictionary = SaveManager.MILESTONE_DEFS[i]
		var done: bool = SaveManager.unlocked_milestones.get(def["id"], false)
		var row_y := r.position.y + 82.0 + float(i) * 38.0
		var col := Color(1.75, 1.55, 0.55) if done else Color(0.58, 0.65, 0.78)
		var badge := "[UNLOCKED]" if done else "[LOCKED]"
		draw_string(font, Vector2(r.position.x + 34.0, row_y), "%s  %s" % [badge, def["title"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, col)
		draw_string(font, Vector2(r.position.x + 325.0, row_y), String(def["desc"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.82, 0.86, 0.95, 0.9))
	_draw_button(Rect2(r.get_center().x - 90.0, r.end.y - 52.0, 180.0, 38.0), "CLOSE [M]", Color(0.8, 0.9, 1.0), "toggle_mastery", false)


func _draw_settings_drawer(vp: Vector2) -> void:
	var r := Rect2(vp.x * 0.5 - 310.0, vp.y * 0.5 - 190.0, 620.0, 340.0)
	_draw_panel_box(r, Color(0.035, 0.03, 0.095, 0.95), Color(1.4, 1.35, 1.85, 0.85), 2.2)
	_draw_centered_text(r.position.y + 42.0, r.get_center().x, "ACCESSIBILITY, COMFORT & AUDIO", 24, Color(1.3, 1.4, 1.8))

	var shake_lbl := "SCREEN SHAKE: %d%%" % int(round(SaveManager.shake_scale * 100.0))
	var lum_lbl := "LUMINANCE & GLOW: %s" % ("HIGH HDR" if SaveManager.high_luminance else "COMFORT SOFT")
	var spd_lbl := "GAME PACE: %s" % ("100% STANDARD" if SaveManager.speed_assist > 0.92 else "85% RELAXED ASSIST")
	var vol_lbl := "MASTER AUDIO: %d%%" % int(round(SaveManager.master_volume * 100.0))

	_draw_button(Rect2(r.position.x + 80.0, r.position.y + 74.0, 460.0, 42.0), shake_lbl, Color(0.75, 1.65, 1.95), "opt_shake", false)
	_draw_button(Rect2(r.position.x + 80.0, r.position.y + 126.0, 460.0, 42.0), lum_lbl, Color(1.75, 1.45, 0.65), "opt_lum", false)
	_draw_button(Rect2(r.position.x + 80.0, r.position.y + 178.0, 460.0, 42.0), spd_lbl, Color(0.65, 1.85, 1.45), "opt_speed", false)
	_draw_button(Rect2(r.position.x + 80.0, r.position.y + 230.0, 460.0, 42.0), vol_lbl, Color(1.25, 1.15, 1.85), "opt_vol", false)
	_draw_button(Rect2(r.get_center().x - 90.0, r.end.y - 50.0, 180.0, 38.0), "DONE [O]", Color(0.85, 0.9, 1.0), "toggle_settings", false)


func _draw_active_hud(vp: Vector2) -> void:
	var font := ThemeDB.fallback_font

	# 1. TOP-LEFT: Obsidian-Glass Pill + 3 Spirit Flames + Flow Multiplier Bar
	var tl_box := Rect2(24.0, 18.0, 256.0, 96.0)
	_draw_panel_box(tl_box, Color(0.035, 0.03, 0.095, 0.80), Color(0.45, 0.54, 0.76, 0.50), 1.6)

	var tl := Vector2(38.0, 30.0)
	for i in range(max_health):
		var fp := tl + Vector2(float(i) * 38.0 + 16.0, 18.0)
		var alive := i < health
		var flicker := sin(_anim_time * 7.0 + float(i) * 1.4) * 2.2 if alive else 0.0
		var fcol := Color(1.95, 1.18, 0.48, 0.96) if alive else Color(0.24, 0.20, 0.36, 0.72)
		if alive:
			draw_texture_rect(_orb_tex, Rect2(fp - Vector2(20.0, 20.0), Vector2(40.0, 40.0)), false, Color(1.8, 0.95, 0.35, 0.22))
		draw_colored_polygon(PackedVector2Array([
			fp + Vector2(0.0, -15.0 + flicker),
			fp + Vector2(10.5, -2.0),
			fp + Vector2(6.0, 11.5),
			fp + Vector2(0.0, 14.5),
			fp + Vector2(-6.0, 11.5),
			fp + Vector2(-10.5, -2.0),
		]), fcol)
		if alive:
			draw_circle(fp + Vector2(0.0, 3.0), 4.0, Color(2.2, 2.0, 1.35, 0.95))

	if aegis_active:
		var wp := tl + Vector2(float(max_health) * 38.0 + 20.0, 18.0)
		draw_arc(wp, 11.0, 0.0, TAU, 24, Color(2.1, 1.75, 0.55, 0.95), 2.6, true)
		draw_string(font, wp + Vector2(17.0, 5.0), "AEGIS", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(2.1, 1.8, 0.65))

	# Flow Multiplier Bar below Spirit Flames
	var flow_rect := Rect2(38.0, 70.0, 226.0, 11.0)
	_draw_panel_box(flow_rect, Color(0.06, 0.05, 0.14, 0.88), Color(0.45, 0.55, 0.75, 0.55), 1.3)
	var fill_t := clampf(flow_meter / 100.0, 0.0, 1.0)
	var fbar_col := Color(0.55, 1.75, 2.05) if flow_mult < 5 else Color(2.1, 1.75, 0.55)
	draw_rect(Rect2(flow_rect.position + Vector2(2, 2), Vector2((flow_rect.size.x - 4.0) * fill_t, flow_rect.size.y - 4.0)), fbar_col, true)
	var flow_lbl := "SOLAR SURGE x5" if flow_mult >= 5 else ("FLOW x%d" % flow_mult)
	draw_string(font, Vector2(38.0, 102.0), flow_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, fbar_col)
	var pts_str := "%d PTS" % score
	var pts_ts := font.get_string_size(pts_str, HORIZONTAL_ALIGNMENT_RIGHT, -1, 14)
	draw_string(font, Vector2(264.0 - pts_ts.x, 102.0), pts_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.86, 0.92, 1.0, 0.92))

	# 2. TOP-CENTER: Signature 3-Creature Portrait Cards (exact ref1 Panel 9 layout & golden active glow!)
	var card_w := 56.0
	var card_h := 68.0
	var card_gap := 12.0
	var total_cards_w := card_w * 3.0 + card_gap * 2.0
	var cards_x0 := vp.x * 0.5 - total_cards_w * 0.5
	var cards_y0 := 18.0
	var gold_glow := Color(2.15, 1.65, 0.58, 0.96)
	var cream_icon := Color(0.95, 0.94, 0.92, 0.98)
	var dim_icon := Color(0.76, 0.78, 0.86, 0.68)

	var form_keys := ["1", "2", "3"]
	for f in range(3):
		var cr := Rect2(cards_x0 + float(f) * (card_w + card_gap), cards_y0, card_w, card_h)
		var is_sel := (f == active_form)
		if is_sel:
			draw_texture_rect(_orb_tex, Rect2(cr.position - Vector2(14.0, 14.0), cr.size + Vector2(28.0, 28.0)), false, Color(1.8, 1.25, 0.35, 0.28))
			_draw_panel_box(cr, Color(0.14, 0.11, 0.14, 0.88), gold_glow, 2.6)
		else:
			_draw_panel_box(cr, Color(0.05, 0.05, 0.12, 0.74), Color(0.50, 0.54, 0.68, 0.48), 1.5)
		var sc := cr.get_center() + Vector2(0.0, -2.0)
		var ic := cream_icon if is_sel else dim_icon
		_draw_form_glyph(sc, f, ic, 0.94 if is_sel else 0.86)
		draw_string(font, cr.position + Vector2(card_w - 13.0, card_h - 6.0), form_keys[f], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, gold_glow if is_sel else dim_icon)
		_clickable_rects.append({"rect": cr, "action": "form_%d" % f})

	# 3. TOP-RIGHT: Obsidian-Glass Pill + Distance (m), NEW BEST badge, Run Time, Live Speed
	var tr_h := 94.0 if (is_ahead_of_pb and SaveManager.best_distance_m >= 5.0) else 76.0
	var tr_box := Rect2(vp.x - 242.0, 18.0, 218.0, tr_h)
	_draw_panel_box(tr_box, Color(0.035, 0.03, 0.095, 0.82), Color(0.45, 0.54, 0.76, 0.50), 1.6)

	var right_x := vp.x - 38.0
	var dist_str := "%.0f m" % distance_m
	var d_ts := font.get_string_size(dist_str, HORIZONTAL_ALIGNMENT_RIGHT, -1, 32)
	var dist_col := Color(2.15, 1.75, 0.58) if is_ahead_of_pb else Color(0.96, 0.98, 1.05)
	draw_string(font, Vector2(right_x - d_ts.x, 54.0), dist_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, dist_col)

	var mins := int(run_time_sec) / 60
	var secs := fmod(run_time_sec, 60.0)
	var kmh := int(round((speed_px / ChunkBuilder.PX_PER_METER) * 3.6))
	var sub_str := "%d:%05.2f  ·  %d km/h" % [mins, secs, kmh]
	var s_ts := font.get_string_size(sub_str, HORIZONTAL_ALIGNMENT_RIGHT, -1, 15)
	draw_string(font, Vector2(right_x - s_ts.x, 78.0), sub_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.84, 0.91, 1.0, 0.96))

	if is_ahead_of_pb and SaveManager.best_distance_m >= 5.0:
		var nb := "NEW PERSONAL BEST"
		var nb_ts := font.get_string_size(nb, HORIZONTAL_ALIGNMENT_RIGHT, -1, 13)
		draw_string(font, Vector2(right_x - nb_ts.x, 99.0), nb, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(2.15, 1.75, 0.55))

	# 4. Biome / Mastery Toast Banner (with crisp dark pill backing!)
	if banner_timer > 0.0:
		var ba := sin(minf(banner_timer * 3.0, 1.0) * PI * 0.5) * clampf((3.2 - banner_timer) * 4.0, 0.0, 1.0)
		var bw := 540.0
		var bh := 56.0 if banner_sub != "" else 38.0
		_draw_panel_box(Rect2(vp.x * 0.5 - bw * 0.5, 92.0, bw, bh), Color(0.03, 0.025, 0.085, 0.80 * ba), Color(0.55, 0.7, 0.95, 0.45 * ba), 1.4)
		var bc := Color(minf(banner_col.r, 1.65), minf(banner_col.g, 1.65), minf(banner_col.b, 1.65), ba)
		_draw_centered_text(118.0, vp.x * 0.5, banner_text, 21, bc)
		if banner_sub != "":
			_draw_centered_text(139.0, vp.x * 0.5, banner_sub, 14, Color(0.88, 0.92, 1.0, ba * 0.92))


func _draw_form_glyph(center: Vector2, form_idx: int, col: Color, sc: float) -> void:
	draw_set_transform(center, 0.0, Vector2(sc, sc))
	if form_idx == 0:
		# Exact ref1 Panel 9 Icon 1: Upright Fox Bust facing right with collar slit & twin pointed ears
		draw_colored_polygon(PackedVector2Array([
			Vector2(-13, 18), Vector2(-9, 6), Vector2(-1, 5), Vector2(5, 11), Vector2(4, 18),
		]), col)
		draw_colored_polygon(PackedVector2Array([
			Vector2(-8, 3), Vector2(-5, -6), Vector2(4, -6), Vector2(14, 0.5), Vector2(12, 3.5), Vector2(3, 4), Vector2(-2, 2.5),
		]), col)
		draw_colored_polygon(PackedVector2Array([Vector2(-5.5, -5), Vector2(-3.5, -18), Vector2(0.5, -6)]), col)
		draw_colored_polygon(PackedVector2Array([Vector2(-0.5, -6), Vector2(3.5, -16.5), Vector2(5.0, -5)]), col)
	elif form_idx == 1:
		# Exact ref1 Panel 9 Icon 2: Symmetrical 4-Wing Butterfly / Luna Moth Silhouette
		draw_colored_polygon(PackedVector2Array([
			Vector2(-1.2, -3), Vector2(-15, -15), Vector2(-17, -7), Vector2(-12, 1), Vector2(-1.2, 0.5),
		]), col)
		draw_colored_polygon(PackedVector2Array([
			Vector2(1.2, -3), Vector2(15, -15), Vector2(17, -7), Vector2(12, 1), Vector2(1.2, 0.5),
		]), col)
		draw_colored_polygon(PackedVector2Array([
			Vector2(-1.2, 1), Vector2(-10, 2.5), Vector2(-11, 13), Vector2(-5, 17), Vector2(-1.2, 8),
		]), col)
		draw_colored_polygon(PackedVector2Array([
			Vector2(1.2, 1), Vector2(10, 2.5), Vector2(11, 13), Vector2(5, 17), Vector2(1.2, 8),
		]), col)
		draw_line(Vector2(0, -10), Vector2(0, 12), col, 2.4, true)
		draw_line(Vector2(0, -9), Vector2(-4.5, -15.5), col, 1.3, true)
		draw_line(Vector2(0, -9), Vector2(4.5, -15.5), col, 1.3, true)
	else:
		# Exact ref1 Panel 9 Icon 3: High-Arched Curled Armadillo / Pangolin Silhouette
		draw_colored_polygon(PackedVector2Array([
			Vector2(-13, 3), Vector2(-12, -8), Vector2(-5, -15), Vector2(5, -15), Vector2(12, -7), Vector2(13, 4), Vector2(5, 2), Vector2(-2, -1), Vector2(-7, 3),
		]), col)
		# Pointed tucked head & tiny forepaw on bottom-left
		draw_colored_polygon(PackedVector2Array([
			Vector2(-13, 2), Vector2(-7, 2), Vector2(-8, 12), Vector2(-13, 14),
		]), col)
		draw_colored_polygon(PackedVector2Array([
			Vector2(-5, 5), Vector2(-1, 5), Vector2(1, 14), Vector2(-3, 15),
		]), col)
		# Curled tapering tail tip on bottom-right
		draw_colored_polygon(PackedVector2Array([
			Vector2(8, 2), Vector2(13, 3), Vector2(12, 13), Vector2(6, 17), Vector2(8, 10),
		]), col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_pause_modal(vp: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.02, 0.015, 0.06, 0.62), true)
	var card := Rect2(vp.x * 0.5 - 230.0, vp.y * 0.5 - 165.0, 460.0, 330.0)
	_draw_panel_box(card, Color(0.04, 0.035, 0.11, 0.94), Color(0.65, 1.65, 2.05, 0.85), 2.2)
	_draw_centered_text(card.position.y + 52.0, card.get_center().x, "RUN PAUSED", 34, Color(1.35, 1.65, 1.95))
	_draw_button(Rect2(card.position.x + 80.0, card.position.y + 92.0, 300.0, 48.0), "RESUME   [ ESC ]", Color(0.65, 1.95, 2.15), "resume", true)
	_draw_button(Rect2(card.position.x + 80.0, card.position.y + 156.0, 300.0, 46.0), "QUICK RESTART   [ R ]", Color(2.15, 1.55, 0.55), "restart", false)
	_draw_button(Rect2(card.position.x + 80.0, card.position.y + 216.0, 300.0, 46.0), "RETURN TO OVERLOOK   [ T ]", Color(0.85, 0.9, 1.05), "title", false)


func _draw_summary_modal(vp: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.02, 0.015, 0.06, 0.58), true)
	var card := Rect2(vp.x * 0.5 - 290.0, vp.y * 0.5 - 240.0, 580.0, 470.0)
	var is_nb: bool = summary_data.get("is_new_best", false)
	var accent := Color(2.35, 1.85, 0.55) if is_nb else Color(0.65, 1.75, 2.15)
	_draw_panel_box(card, Color(0.04, 0.035, 0.11, 0.92), accent * Color(1, 1, 1, 0.85), 2.4)

	var header := "NEW PERSONAL BEST!" if is_nb else "MERIDIAN RUN COMPLETE"
	_draw_centered_text(card.position.y + 46.0, card.get_center().x, header, 22, accent)

	var d_val: float = summary_data.get("distance_m", 0.0)
	_draw_centered_text(card.position.y + 114.0, card.get_center().x, "%.0f m" % d_val, 64, Color(1.65, 1.55, 1.25))

	var t_val: float = summary_data.get("time_sec", 0.0)
	var mins := int(t_val) / 60
	var secs := fmod(t_val, 60.0)
	_draw_centered_text(card.position.y + 148.0, card.get_center().x, "%d:%05.2f   ·   BEST %.0f m" % [mins, secs, SaveManager.best_distance_m], 18, Color(0.78, 0.86, 0.98))

	# Biome Progress Bar (0 -> 350 -> 700 -> 1050m+)
	var bar_r := Rect2(card.position.x + 56.0, card.position.y + 178.0, card.size.x - 112.0, 14.0)
	_draw_panel_box(bar_r, Color(0.06, 0.05, 0.14, 0.9), Color(0.45, 0.52, 0.72, 0.55), 1.4)
	var prog := clampf(d_val / 1050.0, 0.02, 1.0)
	draw_rect(Rect2(bar_r.position + Vector2(2, 2), Vector2((bar_r.size.x - 4.0) * prog, bar_r.size.y - 4.0)), accent, true)
	_draw_centered_text(card.position.y + 212.0, card.get_center().x, "GLOAM (0m)  ·  PRISM (350m)  ·  CITADEL (700m)  ·  ASTRAL (1050m)", 13, Color(0.68, 0.76, 0.90))

	# Run Stats Grid
	var font := ThemeDB.fallback_font
	var stats := [
		["RESONANCE SCORE", "%d" % int(summary_data.get("score", 0))],
		["PEAK VELOCITY", "%d km/h" % int(summary_data.get("peak_kmh", 0))],
		["MONOLITHS SHATTERED", "%d" % int(summary_data.get("shatters", 0))],
		["SHAPESHIFTS / MAX FLOW", "%d  /  x%d" % [int(summary_data.get("shifts", 0)), int(summary_data.get("max_flow", 1))]],
	]
	for i in range(stats.size()):
		var col_i := i % 2
		var row_i := i / 2
		var sx := card.position.x + 62.0 + float(col_i) * 246.0
		var sy := card.position.y + 258.0 + float(row_i) * 62.0
		draw_string(font, Vector2(sx, sy), stats[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.62, 0.72, 0.88))
		draw_string(font, Vector2(sx, sy + 26.0), stats[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.96, 0.98, 1.05))

	_draw_button(Rect2(card.position.x + 56.0, card.end.y - 74.0, 226.0, 50.0), "RUN AGAIN [SPACE]", accent, "restart", true)
	_draw_button(Rect2(card.end.x - 282.0, card.end.y - 74.0, 226.0, 50.0), "OVERLOOK [T]", Color(0.85, 0.9, 1.05), "title", false)
