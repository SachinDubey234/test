class_name GameWorld
extends Node2D

var world_env: WorldEnvironment
var backdrop: ParallaxBackdrop
var chunks: ChunkBuilder
var player: PlayerController
var vfx: VFXManager
var camera: Camera2D

var fx_layer: CanvasLayer
var fx_rect: ColorRect
var fx_mat: ShaderMaterial

var hud_layer: CanvasLayer
var hud: HUDController

var run_time_sec: float = 0.0
var is_paused: bool = false
var hitstop_timer: float = 0.0
var shake_trauma: float = 0.0
var damage_flash: float = 0.0
var shock_progress: float = 1.0
var shock_uv: Vector2 = Vector2(0.32, 0.55)
var shock_tint: Color = Color.WHITE

var _cam_base_pos: Vector2 = Vector2(740.0, 520.0)
var _jump_was_down: bool = false
var _rng := RandomNumberGenerator.new()

# Optional CLI Automated Playtest & Screenshot Harness (`-- --playtest <dir>`)
var _playtest_mode: bool = false
var _playtest_dir: String = ""
var _playtest_elapsed: float = 0.0
var _captured_flags: Dictionary = {}
var _captured_coords: Dictionary = {}
var _telemetry_samples: Array[Dictionary] = []
var _telemetry_accum: float = 0.0


func _ready() -> void:
	_rng.randomize()
	_setup_environment()
	_setup_world_nodes()
	_setup_post_fx()
	_setup_hud()
	_enter_title_overlook()
	_check_cli_playtest_args()


func _exit_tree() -> void:
	ProceduralTextures.clear_cache()


func _setup_environment() -> void:
	world_env = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.set_glow_level(0, true)
	env.set_glow_level(1, true)
	env.set_glow_level(2, true)
	env.set_glow_level(3, true)
	env.set_glow_level(4, false)
	env.glow_normalized = true
	env.glow_intensity = 0.76 if SaveManager.high_luminance else 0.30
	env.glow_strength = 0.98
	env.glow_bloom = 0.04
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = 1.02
	env.glow_hdr_scale = 1.65
	world_env.environment = env
	add_child(world_env)


func _setup_world_nodes() -> void:
	backdrop = ParallaxBackdrop.new()
	backdrop.z_index = -15
	add_child(backdrop)

	chunks = ChunkBuilder.new()
	chunks.z_index = 0
	add_child(chunks)

	vfx = VFXManager.new()
	vfx.z_index = 8
	add_child(vfx)

	player = PlayerController.new()
	player.z_index = 5
	player.world_chunks = chunks
	player.vfx = vfx
	add_child(player)

	player.shifted_form.connect(_on_player_shifted)
	player.shattered_monolith.connect(_on_player_shattered)
	player.took_damage.connect(_on_player_damaged)
	player.entered_sanctuary.connect(_on_entered_sanctuary)
	player.passed_pb_banner.connect(_on_passed_pb)
	player.run_finished.connect(_on_run_finished)

	camera = Camera2D.new()
	camera.position = _cam_base_pos
	add_child(camera)
	camera.make_current()


func _setup_post_fx() -> void:
	fx_layer = CanvasLayer.new()
	fx_layer.layer = 5
	add_child(fx_layer)

	fx_rect = ColorRect.new()
	fx_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_mat = ShaderMaterial.new()
	fx_mat.shader = load("res://shaders/screen_fx.gdshader")
	fx_rect.material = fx_mat
	fx_layer.add_child(fx_rect)


func _setup_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 10
	add_child(hud_layer)

	hud = HUDController.new()
	hud_layer.add_child(hud)
	hud.request_start_run.connect(_start_new_run_from_overlook)
	hud.request_restart_run.connect(_quick_restart_run)
	hud.request_return_title.connect(_enter_title_overlook)
	hud.request_toggle_pause.connect(_toggle_pause)
	hud.request_select_form.connect(func(f: int) -> void:
		if player.is_active_run and not is_paused:
			player.step_player(0.0001, false, false, false, f)
	)


