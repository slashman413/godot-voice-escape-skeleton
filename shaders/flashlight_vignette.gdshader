shader_type canvas_item;

uniform vec2 light_pos = vec2(0.5, 0.5);
uniform float light_radius : hint_range(0.08, 0.85) = 0.24;
uniform float darkness : hint_range(0.0, 0.96) = 0.80;
uniform float flicker_strength : hint_range(0.0, 0.5) = 0.06;
uniform float grain_strength : hint_range(0.0, 0.2) = 0.06;
uniform float aspect_ratio = 1.777;
// 0..1: low-sanity edge pulse (dark red breathing vignette)
uniform float pulse_strength : hint_range(0.0, 1.0) = 0.0;
// 0..1: momentary lamp sputter / light failure, driven from RoomView
uniform float dip_strength : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void fragment() {
	vec2 delta = UV - light_pos;
	delta.x *= aspect_ratio;
	float dist = length(delta);

	float flicker = sin(TIME * 19.0) * 0.5 + sin(TIME * 6.7) * 0.5
		+ sin(TIME * 47.0) * 0.18;
	float radius = max(0.05, light_radius + flicker * flicker_strength * 0.07);
	radius *= 1.0 - dip_strength * 0.55;
	float cone = smoothstep(radius, radius * 1.9, dist);

	float edge = length((UV - vec2(0.5)) * vec2(1.15, 1.0));
	float vignette = smoothstep(0.36, 0.92, edge) * 0.58;

	float pulse = pulse_strength * (0.5 + 0.5 * sin(TIME * 2.6))
		* smoothstep(0.30, 0.95, edge) * 0.38;

	float grain = (hash(UV * 520.0 + fract(TIME * 11.0)) - 0.5) * grain_strength;
	float alpha = clamp(max(cone * darkness, vignette) + grain
		+ dip_strength * 0.30, 0.0, 0.96);

	// cold blue-black darkness; pulse bleeds dark red in from the edges
	vec3 col = mix(vec3(0.008, 0.012, 0.028), vec3(0.10, 0.008, 0.012),
		clamp(pulse * 2.2, 0.0, 1.0));
	COLOR = vec4(col, clamp(alpha + pulse, 0.0, 0.96));
}
