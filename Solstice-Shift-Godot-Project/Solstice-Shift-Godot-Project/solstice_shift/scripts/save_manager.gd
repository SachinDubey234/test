extends Node

signal milestone_unlocked(milestone_id: String, title: String, reward_text: String)

const SAVE_PATH := "user://solstice_shift_save.json"

var best_distance_m: float = 0.0
var best_score: int = 0
var best_combo: int = 0
var total_runs: int = 0
var total_distance_m: float = 0.0
var total_shatters: int = 0
var farthest_biome: int = 1
var tutorial_completed: bool = false

var selected_aspect: int = 0
var unlocked_aspects: Array[int] = [0]
var unlocked_milestones: Dictionary = {}

# Comfort & Accessibility Settings
var shake_scale: float = 1.0
var high_luminance: bool = true
var speed_assist: float = 1.0
var master_volume: float = 0.85

const ASPECTS := [
	{
		"name": "Crimson Scarf",
		"subtitle": "Signature Scarlet Spirit Scarf",
		"ribbon_core": Color(0.90, 0.15, 0.19, 1.0),
		"ribbon_tail": Color(0.62, 0.08, 0.14, 1.0),
		"eye_glow": Color(0.14, 0.10, 0.22, 1.0),
	},
	{
		"name": "Aether Frost",
		"subtitle": "Unlocked at 350m or 3 Milestones",
		"ribbon_core": Color(0.32, 0.82, 0.96, 1.0),
		"ribbon_tail": Color(0.18, 0.42, 0.78, 1.0),
		"eye_glow": Color(0.14, 0.10, 0.22, 1.0),
	},
	{
		"name": "Solar Silk",
		"subtitle": "Unlocked by Shattering 8 Monoliths in a Run",
		"ribbon_core": Color(0.96, 0.68, 0.22, 1.0),
		"ribbon_tail": Color(0.82, 0.28, 0.16, 1.0),
		"eye_glow": Color(0.14, 0.10, 0.22, 1.0),
	},
	{
		"name": "Prismatic Zenith",
		"subtitle": "Unlocked at 1,000m or Solar Surge x5",
		"ribbon_core": Color(0.86, 0.34, 0.68, 1.0),
		"ribbon_tail": Color(0.32, 0.78, 0.82, 1.0),
		"eye_glow": Color(0.14, 0.10, 0.22, 1.0),
	},
]

const MILESTONE_DEFS := [
	{"id": "first_stride", "title": "Awakened Chimera", "desc": "Perform all 3 shapeshifts in a single run."},
	{"id": "reach_350", "title": "Prism Delver", "desc": "Reach the Sunken Prism Caverns (350m). Unlocks Aether Frost."},
	{"id": "shatter_8", "title": "Monolith Breaker", "desc": "Shatter 8 Fractured Monoliths in one run. Unlocks Crimson Eclipse."},
	{"id": "solar_surge", "title": "Solar Surge", "desc": "Reach maximum x5 Flow Multiplier. Unlocks Prismatic Zenith."},
	{"id": "reach_700", "title": "Citadel Sprinter", "desc": "Reach the Emberglass Citadel (700m)."},
	{"id": "unbroken_400", "title": "Untouched Light", "desc": "Pass 400m without losing a Spirit Flame."},
	{"id": "sky_dancer", "title": "Thermals Master", "desc": "Stay continuously airborne for 5.5 seconds."},
	{"id": "reach_1050", "title": "Astral Meridian", "desc": "Reach the Astral Meridian (1,050m)."},
]


func _ready() -> void:
	load_data()


func get_active_aspect() -> Dictionary:
	var idx := clampi(selected_aspect, 0, ASPECTS.size() - 1)
	if not unlocked_aspects.has(idx):
		idx = 0
	return ASPECTS[idx]


func cycle_aspect(dir: int = 1) -> void:
	if unlocked_aspects.size() <= 1:
		return
	var pos := unlocked_aspects.find(selected_aspect)
	if pos < 0:
		pos = 0
	pos = (pos + dir + unlocked_aspects.size()) % unlocked_aspects.size()
	selected_aspect = unlocked_aspects[pos]
	save_data()


func unlock_milestone(id: String) -> bool:
	if unlocked_milestones.get(id, false):
		return false
	unlocked_milestones[id] = true
	var title := id
	var reward := ""
	for def in MILESTONE_DEFS:
		if def["id"] == id:
			title = def["title"]
			break
	if id == "reach_350" and not unlocked_aspects.has(1):
		unlocked_aspects.append(1)
		reward = "Aspect Unlocked: Aether Frost"
	elif id == "shatter_8" and not unlocked_aspects.has(2):
		unlocked_aspects.append(2)
		reward = "Aspect Unlocked: Solar Silk"
	elif (id == "solar_surge" or id == "reach_1050") and not unlocked_aspects.has(3):
		unlocked_aspects.append(3)
		reward = "Aspect Unlocked: Prismatic Zenith"
	if unlocked_milestones.size() >= 3 and not unlocked_aspects.has(1):
		unlocked_aspects.append(1)
	save_data()
	milestone_unlocked.emit(id, title, reward)
	return true


func record_run(distance_m: float, score: int, max_combo: int, shatters: int, biome_reached: int) -> bool:
	var is_new_best := distance_m > best_distance_m and distance_m >= 5.0
	if distance_m > best_distance_m:
		best_distance_m = distance_m
	if score > best_score:
		best_score = score
	if max_combo > best_combo:
		best_combo = max_combo
	if biome_reached > farthest_biome:
		farthest_biome = biome_reached
	total_runs += 1
	total_distance_m += distance_m
	total_shatters += shatters
	if distance_m >= 240.0:
		tutorial_completed = true
	save_data()
	return is_new_best


func save_data() -> void:
	var payload := {
		"best_distance_m": best_distance_m,
		"best_score": best_score,
		"best_combo": best_combo,
		"total_runs": total_runs,
		"total_distance_m": total_distance_m,
		"total_shatters": total_shatters,
		"farthest_biome": farthest_biome,
		"tutorial_completed": tutorial_completed,
		"selected_aspect": selected_aspect,
		"unlocked_aspects": unlocked_aspects,
		"unlocked_milestones": unlocked_milestones,
		"shake_scale": shake_scale,
		"high_luminance": high_luminance,
		"speed_assist": speed_assist,
		"master_volume": master_volume,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "\t"))


func load_data() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	best_distance_m = float(d.get("best_distance_m", 0.0))
	best_score = int(d.get("best_score", 0))
	best_combo = int(d.get("best_combo", 0))
	total_runs = int(d.get("total_runs", 0))
	total_distance_m = float(d.get("total_distance_m", 0.0))
	total_shatters = int(d.get("total_shatters", 0))
	farthest_biome = int(d.get("farthest_biome", 1))
	tutorial_completed = bool(d.get("tutorial_completed", false))
	selected_aspect = int(d.get("selected_aspect", 0))
	shake_scale = float(d.get("shake_scale", 1.0))
	high_luminance = bool(d.get("high_luminance", true))
	speed_assist = float(d.get("speed_assist", 1.0))
	master_volume = float(d.get("master_volume", 0.85))
	unlocked_milestones = d.get("unlocked_milestones", {})
	unlocked_aspects = [0]
	var raw_aspects: Variant = d.get("unlocked_aspects", [0])
	if typeof(raw_aspects) == TYPE_ARRAY:
		for item in raw_aspects:
			var idx := int(item)
			if not unlocked_aspects.has(idx) and idx >= 0 and idx < ASPECTS.size():
				unlocked_aspects.append(idx)
