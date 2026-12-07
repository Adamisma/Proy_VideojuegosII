class_name SanctuaryBoss
extends Enemy

## ====================================================================
## Proyecto Cahuide - Minijefe del Santuario (Estilo Mega Man X)
## ====================================================================
## Pelea por patrones legibles con telegraph, 2 fases (<50% HP),
## barrera de arena y desbloqueo de la última medalla al morir:
##   1. Dash Charge con estela fantasma (esquivar saltando)
##   2. Jump Slam parabólico + ondas rasantes izquierda/derecha
##   3. Ráfaga Triple de proyectiles (en abanico en Fase 2)

signal boss_fight_started(boss_name: String, current_hp: int, max_hp: int)
signal boss_health_changed(current_hp: int, max_hp: int)
signal boss_defeated(boss_node: SanctuaryBoss)

const BOSS_DEATH_SCREAM: AudioStream = preload("res://assets/sounds/efectos/muerte grito.mp3")
const STONE_WALL_TEX: Texture2D = preload("res://assets/environment/inca_wall_carved.png")

enum BossState {
	WAIT_TRIGGER,
	INTRO,
	IDLE_DECIDE,
	DASH_TELEGRAPH,
	DASH_CHARGE,
	JUMP_SLAM,
	TRIPLE_BURST,
	PHASE2_ROAR,
	DEAD
}

@export_category("Boss Arena (Mega Man X)")
@export var arena_trigger_x: float = 5675.0
@export var arena_min_x: float = 5655.0
@export var arena_max_x: float = 6545.0
@export var dash_speed_p1: float = 520.0
@export var dash_speed_p2: float = 630.0
@export var armor_damage_mult: float = 0.65 # 35% de resistencia a golpes melee y distancia (42% en Fase 2)

var _boss_state: BossState = BossState.WAIT_TRIGGER
var _state_timer: float = 0.0
var _phase_2: bool = false
var _pattern_index: int = 0
var _burst_shots_left: int = 0
var _burst_shot_timer: float = 0.0
var _ghost_timer: float = 0.0
var _slam_launched: bool = false
var _arena_barrier: StaticBody2D = null
var _rage_sparks: CPUParticles2D = null


func _ready() -> void:
	super._ready()
	add_to_group("bosses")
	if health_bar:
		health_bar.visible = false # Usa barra de Jefe dedicada en el HUD
	if state_machine:
		state_machine.set_process(false)
		state_machine.set_physics_process(false)
	_create_rage_sparks()


func _create_rage_sparks() -> void:
	_rage_sparks = CPUParticles2D.new()
	_rage_sparks.name = "BossRageSparks"
	_rage_sparks.emitting = false
	_rage_sparks.amount = 18
	_rage_sparks.lifetime = 0.65
	_rage_sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_rage_sparks.emission_rect_extents = Vector2(24, 38)
	_rage_sparks.gravity = Vector2(0, -75)
	_rage_sparks.initial_velocity_min = 12.0
	_rage_sparks.initial_velocity_max = 36.0
	_rage_sparks.scale_amount_min = 2.5
	_rage_sparks.scale_amount_max = 5.0
	_rage_sparks.color = Color(1.0, 0.35, 0.18, 0.9)
	add_child(_rage_sparks)


