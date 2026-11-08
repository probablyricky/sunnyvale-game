shader_type spatial;
render_mode specular_disabled;

uniform vec4 tint : source_color = vec4(1.0);
uniform bool use_vertex_paint = false;
varying vec3 vertex_paint;

void vertex() {
	vertex_paint = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	ALBEDO = tint.rgb * (use_vertex_paint ? vertex_paint : vec3(1.0));
	ROUGHNESS = 1.0;
}

void light() {
	float illumination = max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION;
	vec3 band = vec3(0.30, 0.39, 0.54);
	if (illumination > 0.18) {
		band = vec3(0.64, 0.72, 0.80);
	}
	if (illumination > 0.58) {
		band = vec3(1.0, 0.96, 0.86);
	}
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * band / PI;
}