func _enter_title_overlook() -> void:
	is_paused = false
	run_time_sec = 0.0
	hitstop_timer = 0.0
	shake_trauma = 0.0
	damage_flash = 0.0
	shock_progress = 1.0

	chunks.reset_world()
	vfx.clear_transient()
	var start_y := chunks.get_highest_surface_y_near(chunks.run_start_x)
	player.reset_for_title(Vector2(chunks.run_start_x, start_y))

	_cam_base_pos = Vector2(chunks.run_start_x + 310.0, start_y - 165.0)
	camera.position = _cam_base_pos
	backdrop.update_backdrop(0.016, _cam_base_pos, ChunkBuilder.BIOMES[0])

	hud.ui_state = HUDController.UIState.TITLE
	AudioEngine.set_music_state(false, 0.0, 0.0, false)


func _start_new_run_from_overlook() -> void:
	if hud.ui_state != HUDController.UIState.TITLE:
		return
	is_paused = false
	run_time_sec = 0.0
	hud.ui_state = HUDController.UIState.RUNNING
	hud.show_banner("VIRIDIAN GLOAM", "BIOME I  ·  SHIFT IN STRIDE", Color(0.55, 2.05, 2.15))
	player.begin_run()


func _quick_restart_run() -> void:
	is_paused = false
	run_time_sec = 0.0
	hitstop_timer = 0.0
	shake_trauma = 0.0
	damage_flash = 0.0
	shock_progress = 1.0

	chunks.reset_world(1337 if _playtest_mode else 0)
	vfx.clear_transient()
	var start_y := chunks.get_highest_surface_y_near(chunks.run_start_x)
	player.reset_for_title(Vector2(chunks.run_start_x, start_y))
	_cam_base_pos = Vector2(chunks.run_start_x + 360.0, start_y - 155.0)
	camera.position = _cam_base_pos
	hud.ui_state = HUDController.UIState.RUNNING
	hud.show_banner("VIRIDIAN GLOAM", "BIOME I  ·  SHIFT IN STRIDE", Color(0.55, 2.05, 2.15))
	player.begin_run()


