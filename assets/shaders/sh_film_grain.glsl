shader_type canvas_item;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform float grain_intensity : hint_range(0.0, 1.0) = 0.18;
uniform float grain_size : hint_range(0.01, 1.0) = 0.10;
uniform float channel_noise : hint_range(0.0, 0.5) = 0.03;

void fragment() {
    // Generate random noise per channel
    vec2 seed = gl_FragCoord.xy * 0.01 + vec2(12.9898, 78.233);
    float noise = fract(sin(dot(seed, vec2(12.9898, 78.233))) * 43758.5453);

    // Fractal noise for more natural grain
    float noise2 = fract(sin(dot(seed * 2.0, vec2(12.9898, 78.233))) * 43758.5453);
    noise += 0.5 * fract(sin(dot(seed * 3.0, vec2(12.9898, 78.233))) * 43758.5453);
    noise = (noise + noise2) / 2.0;

    // Apply intensity and size
    float grain = noise * grain_intensity;

    // Slight channel separation for analog look
    float r_grain = grain + channel_noise * fract(sin(seed.x * 7.0) * 43758.5453);
    float g_grain = grain;
    float b_grain = grain - channel_noise * fract(sin(seed.y * 7.0) * 43758.5453);

    // Output with grain overlay
    vec4 base = CANVAS_COLOR;
    CANVAS_COLOR = vec4(base.r + r_grain, base.g + g_grain, base.b + b_grain, base.a);
}