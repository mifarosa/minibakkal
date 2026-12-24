shader_type spatial;
render_mode specular_disabled;

// World-space patterned ground with the same cel lighting as the models.
// pattern: 0 low-poly lawn or sand, 1 floor tiles, 2 asphalt, 3 pavers, 4 dirt, 5 low-poly water
uniform int pattern = 0;
uniform vec4 color_a : source_color = vec4(0.55, 0.8, 0.3, 1.0);
uniform vec4 color_b : source_color = vec4(0.5, 0.75, 0.27, 1.0);
uniform vec4 color_line : source_color = vec4(0.4, 0.4, 0.4, 1.0);
uniform float scale = 2.0;

varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Random value per triangle of an equilateral grid, so flat ground gets the same facets as the models.
float facet(vec2 p) {
	vec2 q = p + (p.x + p.y) * 0.36602540378;
	vec2 cell = floor(q);
	vec2 f = q - cell;
	return hash(cell * 2.0 + vec2(step(f.x, f.y), 0.0));
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz / scale;
	vec3 col = color_a.rgb;
	if (pattern == 0) {
		col = mix(color_a.rgb, color_b.rgb, facet(p));
		col *= 0.95 + 0.07 * noise(world_pos.xz * 0.22);
	} else if (pattern == 1) {
		vec2 cell = floor(p);
		float checker = mod(cell.x + cell.y, 2.0);
		col = mix(color_a.rgb, color_b.rgb, checker);
		vec2 f = fract(p);
		float grout = step(min(min(f.x, f.y), min(1.0 - f.x, 1.0 - f.y)), 0.025);
		col = mix(col, color_line.rgb, grout);
	} else if (pattern == 2) {
		col = color_a.rgb * (0.92 + 0.12 * hash(floor(world_pos.xz * 6.0)));
	} else if (pattern == 3) {
		vec2 q = p;
		q.x += 0.5 * mod(floor(q.y), 2.0);
		vec2 f = fract(q);
		float joint = step(min(min(f.x, f.y), min(1.0 - f.x, 1.0 - f.y)), 0.04);
		col = mix(color_a.rgb, color_b.rgb, hash(floor(q)) * 0.6);
		col = mix(col, color_line.rgb, joint);
	} else if (pattern == 5) {
		float wave = 0.5 + 0.5 * sin(TIME * 1.4 + facet(p) * 6.283);
		col = mix(color_a.rgb, color_b.rgb, wave);
		// Foam rolls against the beach on the north edge.
		float shore = world_pos.z - color_line.a * 20.0;
		float foam = step(shore, 0.45 + 0.3 * sin(TIME * 0.9 + world_pos.x * 0.5) + 0.25 * facet(p * 1.7));
		col = mix(col, color_line.rgb, foam);
	} else {
		float n = noise(world_pos.xz * 0.9);
		col = mix(color_a.rgb, color_b.rgb, smoothstep(0.35, 0.65, n));
	}
	ALBEDO = col;
}

#include "res://shaders/toon_light.gdshaderinc"