func _physics_process(delta: float) -> void:
	# En cliente LAN: interpola desde el Host
	if _is_network_client():
		super._physics_process(delta)
		return

	if _boss_state == BossState.DEAD:
		return

	_refresh_closest_player()

	match _boss_state:
		BossState.WAIT_TRIGGER:
			apply_gravity(delta)
			velocity.x = 0.0
			move_and_slide()
			if _check_arena_entry():
				_start_boss_intro()

		BossState.INTRO:
			apply_gravity(delta)
			velocity.x = 0.0
			move_and_slide()
			_state_timer -= delta
			if _state_timer <= 0.0:
				_enter_state(BossState.IDLE_DECIDE)

		BossState.IDLE_DECIDE:
			apply_gravity(delta)
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			move_and_slide()
			_face_player()
			_state_timer -= delta
			if _state_timer <= 0.0:
				_pick_next_pattern()

		BossState.DASH_TELEGRAPH:
			apply_gravity(delta)
			velocity.x = 0.0
			move_and_slide()
			_face_player()
			_state_timer -= delta
			if animated_sprite:
				var pulse := 1.0 + 0.5 * absf(sin(_state_timer * 24.0))
				animated_sprite.modulate = Color(pulse * 1.4, 0.55, 0.35, 1.0)
			if _state_timer <= 0.0:
				_enter_state(BossState.DASH_CHARGE)

		BossState.DASH_CHARGE:
			apply_gravity(delta)
			var spd := dash_speed_p2 if _phase_2 else dash_speed_p1
			velocity.x = direction * spd
			move_and_slide()

			_ghost_timer -= delta
			if _ghost_timer <= 0.0:
				_ghost_timer = 0.045
				_spawn_boss_ghost()

			_state_timer -= delta
			var hit_edge := (direction < 0.0 and global_position.x <= arena_min_x) or (direction > 0.0 and global_position.x >= arena_max_x)
			if _state_timer <= 0.0 or is_on_wall() or hit_edge:
				if hitbox:
					hitbox.monitoring = false
				velocity.x = 0.0
				_enter_state(BossState.IDLE_DECIDE)

		BossState.JUMP_SLAM:
			apply_gravity(delta)
			move_and_slide()
			global_position.x = clampf(global_position.x, arena_min_x, arena_max_x)
			if not _slam_launched:
				_slam_launched = true
			elif is_on_floor() and velocity.y >= 0.0:
				velocity.x = 0.0
				_on_slam_landed()
				_enter_state(BossState.IDLE_DECIDE)

		BossState.TRIPLE_BURST:
			apply_gravity(delta)
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			move_and_slide()
			_face_player()
			_burst_shot_timer -= delta
			if _burst_shot_timer <= 0.0 and _burst_shots_left > 0:
				_burst_shots_left -= 1
				_burst_shot_timer = 0.24 if _phase_2 else 0.32
				_fire_boss_burst()
			if _burst_shots_left <= 0 and _burst_shot_timer <= -0.25:
				_enter_state(BossState.IDLE_DECIDE)

		BossState.PHASE2_ROAR:
			apply_gravity(delta)
			velocity.x = 0.0
			move_and_slide()
			_state_timer -= delta
			if _state_timer <= 0.0:
				_enter_state(BossState.IDLE_DECIDE)

	# Sincronización LAN con Enemy base
	if NetworkManager and NetworkManager.is_multiplayer_active() and multiplayer.is_server():
		super._physics_process(delta)


func _check_arena_entry() -> bool:
	for node in get_tree().get_nodes_in_group("player"):
		var p := node as Node2D
		if p != null and is_instance_valid(p) and not ("is_dead" in p and p.is_dead):
			if p.global_position.x >= arena_trigger_x and p.global_position.y < 700.0:
				player = p as CharacterBody2D
				return true
	return false


func _start_boss_intro() -> void:
	_boss_state = BossState.INTRO
	_state_timer = 0.95
	_face_player()
	_spawn_arena_barrier()
	play_animation("attack")
	_play_sfx_nearby(&"enemy_alert", 0.02, 0.0, 1200.0)
	boss_fight_started.emit(enemy_name, health, max_health)
	if NetworkManager and NetworkManager.is_multiplayer_active() and multiplayer.is_server():
		_rpc_boss_intro.rpc(health, max_health)


