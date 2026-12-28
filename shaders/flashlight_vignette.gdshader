shader_type canvas_item;

uniform vec2 light_pos = vec2(0.5, 0.5);
uniform float light_radius : hint_range(0.08, 0.85) = 0.30;
uniform float darkness : hint_range(0.0, 0.96) = 0.72;
uniform float flicker_strength : hint_range(0.0, 0.5) = 0.025;
uniform float grain_strength : hint_range(0.0, 0.2) = 0.035;
uniform float aspect_ratio = 1.777;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void fragment() {
	vec2 delta = UV - light_pos;
	delta.x *= aspect_ratio;
	float dist = length(delta);

	float flicker = sin(TIME * 19.0) * 0.5 + sin(TIME * 6.7) * 0.5;
	float radius = max(0.06, light_radius + flicker * flicker_strength * 0.07);
	float cone = smoothstep(radius, radius * 2.15, dist);

	float edge = length((UV - vec2(0.5)) * vec2(1.15, 1.0));
	float vignette = smoothstep(0.45, 0.95, edge) * 0.42;

	float grain = (hash(UV * 520.0 + fract(TIME * 11.0)) - 0.5) * grain_strength;
	float alpha = clamp(max(cone * darkness, vignette) + grain, 0.0, 0.95);

	COLOR = vec4(0.015, 0.012, 0.02, alpha);
}
