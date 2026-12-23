class_name PlayerController
extends Node2D

signal shifted_form(new_form: int, world_pos: Vector2)
signal shattered_monolith(world_pos: Vector2, speed: float, combo: int)
signal took_damage(remaining_hp: int, reason_hint: String, world_pos: Vector2)
signal healed_spirit(new_hp: int, world_pos: Vector2)
signal score_event(points: int, label: String, world_pos: Vector2, col: Color)
signal passed_pb_banner(dist_m: float, world_pos: Vector2)
signal entered_sanctuary(biome_name: String, biome_num: int)
signal run_finished()

enum Form { STRIDER = 0, ZEPHYR = 1, BASTION = 2 }

var renderer: PlayerRenderer
var world_chunks: ChunkBuilder
var vfx: VFXManager

var is_active_run: bool = false
var is_dead: bool = false

var current_form: int = Form.STRIDER
var vel: Vector2 = Vector2.ZERO
var is_grounded: bool = true
var ground_slope: float = 0.0
var current_deck: Dictionary = {}

var health: int = 3
var max_health: int = 3
var aegis_active: bool = false
var invuln_timer: float = 0.0
var took_any_hit: bool = false

# Responsive platformer timers
var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0
var slide_timer: float = 0.0
var shift_cooldown: float = 0.0
var last_shift_age: float = 9.0
var zephyr_flap_ready: bool = true
var continuous_air_time: float = 0.0
var step_sfx_accum: float = 0.0
var updraft_sfx_cd: float = 0.0

# Flow, Score & Run Telemetry
var score: int = 0
var flow_meter: float = 0.0 # 0..100 per multiplier tier
var flow_mult: int = 1
var max_flow_mult: int = 1
var peak_speed_px: float = 0.0
var monoliths_broken: int = 0
var shifts_count: int = 0
var forms_used_mask: int = 1

# External/Bot input overrides (used seamlessly alongside keyboard!)
var bot_enabled: bool = false
var bot_jump_pressed: bool = false
var bot_jump_held: bool = false
var bot_crouch_held: bool = false
var bot_desired_form: int = -1


func _ready() -> void:
	renderer = PlayerRenderer.new()
	add_child(renderer)


func reset_for_title(start_pos: Vector2) -> void:
	position = start_pos
	vel = Vector2.ZERO
	current_form = Form.STRIDER
	is_active_run = false
	is_dead = false
	is_grounded = true
	ground_slope = 0.0
	health = max_health
	aegis_active = false
	invuln_timer = 0.0
	took_any_hit = false
	score = 0
	flow_meter = 0.0
	flow_mult = 1
	max_flow_mult = 1
	peak_speed_px = 0.0
	monoliths_broken = 0
	shifts_count = 0
	forms_used_mask = 1
	continuous_air_time = 0.0
	renderer.current_form = Form.STRIDER
	renderer.is_grounded = true
	renderer.is_sliding = false
	renderer.aegis_active = false
	renderer.invuln_timer = 0.0
	renderer.ribbon.reset_at(renderer.get_neck_world_anchor())


func begin_run() -> void:
	is_active_run = true
	is_dead = false
	vel = Vector2(585.0 * SaveManager.speed_assist, -120.0)
	coyote_timer = 0.12
	zephyr_flap_ready = true
	AudioEngine.play_sfx("shift_strider", 1.05)
	if vfx != null:
		vfx.spawn_ring(position + Vector2(0, -24), Color(0.55, 2.05, 2.35, 0.9), 12.0, 120.0, 7.0, 0.25)


func get_cruise_speed() -> float:
	var dist_m := world_chunks.get_distance_m(position.x) if world_chunks != null else 0.0
	var base := 585.0 + clampf(dist_m * 0.27, 0.0, 295.0)
	var surge_bonus := float(flow_mult - 1) * 22.0
	return (base + surge_bonus) * SaveManager.speed_assist


