shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
void fragment() {
    float radius = length((UV - vec2(0.5)) * 2.0);
    ALBEDO = vec3(0.075, 0.085, 0.035);
    ALPHA = (1.0 - smoothstep(0.05, 1.0, radius)) * 0.16;
}
