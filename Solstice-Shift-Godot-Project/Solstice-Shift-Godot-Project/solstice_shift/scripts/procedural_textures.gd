class_name ProceduralTextures
extends RefCounted

static var _white_tex: ImageTexture
static var _radial_light_tex: ImageTexture
static var _soft_orb_tex: ImageTexture
static var _star_flare_tex: ImageTexture


static func clear_cache() -> void:
	_white_tex = null
	_radial_light_tex = null
	_soft_orb_tex = null
	_star_flare_tex = null


static func get_white_texture() -> ImageTexture:
	if _white_tex != null:
		return _white_tex
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	_white_tex = ImageTexture.create_from_image(img)
	return _white_tex


static func get_radial_light_texture(size: int = 256) -> ImageTexture:
	if _radial_light_tex != null:
		return _radial_light_tex
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := float(size) * 0.5
	for y in range(size):
		for x in range(size):
			var dx := (float(x) + 0.5 - half) / half
			var dy := (float(y) + 0.5 - half) / half
			var d := clampf(sqrt(dx * dx + dy * dy), 0.0, 1.0)
			var falloff := pow(1.0 - d, 2.35) * (1.0 - d * d)
			img.set_pixel(x, y, Color(falloff, falloff, falloff, 1.0))
	_radial_light_tex = ImageTexture.create_from_image(img)
	return _radial_light_tex


static func get_soft_orb_texture(size: int = 64) -> ImageTexture:
	if _soft_orb_tex != null:
		return _soft_orb_tex
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := float(size) * 0.5
	for y in range(size):
		for x in range(size):
			var dx := (float(x) + 0.5 - half) / half
			var dy := (float(y) + 0.5 - half) / half
			var d := clampf(sqrt(dx * dx + dy * dy), 0.0, 1.0)
			var core := exp(-d * d * 7.5)
			var halo := pow(1.0 - d, 2.2) * 0.55
			var a := clampf(core + halo, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_soft_orb_tex = ImageTexture.create_from_image(img)
	return _soft_orb_tex


static func get_star_flare_texture(size: int = 64) -> ImageTexture:
	if _star_flare_tex != null:
		return _star_flare_tex
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := float(size) * 0.5
	for y in range(size):
		for x in range(size):
			var dx := absf(float(x) + 0.5 - half) / half
			var dy := absf(float(y) + 0.5 - half) / half
			var d := clampf(sqrt(dx * dx + dy * dy), 0.0, 1.0)
			var spike_x := exp(-dy * 14.0) * pow(maxf(0.0, 1.0 - dx), 1.8)
			var spike_y := exp(-dx * 14.0) * pow(maxf(0.0, 1.0 - dy), 1.8)
			var core := exp(-d * d * 12.0)
			var a := clampf(core + (spike_x + spike_y) * 0.65, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_star_flare_tex = ImageTexture.create_from_image(img)
	return _star_flare_tex