func step_player(delta: float, jump_just: bool, jump_held: bool, crouch_held: bool, req_form: int) -> void:
	if not is_active_run or is_dead:
		renderer.is_grounded = true
		renderer.update_visuals(delta, Vector2.ZERO, 0.0, 0.0)
		AudioEngine.set_movement_loops(0.0, 0.0, 0.0)
		return

	if bot_enabled:
		jump_just = jump_just or bot_jump_pressed
		jump_held = jump_held or bot_jump_held
		crouch_held = crouch_held or bot_crouch_held
		if bot_desired_form >= 0 and bot_desired_form != current_form:
			req_form = bot_desired_form
		bot_jump_pressed = false

	invuln_timer = maxf(0.0, invuln_timer - delta)
	shift_cooldown = maxf(0.0, shift_cooldown - delta)
	updraft_sfx_cd = maxf(0.0, updraft_sfx_cd - delta)
	last_shift_age += delta

	# Decay flow gently if no stylish actions occur for a while
	flow_meter = maxf(0.0, flow_meter - delta * (5.2 + float(flow_mult) * 1.35))
	if flow_meter <= 0.0 and flow_mult > 1:
		flow_mult -= 1
		flow_meter = 68.0

	if jump_just:
		jump_buffer_timer = 0.14
	else:
		jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta)

	# 1. Handle Instant Shapeshift Request
	if req_form >= 0 and req_form <= 2 and req_form != current_form and shift_cooldown <= 0.0:
		_perform_shapeshift(req_form)

	# 2. Horizontal Speed & Form Physics
	var cruise := get_cruise_speed()
	var in_updraft := _check_in_updraft()

	if current_form == Form.STRIDER:
		var target_vx := cruise * (1.05 if slide_timer > 0.0 else 1.02)
		if vel.x < target_vx:
			vel.x = move_toward(vel.x, target_vx, 780.0 * delta)
		else:
			# Preserve momentum carried from Bastion slopes / shatters!
			vel.x = move_toward(vel.x, target_vx, (95.0 if is_grounded else 65.0) * delta)

		if is_grounded and sin(ground_slope) > 0.05:
			vel.x += sin(ground_slope) * 420.0 * delta

		# Phantom Slide handling
		if is_grounded and crouch_held:
			if slide_timer <= 0.0:
				AudioEngine.play_sfx("slide", 1.0, -2.0)
				if sin(ground_slope) > 0.04:
					vel.x += 55.0
			slide_timer = 0.16
		else:
			slide_timer = maxf(0.0, slide_timer - delta)

	elif current_form == Form.ZEPHYR:
		slide_timer = 0.0
		var glide_cruise := cruise * 0.98
		if crouch_held and not is_grounded:
			# Aerodynamic Dive-Tuck converts altitude into forward speed!
			vel.x = minf(vel.x + 260.0 * delta, cruise * 1.48)
		elif vel.x < glide_cruise:
			vel.x = move_toward(vel.x, glide_cruise, 520.0 * delta)
		else:
			vel.x = move_toward(vel.x, glide_cruise, 52.0 * delta)

	elif current_form == Form.BASTION:
		slide_timer = 0.0
		var roll_cruise := cruise * 0.96
		if is_grounded:
			var slope_s := sin(ground_slope)
			if slope_s > 0.02:
				# Massive downhill gravity overdrive!
				vel.x += slope_s * 1480.0 * delta
				_add_flow(delta * 26.0)
				if vfx != null and Engine.get_process_frames() % 2 == 0:
					vfx.spawn_spark(position + Vector2(-14, -6), Vector2(-vel.x * 0.25, -90.0), Color(2.5, 1.65, 0.38, 0.95), 8.5, 0.28, 220.0)
			elif slope_s < -0.05:
				vel.x = move_toward(vel.x, roll_cruise * 0.90, 260.0 * delta)
			else:
				if vel.x < roll_cruise:
					vel.x = move_toward(vel.x, roll_cruise, 620.0 * delta)
				else:
					vel.x = move_toward(vel.x, roll_cruise, 78.0 * delta)
		else:
			vel.x = maxf(vel.x, roll_cruise)

	vel.x = clampf(vel.x, 380.0, 1290.0)
	peak_speed_px = maxf(peak_speed_px, vel.x)

	# 3. Vertical Gravity, Jump, Updrafts & Glide
	if is_grounded:
		coyote_timer = 0.12
		zephyr_flap_ready = true
		if continuous_air_time >= 5.5:
			SaveManager.unlock_milestone("sky_dancer")
		continuous_air_time = 0.0
	else:
		coyote_timer = maxf(0.0, coyote_timer - delta)
		continuous_air_time += delta
		if continuous_air_time >= 5.5:
			SaveManager.unlock_milestone("sky_dancer")

	# Execute buffered jump or mid-air Zephyr wingbeat!
	if jump_buffer_timer > 0.0:
		if coyote_timer > 0.0:
			jump_buffer_timer = 0.0
			coyote_timer = 0.0
			is_grounded = false
			slide_timer = 0.0
			var jump_v := -735.0
			if current_form == Form.BASTION:
				jump_v = -565.0 # Compact heavy spark-hop
			elif current_form == Form.ZEPHYR:
				jump_v = -660.0
			vel.y = jump_v - clampf(vel.x - 600.0, 0.0, 400.0) * 0.12
			renderer.trigger_squash(0.80, 1.26)
			AudioEngine.play_sfx("jump", 1.0 if current_form != Form.BASTION else 0.78)
			if vfx != null:
				for s in range(7):
					vfx.spawn_spark(position, Vector2(randf_range(-120, 40), randf_range(-180, -30)), renderer.aura_light.color * 1.8, 7.0, 0.26, 360.0)
		elif current_form == Form.ZEPHYR and zephyr_flap_ready:
			jump_buffer_timer = 0.0
			zephyr_flap_ready = false
			vel.y = minf(vel.y, -485.0)
			renderer.trigger_squash(0.84, 1.22)
			AudioEngine.play_sfx("flap", 1.06)
			if vfx != null:
				vfx.spawn_ring(position + Vector2(0, -16), Color(0.45, 2.15, 1.85, 0.8), 10.0, 78.0, 5.0, 0.22)

	# Apply vertical forces when airborne
	if not is_grounded:
		if current_form == Form.ZEPHYR:
			if in_updraft:
				zephyr_flap_ready = true
				vel.y = move_toward(vel.y, -515.0, 1750.0 * delta)
				_add_flow(delta * 24.0)
				if updraft_sfx_cd <= 0.0:
					AudioEngine.play_sfx("updraft", 1.0, -3.0)
					updraft_sfx_cd = 0.45
			elif crouch_held:
				vel.y = move_toward(vel.y, 540.0, 1650.0 * delta)
			else:
				var grav := 760.0 if vel.y < 0.0 else 520.0
				vel.y += grav * delta
				var max_sink := 128.0 if jump_held else 195.0
				if vel.y > max_sink:
					vel.y = move_toward(vel.y, max_sink, 1350.0 * delta)
		elif current_form == Form.BASTION:
			var b_grav := 2450.0 if crouch_held else 1980.0
			vel.y = minf(vel.y + b_grav * delta, 1180.0)
		else:
			# Strider crisp variable-height arc + apex hang
			var s_grav := 1820.0
			if absf(vel.y) < 95.0 and jump_held:
				s_grav = 1180.0 # Silky apex hang!
			elif vel.y < -80.0 and not jump_held:
				vel.y *= pow(0.32, delta * 8.0) # Crisp short-hop release
			if in_updraft:
				vel.y -= 720.0 * delta
			vel.y = minf(vel.y + s_grav * delta, 980.0)

	# 4. Integrate Position & Exact Multi-Tier Spline Ground Resolution
	var prev_pos := position
	var next_pos := position + vel * delta

	var g_res := world_chunks.query_ground(prev_pos, next_pos, is_grounded)
	if bool(g_res["hit"]) and vel.y >= -45.0:
		var was_air := not is_grounded
		var impact_vy := vel.y
		next_pos.y = float(g_res["y"])
		ground_slope = float(g_res["slope"])
		current_deck = g_res["deck"]
		is_grounded = true
		vel.y = tan(ground_slope) * vel.x * 0.25 if ground_slope > 0.0 else 0.0

		# Trigger collapsing crystal bridge if landed upon!
		if bool(current_deck.get("is_crystal", false)):
			if current_form == Form.BASTION and was_air and impact_vy > 420.0:
				# Meteor Slam shatters right through crystal span onto bonus lower canyon!
				current_deck["collapsed"] = true
				is_grounded = false
				vel.y = 320.0
				AudioEngine.play_sfx("shatter", 1.25, -2.0)
				_award_bonus(120, "CRYSTAL SLAM +120", Color(0.65, 2.2, 2.5))
				if vfx != null:
					vfx.spawn_monolith_shatter(next_pos, Vector2(65, 14), vel.x, Color(0.65, 2.2, 2.5))
			else:
				current_deck["crystal_triggered"] = true

		if was_air:
			renderer.trigger_squash(1.22, 0.80)
			AudioEngine.play_sfx("step", 0.92)
			# Stride-Snap timing reward: shifting to Strider right before touching down!
			if current_form == Form.STRIDER and last_shift_age <= 0.24 and impact_vy > 180.0:
				vel.x = minf(vel.x + 95.0, 1260.0)
				_add_flow(30.0)
				AudioEngine.play_sfx("near_miss", 1.15, -2.0)
				_award_bonus(100, "STRIDE SNAP!", Color(0.55, 2.25, 2.45))
				if vfx != null:
					vfx.spawn_ring(next_pos + Vector2(0, -12), Color(0.55, 2.25, 2.45, 0.9), 12.0, 115.0, 6.5, 0.24)
			elif current_form == Form.BASTION and impact_vy > 460.0:
				# Meteor Slam ramp landing boost!
				if ground_slope > 0.04:
					vel.x = minf(vel.x + 135.0, 1280.0)
					_award_bonus(110, "SLOPE SLAM!", Color(2.5, 1.75, 0.45))
				if vfx != null:
					vfx.spawn_ring(next_pos, Color(2.5, 1.65, 0.4, 0.9), 14.0, 125.0, 7.0, 0.25)
	else:
		if is_grounded:
			# Leaving cliff lip: convert slope tangent cleanly into launch trajectory
			vel.y = clampf(tan(ground_slope) * vel.x * 0.65, -290.0, 180.0)
		is_grounded = false
		ground_slope = 0.0

	position = next_pos

	# Footstep cadence & dust sparks
	if is_grounded and current_form == Form.STRIDER and slide_timer <= 0.0:
		step_sfx_accum += vel.x * delta
		if step_sfx_accum >= 155.0:
			step_sfx_accum = 0.0
			AudioEngine.play_sfx("step", randf_range(0.92, 1.14), -5.0)
			if vfx != null:
				vfx.spawn_spark(position + Vector2(-8, -2), Vector2(-vel.x * 0.18, randf_range(-75, -25)), Color(0.55, 1.85, 2.05, 0.75), 5.5, 0.22, 260.0)
	elif is_grounded and slide_timer > 0.0 and vfx != null and Engine.get_process_frames() % 2 == 0:
		vfx.spawn_spark(position + Vector2(10, -3), Vector2(-vel.x * 0.22, randf_range(-65, -15)), Color(0.65, 2.15, 2.45, 0.85), 6.5, 0.20, 220.0)

	# 5. Interactive World Collisions (Monoliths, Briar Arches, Air Thorns, Motes, Shrines, PB, Chasm)
	_check_world_interactions()
	_check_progression_milestones()

	# 6. Update Visual Rig & Continuous Audio Loops
	renderer.is_grounded = is_grounded
	renderer.is_sliding = (current_form == Form.STRIDER and slide_timer > 0.0)
	renderer.is_diving = (current_form == Form.ZEPHYR and crouch_held and not is_grounded)
	renderer.in_updraft = in_updraft
	renderer.aegis_active = aegis_active
	renderer.invuln_timer = invuln_timer

	var surge_ratio := clampf(float(flow_mult - 1) / 4.0, 0.0, 1.0)
	renderer.update_visuals(delta, vel, ground_slope, surge_ratio)

	var roll_amt := 1.0 if (current_form == Form.BASTION and is_grounded) else 0.0
	var glide_amt := 1.0 if (current_form == Form.ZEPHYR and not is_grounded) else 0.0
	AudioEngine.set_movement_loops(roll_amt, clampf((vel.x - 500.0) / 700.0, 0.0, 1.0), glide_amt)