func _enter_state(next_state: BossState) -> void:
	_boss_state = next_state
	if animated_sprite:
		animated_sprite.modulate = Color(1.25, 0.85, 0.78, 1.0) if _phase_2 else Color(1, 1, 1, 1)

	match next_state:
		BossState.IDLE_DECIDE:
			_state_timer = 0.42 if _phase_2 else 0.68
			if hitbox:
				hitbox.monitoring = false
			play_animation("idle")

		BossState.DASH_TELEGRAPH:
			_state_timer = 0.36 if _phase_2 else 0.46
			play_animation("attack")
			_play_sfx_nearby(&"enemy_alert", 0.08, -2.0, 1200.0)

		BossState.DASH_CHARGE:
			_state_timer = 1.05
			if hitbox:
				hitbox.damage = 2
				hitbox.monitoring = true
			play_animation("run")
			_play_sfx_nearby(&"dash", 0.05, 0.0, 1200.0)

		BossState.JUMP_SLAM:
			_slam_launched = false
			_face_player()
			var target_x := player.global_position.x if can_see_player() else (arena_min_x + arena_max_x) * 0.5
			var dx := clampf(target_x - global_position.x, -450.0, 450.0)
			# Subir o bajar libremente entre la plataforma superior y el suelo base
			var player_above := can_see_player() and (player.global_position.y < global_position.y - 60.0)
			var player_below := can_see_player() and (player.global_position.y > global_position.y + 80.0)
			if player_below and is_on_floor():
				position.y += 10.0
				velocity.y = 140.0
				velocity.x = dx * 0.95
			elif player_above:
				velocity.y = -780.0
				velocity.x = dx * 1.15
			else:
				velocity.y = -670.0 if _phase_2 else -620.0
				velocity.x = dx * 1.15
			if hitbox:
				hitbox.damage = 2
				hitbox.monitoring = true
			play_animation("run")
			_play_sfx_nearby(&"jump", 0.05, -1.0, 1200.0)

		BossState.TRIPLE_BURST:
			_burst_shots_left = 3
			_burst_shot_timer = 0.32
			play_animation("attack")

		BossState.PHASE2_ROAR:
			_state_timer = 0.75
			if hitbox:
				hitbox.monitoring = false
			if _rage_sparks:
				_rage_sparks.emitting = true
			play_animation("attack")
			_play_sfx_nearby(&"powerup_sol", 0.03, 0.0, 1200.0)
			_trigger_local_camera_shake(0.6)


func _pick_next_pattern() -> void:
	var sequence: Array[BossState] = [
		BossState.DASH_TELEGRAPH,
		BossState.TRIPLE_BURST,
		BossState.JUMP_SLAM,
	]
	var chosen := sequence[_pattern_index % sequence.size()]
	_pattern_index += 1
	_enter_state(chosen)


func _face_player() -> void:
	if can_see_player():
		var d := signf(player.global_position.x - global_position.x)
		if d != 0.0:
			set_facing(d)


func _spawn_enemy_projectile(spawn_pos: Vector2, shoot_dir: Vector2, spd: float, authoritative: bool) -> void:
	if not projectile_scene:
		return
	var proj := ProjectilePool.acquire(projectile_scene, get_tree().current_scene, spawn_pos) as Projectile
	if not proj:
		return
	proj.is_enemy_projectile = true
	proj.damage = ranged_damage if authoritative else 0
	proj.speed = spd
	proj.set_direction(shoot_dir)
	proj.apply_boss_visual(_phase_2)
	_play_sfx_nearby(&"enemy_shoot", 0.08, -1.0, 1200.0)
	if not authoritative:
		proj.set_deferred("monitoring", false)
		proj.set_deferred("monitorable", false)


func _on_slam_landed() -> void:
	if hitbox:
		hitbox.monitoring = false
	_play_sfx_nearby(&"hazard_hit", 0.05, 0.0, 1200.0)
	_trigger_local_camera_shake(0.45)

	# Ondas de choque rasantes hacia izquierda y derecha
	var spd := 430.0 if _phase_2 else 350.0
	for dir_x in [-1.0, 1.0]:
		var spawn_pos := global_position + Vector2(dir_x * 36.0, 18.0)
		var dir_vec := Vector2(dir_x, 0.0)
		_spawn_enemy_projectile(spawn_pos, dir_vec, spd, true)
		if NetworkManager and NetworkManager.is_multiplayer_active() and multiplayer.is_server():
			_rpc_spawn_enemy_projectile.rpc(spawn_pos, dir_vec, spd)


