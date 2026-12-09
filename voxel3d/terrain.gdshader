shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D grass_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ore_mask : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ice_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool terrain_v4=false;
uniform float grass_detail_strength : hint_range(0.0,1.0)=0.0;
uniform float grass_tile_metres : hint_range(0.5,8.0)=2.0;
varying vec3 world_pos;
varying vec3 world_normal;
// Native cubic mesher stores palette indices in the red vertex channel.
varying flat float terrain_id;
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
	terrain_id=floor(COLOR.r*255.0+0.5);
}
void fragment() {
	float broad=soft_noise(world_pos.xz*0.64);
	float grain=soft_noise(world_pos.xz*5.2+world_pos.y*1.9);
	float variation=0.87+0.16*broad+0.045*(grain-0.5);
	float top=clamp(world_normal.y,0.0,1.0);
	// Voxel palette is authored in sRGB; diffuse output uses the renderer color space.
	vec3 authored=vec3(105.0,115.0,68.0)/255.0;
	if (terrain_id==2.0) { authored=vec3(116.0,86.0,62.0)/255.0; }
	else if (terrain_id==3.0) { authored=vec3(115.0,117.0,109.0)/255.0; }
	else if (terrain_id==4.0) { authored=(terrain_v4 ? vec3(97.0,87.0,68.0) : vec3(136.0,121.0,87.0))/255.0; }
	else if (terrain_id==5.0) { authored=vec3(82.0,84.0,94.0)/255.0; }
	else if (terrain_id==6.0) { authored=vec3(77.0,98.0,65.0)/255.0; }
	else if (terrain_id==7.0) { authored=vec3(140.0,114.0,80.0)/255.0; }
	else if (terrain_id==8.0) { authored=vec3(151.0,144.0,84.0)/255.0; }
	else if (terrain_id==9.0) { authored=vec3(152.0,108.0,80.0)/255.0; }
	else if (terrain_id==10.0) { authored=vec3(181.0,163.0,123.0)/255.0; }
	else if (terrain_id==11.0) { authored=vec3(150.0,146.0,135.0)/255.0; }
	else if (terrain_id==12.0) { authored=vec3(145.0,139.0,131.0)/255.0; }
	else if (terrain_id==13.0) { authored=vec3(73.0,77.0,80.0)/255.0; }
	else if (terrain_id==14.0) { authored=vec3(165.0,161.0,139.0)/255.0; }
	else if (terrain_id==15.0) { authored=vec3(164.0,138.0,101.0)/255.0; }
	else if (terrain_id==16.0) { authored=vec3(98.0,110.0,77.0)/255.0; }
	else if (terrain_id==17.0) { authored=vec3(54.0,57.0,58.0)/255.0; }
	else if (terrain_id==18.0) { authored=vec3(135.0,101.0,78.0)/255.0; }
	else if (terrain_id==19.0) { authored=vec3(102.0,135.0,122.0)/255.0; }
	else if (terrain_id==20.0) { authored=vec3(118.0,159.0,166.0)/255.0; }
	else if (terrain_id==21.0) { authored=vec3(54.0,52.0,62.0)/255.0; }
	else if (terrain_id==22.0) { authored=vec3(216.0,222.0,219.0)/255.0; }
	else if (terrain_id==23.0) { authored=vec3(148.0,186.0,196.0)/255.0; }
	else if (terrain_id==24.0) { authored=vec3(116.0,119.0,115.0)/255.0; }
	else if (terrain_id==25.0) { authored=vec3(0.0,0.0,0.0)/255.0; }
	// Preserve the original V3 grass-only detail behavior. V4 samples a
	// single world-space detail texture per material (two only for ores).
	float detail_factor=1.0;
	bool grass_top=top>0.99 && (terrain_id==1.0 || terrain_id==6.0 || terrain_id==8.0);
	vec3 n=abs(world_normal);
	vec2 uv=world_pos.xz;
	if(n.x>0.9) uv=world_pos.zy;
	else if(n.z>0.9) uv=world_pos.xy;
	float detail=128.0/255.0;
	float strength=0.0;
	if (grass_detail_strength>0.0 && grass_top) {
		detail=texture(grass_detail,world_pos.xz/grass_tile_metres).r;
		strength=grass_detail_strength;
	} else if (terrain_v4) {
		if (terrain_id==1.0 || terrain_id==2.0 || terrain_id==6.0 || terrain_id==7.0 || terrain_id==8.0) {
			detail=texture(soil_detail,uv/1.2).r;
			strength=0.95;
		} else if (terrain_id==4.0 || terrain_id==9.0) {
			detail=texture(mud_detail,uv/1.2).r;
			strength=0.85;
		} else if (terrain_id==10.0) {
			detail=texture(sand_detail,uv/1.4).r;
			strength=0.95;
		} else if (terrain_id==11.0) {
			detail=texture(gravel_detail,uv/0.8).r;
			strength=1.0;
		} else if (terrain_id==16.0) {
			detail=texture(moss_detail,uv/1.0).r;
			strength=1.0;
		} else if (terrain_id==22.0 || terrain_id==24.0) {
			detail=texture(snow_detail,uv/1.4).r;
			strength=terrain_id==22.0 ? 0.80 : 0.55;
		} else if (terrain_id==23.0) {
			detail=texture(ice_detail,uv/1.2).r;
			strength=0.90;
		} else if (terrain_id==3.0 || terrain_id==5.0 || (terrain_id>=12.0 && terrain_id<=15.0) || (terrain_id>=17.0 && terrain_id<=21.0)) {
			detail=texture(rock_detail,uv/0.7).r;
			strength=0.65;
			if (terrain_id>=17.0 && terrain_id<=21.0) {
				float coverage=texture(ore_mask,uv/0.7).r;
				vec3 host=vec3(82.0,84.0,94.0)/255.0;
				// The existing ID palette is the mineral tint, not the host rock.
				authored=mix(host,authored,coverage);
			}
		}
	}
	detail_factor=1.0+strength*2.0*(detail-128.0/255.0);
	vec3 matte=OUTPUT_IS_SRGB ? authored : pow(authored,vec3(2.2));
	ALBEDO=matte*variation*mix(0.88,1.0,top)*detail_factor;
	if(terrain_id==25.0) ALBEDO=vec3(0.0);
	ROUGHNESS=1.0;
}
