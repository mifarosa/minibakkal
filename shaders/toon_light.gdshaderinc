// Cel lighting shared by models and ground: four flat bands (shadow, side, front, top).
void light() {
	float nl = dot(NORMAL, LIGHT);
	float band = smoothstep(-0.02, 0.03, nl) * 0.5 + smoothstep(0.33, 0.38, nl) * 0.3 + smoothstep(0.68, 0.73, nl) * 0.2;
	DIFFUSE_LIGHT += band * ATTENUATION * LIGHT_COLOR / PI;
}
