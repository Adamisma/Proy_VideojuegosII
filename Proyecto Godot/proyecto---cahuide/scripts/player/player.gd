class_name Player
extends CharacterBody2D

## ====================================================================
## Proyecto Cahuide - Controlador Principal Refactorizado
## ====================================================================
## - Arquitectura modular (PlayerCombat, PlayerSolPowerup, PlayerNetworkSync)
##   y componentes hijos (MovementComponent, HealthComponent).
## - Héroes jugables: Cahuide (Lanza + Transformación Solar),
##   Chasqui (Piedra Ígnea) y Guardián (Orbe Glacial).
## - VFX: Flash de daño por shader, ghost trail en Dash y polvo al caer.
## - Desacoplamiento total mediante EventBus y AudioManager.

signal health_changed(new_health: int, max_health: int)
signal player_died
@warning_ignore("unused_signal")
signal respawn_requested

const LAND_DUST_SCENE: PackedScene = preload("res://scenes/vfx/fx_land_dust.tscn")
const DAMAGE_FLASH_MAT: Material = preload("res://materials/mat_damage_flash.tres")

# --- SKINS Y ANIMACIONES ---
@export_category("Skins & Animations")
@export var normal_frames: SpriteFrames = preload("res://scenes/player/player_frames.tres")
@export var sol_frames: SpriteFrames = preload("res://scenes/player/player_sol_frames.tres")

# --- ESTADÍSTICAS Y SALUD ---
@export_category("Health")
@export var max_health: int = 20
var health: int = 20

# --- FÍSICAS Y LOCOMOCIÓN ---
@export_category("Locomotion")
@export var max_speed: float = 260.0
@export var acceleration: float = 1600.0
@export var deceleration: float = 1900.0
@export var gravity: float = 1350.0
@export var jump_velocity: float = -570.0
@export var coyote_time: float = 0.12
@export var jump_buffer_time: float = 0.12
@export var jump_cut_multiplier: float = 0.65
@export var max_jump_hold_time: float = 0.28
@export var min_jump_velocity: float = -380.0

# --- PARED Y SALTO ---
@export_category("Wall Mechanics")
@export var wall_slide_speed: float = 110.0
@export var wall_jump_horizontal_speed: float = 310.0
@export var wall_jump_vertical_speed: float = -620.0

# --- DASH ---
@export_category("Dash")
@export var dash_speed: float = 650.0
@export var dash_duration: float = 0.16
@export var dash_cooldown: float = 0.45

# --- COMBATE MELEE Y A DISTANCIA ---
@export_category("Combat")
@export var melee_damage: int = 25
@export var stone_projectile_scene: PackedScene = preload("res://scenes/projectiles/stone_projectile.tscn")
@export var spear_projectile_scene: PackedScene = preload("res://scenes/projectiles/spear_projectile.tscn")
@export var ice_orb_projectile_scene: PackedScene = preload("res://scenes/projectiles/ice_orb_projectile.tscn")
@export var stone_speed_x: float = 430.0
@export var stone_speed_y: float = -380.0
@export var attack_cooldown: float = 0.38
@export var shoot_cooldown: float = 0.45

# --- POWER-UP DEL SOL ---
@export_category("Power-Up Sol")
@export var sol_duration: float = 15.0
var has_sol_powerup: bool = false
var sol_timer: float = 0.0

# --- REFERENCIAS A NODOS ---
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var melee_hitbox: Area2D = $MeleeHitbox
@onready var hurtbox: Area2D = $Hurtbox
@onready var camera: Camera2D = get_node_or_null("Camera2D")

# Componentes desacoplados (opcionales por inspección segura)
@onready var movement: MovementComponent = get_node_or_null("MovementComponent")
@onready var health_comp: HealthComponent = get_node_or_null("HealthComponent")

