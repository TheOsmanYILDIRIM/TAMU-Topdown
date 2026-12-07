shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D bark_detail : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 local_pos;
varying vec3 local_normal;
void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
}
void fragment() {
	vec3 n = abs(normalize(local_normal));
	vec2 uv = local_pos.xy * 2.0;
	if (n.x > 0.5) { uv = local_pos.zy * 2.0; }
	if (n.y > 0.5) { uv = local_pos.xz * 2.0; }
	float d = texture(bark_detail, uv).r;
	vec3 c = clamp(COLOR.rgb, vec3(0.0), vec3(1.0));
	vec3 matte = OUTPUT_IS_SRGB ? c : pow(c, vec3(2.2));
	ALBEDO = matte * (1.0 + 1.1 * (d - 128.0 / 255.0));
	ROUGHNESS = 1.0;
}