func _toggle_pause() -> void:
	if hud.ui_state == HUDController.UIState.RUNNING:
		is_paused = true
		hud.ui_state = HUDController.UIState.PAUSED
	elif hud.ui_state == HUDController.UIState.PAUSED:
		is_paused = false
		hud.ui_state = HUDController.UIState.RUNNING


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var kc: int = event.keycode

	if hud.ui_state == HUDController.UIState.TITLE:
		if kc == KEY_SPACE or kc == KEY_ENTER:
			_start_new_run_from_overlook()
		elif kc == KEY_A or kc == KEY_LEFT:
			SaveManager.cycle_aspect(-1)
			AudioEngine.play_sfx("ui_click")
		elif kc == KEY_D or kc == KEY_RIGHT:
			SaveManager.cycle_aspect(1)
			AudioEngine.play_sfx("ui_click")
		elif kc == KEY_M:
			hud.show_mastery_drawer = not hud.show_mastery_drawer
			hud.show_settings_drawer = false
			AudioEngine.play_sfx("ui_click")
		elif kc == KEY_O:
			hud.show_settings_drawer = not hud.show_settings_drawer
			hud.show_mastery_drawer = false
			AudioEngine.play_sfx("ui_click")
		return

	if hud.ui_state == HUDController.UIState.SUMMARY:
		if kc == KEY_SPACE or kc == KEY_ENTER or kc == KEY_R:
			_quick_restart_run()
		elif kc == KEY_T or kc == KEY_ESCAPE:
			_enter_title_overlook()
		return

	if kc == KEY_ESCAPE or kc == KEY_P:
		_toggle_pause()
		return
	if kc == KEY_R:
		_quick_restart_run()
		return
	if hud.ui_state == HUDController.UIState.PAUSED and kc == KEY_T:
		_enter_title_overlook()
		return
	if hud.ui_state == HUDController.UIState.RUNNING and not is_paused:
		if kc == KEY_E or kc == KEY_TAB:
			player.step_player(0.0001, false, false, false, (player.current_form + 1) % 3)
		elif kc == KEY_Q:
			player.step_player(0.0001, false, false, false, (player.current_form + 2) % 3)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)

	# Keep HDR luminance responsive to user preference
	if world_env != null and world_env.environment != null:
		world_env.environment.glow_intensity = 0.76 if SaveManager.high_luminance else 0.30

	if _playtest_mode:
		_step_playtest_harness(dt)

	if is_paused:
		AudioEngine.set_music_state(true, 0.2, 0.0, true)
		AudioEngine.set_movement_loops(0.0, 0.0, 0.0)
		hud.step_hud(dt)
		return

	# Read crisp live controls
	var jump_down := (
		Input.is_physical_key_pressed(KEY_SPACE) or
		Input.is_physical_key_pressed(KEY_W) or
		Input.is_physical_key_pressed(KEY_UP)
	)
	var jump_just := jump_down and not _jump_was_down
	_jump_was_down = jump_down

	var crouch_down := (
		Input.is_physical_key_pressed(KEY_S) or
		Input.is_physical_key_pressed(KEY_DOWN) or
		Input.is_physical_key_pressed(KEY_CTRL)
	)

	var req_form := -1
	if Input.is_physical_key_pressed(KEY_1) or Input.is_physical_key_pressed(KEY_J) or Input.is_physical_key_pressed(KEY_Z):
		req_form = 0
	elif Input.is_physical_key_pressed(KEY_2) or Input.is_physical_key_pressed(KEY_K) or Input.is_physical_key_pressed(KEY_X):
		req_form = 1
	elif Input.is_physical_key_pressed(KEY_3) or Input.is_physical_key_pressed(KEY_L) or Input.is_physical_key_pressed(KEY_C):
		req_form = 2

	# Brief tactile hitstop on heavy shatters
	if hitstop_timer > 0.0:
		hitstop_timer = maxf(0.0, hitstop_timer - dt)
		dt *= 0.12

	if hud.ui_state == HUDController.UIState.RUNNING and player.is_active_run:
		chunks.show_hints = true
		run_time_sec += dt
		if _playtest_mode:
			_update_playtest_bot()
		player.step_player(dt, jump_just, jump_down, crouch_down, req_form)
		chunks.update_streaming(dt, player.position.x)

		# Smooth Look-Ahead Speedrunner Camera
		var spd_ratio := clampf((player.vel.x - 550.0) / 680.0, 0.0, 1.0)
		var target_cx := player.position.x + 375.0 + spd_ratio * 135.0
		var target_cy := clampf(player.position.y - 145.0, 220.0, 620.0)
		_cam_base_pos.x = target_cx
		var y_lerp := 6.5 if not player.is_grounded else 8.5
		_cam_base_pos.y = lerpf(_cam_base_pos.y, target_cy, clampf(dt * y_lerp, 0.0, 1.0))

		var surge_r := clampf(float(player.flow_mult - 1) / 4.0, 0.0, 1.0)
		AudioEngine.set_music_state(true, spd_ratio, surge_r, player.invuln_timer > 0.9)
	else:
		chunks.show_hints = false
		player.step_player(dt, false, false, false, -1)
		chunks.update_streaming(dt, player.position.x)
		AudioEngine.set_music_state(false, 0.0, 0.0, hud.ui_state == HUDController.UIState.SUMMARY)

	# Apply trauma shake + post-FX uniforms
	shake_trauma = maxf(0.0, shake_trauma - dt * 2.4)
	damage_flash = maxf(0.0, damage_flash - dt * 2.8)
	shock_progress = minf(1.0, shock_progress + dt * 2.8)

	var shake_mag := shake_trauma * shake_trauma * 24.0 * SaveManager.shake_scale
	var shake_off := Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * shake_mag
	camera.position = _cam_base_pos + shake_off

	var cur_biome := chunks.get_biome_dict_at_x(player.position.x)
	backdrop.update_backdrop(dt, _cam_base_pos, cur_biome)
	vfx.step_vfx(dt, _cam_base_pos, cur_biome["accent"])

	var overdrive_amt := clampf((player.vel.x - 760.0) / 450.0, 0.0, 1.0)
	fx_mat.set_shader_parameter("shock_uv", shock_uv)
	fx_mat.set_shader_parameter("shock_progress", shock_progress)
	fx_mat.set_shader_parameter("shock_tint", shock_tint)
	fx_mat.set_shader_parameter("overdrive_amount", overdrive_amt)
	fx_mat.set_shader_parameter("damage_flash", damage_flash)

	# Feed HUD telemetry
	var dist_m := chunks.get_distance_m(player.position.x)
	hud.distance_m = dist_m
	hud.run_time_sec = run_time_sec
	hud.speed_px = player.vel.x
	hud.health = player.health
	hud.max_health = player.max_health
	hud.aegis_active = player.aegis_active
	hud.active_form = player.current_form
	hud.flow_mult = player.flow_mult
	hud.flow_meter = player.flow_meter
	hud.score = player.score
	hud.is_ahead_of_pb = (dist_m > SaveManager.best_distance_m and dist_m > 5.0)
	hud.step_hud(dt)


