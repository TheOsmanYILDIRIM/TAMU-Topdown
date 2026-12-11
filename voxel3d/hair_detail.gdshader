shader_type spatial;
render_mode cull_back, specular_disabled;

// Shared linear grayscale data; no source_color flag for the detail map.
uniform sampler2D detail_map : filter_linear_mipmap, repeat_enable;
uniform vec4 hair_color : source_color = vec4(0.4, 0.298, 0.212, 1.0);
uniform float detail_strength : hint_range(0.0, 1.0) = 0.7;

void fragment() {
	float gray = texture(detail_map, UV).r * 255.0;
	float factor = 1.0 + detail_strength * (gray - 128.4384765625) / 128.0;
	ALBEDO = clamp(hair_color.rgb * factor, vec3(0.0), vec3(1.0));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
