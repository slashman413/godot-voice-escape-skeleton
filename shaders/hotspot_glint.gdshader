shader_type canvas_item;

// Subtle organic dust-glint / flashlight reflection pulse for stealth diegetic hotspots.
// Completely invisible when reveal_alpha == 0.0 (outside flashlight cone).

uniform float reveal_alpha : hint_range(0.0, 1.0) = 0.0;
uniform float hover_boost : hint_range(0.0, 1.0) = 0.0;
uniform float phase_offset : hint_range(0.0, 6.283) = 0.0;
uniform vec4 tint_color : source_color = vec4(0.98, 0.90, 0.72, 1.0);

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered) * 2.0;

	// Soft pinpoint core + delicate radial halo (no hard edges or boxes)
	float core = exp(-dist * dist * 16.0);
	float halo = exp(-dist * dist * 3.8) * 0.42;

	// Subtle 4-point star glint when hovered
	float cross_glint = (exp(-abs(centered.x) * 26.0) * exp(-abs(centered.y) * 5.5)
		+ exp(-abs(centered.y) * 26.0) * exp(-abs(centered.x) * 5.5)) * 0.35 * hover_boost;

	float breathe = 0.72 + 0.28 * sin(TIME * 2.2 + phase_offset);
	float intensity = (core + halo + cross_glint) * breathe;

	float final_alpha = clamp(intensity * (reveal_alpha * 0.55 + hover_boost * 0.40), 0.0, 0.92);
	COLOR = vec4(tint_color.rgb, final_alpha * tint_color.a);
}
