extends Node

const SFX_RATE := 28000
const MUSIC_RATE := 22050

var _sfx_bank: Dictionary = {}
var _sfx_pool: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0

var _pad_player: AudioStreamPlayer
var _pulse_player: AudioStreamPlayer
var _surge_player: AudioStreamPlayer
var _roll_player: AudioStreamPlayer
var _glide_player: AudioStreamPlayer

var _music_filter: AudioEffectLowPassFilter
var _target_pulse_vol: float = 0.0
var _target_surge_vol: float = 0.0
var _target_roll_vol: float = 0.0
var _target_glide_vol: float = 0.0
var _target_cutoff: float = 18000.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 90210
	_setup_buses()
	_build_sfx_bank()
	_build_music_stems()
	apply_master_volume(SaveManager.master_volume)


func _exit_tree() -> void:
	for p in [_pad_player, _pulse_player, _surge_player, _roll_player, _glide_player]:
		if p != null:
			p.stop()
			p.stream = null
	for sp in _sfx_pool:
		if sp != null:
			sp.stop()
			sp.stream = null
	_sfx_bank.clear()
	_music_filter = null
	for bus_name in ["SFX", "Music"]:
		var idx := AudioServer.get_bus_index(bus_name)
		if idx != -1:
			while AudioServer.get_bus_effect_count(idx) > 0:
				AudioServer.remove_bus_effect(idx, 0)
			AudioServer.remove_bus(idx)


func _setup_buses() -> void:
	if AudioServer.get_bus_index("Music") == -1:
		var m_idx := AudioServer.bus_count
		AudioServer.add_bus(m_idx)
		AudioServer.set_bus_name(m_idx, "Music")
		AudioServer.set_bus_send(m_idx, "Master")

		_music_filter = AudioEffectLowPassFilter.new()
		_music_filter.cutoff_hz = 18000.0
		_music_filter.resonance = 0.35
		AudioServer.add_bus_effect(m_idx, _music_filter)

		var rev := AudioEffectReverb.new()
		rev.room_size = 0.62
		rev.damping = 0.45
		rev.spread = 0.9
		rev.wet = 0.26
		rev.dry = 0.85
		AudioServer.add_bus_effect(m_idx, rev)

	if AudioServer.get_bus_index("SFX") == -1:
		var s_idx := AudioServer.bus_count
		AudioServer.add_bus(s_idx)
		AudioServer.set_bus_name(s_idx, "SFX")
		AudioServer.set_bus_send(s_idx, "Master")

		var s_rev := AudioEffectReverb.new()
		s_rev.room_size = 0.38
		s_rev.damping = 0.6
		s_rev.spread = 0.75
		s_rev.wet = 0.14
		s_rev.dry = 0.92
		AudioServer.add_bus_effect(s_idx, s_rev)

	for i in range(14):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_sfx_pool.append(p)


func apply_master_volume(linear_vol: float) -> void:
	var clamped := clampf(linear_vol, 0.0, 1.0)
	AudioServer.set_bus_mute(0, clamped <= 0.001)
	if clamped > 0.001:
		AudioServer.set_bus_volume_db(0, linear_to_db(clamped))


func set_music_state(is_running: bool, speed_ratio: float, surge_ratio: float, muffled: bool = false) -> void:
	_target_pulse_vol = clampf(0.35 + speed_ratio * 0.65, 0.0, 1.0) if is_running else 0.0
	_target_surge_vol = clampf(surge_ratio * 0.95, 0.0, 1.0) if is_running else 0.0
	_target_cutoff = 1400.0 if muffled else 18500.0


func set_movement_loops(roll_amount: float, roll_speed_ratio: float, glide_amount: float) -> void:
	_target_roll_vol = clampf(roll_amount, 0.0, 1.0)
	_target_glide_vol = clampf(glide_amount, 0.0, 1.0)
	if _roll_player != null:
		_roll_player.pitch_scale = lerpf(0.82, 1.48, clampf(roll_speed_ratio, 0.0, 1.0))


