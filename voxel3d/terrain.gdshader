shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D grass_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grass_detail_strength : hint_range(0.0,1.0)=0.0;
uniform float grass_tile_metres : hint_range(0.5,8.0)=2.0;
varying vec3 world_pos;
varying vec3 world_normal;
float hash21(vec2 p) {
	vec3 q=fract(vec3(p.xyx)*0.1031);
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float soft_noise(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1.0,0.0)),f.x),mix(hash21(i+vec2(0.0,1.0)),hash21(i+1.0),f.x),f.y);
}
void vertex() {
	world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	world_normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment() {
	float broad=soft_noise(world_pos.xz*0.64);
	float grain=soft_noise(world_pos.xz*5.2+world_pos.y*1.9);
	float variation=0.87+0.16*broad+0.045*(grain-0.5);
	float top=clamp(world_normal.y,0.0,1.0);
	// Voxel palette is authored in sRGB; diffuse output uses the renderer color space.
	vec3 authored=clamp(COLOR.rgb,vec3(0.0),vec3(1.0));
	vec3 matte=OUTPUT_IS_SRGB ? authored : pow(authored,vec3(2.2));
	// Detail data is neutral at 128/255; only grass material and upward faces.
	float detail_factor=1.0;
	if (grass_detail_strength > 0.0 && top > 0.99) {
		float detail=texture(grass_detail,world_pos.xz/grass_tile_metres).r;
		detail_factor=1.0+grass_detail_strength*2.0*(detail-128.0/255.0);
	}
	ALBEDO=matte*variation*mix(0.88,1.0,top)*detail_factor;
	ROUGHNESS=1.0;
}
