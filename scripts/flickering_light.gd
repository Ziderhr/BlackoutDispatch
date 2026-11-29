extends Light3D
## Flickering emergency light.
## Produces a subtle, unpredictable flicker (smooth multi-sine noise plus the
## occasional brief dropout) without being aggressive or nauseating.

@export var base_energy: float = 1.3
@export var flicker_amount: float = 0.35  ## 0.0 = steady, 1.0 = maximum variation
@export var flicker_speed: float = 7.0
@export var dropout_duration: float = 0.12
@export var dropout_min_interval: float = 3.0
@export var dropout_max_interval: float = 9.0

var _rng := RandomNumberGenerator.new()
var _time: float = 0.0
var _dropout_timer: float = 0.0
var _next_dropout_at: float = 0.0
var _event_flicker_remaining := 0.0

func _ready() -> void:
	_rng.randomize()
	light_energy = base_energy
	_next_dropout_at = _rng.randf_range(dropout_min_interval, dropout_max_interval)

func _process(delta: float) -> void:
	_time += delta
	_event_flicker_remaining = maxf(0.0, _event_flicker_remaining - delta)

	# Smooth, layered noise so the flicker feels organic instead of a strobe.
	var n := sin(_time * flicker_speed) * 0.55 \
		+ sin(_time * flicker_speed * 2.31 + 1.7) * 0.30 \
		+ sin(_time * flicker_speed * 0.53 + 4.2) * 0.15
	var factor := 1.0 - flicker_amount * (n * 0.5 + 0.5)
	if _event_flicker_remaining > 0.0:
		factor *= _rng.randf_range(0.08, 0.38)

	# Occasional short dropout for unpredictability.
	if _dropout_timer > 0.0:
		_dropout_timer -= delta
		factor *= 0.12
	elif _time >= _next_dropout_at:
		_dropout_timer = dropout_duration
		_next_dropout_at = _time + _rng.randf_range(dropout_min_interval, dropout_max_interval)
		factor *= 0.12

	light_energy = base_energy * clampf(factor, 0.05, 1.0)

func trigger_event_flicker(duration: float = 1.4) -> void:
	_event_flicker_remaining = maxf(_event_flicker_remaining, duration)

func cancel_event_flicker() -> void:
	_event_flicker_remaining = 0.0