func _perform_shapeshift(new_form: int) -> void:
	var prev_form := current_form
	current_form = new_form
	shift_cooldown = 0.055
	last_shift_age = 0.0
	shifts_count += 1
	forms_used_mask |= (1 << new_form)
	if forms_used_mask == 7:
		SaveManager.unlock_milestone("first_stride")

	# Form-specific transition momentum dynamics
	if new_form == Form.ZEPHYR:
		slide_timer = 0.0
		if is_grounded:
			# Crisp takeoff lift when spreading wings from ground!
			is_grounded = false
			vel.y = minf(vel.y, -260.0)
		elif vel.y > 160.0:
			vel.y *= 0.42
		AudioEngine.play_sfx("shift_zephyr")
	elif new_form == Form.BASTION:
		slide_timer = 0.0
		if not is_grounded:
			# Mid-air Meteor Slam dive!
			vel.x = maxf(vel.x, get_cruise_speed() + 85.0)
			vel.y = maxf(vel.y + 280.0, 520.0)
		else:
			vel.x = maxf(vel.x, get_cruise_speed() + 35.0)
		AudioEngine.play_sfx("shift_bastion")
	else:
		# Shifting back to Strider preserves all built Bastion/Zephyr speed!
		if prev_form == Form.BASTION and vel.x > get_cruise_speed() + 60.0:
			vel.x = minf(vel.x + 30.0, 1280.0)
		AudioEngine.play_sfx("shift_strider")

	renderer.trigger_morph_visual(new_form)
	var burst_col := Color(0.55, 2.05, 2.35)
	if new_form == Form.ZEPHYR:
		burst_col = Color(0.45, 2.15, 1.75)
	elif new_form == Form.BASTION:
		burst_col = Color(2.5, 1.65, 0.38)
	if vfx != null:
		vfx.spawn_morph_burst(position + Vector2(0, -22), vel, burst_col)
	shifted_form.emit(new_form, position + Vector2(0, -22))


