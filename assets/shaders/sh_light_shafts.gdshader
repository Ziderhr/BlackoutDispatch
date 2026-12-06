shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform float shaft_intensity : hint_range(0.0, 5.0) = 1.0;
uniform float shaft_absorption : hint_range(0.0, 1.0) = 0.2;
uniform vec3 shaft_color : source_color = vec3(1.0, 0.4, 0.1);
uniform float light_height : hint_range(0.5, 10.0) = 3.0;

vec3 sample_shaft(vec3 ro, vec3 rd, float min_d, float max_d) {
    float t = 0.0;
    float accum = 0.0;
    for (int i = 0; i < 48; i++) {
        float h = min_d + (max_d - min_d) * float(i) / 48.0;
        vec3 p = ro + rd * h;
        float scene_d = length(p - ro);
        float alpha = smoothstep(0.03, 0.15, scene_d) * shaft_absorption;
        accum = accum + (1.0 - accum) * alpha;
        t += scene_d;
        if (accum > 0.9) break;
    }
    return vec3(1.0, 1.0, 1.0) * accum * shaft_color;
}

void fragment() {
    // Get camera position for shaft direction
    vec3 cam_pos = VIEW_POS;

    // Get fragment world position
    vec3 frag_pos = FRAGCoord;

    // Get light direction (approximate - from above/center of scene)
    vec3 light_pos = vec3(0.0, light_height, 0.0);
    vec3 light_dir = normalize(light_pos - frag_pos);

    // Sample for light shafts
    vec3 shaft_color = sample_shaft(frag_pos, light_dir, 0.5, 40.0);

    // Apply intensity
    shaft_color = shaft_color * shaft_intensity;

    // Add to albedo with low opacity
    ALBEDO = ALBEDO + shaft_color * 0.08;
}