# Efectos visuales y audio
@onready var solar_sparks: CPUParticles2D = get_node_or_null("SolarSparks")
@onready var sfx_attack: AudioStreamPlayer2D = get_node_or_null("SFXAttack")
@onready var sfx_transform: AudioStreamPlayer2D = get_node_or_null("SFXTransform")
@onready var sfx_footsteps: AudioStreamPlayer2D = get_node_or_null("SFXFootsteps")

# --- VARIABLES DE ESTADO ---
var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0
var is_jumping: bool = false
var jump_hold_timer: float = 0.0
var dash_timer: float = 0.0
var dash_cooldown_timer: float = 0.0
var _dash_phase_grace: float = 0.0
var _dash_phased_enemies: Array[Node] = []
var attack_timer: float = 0.0
var shoot_timer: float = 0.0
var ghost_trail_timer: float = 0.0

var is_dashing: bool = false
var is_attacking: bool = false
var is_invulnerable: bool = false
var is_dead: bool = false
var is_transforming: bool = false
var is_victory: bool = false
var was_on_floor: bool = false
var facing_direction: float = 1.0 # 1 derecha, -1 izquierda

# 0 = Piedra Ígnea, 1 = Lanza Inca, 2 = Orbe Glacial
var current_ranged_weapon: int = 1
var flash_material: ShaderMaterial

# --- MULTIJUGADOR LAN (US-05) ---
var peer_id: int = 1
var player_slot: int = 1
var player_display_name: String = "Cahuide"
var character_id: String = "cahuide"
var can_transform_sol: bool = true
var base_tint: Color = Color(1.0, 1.0, 1.0, 1.0)
var ranged_damage_mult: float = 1.0
var _base_max_speed: float = 260.0
var _base_melee_damage: int = 25
var _char_max_speed: float = 260.0
var _char_melee_damage: int = 25
var _char_ranged_mult: float = 1.0
var _sol_speed_mult: float = 1.0
var _sol_melee_mult: float = 1.25
var _sol_ranged_mult: float = 1.25

# --- MÓDULOS DELEGADOS ---
var _combat: PlayerCombat
var _sol_powerup: PlayerSolPowerup
var _net_sync: PlayerNetworkSync


func _init() -> void:
	_combat = PlayerCombat.new(self)
	_sol_powerup = PlayerSolPowerup.new(self)
	_net_sync = PlayerNetworkSync.new(self)


func is_local_controlled() -> bool:
	if NetworkManager == null or not NetworkManager.is_multiplayer_active():
		return true
	return is_multiplayer_authority()


func configure_network_player(p_peer_id: int, p_name: String, p_char_id: String, p_slot: int) -> void:
	peer_id = p_peer_id
	player_display_name = p_name
	character_id = p_char_id
	player_slot = p_slot
	set_multiplayer_authority(p_peer_id)
	if is_inside_tree():
		_net_sync.apply_network_setup()


func get_current_weapon_name() -> String:
	return _combat.get_weapon_name(current_ranged_weapon)


func _ready() -> void:
	add_to_group("player")
	# Colisión física con enemigos (Layer 3), manteniendo libre el paso entre jugadores LAN (Layer 2)
	set_collision_mask_value(3, true)
	_base_max_speed = max_speed
	_base_melee_damage = melee_damage
	health = max_health

	if normal_frames and animated_sprite:
		animated_sprite.sprite_frames = normal_frames

	# Inicializar material de flash blanco
	if DAMAGE_FLASH_MAT:
		flash_material = DAMAGE_FLASH_MAT.duplicate() as ShaderMaterial
		if animated_sprite:
			animated_sprite.material = flash_material

	# Conexiones de combate
	if melee_hitbox:
		melee_hitbox.monitoring = false
	if hurtbox and hurtbox.has_signal("received_damage"):
		hurtbox.connect("received_damage", _on_received_damage)

	if animated_sprite:
		animated_sprite.animation_finished.connect(_on_animation_finished)
		animated_sprite.play("idle")

	# Configurar loop en pisadas, rutear al bus SFX y apagar chispas iniciales
	if AudioManager:
		for sfx_node in [sfx_attack, sfx_transform, sfx_footsteps]:
			if sfx_node:
				sfx_node.bus = AudioManager.BUS_SFX
	if sfx_footsteps and sfx_footsteps.stream is AudioStreamMP3:
		(sfx_footsteps.stream as AudioStreamMP3).loop = true

	if solar_sparks:
		solar_sparks.emitting = false

	_net_sync.apply_network_setup()