func _world_to_screen_uv(world_pos: Vector2) -> Vector2:
	var vp_size := get_viewport_rect().size
	if vp_size.x < 10.0:
		vp_size = Vector2(1920.0, 1080.0)
	var rel := world_pos - (_cam_base_pos - vp_size * 0.5)
	return Vector2(clampf(rel.x / vp_size.x, 0.05, 0.95), clampf(rel.y / vp_size.y, 0.05, 0.95))


func _on_player_shifted(new_form: int, world_pos: Vector2) -> void:
	shock_uv = _world_to_screen_uv(world_pos)
	shock_progress = 0.0
	shock_tint = Color(0.65, 2.0, 2.3) if new_form == 0 else (Color(0.5, 2.1, 1.7) if new_form == 1 else Color(2.4, 1.6, 0.45))
	shake_trauma = maxf(shake_trauma, 0.22)


func _on_player_shattered(world_pos: Vector2, _spd: float, _combo: int) -> void:
	hitstop_timer = 0.032
	shake_trauma = maxf(shake_trauma, 0.62)
	shock_uv = _world_to_screen_uv(world_pos)
	shock_progress = 0.0
	shock_tint = Color(2.5, 1.75, 0.45)


func _on_player_damaged(_hp: int, _hint: String, world_pos: Vector2) -> void:
	hitstop_timer = 0.045
	shake_trauma = maxf(shake_trauma, 0.78)
	damage_flash = 0.92
	shock_uv = _world_to_screen_uv(world_pos)
	shock_progress = 0.0
	shock_tint = Color(2.4, 0.35, 0.55)


func _on_entered_sanctuary(biome_name: String, biome_num: int) -> void:
	hud.show_banner(biome_name.to_upper(), "SANCTUARY REACHED  ·  STAGE %d" % biome_num, Color(2.35, 2.0, 0.75))


func _on_passed_pb(_dist: float, _pos: Vector2) -> void:
	hud.show_banner("NEW PERSONAL BEST!", "KEEP PUSHING BEYOND THE HORIZON", Color(2.5, 2.05, 0.55))


func _on_run_finished() -> void:
	var dist_m := chunks.get_distance_m(player.position.x)
	var biome_num := chunks.get_biome_index_at_x(player.position.x) + 1
	var is_nb := SaveManager.record_run(dist_m, player.score, player.max_flow_mult, player.monoliths_broken, biome_num)
	var peak_kmh := int(round((player.peak_speed_px / ChunkBuilder.PX_PER_METER) * 3.6))

	hud.summary_data = {
		"is_new_best": is_nb,
		"distance_m": dist_m,
		"time_sec": run_time_sec,
		"score": player.score,
		"peak_kmh": peak_kmh,
		"shatters": player.monoliths_broken,
		"shifts": player.shifts_count,
		"max_flow": player.max_flow_mult,
	}
	hud.ui_state = HUDController.UIState.SUMMARY


