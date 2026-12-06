shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;
uniform sampler2D tree_image : source_color, filter_linear_mipmap, repeat_disable;
void fragment() {
	vec4 tex = texture(tree_image, UV);
	ALBEDO = tex.rgb;
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
}