func _process(delta: float) -> void:
	var rate := clampf(delta * 5.0, 0.0, 1.0)
	if _pulse_player != null:
		var cur_p := db_to_linear(_pulse_player.volume_db) if _pulse_player.volume_db > -65.0 else 0.0
		var next_p := lerpf(cur_p, _target_pulse_vol * 0.52, rate)
		_pulse_player.volume_db = linear_to_db(maxf(next_p, 0.0002))
	if _surge_player != null:
		var cur_s := db_to_linear(_surge_player.volume_db) if _surge_player.volume_db > -65.0 else 0.0
		var next_s := lerpf(cur_s, _target_surge_vol * 0.44, rate)
		_surge_player.volume_db = linear_to_db(maxf(next_s, 0.0002))
	if _roll_player != null:
		var cur_r := db_to_linear(_roll_player.volume_db) if _roll_player.volume_db > -65.0 else 0.0
		var next_r := lerpf(cur_r, _target_roll_vol * 0.36, clampf(delta * 10.0, 0.0, 1.0))
		_roll_player.volume_db = linear_to_db(maxf(next_r, 0.0001))
	if _glide_player != null:
		var cur_g := db_to_linear(_glide_player.volume_db) if _glide_player.volume_db > -65.0 else 0.0
		var next_g := lerpf(cur_g, _target_glide_vol * 0.28, clampf(delta * 8.0, 0.0, 1.0))
		_glide_player.volume_db = linear_to_db(maxf(next_g, 0.0001))
	if _music_filter != null:
		_music_filter.cutoff_hz = lerpf(_music_filter.cutoff_hz, _target_cutoff, clampf(delta * 7.0, 0.0, 1.0))


func play_sfx(sfx_name: String, pitch: float = 1.0, vol_db_offset: float = 0.0) -> void:
	if not _sfx_bank.has(sfx_name):
		return
	var p := _sfx_pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _sfx_pool.size()
	p.stream = _sfx_bank[sfx_name]
	p.pitch_scale = clampf(pitch, 0.45, 2.4)
	p.volume_db = vol_db_offset
	p.play()


func _make_wav(samples: PackedFloat32Array, rate: int, looped: bool = false) -> AudioStreamWAV:
	var n := samples.size()
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in range(n):
		var s := clampi(int(samples[i] * 32760.0), -32767, 32767)
		bytes.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = bytes
	if looped:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = n
	return wav


