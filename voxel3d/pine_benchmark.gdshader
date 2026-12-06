shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D detail_map : filter_linear_mipmap, repeat_enable;
uniform vec4 base_color : source_color = vec4(0.27, 0.38, 0.23, 1.0);
uniform float reference_gray = 0.56862745;
uniform float uv_scale = 1.0;
void fragment() {
	float detail = texture(detail_map, UV * uv_scale).r;
	float shade = COLOR.r / reference_gray;
	ALBEDO = clamp(base_color.rgb * shade * (1.0 + 2.0 * (detail - 128.0/255.0)), vec3(0.0), vec3(1.0));
	ROUGHNESS = 1.0;
}