# ==============================================================================
# AUTOMATED PLAYTEST BOT & VISUAL SHOWCASE CAPTURE (Activated ONLY via `--playtest`)
# ==============================================================================
func _check_cli_playtest_args() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--playtest":
			_playtest_mode = true
			Engine.time_scale = 2.0
			_playtest_dir = args[i + 1] if (i + 1 < args.size()) else "user://playtest"
			DirAccess.make_dir_recursive_absolute(_playtest_dir)
			chunks.reset_world(1337)
			var start_y := chunks.get_highest_surface_y_near(chunks.run_start_x)
			player.reset_for_title(Vector2(chunks.run_start_x, start_y))
			player.bot_enabled = true
			break


func _save_screenshot(filename: String) -> void:
	if _captured_flags.get(filename, false):
		return
	_captured_flags[filename] = true
	var uv := _world_to_screen_uv(player.position + Vector2(0.0, -24.0))
	_captured_coords[filename] = {"x": int(uv.x * 1920.0), "y": int(uv.y * 1080.0)}
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(_playtest_dir.path_join(filename))


func _step_playtest_harness(dt: float) -> void:
	_playtest_elapsed += dt
	_telemetry_accum += dt

	if _playtest_elapsed >= 0.45 and not _captured_flags.get("01_title_overlook.png", false):
		_save_screenshot("01_title_overlook.png")
		_start_new_run_from_overlook()
		return

	if hud.ui_state == HUDController.UIState.RUNNING:
		var dist_m := chunks.get_distance_m(player.position.x)
		if _telemetry_accum >= 1.0:
			_telemetry_accum = 0.0
			_telemetry_samples.append({
				"t": snappedf(run_time_sec, 0.01),
				"dist_m": snappedf(dist_m, 0.1),
				"vx": snappedf(player.vel.x, 0.1),
				"form": player.current_form,
				"flow": player.flow_mult,
				"hp": player.health,
				"fps": Engine.get_frames_per_second(),
			})

		if dist_m >= 28.0 and player.current_form == 0 and player.is_grounded and player.renderer.morph_flash < 0.05:
			_save_screenshot("02_strider_sprint.png")
		if dist_m >= 84.0 and player.current_form == 1 and not player.is_grounded and player.renderer.updraft_blend > 0.82 and player.renderer.morph_flash < 0.05:
			_save_screenshot("03_zephyr_updraft.png")
		if dist_m >= 95.0 and player.current_form == 1 and not player.is_grounded and player.renderer.updraft_blend < 0.15 and player.renderer.morph_flash < 0.05:
			_save_screenshot("03b_moth_glide.png")
		if dist_m >= 63.5 and player.current_form == 2 and player.is_grounded and player.monoliths_broken == 0 and player.renderer.morph_flash < 0.02:
			_save_screenshot("04a_pangolin_roll.png")
		if player.monoliths_broken >= 1 and shock_progress > 0.12 and shock_progress < 0.52 and player.renderer.morph_flash < 0.1:
			_save_screenshot("04_bastion_shatter.png")
		if dist_m >= 385.0:
			_save_screenshot("05_biome2_prism.png")
		if dist_m >= 735.0:
			_save_screenshot("06_biome3_citadel.png")
		if dist_m >= 1075.0:
			_save_screenshot("07_biome4_astral.png")

		# Conclude playtest showcase cleanly once we pass all 4 biomes (1100m+)!
		if dist_m >= 1110.0 and not _captured_flags.get("trigger_end", false):
			_captured_flags["trigger_end"] = true
			player._finish_run()

	elif hud.ui_state == HUDController.UIState.SUMMARY:
		if not _captured_flags.get("summary_wait", false):
			_captured_flags["summary_wait"] = true
			_playtest_elapsed = 900.0
		elif _playtest_elapsed >= 900.35:
			_save_screenshot("08_summary_screen.png")
			var report := {
				"final_distance_m": hud.summary_data.get("distance_m", 0.0),
				"run_time_sec": run_time_sec,
				"score": player.score,
				"peak_kmh": hud.summary_data.get("peak_kmh", 0),
				"monoliths_broken": player.monoliths_broken,
				"shifts_count": player.shifts_count,
				"max_flow": player.max_flow_mult,
				"milestones_unlocked": SaveManager.unlocked_milestones.keys(),
				"captured_coords": _captured_coords,
				"samples": _telemetry_samples,
			}
			var f := FileAccess.open(_playtest_dir.path_join("playtest_report.json"), FileAccess.WRITE)
			if f != null:
				f.store_string(JSON.stringify(report, "\t"))
				f.close()
			# Reset save file cleanly after automated test if desired? Wait: we'll reset save before shipping!
			get_tree().quit(0)


