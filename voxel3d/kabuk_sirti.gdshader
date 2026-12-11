shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
uniform sampler2D pose_atlas : filter_nearest, repeat_disable;
uniform sampler2D skin_atlas : source_color, filter_nearest_mipmap, repeat_disable;
uniform int atlas_width = 1024;
uniform int frame_rows = 3;
uniform vec2 frames = vec2(0.0);
uniform float frame_mix = 0.0;
uniform vec2 previous_frames = vec2(0.0);
uniform float previous_mix = 0.0;
uniform float transition = 1.0;
uniform int broken_mask = 0;
varying float plate_visible;
vec3 sample_pose(int index, int frame) {
 return texelFetch(pose_atlas, ivec2(index % atlas_width, frame * frame_rows + index / atlas_width), 0).xyz;
}
vec3 blend_pose(int index) {
 vec3 a = mix(sample_pose(index,int(frames.x)),sample_pose(index,int(frames.y)),frame_mix);
 if (transition >= 0.9999) { return a; }
 vec3 b = mix(sample_pose(index,int(previous_frames.x)),sample_pose(index,int(previous_frames.y)),previous_mix);
 return mix(b,a,transition);
}
void vertex() {
 VERTEX = blend_pose(int(UV2.x + 0.5));
 NORMAL = normalize(blend_pose(int(UV2.y + 0.5)));
 int plate = int(COLOR.a * 255.0 + 0.5);
 plate_visible = 1.0;
 if (plate > 0) { if ((broken_mask & (1 << (plate - 1))) != 0) { plate_visible = 0.0; } }
}
void fragment() {
 if (plate_visible < 0.5) { discard; }
 ALBEDO = texture(skin_atlas, UV).rgb * COLOR.rgb;
 ROUGHNESS = 1.0;
}
