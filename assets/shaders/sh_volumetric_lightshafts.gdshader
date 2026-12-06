shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform float shaft_intensity : hint_range(0.0, 5.0) = 1.5;
uniform float shaft_absorption : hint_range(0.0, 1.0) = 0.3;
uniform vec3 shaft_color : source_color = vec3(1.0, 0.4, 0.1);
uniform float light_height : hint_range(0.5, 10.0) = 3.0;

vec3 sampling(vec3 ro, vec3 rd, float min_d, float max_d) {
    float t = 0.0;
    float accum = 0.0;
    for (int i = 0; i < 64; i++) {
        float h = min_d + (max_d - min_d) * float(i) / 64.0;
        vec3 p = ro + rd * h;
        float d = length(p - ro);
        float scene_d = length(p);
        float alpha = smoothstep(0.05, 0.2, scene_d) * shaft_absorption;
        accum = accum + (1.0 - accum) * alpha;
        t += d;
        if (accum > 0.95) break;
    }
    return vec3(1.0, 1.0, 1.0) * accum;
}

void fragment() {
    // Calculate view direction from fragment to camera
    vec3 view_dir = normalize(VIEW_POS - FRAGCoord);

    // Get light position (approximate from light properties)
    vec3 light_pos = vec3(0.0, light_height, 0.0);
    vec3 light_dir = normalize(light_pos - FRAGCoord);

    // Sample along light direction for shafts
    vec3 color = sampling(FRAGCoord, light_dir, 0.1, 50.0);

    // Apply intensity and color
    color = color * shaft_intensity * shaft_color;

    // Accumulate with existing emission
    ALBEDO = ALBEDO + color * 0.1;
}