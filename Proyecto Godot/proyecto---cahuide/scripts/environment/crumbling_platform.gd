class_name CrumblingPlatform
extends StaticBody2D

## ====================================================================
## Proyecto Cahuide - Plataforma Quebradiza / Inestable
## ====================================================================
## Al ser pisada por el jugador tiembla brevemente, colapsa durante unos
## segundos y se regenera automáticamente para no bloquear el recorrido.

@export var shake_duration: float = 0.65
@export var respawn_delay: float = 2.8

@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var visual_root: Node2D = $VisualRoot
@onready var step_detector: Area2D = $StepDetector

var _is_triggered: bool = false
var _visual_origin: Vector2 = Vector2.ZERO


func _ready() -> void:
	if visual_root:
		_visual_origin = visual_root.position
	if step_detector:
		step_detector.body_entered.connect(_on_step_body_entered)


func _on_step_body_entered(body: Node2D) -> void:
	if _is_triggered or not body.is_in_group("player"):
		return
	_trigger_crumble()


func _trigger_crumble() -> void:
	_is_triggered = true
	if AudioManager:
		AudioManager.play_sfx_named(&"land", 0.12, -2.0)

	# Fase de temblor y advertencia visual
	var elapsed := 0.0
	while elapsed < shake_duration and is_inside_tree():
		if visual_root:
			visual_root.position = _visual_origin + Vector2(randf_range(-3.0, 3.0), randf_range(-1.5, 1.5))
			visual_root.modulate = Color(1.25, 0.85, 0.65, 1.0)
		await get_tree().create_timer(0.04).timeout
		elapsed += 0.04

	if not is_inside_tree():
		return

	# Colapso
	if AudioManager:
		AudioManager.play_sfx_named(&"projectile_impact", 0.1, -2.0)
	if collision_shape:
		collision_shape.set_deferred("disabled", true)
	if visual_root:
		visual_root.position = _visual_origin
		var tween := create_tween()
		tween.tween_property(visual_root, "modulate:a", 0.0, 0.18)
		tween.parallel().tween_property(visual_root, "position:y", _visual_origin.y + 18.0, 0.18)

	await get_tree().create_timer(respawn_delay).timeout
	if not is_inside_tree():
		return

	# Regeneración suave
	if collision_shape:
		collision_shape.set_deferred("disabled", false)
	if visual_root:
		visual_root.position = _visual_origin
		visual_root.modulate = Color(1.0, 1.0, 1.0, 0.0)
		var restore := create_tween()
		restore.tween_property(visual_root, "modulate:a", 1.0, 0.28)
	_is_triggered = false