func _physics_process(delta: float) -> void:
	if not is_local_controlled():
		_net_sync.process_remote_puppet(delta)
		return

	if is_dead:
		stop_footsteps()
		_net_sync.send_state(delta)
		return

	if is_transforming:
		velocity = Vector2.ZERO
		stop_footsteps()
		_net_sync.send_state(delta)
		return

	if is_victory:
		velocity.x = 0.0
		_apply_gravity(delta)
		move_and_slide()
		stop_footsteps()
		_net_sync.send_state(delta)
		return

	_update_timers(delta)
	_sol_powerup.update(delta)
	_update_dash(delta)
	_try_start_dash()

	if not is_dashing:
		_apply_gravity(delta)
		_update_horizontal_movement(delta)
		_try_jump()
		_try_wall_jump()
		_apply_jump_cut()
		_apply_wall_slide()

	move_and_slide()

	_check_landing_dust()
	_combat.handle_inputs()
	_update_animations()
	_update_footsteps()

	if is_dashing:
		process_dash_ghost_trail(delta)

	_net_sync.send_state(delta)


# ====================================================================
# LOCOMOCIÓN Y FÍSICAS
# ====================================================================
func _update_horizontal_movement(delta: float) -> void:
	var direction := Input.get_axis("move_left", "move_right")

	if movement:
		velocity.x = movement.calculate_horizontal_velocity(velocity.x, direction, delta)
	else:
		var target_speed := direction * max_speed
		var rate: float = acceleration if direction != 0.0 else deceleration
		velocity.x = move_toward(velocity.x, target_speed, rate * delta)

	if direction != 0.0 and not is_attacking:
		facing_direction = sign(direction)
		update_facing()


func update_facing() -> void:
	if animated_sprite:
		animated_sprite.flip_h = (facing_direction < 0.0)
	if melee_hitbox:
		melee_hitbox.position.x = facing_direction * 38.0


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		var current_gravity := gravity
		if is_jumping and velocity.y < 0.0:
			if Input.is_action_pressed("jump") and jump_hold_timer > 0.0:
				current_gravity *= 0.45
			else:
				is_jumping = false
		velocity.y += current_gravity * delta


func _update_timers(delta: float) -> void:
	if is_on_floor():
		coyote_timer = coyote_time
		is_jumping = false
		jump_hold_timer = 0.0
	else:
		coyote_timer = max(0.0, coyote_timer - delta)

	if is_jumping and jump_hold_timer > 0.0:
		jump_hold_timer = max(0.0, jump_hold_timer - delta)

	if Input.is_action_just_pressed("jump"):
		jump_buffer_timer = jump_buffer_time
	else:
		jump_buffer_timer = max(0.0, jump_buffer_timer - delta)

	attack_timer = max(0.0, attack_timer - delta)
	shoot_timer = max(0.0, shoot_timer - delta)


