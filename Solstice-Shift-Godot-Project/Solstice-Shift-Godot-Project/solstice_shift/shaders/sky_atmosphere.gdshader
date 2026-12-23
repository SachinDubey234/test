shader_type canvas_item;

uniform vec4 top_color : source_color = vec4(0.035, 0.03, 0.10, 1.0);
uniform vec4 mid_color : source_color = vec4(0.11, 0.08, 0.26, 1.0);
uniform vec4 horizon_color : source_color = vec4(0.24, 0.16, 0.44, 1.0);
uniform vec4 accent_glow : source_color = vec4(0.32, 0.85, 0.95, 1.0);
uniform float scroll_x = 0.0;
uniform float time_sec = 0.0;
uniform float godray_intensity = 0.24;
uniform float star_intensity = 0.78;
uniform vec2 moon_uv = vec2(0.73, 0.23);

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		v += amp * noise(p);
		p *= 2.03;
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV;
	vec2 aspect_uv = vec2(uv.x * 1.7778, uv.y);

	// Rich 3-stop atmospheric sky gradient
	float y_mid = smoothstep(0.0, 0.58, uv.y);
	float y_hor = smoothstep(0.42, 1.0, uv.y);
	vec3 col = mix(top_color.rgb, mid_color.rgb, y_mid);
	col = mix(col, horizon_color.rgb, y_hor);

	// High-altitude aurora / nebula veil
	vec2 neb_uv = vec2(uv.x * 2.4 + scroll_x * 0.00004, uv.y * 3.2 - time_sec * 0.015);
	float neb = fbm(neb_uv);
	float neb_mask = smoothstep(0.65, 0.05, uv.y) * smoothstep(0.38, 0.80, neb);
	col += clamp(accent_glow.rgb, vec3(0.0), vec3(1.1)) * neb_mask * 0.18;

	// Twinkling crisp stars in upper sky (masked out inside eclipse moon disc!)
	vec2 m_pos = vec2(moon_uv.x * 1.7778, moon_uv.y);
	float d_moon = length(aspect_uv - m_pos);

	vec2 star_uv = aspect_uv * 48.0 + vec2(scroll_x * 0.00022, 0.0);
	vec2 grid_id = floor(star_uv);
	vec2 grid_f = fract(star_uv) - 0.5;
	float rnd = hash21(grid_id);
	if (rnd > 0.87 && d_moon > 0.072) {
		vec2 offset = vec2(fract(rnd * 17.3) - 0.5, fract(rnd * 53.7) - 0.5) * 0.55;
		float d = length(grid_f - offset);
		float twinkle = 0.65 + 0.35 * sin(time_sec * (1.8 + rnd * 4.0) + rnd * 40.0);
		float star = smoothstep(0.10, 0.0, d) * twinkle * smoothstep(0.72, 0.10, uv.y);
		col += vec3(0.95, 0.98, 1.28) * star * star_intensity * (0.4 + 0.85 * fract(rnd * 91.1));
	}

	// Razor-crisp Crescent Solar Eclipse + delicate corona ring
	float d_shadow = length(aspect_uv - (m_pos + vec2(-0.020, -0.011)));
	float moon_disc = smoothstep(0.064, 0.060, d_moon);
	float shadow_disc = smoothstep(0.059, 0.055, d_shadow);
	float crescent = clamp(moon_disc - shadow_disc, 0.0, 1.0);
	float outer_halo = exp(-d_moon * 22.0) * 0.26 + exp(-abs(d_moon - 0.062) * 95.0) * 0.38;

	// Dark umbral interior so crescent silhouette is unmistakably crisp!
	col = mix(col, top_color.rgb * 0.72, shadow_disc * moon_disc * 0.88);
	col += mix(clamp(accent_glow.rgb, vec3(0.0), vec3(1.0)), vec3(1.25, 1.12, 0.88), 0.65) * outer_halo;
	col += vec3(1.55, 1.42, 1.15) * crescent;

	// Diagonal crepuscular volumetric god-rays
	float ray_coord = (uv.x + (1.0 - uv.y) * 0.44) * 7.2 + scroll_x * 0.00028;
	float ray1 = noise(vec2(ray_coord, time_sec * 0.05));
	float ray2 = noise(vec2(ray_coord * 2.1 - 3.4, -time_sec * 0.035));
	float rays = pow(clamp(ray1 * 0.6 + ray2 * 0.45, 0.0, 1.0), 3.2);
	float ray_fade = smoothstep(0.04, 0.42, uv.y) * smoothstep(0.98, 0.36, uv.y);
	col += mix(horizon_color.rgb, clamp(accent_glow.rgb, vec3(0.0), vec3(1.1)), 0.48) * rays * ray_fade * godray_intensity * 1.35;

	// Soft horizon mist glow
	float hor_bloom = pow(clamp(uv.y, 0.0, 1.0), 3.4);
	col += horizon_color.rgb * hor_bloom * 0.24;

	COLOR = vec4(col, 1.0);
}