func _fire_boss_burst() -> void:
	var spd := 460.0 if _phase_2 else 390.0
	var base_dir := Vector2(direction, 0.0)
	if can_see_player():
		base_dir = (player.global_position - global_position).normalized()
		base_dir.y = clampf(base_dir.y, -0.35, 0.25)
		base_dir = base_dir.normalized()

	var angles: Array[float] = [0.0]
	if _phase_2 and _burst_shots_left == 1:
		angles = [-0.18, 0.0, 0.18] # Abanico final en Fase 2

	for ang in angles:
		var shot_dir := base_dir.rotated(ang)
		var spawn_pos := global_position + Vector2(direction * 42.0, -8.0)
		_spawn_enemy_projectile(spawn_pos, shot_dir, spd, true)
		if NetworkManager and NetworkManager.is_multiplayer_active() and multiplayer.is_server():
			_rpc_spawn_enemy_projectile.rpc(spawn_pos, shot_dir, spd)


func _spawn_boss_ghost() -> void:
	if animated_sprite == null or get_parent() == null:
		return
	var tex := animated_sprite.sprite_frames.get_frame_texture(animated_sprite.animation, animated_sprite.frame)
	if tex == null:
		return
	var ghost := Sprite2D.new()
	ghost.texture = tex
	ghost.global_position = animated_sprite.global_position
	ghost.scale = animated_sprite.global_scale
	ghost.flip_h = animated_sprite.flip_h
	ghost.modulate = Color(1.0, 0.28, 0.18, 0.55) if _phase_2 else Color(1.0, 0.62, 0.22, 0.45)
	ghost.z_index = z_index - 1
	get_parent().add_child(ghost)
	var t := ghost.create_tween()
	t.tween_property(ghost, "modulate:a", 0.0, 0.22)
	t.tween_callback(ghost.queue_free)


func _spawn_arena_barrier() -> void:
	if _arena_barrier != null or get_tree().current_scene == null:
		return
	_arena_barrier = StaticBody2D.new()
	_arena_barrier.name = "BossStoneWallBarrier"
	_arena_barrier.collision_layer = 1
	_arena_barrier.collision_mask = 0
	_arena_barrier.z_index = 5
	var final_pos := Vector2(arena_min_x - 28.0, 343.0)
	_arena_barrier.global_position = Vector2(final_pos.x, -320.0)

	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(64, 620)
	col.shape = rect
	_arena_barrier.add_child(col)

	# Fondo sólido de respaldo para que nunca se vea transparente
	var backing := Polygon2D.new()
	backing.color = Color(0.28, 0.23, 0.19, 1.0)
	backing.polygon = PackedVector2Array([-32, -310, 32, -310, 32, 310, -32, 310])
	_arena_barrier.add_child(backing)

	# Sprites apilados del muro de piedra inca tallada (inca_wall_carved.png)
	for row_y in [-248.0, -124.0, 0.0, 124.0, 248.0]:
		var wall_spr := Sprite2D.new()
		wall_spr.texture = STONE_WALL_TEX
		wall_spr.position = Vector2(0.0, row_y)
		wall_spr.scale = Vector2(0.26, 0.90)
		wall_spr.modulate = Color(0.95, 0.88, 0.78, 1.0)
		_arena_barrier.add_child(wall_spr)

	# Borde dorado vertical hacia la arena para resaltar claramente el bloqueo
	var border := Polygon2D.new()
	border.color = Color(0.95, 0.76, 0.26, 0.95)
	border.polygon = PackedVector2Array([27, -310, 32, -310, 32, 310, 27, 310])
	_arena_barrier.add_child(border)

	get_tree().current_scene.add_child(_arena_barrier)

	# Caída pesada del muro de piedra sellando la cámara del jefe
	var t := _arena_barrier.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(_arena_barrier, "global_position:y", final_pos.y, 0.35)
	t.tween_callback(func() -> void:
		_trigger_local_camera_shake(0.45)
		_play_sfx_nearby(&"land", 0.05, 1.0, 1400.0)
	)


