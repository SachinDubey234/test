shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec2 shock_uv = vec2(0.35, 0.55);
uniform float shock_progress = 1.0;
uniform float shock_strength = 0.015;
uniform vec4 shock_tint : source_color = vec4(0.8, 0.9, 1.0, 1.0);
uniform float overdrive_amount = 0.0;
uniform float damage_flash = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 aspect = vec2(1.7778, 1.0);
	vec2 delta = (uv - shock_uv) * aspect;
	float dist = length(delta);

	// Sleek, tight glass-refraction ripple on morph / shatter (no muddy color wash!)
	float ring_radius = shock_progress * 0.62;
	float ring_band = exp(-pow((dist - ring_radius) * 38.0, 2.0)) * pow(1.0 - shock_progress, 1.6);
	vec2 dir = dist > 0.0001 ? normalize(delta) : vec2(0.0);
	vec2 warped_uv = clamp(uv + (dir / aspect) * ring_band * shock_strength, vec2(0.001), vec2(0.999));

	float edge_dist = length((uv - vec2(0.5)) * vec2(1.15, 1.0));
	float ca = ring_band * 0.0035 + overdrive_amount * smoothstep(0.42, 0.88, edge_dist) * 0.0018;
	float r = texture(screen_tex, clamp(warped_uv + vec2(ca, 0.0), vec2(0.001), vec2(0.999))).r;
	float g = texture(screen_tex, warped_uv).g;
	float b = texture(screen_tex, clamp(warped_uv - vec2(ca, 0.0), vec2(0.001), vec2(0.999))).b;
	vec3 col = vec3(r, g, b);

	// Delicate refraction glint on the shockwave crest
	col += clamp(shock_tint.rgb, vec3(0.0), vec3(1.15)) * ring_band * 0.09;

	// Subtle cinematic vignette & Solar Surge peripheral warmth
	float vignette = smoothstep(0.48, 0.98, edge_dist);
	col *= (1.0 - vignette * 0.16);
	col += vec3(0.18, 0.14, 0.05) * vignette * overdrive_amount * 0.35;

	// Crisp crimson edge warning on hit without obscuring center gameplay
	float dmg_rim = smoothstep(0.32, 0.90, edge_dist) * damage_flash;
	col = mix(col, vec3(0.92, 0.12, 0.24), dmg_rim * 0.52);

	COLOR = vec4(col, 1.0);
}
