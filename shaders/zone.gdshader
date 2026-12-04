shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Rounded-rectangle floor marker used for interaction areas and unlock pads.
// The plane's UV spans the marker; `size` is its world size so the border width stays even.
uniform vec4 line_color : source_color = vec4(1.0, 1.0, 1.0, 0.95);
uniform vec4 fill_color : source_color = vec4(1.0, 1.0, 1.0, 0.16);
uniform vec4 progress_color : source_color = vec4(0.37, 0.83, 0.33, 0.8);
// Soft dark rim around the line so white markers stay readable on light floors.
uniform vec4 rim_color : source_color = vec4(0.17, 0.11, 0.09, 0.22);
uniform vec2 size = vec2(2.0, 2.0);
uniform float radius = 0.35;
uniform float thickness = 0.1;
uniform float progress = 0.0;
uniform float dashes = 0.0;
uniform float glow = 0.0;
uniform float time_offset = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * size;
	vec2 q = abs(p) - (size * 0.5 - vec2(radius));
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
	float aa = max(fwidth(d), 0.001) * 1.25;
	float inside = 1.0 - smoothstep(-aa, 0.0, d);
	float line = inside * smoothstep(-thickness - aa, -thickness, d);
	if (dashes > 0.0) {
		float along = (p.x + p.y) / (size.x + size.y);
		line *= step(0.42, fract(along * dashes - TIME * 0.35 + time_offset));
	}
	// Progress fills diagonally from the corner nearest the camera (+X, +Z) so it rises on screen.
	float level = (UV.x + UV.y) * 0.5;
	float filled = inside * step(1.0 - progress, level) * step(0.001, progress);
	vec4 c = vec4(fill_color.rgb, fill_color.a * inside);
	c = mix(c, vec4(progress_color.rgb, progress_color.a * inside), filled);
	c.rgb = mix(c.rgb, vec3(1.0), glow * 0.35);
	c.a = min(1.0, c.a + glow * 0.2 * inside);
	float rim_w = thickness * 0.55;
	float rim = smoothstep(-thickness - rim_w - aa, -thickness - rim_w, d) * (1.0 - smoothstep(rim_w * 0.6, rim_w * 0.6 + aa, d));
	if (dashes > 0.0) {
		rim *= 0.6;
	}
	float ra = rim_color.a * rim;
	c = vec4(mix(c.rgb, rim_color.rgb, ra / max(0.001, ra + c.a * (1.0 - ra))), ra + c.a * (1.0 - ra));
	c = mix(c, line_color, line * line_color.a);
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
