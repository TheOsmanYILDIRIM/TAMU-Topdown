shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;
void fragment(){
 vec3 c=clamp(COLOR.rgb,vec3(0.0),vec3(1.0));
 ALBEDO=OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
 ROUGHNESS=1.0;
}
