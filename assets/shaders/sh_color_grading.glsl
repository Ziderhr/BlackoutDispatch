shader_type canvas_item;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec3 color_shift : source_color = vec3(0.0, 0.025, 0.04);
uniform float contrast : hint_range(0.5, 2.0) = 1.25;
uniform float saturation : hint_range(0.0, 2.0) = 1.15;
uniform float vignette : hint_range(0.0, 1.0) = 0.35;

vec3 apply_lut(vec3 color) {
    // Simple color grading matrix for cold/amber horror look
    // Boost reds and ambers, lift shadows slightly
    mat3 lut = mat3(
        1.2, 0.0, 0.0,
        0.1, 1.1, 0.0,
        0.0, 0.2, 0.9
    );
    color = lut * color;

    // Apply color shift
    color = color + color_shift;

    // Increase contrast
    color = mix(vec3(0.0), color, contrast);

    // Adjust saturation
    float gray = dot(color, vec3(0.33, 0.33, 0.33));
    color = mix(gray, color, saturation);

    return color;
}

void fragment() {
    vec4 color = CANVAS_COLOR;

    // Apply color grading
    color.rgb = apply_lut(color.rgb);

    // Apply vignette (radial darkening toward edges)
    vec2 uv = gl_FragCoord.xy / CANVAS_SIZE;
    float center = length(uv - 0.5) * 2.0;
    float vign = 1.0 - smoothstep(0.6, 1.0, center) * vignette;
    color.rgb *= vign;

    CANVAS_COLOR = color;
}