func trigger_haptic(ms: int) -> void:
	if is_local_controlled() and (OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")):
		Input.vibrate_handheld(ms)


func _try_jump() -> void:
	# Bajar a través de plataformas atravesables (one-way) con Abajo + Saltar
	if jump_buffer_timer > 0.0 and is_on_floor() and Input.is_action_pressed("move_down"):
		position.y += 6.0
		jump_buffer_timer = 0.0
		coyote_timer = 0.0
		return

	if jump_buffer_timer > 0.0 and coyote_timer > 0.0:
		velocity.y = jump_velocity
		jump_buffer_timer = 0.0
		coyote_timer = 0.0
		is_jumping = true
		jump_hold_timer = max_jump_hold_time
		trigger_haptic(20)
		if AudioManager:
			AudioManager.play_sfx_named(&"jump", 0.07, -2.0)
		if not is_attacking and animated_sprite:
			animated_sprite.play("jump")


func _apply_wall_slide() -> void:
	if is_on_wall() and not is_on_floor() and velocity.y > 0.0:
		velocity.y = min(velocity.y, wall_slide_speed)


func _try_wall_jump() -> void:
	if jump_buffer_timer > 0.0 and is_on_wall() and not is_on_floor():
		var wall_normal := get_wall_normal()
		velocity.x = wall_normal.x * wall_jump_horizontal_speed
		velocity.y = wall_jump_vertical_speed
		jump_buffer_timer = 0.0
		is_jumping = true
		jump_hold_timer = max_jump_hold_time
		trigger_haptic(25)
		if AudioManager:
			AudioManager.play_sfx_named(&"wall_jump", 0.07, -2.0)
		facing_direction = sign(velocity.x)
		update_facing()


func _apply_jump_cut() -> void:
	if Input.is_action_just_released("jump") and velocity.y < 0.0:
		is_jumping = false
		if velocity.y < min_jump_velocity:
			velocity.y = min_jump_velocity
		else:
			velocity.y *= jump_cut_multiplier


func _check_landing_dust() -> void:
	if is_on_floor() and not was_on_floor:
		_spawn_land_dust()
		if AudioManager:
			AudioManager.play_sfx_named(&"land", 0.1, -4.0)
	was_on_floor = is_on_floor()


func _spawn_land_dust() -> void:
	if LAND_DUST_SCENE and get_parent():
		var dust := LAND_DUST_SCENE.instantiate() as Node2D
		get_parent().add_child(dust)
		dust.global_position = global_position + Vector2(0, 38)


# ====================================================================
# DASH CON GHOST TRAIL
# ====================================================================
func _try_start_dash() -> void:
	if Input.is_action_just_pressed("dash") and dash_cooldown_timer <= 0.0 and not is_dashing and not is_dead:
		is_dashing = true
		dash_timer = dash_duration
		dash_cooldown_timer = dash_cooldown
		_enable_dash_enemy_passthrough()
		trigger_haptic(25)
		if AudioManager:
			AudioManager.play_sfx_named(&"dash", 0.08, -1.5)


func _update_dash(delta: float) -> void:
	dash_cooldown_timer = max(0.0, dash_cooldown_timer - delta)
	if not is_dashing:
		if _dash_phase_grace > 0.0:
			_dash_phase_grace -= delta
			if _dash_phase_grace <= 0.0:
				_disable_dash_enemy_passthrough()
		return

	dash_timer -= delta
	velocity.x = facing_direction * dash_speed
	velocity.y = 0.0

	if dash_timer <= 0.0:
		is_dashing = false
		# Breve ventana de gracia para terminar de salir si quedó superpuesto con un enemigo
		_dash_phase_grace = 0.12


func _enable_dash_enemy_passthrough() -> void:
	_dash_phase_grace = 0.0
	set_collision_mask_value(3, false)
	for node in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(node) and node is PhysicsBody2D:
			add_collision_exception_with(node)
			if not _dash_phased_enemies.has(node):
				_dash_phased_enemies.append(node)


func _disable_dash_enemy_passthrough() -> void:
	set_collision_mask_value(3, true)
	for node in _dash_phased_enemies:
		if is_instance_valid(node) and node is PhysicsBody2D:
			remove_collision_exception_with(node)
	_dash_phased_enemies.clear()


func process_dash_ghost_trail(delta: float) -> void:
	ghost_trail_timer -= delta
	if ghost_trail_timer <= 0.0 and animated_sprite:
		ghost_trail_timer = 0.04
		_spawn_ghost_sprite()


func _spawn_ghost_sprite() -> void:
	if get_parent() == null:
		return
	var ghost := Sprite2D.new()
	var current_tex: Texture2D = animated_sprite.sprite_frames.get_frame_texture(animated_sprite.animation, animated_sprite.frame)
	if current_tex == null:
		return
	ghost.texture = current_tex
	ghost.global_position = animated_sprite.global_position
	ghost.scale = animated_sprite.global_scale
	ghost.flip_h = animated_sprite.flip_h
	ghost.modulate = Color(1.0, 0.85, 0.3, 0.6) if has_sol_powerup else Color(0.4, 0.7, 1.0, 0.5)
	ghost.z_index = z_index - 1
	get_parent().add_child(ghost)

	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, 0.22)
	tween.tween_callback(ghost.queue_free)