func _check_in_updraft() -> bool:
	if world_chunks == null:
		return false
	var body_pt := position + Vector2(0.0, -22.0)
	for u in world_chunks.updrafts:
		var r: Rect2 = u["rect"]
		if r.has_point(body_pt):
			return true
	return false


func _check_world_interactions() -> void:
	if world_chunks == null:
		return

	var body_center := position + Vector2(0.0, -22.0)
	var player_height := 48.0
	if current_form == Form.BASTION:
		player_height = 29.0
		body_center = position + Vector2(0.0, -18.0)
	elif current_form == Form.STRIDER and slide_timer > 0.0:
		player_height = 24.0
		body_center = position + Vector2(0.0, -13.0)

	# A. Fractured Monoliths
	for m in world_chunks.monoliths:
		if bool(m["broken"]):
			continue
		var mx: float = m["x"]
		var my: float = m["y"]
		var hw: float = m["half_w"]
		var mh: float = m["height"]
		if position.x + 24.0 >= mx - hw and position.x - 20.0 <= mx + hw:
			if position.y >= my - mh + 6.0 and (position.y - player_height) <= my + 8.0:
				m["broken"] = true
				if current_form == Form.BASTION:
					# SHATTER!
					monoliths_broken += 1
					if monoliths_broken >= 8:
						SaveManager.unlock_milestone("shatter_8")
					vel.x = minf(vel.x + 115.0, 1280.0)
					_add_flow(44.0)
					var pts := 150 * flow_mult
					score += pts
					AudioEngine.play_sfx("shatter", randf_range(0.95, 1.08))
					if vfx != null:
						vfx.spawn_monolith_shatter(Vector2(mx, my - mh * 0.5), Vector2(hw, mh * 0.48), vel.x, Color(2.55, 1.6, 0.38))
						vfx.spawn_callout(Vector2(mx, my - mh - 18.0), "SHATTER +%d" % pts, Color(2.5, 1.8, 0.5), 1.12)
					shattered_monolith.emit(Vector2(mx, my - mh * 0.5), vel.x, flow_mult)
				else:
					if vfx != null:
						vfx.spawn_monolith_shatter(Vector2(mx, my - mh * 0.5), Vector2(hw, mh * 0.45), 360.0, Color(1.8, 0.5, 0.4))
					_apply_hazard_hit("SHIFT TO PANGOLIN [3] TO SHATTER WALLS!", Vector2(mx, my - mh * 0.5))

	# B. Low Crimson Briar Arches
	for la in world_chunks.low_arches:
		if not bool(la["active"]):
			continue
		var x0: float = la["x0"]
		var x1: float = la["x1"]
		if position.x >= x0 + 8.0 and position.x <= x1 - 8.0:
			var under: PackedVector2Array = la["under_pts"]
			var t := clampf((position.x - x0) / maxf(1.0, x1 - x0), 0.0, 1.0)
			var idx := clampi(int(round(t * float(under.size() - 1))), 0, under.size() - 1)
			var ceil_y := under[idx].y
			# Hit if player's head exceeds underside of arch while under the arch roof
			if (position.y - player_height) < ceil_y and position.y > ceil_y - 68.0:
				la["active"] = false
				_apply_hazard_hit("SLIDE [S] OR PANGOLIN [3] UNDER BRIAR ARCHES!", Vector2(position.x, ceil_y))
			elif (position.y - player_height) >= ceil_y and position.y <= ceil_y + 52.0 and not la.get("rewarded", false):
				la["rewarded"] = true
				_add_flow(26.0)
				_award_bonus(60, "CLEAN THREAD!", Color(0.65, 2.25, 2.4))

	# C. Aerial Eclipse Hazards + Near-Miss Detection
	for ah in world_chunks.air_hazards:
		if not bool(ah["active"]):
			continue
		var ap: Vector2 = ah["pos"]
		var r: float = ah["radius"]
		var d := body_center.distance_to(ap)
		if d < r + 15.0:
			ah["active"] = false
			_apply_hazard_hit("WEAVE CLEAR OF ECLIPSE THORNS!", ap)
		elif d < r + 52.0 and not bool(ah["grazed"]) and position.x >= ap.x - 10.0:
			ah["grazed"] = true
			_add_flow(32.0)
			AudioEngine.play_sfx("near_miss", 1.22, -2.5)
			_award_bonus(75, "NEAR MISS!", Color(1.9, 1.35, 2.5))

	# D. Lumen Motes & Golden Resonance Rings
	for mo in world_chunks.motes:
		if bool(mo["collected"]):
			continue
		var mp: Vector2 = mo["pos"]
		var pickup_r := 52.0 if bool(mo["gold"]) else 42.0
		if body_center.distance_to(mp) <= pickup_r:
			mo["collected"] = true
			var is_gold: bool = mo["gold"]
			if is_gold:
				zephyr_flap_ready = true
				_add_flow(34.0)
				score += 80 * flow_mult
				AudioEngine.play_sfx("mote", 1.32)
			else:
				_add_flow(12.5)
				score += 20 * flow_mult
				var pitch := 0.95 + float(flow_mult - 1) * 0.09
				AudioEngine.play_sfx("mote", pitch, -4.0)
			if vfx != null:
				var mc := Color(2.5, 2.0, 0.6) if is_gold else Color(0.65, 2.2, 2.5)
				vfx.spawn_ring(mp, mc, 6.0, 44.0 if is_gold else 28.0, 3.5, 0.20)

	# E. Sanctuary Shrines (Heal + Biome Banner)
	for sh in world_chunks.shrines:
		if bool(sh["activated"]):
			continue
		var sp: Vector2 = sh["pos"]
		if position.x >= sp.x - 24.0:
			sh["activated"] = true
			AudioEngine.play_sfx("sanctuary")
			if health < max_health:
				health += 1
				healed_spirit.emit(health, sp + Vector2(0, -60))
				if vfx != null:
					vfx.spawn_callout(sp + Vector2(0, -110), "SANCTUARY: +1 SPIRIT FLAME", Color(0.55, 2.35, 1.85), 1.15)
			else:
				score += 350 * flow_mult
				if vfx != null:
					vfx.spawn_callout(sp + Vector2(0, -110), "SANCTUARY RESONANCE +350", Color(2.5, 2.05, 0.75), 1.15)
			if vfx != null:
				vfx.spawn_ring(sp + Vector2(0, -64), Color(2.4, 2.05, 0.85, 0.95), 20.0, 220.0, 9.0, 0.42)
			entered_sanctuary.emit(String(sh["biome_name"]), int(sh["biome_num"]))

	# F. Physical Personal Best Banner
	if not world_chunks.pb_banner.is_empty() and not bool(world_chunks.pb_banner["passed"]):
		var pbx: float = world_chunks.pb_banner["x"]
		if position.x >= pbx:
			world_chunks.pb_banner["passed"] = true
			AudioEngine.play_sfx("new_best")
			var pb_pos := Vector2(pbx, position.y - 70.0)
			if vfx != null:
				vfx.spawn_morph_burst(pb_pos, vel, Color(2.5, 2.0, 0.55))
				vfx.spawn_callout(pb_pos + Vector2(0, -35), "NEW PERSONAL BEST!", Color(2.6, 2.1, 0.55), 1.28)
			passed_pb_banner.emit(float(world_chunks.pb_banner["dist_m"]), pb_pos)

	# G. Abyssal Chasm Fall Check
	if position.y > 1045.0:
		if aegis_active or health > 1:
			# Astral Tether Rescue keeps great runs alive at the cost of 1 Spirit Flame / Ward!
			if aegis_active:
				aegis_active = false
			else:
				health -= 1
				took_any_hit = true
			invuln_timer = 1.6
			flow_mult = maxi(1, flow_mult - 1)
			flow_meter = 0.0
			var ledge := world_chunks.find_rescue_ledge(position.x)
			position = ledge + Vector2(0.0, -70.0)
			vel = Vector2(get_cruise_speed() * 0.92, -340.0)
			is_grounded = false
			current_form = Form.ZEPHYR
			zephyr_flap_ready = true
			renderer.trigger_morph_visual(Form.ZEPHYR)
			renderer.ribbon.reset_at(renderer.get_neck_world_anchor())
			AudioEngine.play_sfx("shift_zephyr", 0.92)
			if vfx != null:
				vfx.spawn_morph_burst(position, Vector2.UP * 220.0, Color(0.55, 2.25, 2.15))
				vfx.spawn_callout(position + Vector2(0, -48), "ASTRAL TETHER RESCUE! (-1 FLAME)", Color(0.65, 2.25, 2.35), 1.12)
			took_damage.emit(health, "USE LUNA MOTH [2] TO GLIDE ACROSS WIDE CHASMS", position)
		else:
			health = 0
			_finish_run()


