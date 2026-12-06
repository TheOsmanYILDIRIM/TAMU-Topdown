shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;
uniform sampler2D tree_image : source_color, filter_linear_mipmap, repeat_disable;
uniform float light_factor : hint_range(0.2, 1.2) = 1.0;
void fragment() {
	vec4 tex = texture(tree_image, UV);
	ALBEDO = tex.rgb * light_factor;
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
}
