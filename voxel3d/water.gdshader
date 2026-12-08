shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
varying vec2 world_xz;
void vertex() {
	world_xz=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz;
}
void fragment() {
	float depth=clamp(COLOR.r,0.0,1.0);
	float bank=clamp(COLOR.g,0.0,1.0);
	vec2 p=world_xz;
	float a=sin(p.x*3.8+p.y*2.1-TIME*0.7);
	float b=sin(p.x*1.7-p.y*4.2+TIME*0.44);
	float ripple=0.5+0.25*(a+b);
	vec3 shallow=vec3(0.17,0.38,0.35);
	vec3 deep=vec3(0.045,0.19,0.21);
	vec3 water=mix(shallow,deep,depth);
	float glint=smoothstep(0.76,0.98,ripple)*0.055;
	float foam=bank*smoothstep(0.63,0.96,0.5+0.5*sin(p.y*7.0+p.x*2.7-TIME*1.15));
	ALBEDO=mix(water+glint,vec3(0.55,0.70,0.61),foam*0.27);
	if(COLOR.b>0.5) {
		vec3 lava=mix(vec3(0.52,0.075,0.015),vec3(1.0,0.39,0.055),ripple);
		ALBEDO=lava;
		EMISSION=lava*0.6;
	}
	ROUGHNESS=0.9;
}