func _build_sfx_bank() -> void:
	# 1. Soft organic paw-step
	_sfx_bank["step"] = _synth_sfx(0.075, func(t: float, progress: float) -> float:
		var env := exp(-progress * 9.5)
		var thump := sin(TAU * (135.0 - 70.0 * progress) * t) * 0.45
		var grit := (_rng.randf() * 2.0 - 1.0) * 0.16 * exp(-progress * 15.0)
		return (thump + grit) * env * 0.55
	)

	# 2. Strider athletic jump
	_sfx_bank["jump"] = _synth_sfx(0.20, func(t: float, p: float) -> float:
		var env := sin(minf(p * 12.0, 1.0) * PI * 0.5) * exp(-p * 4.5)
		var f := lerpf(240.0, 620.0, pow(p, 0.6))
		var tone := sin(TAU * f * t) * 0.42 + sin(TAU * f * 1.5 * t) * 0.18
		var air := (_rng.randf() * 2.0 - 1.0) * 0.12 * (1.0 - p)
		return (tone + air) * env * 0.72
	)

	# 3. Phantom slide
	_sfx_bank["slide"] = _synth_sfx(0.22, func(t: float, p: float) -> float:
		var env := exp(-p * 5.2)
		var whoosh := sin(TAU * lerpf(320.0, 140.0, p) * t) * 0.32
		var silk := (_rng.randf() * 2.0 - 1.0) * 0.22 * exp(-p * 3.8)
		return (whoosh + silk) * env * 0.65
	)

	# 4. Shift -> Strider (crystalline cyan snap + harmonic fifth)
	_sfx_bank["shift_strider"] = _synth_sfx(0.24, func(t: float, p: float) -> float:
		var env := exp(-p * 6.5)
		var f1 := 587.33 # D5
		var f2 := 880.00 # A5
		var snap := sin(TAU * lerpf(900.0, 440.0, minf(p * 5.0, 1.0)) * t) * exp(-p * 18.0) * 0.45
		var chime := (sin(TAU * f1 * t) + 0.6 * sin(TAU * f2 * t)) * 0.34
		return (snap + chime) * env * 0.80
	)

	# 5. Shift -> Zephyr (luminous airy chord + breeze shimmer)
	_sfx_bank["shift_zephyr"] = _synth_sfx(0.32, func(t: float, p: float) -> float:
		var env := sin(minf(p * 8.0, 1.0) * PI * 0.5) * exp(-p * 4.0)
		var chord := (
			sin(TAU * 523.25 * t) * 0.30 +
			sin(TAU * 659.25 * t) * 0.26 +
			sin(TAU * 987.77 * t) * 0.22
		)
		var air := (_rng.randf() * 2.0 - 1.0) * 0.14 * exp(-p * 5.0)
		return (chord + air) * env * 0.82
	)

	# 6. Shift -> Bastion (deep obsidian lock + molten sub punch)
	_sfx_bank["shift_bastion"] = _synth_sfx(0.28, func(t: float, p: float) -> float:
		var env := exp(-p * 5.8)
		var sub := sin(TAU * lerpf(190.0, 68.0, pow(p, 0.45)) * t) * 0.62
		var clang := sin(TAU * 392.0 * t + sin(TAU * 196.0 * t) * 2.2 * (1.0 - p)) * exp(-p * 9.0) * 0.35
		return (sub + clang) * env * 0.85
	)

	# 7. Zephyr wingbeat flap
	_sfx_bank["flap"] = _synth_sfx(0.22, func(t: float, p: float) -> float:
		var env := sin(p * PI) * exp(-p * 2.2)
		var body := sin(TAU * lerpf(180.0, 310.0, p) * t) * 0.28
		var feather := (_rng.randf() * 2.0 - 1.0) * 0.24
		return (body + feather) * env * 0.70
	)

	# 8. Thermal updraft lift chime
	_sfx_bank["updraft"] = _synth_sfx(0.38, func(t: float, p: float) -> float:
		var env := sin(minf(p * 6.0, 1.0) * PI * 0.5) * exp(-p * 3.1)
		var sweep := lerpf(440.0, 880.0, p)
		var shimmer := sin(TAU * sweep * t) * 0.28 + sin(TAU * 1174.66 * t) * 0.18
		return shimmer * env * 0.65
	)

	# 9. Monolith SHATTER (heavy sub impact + rock crackle + golden resonance)
	_sfx_bank["shatter"] = _synth_sfx(0.46, func(t: float, p: float) -> float:
		var boom := sin(TAU * lerpf(155.0, 42.0, pow(p, 0.35)) * t) * exp(-p * 5.0) * 0.68
		var crack := (_rng.randf() * 2.0 - 1.0) * exp(-p * 7.5) * (0.45 if p < 0.18 else 0.18)
		var ring := (sin(TAU * 587.33 * t) + 0.5 * sin(TAU * 880.0 * t)) * exp(-p * 4.2) * 0.24
		return clampf((boom + crack + ring) * 0.92, -0.98, 0.98)
	)

	# 10. Lumen mote pickup (pure celestial bell)
	_sfx_bank["mote"] = _synth_sfx(0.24, func(t: float, p: float) -> float:
		var env := exp(-p * 7.2)
		var bell := sin(TAU * 783.99 * t + sin(TAU * 1567.98 * t) * 0.6 * env) * 0.42
		var over := sin(TAU * 1567.98 * t) * 0.18 * exp(-p * 11.0)
		return (bell + over) * env * 0.72
	)

	# 11. Stride-Snap / Near-Miss zing
	_sfx_bank["near_miss"] = _synth_sfx(0.20, func(t: float, p: float) -> float:
		var env := exp(-p * 7.0)
		var z := sin(TAU * lerpf(660.0, 1320.0, p) * t) * 0.36
		return z * env * 0.72
	)

	# 12. Spirit damage hit
	_sfx_bank["damage"] = _synth_sfx(0.38, func(t: float, p: float) -> float:
		var env := exp(-p * 4.8)
		var low := sin(TAU * lerpf(160.0, 52.0, p) * t) * 0.58
		var dissonance := (sin(TAU * 311.13 * t) + sin(TAU * 329.63 * t)) * 0.24 * exp(-p * 6.5)
		var noise_hit := (_rng.randf() * 2.0 - 1.0) * 0.32 * exp(-p * 10.0)
		return (low + dissonance + noise_hit) * env * 0.88
	)

	# 13. Sanctuary / Heal chord
	_sfx_bank["sanctuary"] = _synth_sfx(0.65, func(t: float, p: float) -> float:
		var env := sin(minf(p * 6.0, 1.0) * PI * 0.5) * exp(-p * 2.4)
		var c := (
			sin(TAU * 293.66 * t) * 0.28 +
			sin(TAU * 440.00 * t) * 0.25 +
			sin(TAU * 523.25 * t) * 0.22 +
			sin(TAU * 659.25 * t) * 0.22
		)
		return c * env * 0.78
	)

	# 14. New Personal Best fanfare
	_sfx_bank["new_best"] = _synth_sfx(0.75, func(t: float, p: float) -> float:
		var env := exp(-p * 2.1)
		var note := 587.33
		if p > 0.18:
			note = 739.99
		if p > 0.36:
			note = 880.0
		if p > 0.52:
			note = 1174.66
		var lead := sin(TAU * note * t) * 0.36 + sin(TAU * note * 0.5 * t) * 0.22
		return lead * env * 0.80
	)

	# 15. UI click
	_sfx_bank["ui_click"] = _synth_sfx(0.08, func(t: float, p: float) -> float:
		return sin(TAU * 740.0 * t) * exp(-p * 14.0) * 0.45
	)


