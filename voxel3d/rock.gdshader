shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D rock_detail : filter_nearest_mipmap, repeat_enable;
uniform float detail_strength : hint_range(0.0,1.0)=1.0;
varying vec3 object_pos;
varying vec3 object_normal;
void vertex(){
 object_pos=VERTEX;
 object_normal=NORMAL;
}
float hash3(vec3 p){
 p=fract(p*0.1031);
 p+=dot(p,p.yzx+33.33);
 return fract((p.x+p.y)*p.z);
}
void fragment(){
 vec3 cell=floor(object_pos/0.065);
 float voxel_tone=1.0+0.13*(hash3(cell)-0.5);
 float patches=sin(cell.x*0.37+cell.z*0.27)+0.65*cos(cell.z*0.48-cell.x*0.23)+0.3*sin(cell.y*0.65);
 float top=step(0.70,object_normal.y);
 float moss=step(0.68, COLOR.a)*step(0.72,patches+top*0.32)*step(0.05,COLOR.a);
 vec3 base=mix(clamp(COLOR.rgb,vec3(0.0),vec3(1.0)),vec3(0.40,0.43,0.16),moss*0.87);
 vec3 matte=OUTPUT_IS_SRGB ? base : pow(base,vec3(2.2));
 float d=texture(rock_detail,UV).r;
 ALBEDO=matte*voxel_tone*(1.0+detail_strength*2.0*(d-128.0/255.0));
 ROUGHNESS=1.0;
}
