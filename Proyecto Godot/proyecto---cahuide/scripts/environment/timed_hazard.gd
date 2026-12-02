class_name TimedHazard
extends Node2D

## ====================================================================
## Proyecto Cahuide - Trampa de Pinchos Rítmicos / Retráctiles
## ====================================================================
## Alterna entre seguro -> advertencia -> activo de forma determinista.

@export var safe_duration: float = 1.6
@export var warn_duration: float = 0.45
@export var active_duration: float = 1.3
@export var phase_offset: float = 0.0

@onready var hazard: Hazard = $Hazard
@onready var hazard_collision: CollisionShape2D = $Hazard/CollisionShape2D
@onready var spikes_visual: Sprite2D = $Hazard/Sprite2D

var _elapsed: float = 0.0
var _state: int = -1 # 0=safe, 1=warn, 2=active


func _ready() -> void:
	_elapsed = phase_offset
	_apply_state(0)


func _physics_process(delta: float) -> void:
	_elapsed += delta
	var cycle := maxf(safe_duration + warn_duration + active_duration, 0.2)
	var t := fposmod(_elapsed, cycle)

	var next_state := 0
	if t < safe_duration:
		next_state = 0
	elif t < safe_duration + warn_duration:
		next_state = 1
	else:
		next_state = 2

	if next_state != _state:
		_apply_state(next_state)


func _apply_state(new_state: int) -> void:
	_state = new_state
	if hazard == null:
		return

	match _state:
		0: # Oculto / Seguro
			hazard.monitoring = false
			if hazard_collision:
				hazard_collision.set_deferred("disabled", true)
			if spikes_visual:
				spikes_visual.position.y = 14.0
				spikes_visual.modulate = Color(0.55, 0.55, 0.55, 0.35)
		1: # Advertencia (asoma puntas con destello)
			hazard.monitoring = false
			if hazard_collision:
				hazard_collision.set_deferred("disabled", true)
			if spikes_visual:
				spikes_visual.position.y = 6.0
				spikes_visual.modulate = Color(1.4, 0.9, 0.4, 0.85)
		2: # Activo / Letal
			hazard.monitoring = true
			if hazard_collision:
				hazard_collision.set_deferred("disabled", false)
			if spikes_visual:
				spikes_visual.position.y = 0.0
				spikes_visual.modulate = Color(1.0, 1.0, 1.0, 1.0)