# ====================================================================
# CONTROL DE PISADAS
# ====================================================================
func _update_footsteps() -> void:
	if sfx_footsteps == null:
		return

	if is_on_floor() and abs(velocity.x) > 20.0 and not is_dashing and not is_attacking and not is_dead and not is_transforming:
		sfx_footsteps.pitch_scale = 1.15 if abs(velocity.x) > 180.0 else 0.95
		if not sfx_footsteps.playing:
			sfx_footsteps.play()
	else:
		if sfx_footsteps.playing:
			sfx_footsteps.stop()


func stop_footsteps() -> void:
	if sfx_footsteps and sfx_footsteps.playing:
		sfx_footsteps.stop()


# ====================================================================
# POWER-UP DEL SOL (DELEGADO EN PlayerSolPowerup)
# ====================================================================
func apply_powerup_sol() -> void:
	_sol_powerup.apply()


func activate_power_up_sol(duration: float = -1.0) -> void:
	if duration > 0.0:
		sol_duration = duration
	_sol_powerup.apply()


# ====================================================================
# GESTIÓN DE DAÑO, SHADERS Y MUERTE
# ====================================================================
func _on_received_damage(amount: int, knockback: Vector2) -> void:
	take_direct_damage(amount, knockback)


func _calculate_mitigated_damage(incoming: int) -> int:
	if has_sol_powerup:
		return 0 if incoming <= 1 else 1
	return clampi(incoming, 1, 2)


func take_direct_damage(amount: int = 1, knockback: Vector2 = Vector2.ZERO) -> void:
	if is_invulnerable or is_dead or is_transforming:
		return

	# En multijugador: si el Host detecta daño sobre el jugador remoto, lo reenvía al dueño
	if NetworkManager and NetworkManager.is_multiplayer_active() and not is_local_controlled():
		if multiplayer.is_server():
			_rpc_apply_damage.rpc_id(get_multiplayer_authority(), amount, knockback)
		return

	var applied := _calculate_mitigated_damage(amount)
	if applied <= 0:
		return

	health = maxi(0, health - applied)
	health_changed.emit(health, max_health)

	if EventBus:
		EventBus.player_damaged.emit(health, max_health)

	if NetworkManager and NetworkManager.is_multiplayer_active():
		NetworkManager.broadcast_local_health(health, max_health, health <= 0)
		_rpc_remote_damage_fx.rpc()

	if knockback != Vector2.ZERO:
		velocity = knockback

	trigger_camera_shake(0.55)
	trigger_haptic(55)
	_play_damage_flash()

	if health <= 0:
		if AudioManager:
			AudioManager.play_sfx_named(&"player_death", 0.03, 0.0)
		_die()
		return

	if AudioManager:
		AudioManager.play_sfx_named(&"player_hurt", 0.08, 0.0)

	is_attacking = false
	if animated_sprite:
		animated_sprite.play("hurt")

	_start_invulnerability(0.45)


func _play_damage_flash() -> void:
	if flash_material:
		flash_material.set_shader_parameter("flash_amount", 1.0)
		var tween := create_tween()
		tween.tween_method(
			func(val: float): flash_material.set_shader_parameter("flash_amount", val),
			1.0, 0.0, 0.16
		)


func trigger_camera_shake(intensity: float) -> void:
	if camera and camera.enabled and camera.has_method("trigger_shake"):
		camera.trigger_shake(intensity)