func _apply_hazard_hit(hint_text: String, hit_pos: Vector2) -> void:
	if invuln_timer > 0.0:
		return
	if aegis_active:
		aegis_active = false
		invuln_timer = 1.25
		AudioEngine.play_sfx("near_miss", 0.78)
		if vfx != null:
			vfx.spawn_ring(position + Vector2(0, -22), Color(2.5, 2.0, 0.65, 0.95), 18.0, 165.0, 8.5, 0.30)
			vfx.spawn_callout(position + Vector2(0, -72), "AEGIS WARD ABSORBED HIT!", Color(2.5, 2.05, 0.7), 1.1)
		return

	health -= 1
	took_any_hit = true
	invuln_timer = 1.45
	flow_mult = 1
	flow_meter = 0.0
	vel.x = maxf(470.0, vel.x * 0.76)
	vel.y = minf(vel.y, -240.0)
	is_grounded = false
	AudioEngine.play_sfx("damage")
	if vfx != null:
		vfx.spawn_ring(hit_pos, Color(2.4, 0.35, 0.55, 0.95), 14.0, 150.0, 8.0, 0.28)
		vfx.spawn_callout(position + Vector2(0, -78), hint_text, Color(2.5, 0.95, 1.05), 1.08)
	took_damage.emit(health, hint_text, hit_pos)

	if health <= 0:
		_finish_run()


