shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform vec4 glow_color : source_color = vec4(0.62, 0.95, 1.0, 1.0);
uniform float glow_intensity = 1.95;
uniform float glow_radius_px = 32.0;
uniform float flash_mix = 0.0;
uniform float group_alpha = 1.0;

void fragment() {
	vec4 c = textureLod(screen_texture, SCREEN_UV, 0.0);
	if (c.a > 0.0001) {
		c.rgb /= c.a;
	}

	// 4 concentric staggered 12-tap rings (48 taps, LOD 0) for silky contour-hugging luminescence
	vec2 px = SCREEN_PIXEL_SIZE;
	float r1 = 0.0;
	float r2 = 0.0;
	float r3 = 0.0;
	float r4 = 0.0;
	float min_inner_a = 1.0;

	for (int i = 0; i < 12; i++) {
		float fi = float(i);
		float a0 = 6.2831853 * (fi / 12.0);
		float a1 = a0 + 0.2617994;
		vec2 d0 = vec2(cos(a0), sin(a0));
		vec2 d1 = vec2(cos(a1), sin(a1));

		float rim_a = textureLod(screen_texture, SCREEN_UV + d0 * px * 2.0, 0.0).a;
		min_inner_a = min(min_inner_a, rim_a);

		r1 += textureLod(screen_texture, SCREEN_UV + d0 * px * (glow_radius_px * 0.16), 0.0).a;
		r2 += textureLod(screen_texture, SCREEN_UV + d1 * px * (glow_radius_px * 0.38), 0.0).a;
		r3 += textureLod(screen_texture, SCREEN_UV + d0 * px * (glow_radius_px * 0.68), 0.0).a;
		r4 += textureLod(screen_texture, SCREEN_UV + d1 * px * (glow_radius_px * 1.05), 0.0).a;
	}

	r1 /= 12.0;
	r2 /= 12.0;
	r3 /= 12.0;
	r4 /= 12.0;

	float aura_tight = pow(clamp(r1, 0.0, 1.0), 1.05);
	float aura_wide = clamp(r1 * 0.36 + r2 * 0.30 + r3 * 0.21 + r4 * 0.13, 0.0, 1.0);
	float aura = clamp(aura_tight * 0.55 + pow(aura_wide, 1.12) * 0.88, 0.0, 1.45);

	vec3 hdr_glow = glow_color.rgb * glow_intensity;

	// Keep internal painted anatomy 100% crisp & saturated below HDR bloom threshold (0.95)
	// with only a delicate 2px silhouette edge rim; surge to HDR white-gold ONLY during morph flash!
	float inner_rim = clamp(1.0 - min_inner_a, 0.0, 1.0) * c.a;
	vec3 crisp_body = min(c.rgb + glow_color.rgb * inner_rim * 0.16, vec3(0.95));
	vec3 body_lit = mix(crisp_body, vec3(2.25, 2.18, 1.88), flash_mix);

	float vis_a = c.a * group_alpha;
	vec3 premul_body = body_lit * vis_a;
	// Pure additive HDR halo strictly OUTSIDE the opaque silhouette ((1.0 - c.a)) so inner details stay razor-sharp!
	vec3 additive_aura = hdr_glow * aura * (1.0 - c.a) * group_alpha;

	COLOR = vec4(premul_body + additive_aura, vis_a);
}