func _synth_sfx(duration: float, gen: Callable) -> AudioStreamWAV:
	var count := maxi(64, int(duration * float(SFX_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(count)
	var inv_rate := 1.0 / float(SFX_RATE)
	var inv_count := 1.0 / float(count)
	for i in range(count):
		var t := float(i) * inv_rate
		var p := float(i) * inv_count
		buf[i] = clampf(float(gen.call(t, p)), -0.99, 0.99)
	return _make_wav(buf, SFX_RATE, false)


func _build_music_stems() -> void:
	# 4-bar seamless loop at 128 BPM -> 16 beats -> 7.5 seconds exact
	var beat_sec := 60.0 / 128.0
	var loop_sec := beat_sec * 16.0
	var n := int(round(loop_sec * float(MUSIC_RATE)))
	var inv_r := 1.0 / float(MUSIC_RATE)

	var pad_buf := PackedFloat32Array()
	var pulse_buf := PackedFloat32Array()
	var surge_buf := PackedFloat32Array()
	pad_buf.resize(n)
	pulse_buf.resize(n)
	surge_buf.resize(n)

	# Chord roots (D2, Bb1, F2, C2) and lush upper triad/9th voicings
	var roots := [73.42, 58.27, 87.31, 65.41]
	var chord_tones := [
		[293.66, 349.23, 440.00, 659.25], # Dm9
		[233.08, 293.66, 349.23, 523.25], # Bbmaj9
		[261.63, 349.23, 440.00, 523.25], # Fmaj7
		[261.63, 329.63, 392.00, 440.00], # C6
	]
	var arp_pattern := [0, 1, 2, 3, 2, 1, 3, 2]

	for i in range(n):
		var t := float(i) * inv_r
		var beat_f := t / beat_sec
		var bar := clampi(int(beat_f / 4.0), 0, 3)
		var bar_pos := fmod(beat_f, 4.0) / 4.0
		var bar_fade := sin(clampf(bar_pos * 14.0, 0.0, 1.0) * PI * 0.5) * sin(clampf((1.0 - bar_pos) * 14.0, 0.0, 1.0) * PI * 0.5)

		var root: float = roots[bar]
		var tones: Array = chord_tones[bar]

		# Stem 1: Warm sub + celestial fifths pad
		var pad_sample := sin(TAU * root * t) * 0.34
		pad_sample += sin(TAU * (tones[0] * 0.5) * t) * 0.20
		pad_sample += sin(TAU * (tones[1] * 0.501) * t) * 0.16
		pad_sample += sin(TAU * (tones[2] * 0.499) * t) * 0.16
		pad_buf[i] = pad_sample * bar_fade * 0.62

		# Stem 2: Driving 8th/16th pluck arpeggio + soft heartbeat kick
		var step16 := int(beat_f * 4.0)
		var step_frac := fmod(beat_f * 4.0, 1.0)
		var arp_note: float = tones[arp_pattern[step16 % 8]]
		var pluck_env := exp(-step_frac * 4.6)
		var pluck := (sin(TAU * arp_note * t) + 0.35 * sin(TAU * arp_note * 2.0 * t) * exp(-step_frac * 8.0)) * pluck_env * 0.34

		var beat_frac := fmod(beat_f, 1.0)
		var kick_env := exp(-beat_frac * 9.5)
		var kick := sin(TAU * (52.0 + 90.0 * exp(-beat_frac * 22.0)) * t) * kick_env * 0.48
		pulse_buf[i] = (pluck + kick) * 0.72

		# Stem 3: High-velocity octave crystal shimmer + offbeat momentum hat
		var high_note: float = tones[(step16 + 2) % 4] * 2.0
		var bell_env := exp(-step_frac * 6.2)
		var bell := sin(TAU * high_note * t) * bell_env * 0.24
		var offbeat_frac := fmod(beat_f + 0.5, 1.0)
		var hat := (_rng.randf() * 2.0 - 1.0) * exp(-offbeat_frac * 18.0) * 0.14
		surge_buf[i] = (bell + hat) * 0.75

	_pad_player = AudioStreamPlayer.new()
	_pad_player.bus = "Music"
	_pad_player.stream = _make_wav(pad_buf, MUSIC_RATE, true)
	_pad_player.volume_db = linear_to_db(0.46)
	add_child(_pad_player)

	_pulse_player = AudioStreamPlayer.new()
	_pulse_player.bus = "Music"
	_pulse_player.stream = _make_wav(pulse_buf, MUSIC_RATE, true)
	_pulse_player.volume_db = -70.0
	add_child(_pulse_player)

	_surge_player = AudioStreamPlayer.new()
	_surge_player.bus = "Music"
	_surge_player.stream = _make_wav(surge_buf, MUSIC_RATE, true)
	_surge_player.volume_db = -70.0
	add_child(_surge_player)

	_pad_player.play()
	_pulse_player.play()
	_surge_player.play()

	# Movement loops (Bastion roll + Zephyr wind)
	var loop_n := MUSIC_RATE # 1.0s exact loop
	var roll_buf := PackedFloat32Array()
	var glide_buf := PackedFloat32Array()
	roll_buf.resize(loop_n)
	glide_buf.resize(loop_n)
	for i in range(loop_n):
		var lt := float(i) / float(loop_n)
		# Seamless periodic frequencies (multiples of 1 Hz)
		var rumble := sin(TAU * 68.0 * lt) * 0.36 + sin(TAU * 136.0 * lt) * 0.22 + sin(TAU * 204.0 * lt + sin(TAU * 12.0 * lt) * 0.8) * 0.16
		roll_buf[i] = rumble * 0.7
		var shimmer := sin(TAU * 440.0 * lt) * 0.14 + sin(TAU * 660.0 * lt) * 0.12 + sin(TAU * 880.0 * lt) * (0.08 + 0.05 * sin(TAU * 3.0 * lt))
		glide_buf[i] = shimmer * 0.75

	_roll_player = AudioStreamPlayer.new()
	_roll_player.bus = "SFX"
	_roll_player.stream = _make_wav(roll_buf, MUSIC_RATE, true)
	_roll_player.volume_db = -70.0
	add_child(_roll_player)
	_roll_player.play()

	_glide_player = AudioStreamPlayer.new()
	_glide_player.bus = "SFX"
	_glide_player.stream = _make_wav(glide_buf, MUSIC_RATE, true)
	_glide_player.volume_db = -70.0
	add_child(_glide_player)
	_glide_player.play()