func _remove_arena_barrier() -> void:
	if _arena_barrier != null and is_instance_valid(_arena_barrier):
		var wall := _arena_barrier
		_arena_barrier = null
		var t := wall.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(wall, "global_position:y", -320.0, 0.55)
		t.tween_callback(wall.queue_free)


func _trigger_local_camera_shake(intensity: float) -> void:
	for node in get_tree().get_nodes_in_group("player"):
		if node is Player and node.is_local_controlled():
			node.trigger_camera_shake(intensity)
			break


func take_direct_damage(amount: int, knockback: Vector2 = Vector2.ZERO) -> void:
	if _is_network_client() or is_dead or health <= 0:
		return
	# Si el jugador ataca desde lejos antes de cruzar la puerta, activar la pelea
	if _boss_state == BossState.WAIT_TRIGGER:
		_start_boss_intro()
	if _boss_state == BossState.PHASE2_ROAR:
		return

	# Blindaje del Jefe: reduce daño de golpes melee y ataques a distancia
	var dmg_mult := armor_damage_mult * (0.88 if _phase_2 else 1.0)
	var mitigated := maxi(1, int(round(float(amount) * dmg_mult)))
	health = maxi(0, health - mitigated)
	_play_damage_flash()
	_spawn_hit_sparks(knockback)
	boss_health_changed.emit(health, max_health)

	if health <= 0:
		_begin_boss_death()
	else:
		_play_sfx_nearby(&"enemy_hit", 0.08, -1.0, 1200.0)
		if not _phase_2 and health <= int(max_health * 0.5):
			_phase_2 = true
			_enter_state(BossState.PHASE2_ROAR)

	if NetworkManager and NetworkManager.is_multiplayer_active() and multiplayer.is_server():
		_rpc_boss_damaged.rpc(health, is_dead, knockback, _phase_2)


func _begin_boss_death() -> void:
	is_dead = true
	_boss_state = BossState.DEAD
	velocity = Vector2.ZERO
	disable_collisions()
	if _rage_sparks:
		_rage_sparks.emitting = false
	play_animation("dead")
	_remove_arena_barrier()

	# Grito de muerte característico del Minijefe (Juan Pizarro)
	if AudioManager and BOSS_DEATH_SCREAM:
		AudioManager.play_sfx(BOSS_DEATH_SCREAM, 0.0, 2.0)

	# Secuencia de explosiones en cadena estilo Mega Man X
	for i in range(3):
		if not is_inside_tree():
			return
		_play_sfx_nearby(&"enemy_death", 0.1, 0.0, 1400.0)
		_spawn_death_burst()
		_trigger_local_camera_shake(0.5)
		await get_tree().create_timer(0.26).timeout

	if not is_inside_tree():
		return
	emit_defeat()
	boss_defeated.emit(self)

	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.45)
	tween.tween_callback(queue_free)


@rpc("authority", "call_remote", "reliable")
func _rpc_boss_intro(cur_hp: int, max_hp: int) -> void:
	_spawn_arena_barrier()
	boss_fight_started.emit(enemy_name, cur_hp, max_hp)


@rpc("authority", "call_remote", "reliable")
func _rpc_boss_damaged(new_hp: int, dead_flag: bool, knockback: Vector2, p2_flag: bool) -> void:
	health = new_hp
	_phase_2 = p2_flag
	if _phase_2 and _rage_sparks:
		_rage_sparks.emitting = true
	_play_damage_flash()
	_spawn_hit_sparks(knockback)
	boss_health_changed.emit(health, max_health)

	if dead_flag and not is_dead:
		_begin_boss_death()
	elif not dead_flag:
		_play_sfx_nearby(&"enemy_hit", 0.08, -1.0, 1200.0)