func _start_invulnerability(duration: float) -> void:
	is_invulnerable = true
	var elapsed := 0.0
	while elapsed < duration and not is_dead and is_inside_tree():
		if animated_sprite:
			animated_sprite.visible = not animated_sprite.visible
		await get_tree().create_timer(0.06).timeout
		elapsed += 0.06

	if animated_sprite:
		animated_sprite.visible = true
	is_invulnerable = false


func _die() -> void:
	is_dead = true
	is_transforming = false
	velocity = Vector2.ZERO
	stop_footsteps()
	if solar_sparks:
		solar_sparks.emitting = false
	player_died.emit()
	if is_local_controlled():
		if NetworkManager and NetworkManager.is_multiplayer_active():
			NetworkManager.broadcast_local_health(0, max_health, true)
		elif EventBus:
			EventBus.player_died.emit()
	if animated_sprite:
		animated_sprite.play("dead")


func respawn_at(new_position: Vector2) -> void:
	global_position = new_position
	_net_sync.set_target_pos(new_position)
	velocity = Vector2.ZERO
	is_dead = false
	is_attacking = false
	is_invulnerable = false
	is_victory = false
	stop_footsteps()
	_sol_powerup.reset_on_respawn()
	health = max_health
	health_changed.emit(health, max_health)
	if is_local_controlled():
		if EventBus:
			EventBus.player_damaged.emit(health, max_health)
		if NetworkManager and NetworkManager.is_multiplayer_active():
			NetworkManager.broadcast_local_health(health, max_health, false)
			_rpc_remote_respawn.rpc(new_position)
	if animated_sprite:
		animated_sprite.visible = true
		animated_sprite.modulate = base_tint
		animated_sprite.play("idle")


# ====================================================================
# ANIMACIONES
# ====================================================================
func _update_animations() -> void:
	if is_dead or is_attacking or is_transforming or is_victory or animated_sprite == null:
		return

	if not is_on_floor():
		if animated_sprite.animation != "jump":
			animated_sprite.play("jump")
	elif abs(velocity.x) > 180.0:
		if animated_sprite.animation != "run":
			animated_sprite.play("run")
	elif abs(velocity.x) > 10.0:
		if animated_sprite.animation != "walk":
			animated_sprite.play("walk")
	else:
		if animated_sprite.animation != "idle":
			animated_sprite.play("idle")


func _on_animation_finished() -> void:
	if animated_sprite and (animated_sprite.animation == "attack" or animated_sprite.animation == "hurt"):
		is_attacking = false


func play_victory_animation() -> void:
	if is_dead or is_victory:
		return
	is_victory = true
	is_dashing = false
	is_attacking = false
	velocity.x = 0.0
	stop_footsteps()
	if melee_hitbox:
		melee_hitbox.monitoring = false

	_spawn_victory_solar_aura()

	if animated_sprite:
		var sf := animated_sprite.sprite_frames
		if sf and not sf.has_animation("victory") and normal_frames and normal_frames.has_animation("victory"):
			animated_sprite.sprite_frames = normal_frames
			sf = normal_frames
		if sf and sf.has_animation("victory"):
			animated_sprite.play("victory")
			if sf.get_animation_loop("victory"):
				await get_tree().create_timer(1.25).timeout
			else:
				await animated_sprite.animation_finished
			return

	await get_tree().create_timer(0.8).timeout