func _update_playtest_bot() -> void:
	var px := player.position.x
	var py := player.position.y
	player.bot_crouch_held = false
	player.bot_jump_held = true

	# 1. Look ahead for Fractured Monoliths -> Shift to Bastion [2]!
	for m in chunks.monoliths:
		if bool(m["broken"]):
			continue
		var dx := float(m["x"]) - px
		if dx > -20.0 and dx < 280.0 and absf(float(m["y"]) - py) < 150.0:
			player.bot_desired_form = 2
			return

	# 2. Look ahead for Low Briar Arches -> Slide in Strider or roll in Bastion!
	for la in chunks.low_arches:
		if not bool(la["active"]):
			continue
		if px >= float(la["x0"]) - 140.0 and px <= float(la["x1"]) + 20.0:
			player.bot_desired_form = 0
			player.bot_crouch_held = true
			return

	# 3. Check if inside or approaching an Updraft / Wide Chasm -> Shift to Zephyr [1]!
	for u in chunks.updrafts:
		var r: Rect2 = u["rect"]
		if px >= r.position.x - 130.0 and px <= r.end.x + 120.0:
			player.bot_desired_form = 1
			for ah in chunks.air_hazards:
				if not bool(ah["active"]):
					continue
				var ap: Vector2 = ah["pos"]
				if ap.x > px - 25.0 and ap.x < px + 260.0 and absf(ap.y - (py - 22.0)) < 78.0:
					if ap.y < py - 18.0:
						player.bot_desired_form = 2 if not player.is_grounded else 1
						player.bot_crouch_held = true
						return
					elif player.zephyr_flap_ready:
						player.bot_jump_pressed = true
						return
			if player.vel.y > 60.0 and player.zephyr_flap_ready:
				player.bot_jump_pressed = true
			return

	# 4. Check ground ahead for gaps or steep downhill slopes
	var ground_now := chunks.get_highest_surface_y_near(px + 20.0)
	var ground_ahead := chunks.get_highest_surface_y_near(px + 135.0)
	if player.is_grounded and ground_ahead > 9000.0:
		# Approaching cliff lip! Leap cleanly, then open Zephyr wings if wide gap!
		player.bot_desired_form = 0
		player.bot_jump_pressed = true
		return
	if not player.is_grounded and ground_now > 9000.0 and player.vel.y > 40.0:
		# Airborne over chasm: glide in Zephyr & dodge any aerial hazard!
		player.bot_desired_form = 1
		for ah in chunks.air_hazards:
			if not bool(ah["active"]):
				continue
			var ap: Vector2 = ah["pos"]
			if ap.x > px - 20.0 and ap.x < px + 240.0:
				if ap.y < py - 10.0:
					player.bot_crouch_held = true # Dive below upper thorn!
				elif player.zephyr_flap_ready:
					player.bot_jump_pressed = true # Flap above lower thorn!
		return

	# 5. Steep downhill slope -> Bastion Overdrive! Otherwise -> Strider Sprint (triggers Stride-Snap on landing!)
	if player.is_grounded and player.ground_slope > 0.11:
		player.bot_desired_form = 2
	else:
		player.bot_desired_form = 0
