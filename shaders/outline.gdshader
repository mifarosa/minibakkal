shader_type spatial;
render_mode cull_front, unshaded, shadows_disabled;

// Inverted-hull outline. Baked meshes store a per-vertex outline offset in CUSTOM0
// (computed per primitive so boxes, balls and cylinders all get an even line width).
// The line takes a dark tone of the part it surrounds, which keeps low-poly shapes soft.
uniform vec4 outline_color : source_color = vec4(0.17, 0.11, 0.09, 1.0);
uniform float own_tone = 0.3;
uniform float width_scale = 0.6;

void vertex() {
	// Parts without an outline collapse to a point, so their back faces never show through.
	VERTEX = dot(CUSTOM0.xyz, CUSTOM0.xyz) > 1e-8 ? VERTEX + CUSTOM0.xyz * width_scale : vec3(0.0);
}

void fragment() {
	ALBEDO = mix(outline_color.rgb, COLOR.rgb * 0.3, own_tone);
}
