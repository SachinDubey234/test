shader_type canvas_item;
render_mode blend_add;

uniform vec4 core_color : source_color = vec4(0.35, 1.35, 1.25, 0.85);
uniform vec4 edge_color : source_color = vec4(0.15, 0.65, 0.95, 0.55);
uniform float flow_speed = -2.2;
uniform float density = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void fragment() {
	vec2 uv = UV;
	float edge_x = sin(uv.x * 3.14159265);
	edge_x = pow(clamp(edge_x, 0.0, 1.0), 0.75);
	float edge_y = smoothstep(0.0, 0.14, uv.y) * smoothstep(1.0, 0.84, uv.y);

	float t = TIME * flow_speed;
	float s1 = vnoise(vec2(uv.x * 8.0, uv.y * 4.5 + t));
	float s2 = vnoise(vec2(uv.x * 17.0 + 4.1, uv.y * 8.0 + t * 1.45));
	float streaks = pow(clamp(s1 * 0.62 + s2 * 0.52, 0.0, 1.0), 1.8);

	float base_ribbons = 0.35 + 0.65 * streaks;
	vec3 col = mix(edge_color.rgb, core_color.rgb, streaks);
	float alpha = edge_x * edge_y * base_ribbons * density * core_color.a;
	COLOR = vec4(col * alpha, alpha);
}
