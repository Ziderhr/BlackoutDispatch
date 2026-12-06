extends Spatial3D
class_name RelayVisuals

@export var use_pulsating_emission := true
@export var pulsation_speed := 3.0
@export var pulsation_amplitude := 2.0

@onready var _pulsate_shader := ShaderMaterial.new()

func _ready() -> void:
    material_override = _pulsate_shader

    if use_pulsating_emission:
        _pulsate_shader.shader_type = "spatial"
        _pulsate_shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform float pulsation_speed : hint_range(0.1, 10.0) = """ + str(pulsation_speed) + """;
uniform float pulsation_amplitude : hint_range(0.0, 5.0) = """ + str(pulsation_amplitude) + """;
uniform vec3 base_emission_color : source_color = vec3(1.0, 0.02, 0.0);
uniform float base_emission_energy : hint_range(0.0, 20.0) = 6.0;

uniform float pulse_offset : hint_range(0.0, 6.28) = 0.0;

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
    float t = TIME * pulsation_speed;
    float pulse = sin(t + pulse_offset) * 0.5 + 0.5;
    float energy = base_emission_energy * (0.7 + 0.3 * pulse * pulsation_amplitude);

    vec3 emission = base_emission_color * energy;

    EMISSION = emission;
    EMISSION_ENERGY_MULTIPLIER = pulse;
}
"""