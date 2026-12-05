shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D bark_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_strength : hint_range(0.0,1.0)=1.0;
uniform float bark_uv_scale : hint_range(0.25,2.0)=1.0;
void fragment() {
 vec3 c=clamp(COLOR.rgb,vec3(0.0),vec3(1.0));
 vec3 matte=OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
 vec2 uv=UV*bark_uv_scale;
 float d=texture(bark_detail,uv).r;
 // Preserve continuity at the cylindrical UV wrap even with fractional tiling.
 if (abs(bark_uv_scale-1.0)>0.001) {
  float seam=texture(bark_detail,uv-vec2(bark_uv_scale,0.0)).r;
  d=mix(d,seam,smoothstep(0.85,1.0,UV.x));
 }
 ALBEDO=matte*(1.0+detail_strength*2.0*(d-128.0/255.0));
 ROUGHNESS=1.0;
}
