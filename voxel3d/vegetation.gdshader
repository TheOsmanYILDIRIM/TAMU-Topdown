shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
varying flat float family;
varying flat float palette;
varying vec2 atlas_uv;
void vertex() {
    float id = floor(INSTANCE_CUSTOM.r * 255.0 + 0.5);
    family = floor(id / 5.0);
    palette = floor(INSTANCE_CUSTOM.g * 255.0 + 0.5);
    vec2 cell = vec2(mod(id, 5.0), family);
    atlas_uv = (cell * 128.0 + vec2(8.5) + UV * 111.0) / vec2(640.0, 384.0);
    float bend = INSTANCE_CUSTOM.a;
    if (bend > 0.0) {
        float h = VERTEX.y;
        float a = INSTANCE_CUSTOM.b * 6.2831853;
        vec2 direction = vec2(cos(a), sin(a));
        float lateral = family < 0.5 ? 0.72 : (family < 1.5 ? 1.38 : 0.65);
        float squash = family < 0.5 ? 0.64 : (family < 1.5 ? 0.24 : 0.36);
        VERTEX.xz += direction * lateral * bend * h * h;
        VERTEX.y *= 1.0 - squash * bend * h;
    }
}
void fragment() {
    vec4 data = texture(atlas, atlas_uv);
    float d = data.r;
    // The accepted five coherent meadow palettes (02–06); no per-blade noise.
    vec3 short_base = vec3(122.0, 135.0, 64.0);
    vec3 tall_base = vec3(105.0, 125.0, 56.0);
    vec3 dry_base = vec3(169.0, 153.0, 81.0);
    if (palette > 0.5 && palette < 1.5) { short_base=vec3(127,141,70); tall_base=vec3(101,125,61); dry_base=vec3(177,157,79); }
    else if (palette > 1.5 && palette < 2.5) { short_base=vec3(126,139,68); tall_base=vec3(126,145,69); dry_base=vec3(185,165,86); }
    else if (palette > 2.5 && palette < 3.5) { short_base=vec3(125,139,67); tall_base=vec3(111,130,58); dry_base=vec3(196,166,77); }
    else if (palette > 3.5) { short_base=vec3(118,132,63); tall_base=vec3(120,142,64); dry_base=vec3(179,157,79); }
    vec3 leaf = family < 0.5 ? short_base : tall_base;
    vec3 stem = family < 1.5 ? dry_base : vec3(113,89,51);
    // Preserve full independent grayscale material contrast, not flat tints.
    float detail = mix(0.60, 1.42, d);
    vec3 c = mix(stem, leaf, data.g / max(0.001, data.g + data.b)) * detail * 0.96 / 255.0;
    ALBEDO = OUTPUT_IS_SRGB ? clamp(c, vec3(0.0), vec3(1.0)) : pow(clamp(c, vec3(0.0), vec3(1.0)), vec3(2.2));
    // Broad foliage lighting: soften camera-facing card orientation without losing texture detail.
    NORMAL = normalize(mix(NORMAL, normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz), 0.30));
    ROUGHNESS = 1.0;
    ALPHA = data.a;
    ALPHA_SCISSOR_THRESHOLD = 0.45;
}
