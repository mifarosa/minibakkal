// Light shared by models and ground. Flat facets need a soft ramp: every facet has a single
// normal, so the shading already steps from face to face.
void light() {
	float nl = dot(NORMAL, LIGHT);
	float ramp = smoothstep(-0.15, 1.0, nl);
	DIFFUSE_LIGHT += ramp * ATTENUATION * LIGHT_COLOR / PI;
}