func _spawn_victory_solar_aura() -> void:
	if get_node_or_null("VictorySolarAura") != null:
		return

	var aura_root := Node2D.new()
	aura_root.name = "VictorySolarAura"
	aura_root.z_index = -1
	add_child(aura_root)

	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	# Haz vertical de luz solar descendente
	var beam := Polygon2D.new()
	beam.material = add_mat
	beam.color = Color(1.0, 0.90, 0.30, 0.28)
	beam.polygon = PackedVector2Array([-44, 48, 44, 48, 22, -260, -22, -260])
	aura_root.add_child(beam)

	# Textura radial solar dorada
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(1.0, 0.98, 0.65, 1.0),
		Color(1.0, 0.82, 0.20, 0.55),
		Color(1.0, 0.60, 0.05, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 160
	tex.height = 160

	# Aura radial pulsante en mezcla aditiva
	var halo := Sprite2D.new()
	halo.position = Vector2(0, -6)
	halo.texture = tex
	halo.material = add_mat
	halo.scale = Vector2(0.2, 0.2)
	halo.modulate = Color(1.0, 0.92, 0.35, 0.85)
	aura_root.add_child(halo)

	var grow := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	grow.tween_property(halo, "scale", Vector2(1.45, 1.45), 0.38)
	var pulse := create_tween().set_loops()
	pulse.tween_property(halo, "modulate:a", 0.55, 0.6).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(halo, "modulate:a", 0.95, 0.6).set_trans(Tween.TRANS_SINE)

	# Luz real solar PointLight2D iluminando el Santuario alrededor
	var light := PointLight2D.new()
	light.position = Vector2(0, -10)
	light.texture = tex
	light.texture_scale = 3.2
	light.energy = 1.45
	light.color = Color(1.0, 0.90, 0.32, 1.0)
	aura_root.add_child(light)

	if solar_sparks:
		solar_sparks.emitting = true
	if animated_sprite:
		animated_sprite.modulate = Color(1.22, 1.15, 0.85, 1.0)


# ====================================================================
# PUENTES Y RPCs DE RED LAN
# ====================================================================
func send_sync_state_rpc(pos: Vector2, vel: Vector2, facing: float, anim_idx: int, flags: int) -> void:
	_rpc_sync_state.rpc(pos, vel, facing, anim_idx, flags)


func broadcast_remote_melee(facing: float) -> void:
	_rpc_remote_melee.rpc(facing)


func broadcast_remote_projectile(weapon_type: int, spawn_pos: Vector2, dir_x: float, bonus_dmg: int) -> void:
	_rpc_remote_projectile.rpc(weapon_type, spawn_pos, dir_x, bonus_dmg)


func broadcast_remote_powerup_sol(duration: float) -> void:
	_rpc_remote_powerup_sol.rpc(duration)


func broadcast_remote_remove_powerup_sol() -> void:
	_rpc_remote_remove_powerup_sol.rpc()


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_state(pos: Vector2, vel: Vector2, facing: float, anim_idx: int, flags: int) -> void:
	_net_sync.on_sync_state(pos, vel, facing, anim_idx, flags)


@rpc("authority", "call_remote", "reliable")
func _rpc_remote_melee(facing: float) -> void:
	_combat.execute_remote_melee(facing)


@rpc("authority", "call_remote", "reliable")
func _rpc_remote_projectile(weapon_type: int, spawn_pos: Vector2, dir_x: float, bonus_dmg: int) -> void:
	_combat.spawn_remote_projectile(weapon_type, spawn_pos, dir_x, bonus_dmg)


@rpc("authority", "call_remote", "reliable")
func _rpc_remote_powerup_sol(duration: float) -> void:
	sol_duration = duration
	_sol_powerup.apply()


@rpc("authority", "call_remote", "reliable")
func _rpc_remote_remove_powerup_sol() -> void:
	_sol_powerup.remove()


@rpc("authority", "call_remote", "reliable")
func _rpc_remote_damage_fx() -> void:
	_play_damage_flash()
	if animated_sprite and not is_dead:
		animated_sprite.play("hurt")


@rpc("authority", "call_remote", "reliable")
func _rpc_remote_respawn(new_pos: Vector2) -> void:
	respawn_at(new_pos)


@rpc("any_peer", "call_local", "reliable")
func _rpc_apply_damage(amount: int, knockback: Vector2) -> void:
	# Solo aceptamos daño reenviado desde el Host (peer 1)
	if multiplayer.get_remote_sender_id() != 1 and multiplayer.get_remote_sender_id() != 0:
		return
	if is_local_controlled():
		take_direct_damage(amount, knockback)
