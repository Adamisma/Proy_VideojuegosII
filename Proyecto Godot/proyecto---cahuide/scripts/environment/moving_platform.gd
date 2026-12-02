class_name MovingPlatform
extends AnimatableBody2D

## ====================================================================
## Proyecto Cahuide - Plataforma Móvil de Piedra Inca
## ====================================================================
## Desplazamiento suave sinusoidal determinista (compatible con LAN sin
## consumo extra de ancho de banda).

@export var move_offset: Vector2 = Vector2(180.0, 0.0)
@export var travel_time: float = 2.6
@export var pause_time: float = 0.5
@export var phase_offset: float = 0.0

var _start_pos: Vector2
var _elapsed: float = 0.0


func _ready() -> void:
	_start_pos = global_position
	_elapsed = phase_offset
	sync_to_physics = true


func _physics_process(delta: float) -> void:
	_elapsed += delta
	var half_cycle := maxf(travel_time + pause_time, 0.1)
	var cycle := half_cycle * 2.0
	var t := fposmod(_elapsed, cycle)

	var factor: float = 0.0
	if t < travel_time:
		factor = _smoothstep01(t / maxf(travel_time, 0.01))
	elif t < half_cycle:
		factor = 1.0
	elif t < half_cycle + travel_time:
		factor = 1.0 - _smoothstep01((t - half_cycle) / maxf(travel_time, 0.01))
	else:
		factor = 0.0

	global_position = _start_pos + move_offset * factor


func _smoothstep01(x: float) -> float:
	var c := clampf(x, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)
