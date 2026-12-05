shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
varying vec3 world_pos;
varying vec3 world_normal;
float hash21(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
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
	float variation=0.86+0.24*broad+0.095*(grain-0.5);
	float top=clamp(world_normal.y,0.0,1.0);
	ALBEDO=COLOR.rgb*variation*mix(0.78,1.0,top);
	ROUGHNESS=1.0;
}
