class_name IceOrbProjectile
extends Area2D

## ====================================================================
## Proyecto Cahuide - Orbe Glacial del Guardián (Remolino Circular)
## ====================================================================
## Proyectil mágico lanzado desde el bastón que avanza trazando un
## remolino circular con partículas de hielo azulado.

const HIT_SPARKS_SCENE: PackedScene = preload("res://scenes/vfx/fx_hit_sparks.tscn")

@export var forward_speed: float = 400.0
@export var swirl_radius_x: float = 14.0
@export var swirl_radius_y: float = 24.0
@export var swirl_speed: float = 15.0
@export var damage: int = 24
@export var knockback_force: float = 260.0
@export var lifetime: float = 2.6
@export var is_enemy_projectile: bool = false

var dir_x: float = 1.0
var _base_pos: Vector2 = Vector2.ZERO
var _swirl_angle: float = 0.0
var _has_impacted: bool = false
var _time_alive: float = 0.0
var is_pooled: bool = false

@onready var ice_trail: CPUParticles2D = get_node_or_null("IceSwirlTrail")
@onready var orb_sprite: Sprite2D = get_node_or_null("Sprite2D")


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)


func activate(pos: Vector2) -> void:
	global_position = pos
	_base_pos = pos
	_swirl_angle = 0.0
	_has_impacted = false
	_time_alive = 0.0
	show()
	set_deferred("monitoring", true)
	set_deferred("monitorable", true)
	set_physics_process(true)
	if ice_trail:
		ice_trail.emitting = true
		ice_trail.restart()


func recycle() -> void:
	_has_impacted = false
	_time_alive = 0.0
	if ice_trail:
		ice_trail.emitting = false
	hide()
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	set_physics_process(false)


func launch(direction_x: float) -> void:
	dir_x = 1.0 if direction_x >= 0.0 else -1.0
	_base_pos = global_position
	_swirl_angle = 0.0
	if ice_trail:
		ice_trail.emitting = true


func _physics_process(delta: float) -> void:
	if _has_impacted:
		return

	_base_pos.x += dir_x * forward_speed * delta
	_swirl_angle += swirl_speed * delta

	var offset := Vector2(
		cos(_swirl_angle) * swirl_radius_x * dir_x,
		sin(_swirl_angle) * swirl_radius_y
	)
	global_position = _base_pos + offset

	if orb_sprite:
		orb_sprite.rotation += 8.0 * delta * dir_x

	_time_alive += delta
	if _time_alive >= lifetime:
		if is_pooled:
			recycle()
		else:
			queue_free()


func _on_body_entered(body: Node2D) -> void:
	if _has_impacted:
		return

	if body is TileMap or body is TileMapLayer or body is StaticBody2D:
		_impact_and_destroy()
		return

	if body.has_method("take_direct_damage"):
		var is_player := body.is_in_group("player")
		if is_enemy_projectile == is_player:
			_has_impacted = true
			body.take_direct_damage(damage, Vector2(dir_x, -0.15).normalized() * knockback_force)
			_impact_and_destroy()


func _on_area_entered(area: Area2D) -> void:
	if _has_impacted:
		return

	if area is HurtboxComponent:
		var hurtbox := area as HurtboxComponent
		_has_impacted = true
		var atk := AttackData.new()
		atk.damage = damage
		atk.knockback_force = knockback_force
		hurtbox.receive_hit(atk, Vector2(dir_x, 0.0))
		_impact_and_destroy()
	elif area is Hurtbox:
		var hurtbox := area as Hurtbox
		if hurtbox.is_enemy_hurtbox != is_enemy_projectile:
			_has_impacted = true
			hurtbox.take_damage(damage, Vector2(dir_x, -0.15).normalized() * knockback_force)
			_impact_and_destroy()


func _impact_and_destroy() -> void:
	_has_impacted = true
	_spawn_ice_sparks()
	if is_pooled:
		recycle()
	else:
		queue_free()


func _spawn_ice_sparks() -> void:
	if HIT_SPARKS_SCENE:
		var sparks := HIT_SPARKS_SCENE.instantiate() as Node2D
		get_tree().current_scene.add_child(sparks)
		sparks.global_position = global_position
		sparks.modulate = Color(0.35, 0.85, 1.0, 1.0)
		if sparks.has_method("orient_to_direction"):
			sparks.orient_to_direction(Vector2(-dir_x, 0.0))
