shader_type spatial;
render_mode specular_disabled, cull_back;

// Cel shading driven by vertex colors (baked models) multiplied by an optional tint.
uniform vec4 tint : source_color = vec4(1.0);
uniform float flash = 0.0;

void fragment() {
	ALBEDO = COLOR.rgb * tint.rgb;
	EMISSION = vec3(flash);
}

#include "res://shaders/toon_light.gdshaderinc"
