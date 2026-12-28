shader_type canvas_item;

uniform vec2 light_pos = vec2(0.5, 0.5);
uniform float light_radius : hint_range(0.08, 0.8) = 0.28;
uniform float darkness : hint_range(0.0, 0.96) = 0.78;
uniform float flicker_strength : hint_range(0.0, 0.5) = 0.03;
uniform float grain_strength : hint_range(0.0, 0.2) = 0.04;
uniform float aspect_ratio = 1.68;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void fragment() {
	vec2 delta = UV - light_pos;
	delta.x *= aspect_ratio;
	float dist = length(delta);

	float flicker = sin(TIME * 21.0) * 0.5 + sin(TIME * 7.3) * 0.5;
	float radius = max(0.05, light_radius + flicker * flicker_strength * 0.08);
	float cone = smoothstep(radius, radius * 2.1, dist);

	float grain = (hash(UV * 480.0 + fract(TIME * 13.0)) - 0.5) * grain_strength;
	float alpha = clamp(cone * darkness + grain, 0.0, 0.96);

	COLOR = vec4(0.02, 0.015, 0.025, alpha);
}
