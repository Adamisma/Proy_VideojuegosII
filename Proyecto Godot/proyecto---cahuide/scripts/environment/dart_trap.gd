class_name DartTrap
extends Node2D

## ====================================================================
## Proyecto Cahuide - Trampa Ancestral de Dardos en Muro
## ====================================================================
## Bloque de piedra tallada que emite un destello de advertencia y dispara
## un dardo horizontal periódicamente. Determinista y compatible con LAN.

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/projectiles/projectile.tscn")

@export var fire_direction: Vector2 = Vector2.LEFT
@export var fire_interval: float = 2.6
@export var warn_duration: float = 0.45
@export var phase_offset: float = 0.0
@export var dart_speed: float = 390.0
@export var dart_damage: int = 1

@onready var warning_glow: Polygon2D = get_node_or_null("WarningGlow")
@onready var muzzle: Marker2D = get_node_or_null("Muzzle")

var _elapsed: float = 0.0
var _fired_this_cycle: bool = false


func _ready() -> void:
	_elapsed = phase_offset
	if fire_direction.x > 0.0:
		scale.x = -absf(scale.x)
	if warning_glow:
		warning_glow.visible = false


func _physics_process(delta: float) -> void:
	var cycle := maxf(fire_interval, warn_duration + 0.3)
	var prev_t := fposmod(_elapsed, cycle)
	_elapsed += delta
	var t := fposmod(_elapsed, cycle)

	# Nuevo ciclo iniciado
	if t < prev_t:
		_fired_this_cycle = false

	var warn_start := cycle - warn_duration
	if warning_glow:
		if t >= warn_start:
			warning_glow.visible = true
			var pulse := 0.55 + 0.45 * sin(_elapsed * 28.0)
			warning_glow.modulate = Color(1.0, 0.35, 0.15, pulse)
		else:
			warning_glow.visible = false

	if not _fired_this_cycle and t >= cycle - 0.04:
		_fired_this_cycle = true
		_fire_dart()


func _fire_dart() -> void:
	if not is_inside_tree() or get_tree().current_scene == null:
		return

	var spawn_pos := muzzle.global_position if muzzle else (global_position + fire_direction.normalized() * 24.0)
	var proj := ProjectilePool.acquire(PROJECTILE_SCENE, get_tree().current_scene, spawn_pos) as Projectile
	if proj == null:
		return

	var is_client := NetworkManager != null and NetworkManager.is_multiplayer_active() and not multiplayer.is_server()
	proj.is_enemy_projectile = true
	proj.damage = 0 if is_client else dart_damage
	proj.speed = dart_speed
	proj.set_direction(fire_direction.normalized())
	if is_client:
		proj.set_deferred("monitoring", false)
		proj.set_deferred("monitorable", false)

	if AudioManager and _is_near_local_player(760.0):
		AudioManager.play_sfx_named(&"enemy_shoot", 0.1, -4.5)


func _is_near_local_player(max_dist: float) -> bool:
	for node in get_tree().get_nodes_in_group("player"):
		var p := node as Node2D
		if p != null and is_instance_valid(p) and (not p.has_method("is_local_controlled") or p.is_local_controlled()):
			return global_position.distance_to(p.global_position) <= max_dist
	return true
