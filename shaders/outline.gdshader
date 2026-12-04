shader_type spatial;
render_mode cull_front, unshaded, shadows_disabled;

// Inverted-hull outline. Baked meshes store a per-vertex outline offset in CUSTOM0
// (computed per primitive so boxes, spheres and cylinders all get an even line width).
uniform vec4 outline_color : source_color = vec4(0.17, 0.11, 0.09, 1.0);
uniform float width_scale = 1.0;

void vertex() {
	VERTEX += CUSTOM0.xyz * width_scale;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