func _add_flow(amount: float) -> void:
	flow_meter += amount
	while flow_meter >= 100.0 and flow_mult < 5:
		flow_meter -= 100.0
		flow_mult += 1
		max_flow_mult = maxi(max_flow_mult, flow_mult)
		if flow_mult == 5:
			aegis_active = true
			SaveManager.unlock_milestone("solar_surge")
			AudioEngine.play_sfx("new_best", 1.15, -2.0)
			if vfx != null:
				vfx.spawn_callout(position + Vector2(0, -82), "SOLAR SURGE x5! +AEGIS WARD", Color(2.6, 2.1, 0.65), 1.2)
	if flow_mult == 5:
		flow_meter = minf(flow_meter, 100.0)


func _award_bonus(base_pts: int, label: String, col: Color) -> void:
	var pts := base_pts * flow_mult
	score += pts
	var p := position + Vector2(0.0, -64.0)
	if vfx != null:
		vfx.spawn_callout(p, label, col, 1.0)
	score_event.emit(pts, label, p, col)


func _check_progression_milestones() -> void:
	if world_chunks == null:
		return
	var dist_m := world_chunks.get_distance_m(position.x)
	if dist_m >= 350.0:
		SaveManager.unlock_milestone("reach_350")
	if dist_m >= 400.0 and not took_any_hit:
		SaveManager.unlock_milestone("unbroken_400")
	if dist_m >= 700.0:
		SaveManager.unlock_milestone("reach_700")
	if dist_m >= 1050.0:
		SaveManager.unlock_milestone("reach_1050")


func _finish_run() -> void:
	is_dead = true
	is_active_run = false
	AudioEngine.set_movement_loops(0.0, 0.0, 0.0)
	run_finished.emit()
