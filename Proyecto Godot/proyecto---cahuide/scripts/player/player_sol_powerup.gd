class_name PlayerSolPowerup
extends RefCounted

## ====================================================================
## Proyecto Cahuide - Módulo del Power-Up del Sol (Transformación y Buffs)
## ====================================================================
## - Cahuide: animación "transform", cambio a skin solar, resistencia solar
##   y +25% de daño (cuerpo a cuerpo y Lanza Inca).
## - Chasqui y Guardián: se mantienen posicionados mientras reproducen su
##   animación "transform", potencian sus estadísticas positivas y reducen
##   parcialmente sus penalizaciones, manteniendo sus propios sprites.

var player: Player


func _init(p_player: Player) -> void:
	player = p_player


func apply() -> void:
	if player.is_transforming or player.is_dead:
		return

	var local_ctrl := player.is_local_controlled()
	if NetworkManager and NetworkManager.is_multiplayer_active() and local_ctrl:
		player.broadcast_remote_powerup_sol(player.sol_duration)

	# Curación de 2 puntos (1 corazón)
	player.health = mini(player.health + 2, player.max_health)
	player.health_changed.emit(player.health, player.max_health)
	if local_ctrl:
		if EventBus:
			EventBus.player_damaged.emit(player.health, player.max_health)
		if NetworkManager and NetworkManager.is_multiplayer_active():
			NetworkManager.broadcast_local_health(player.health, player.max_health, false)

	# Todos los héroes se mantienen posicionados durante su animación "transform"
	await _run_transform_transition(true)
	if not is_instance_valid(player) or not player.is_inside_tree() or player.is_dead:
		return

	# Solo Cahuide cambia a skin de transformación solar completa
	if player.can_transform_sol and player.sol_frames and player.animated_sprite:
		player.animated_sprite.sprite_frames = player.sol_frames

	if player.solar_sparks:
		player.solar_sparks.emitting = true

	# Aplicar multiplicadores solares del personaje (Cahuide +25% daño; Chasqui/Guardián buffs)
	_apply_sol_stats(true)

	player.is_transforming = false
	player.is_invulnerable = false
	player.has_sol_powerup = true
	player.sol_timer = player.sol_duration

	if local_ctrl:
		if EventBus:
			EventBus.player_powerup_activated.emit(player.sol_duration)
		player.trigger_camera_shake(0.65 if player.can_transform_sol else 0.4)

	if player.animated_sprite:
		player.animated_sprite.modulate = player.base_tint
		player.animated_sprite.play("idle")


func update(delta: float) -> void:
	if not player.has_sol_powerup:
		return

	player.sol_timer -= delta

	# Parpadeo sutil de advertencia en los últimos 3 segundos
	if player.sol_timer <= 3.0 and player.sol_timer > 0.0:
		var blink := fmod(player.sol_timer * 10.0, 2.0) > 1.0
		if player.animated_sprite and not player.is_invulnerable:
			player.animated_sprite.modulate = Color(1.8, 1.6, 0.8, 1.0) if blink else player.base_tint

	if player.sol_timer <= 0.0:
		remove()


func remove() -> void:
	if player.is_transforming or player.is_dead:
		return

	var local_ctrl := player.is_local_controlled()
	if NetworkManager and NetworkManager.is_multiplayer_active() and local_ctrl:
		player.broadcast_remote_remove_powerup_sol()

	if player.solar_sparks:
		player.solar_sparks.emitting = false

	# Chasqui y Guardián: solo pausan si cuentan con animación "detransform"
	var has_detransform := (
		player.animated_sprite != null
		and player.animated_sprite.sprite_frames != null
		and player.animated_sprite.sprite_frames.has_animation("detransform")
	)
	if not player.can_transform_sol and not has_detransform:
		player.has_sol_powerup = false
		_apply_sol_stats(false)
		if player.animated_sprite:
			player.animated_sprite.modulate = player.base_tint
		if local_ctrl and EventBus:
			EventBus.player_powerup_ended.emit()
		return

	# Transición de retorno a estado normal
	await _run_transform_transition(false)
	if not is_instance_valid(player) or not player.is_inside_tree() or player.is_dead:
		return

	if player.can_transform_sol and player.normal_frames and player.animated_sprite:
		player.animated_sprite.sprite_frames = player.normal_frames
	if player.animated_sprite:
		player.animated_sprite.modulate = player.base_tint
		player.animated_sprite.play("idle")

	_apply_sol_stats(false)
	player.has_sol_powerup = false
	player.is_transforming = false
	player.is_invulnerable = false

	if local_ctrl and EventBus:
		EventBus.player_powerup_ended.emit()


func reset_on_respawn() -> void:
	player.has_sol_powerup = false
	player.sol_timer = 0.0
	player.is_transforming = false
	_apply_sol_stats(false)
	if player.solar_sparks:
		player.solar_sparks.emitting = false
	if player.normal_frames and player.animated_sprite:
		player.animated_sprite.sprite_frames = player.normal_frames


func _apply_sol_stats(active: bool) -> void:
	if active:
		player.max_speed = player._base_max_speed * player._sol_speed_mult
		player.melee_damage = maxi(1, int(round(float(player._base_melee_damage) * player._sol_melee_mult)))
		player.ranged_damage_mult = player._sol_ranged_mult
	else:
		player.max_speed = player._char_max_speed
		player.melee_damage = player._char_melee_damage
		player.ranged_damage_mult = player._char_ranged_mult

	if player.movement:
		player.movement.max_speed = player.max_speed
	if player.melee_hitbox and "damage" in player.melee_hitbox:
		player.melee_hitbox.damage = player.melee_damage


func _run_transform_transition(activating: bool) -> void:
	player.is_transforming = true
	player.is_invulnerable = true
	player.is_dashing = false
	player.is_attacking = false
	player.velocity = Vector2.ZERO
	player.stop_footsteps()

	if player.melee_hitbox:
		player.melee_hitbox.monitoring = false

	if player.sfx_transform:
		player.sfx_transform.play()

	if player.flash_material:
		player.flash_material.set_shader_parameter("flash_amount", 0.0)

	var anim_name := "transform" if activating else "detransform"
	if player.animated_sprite:
		player.animated_sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)
		var sf := player.animated_sprite.sprite_frames
		if sf and sf.has_animation(anim_name):
			player.animated_sprite.play(anim_name)
			if sf.get_animation_loop(anim_name):
				# Salvaguarda: si la animación quedó marcada en loop, evitar bloqueo infinito
				await player.get_tree().create_timer(0.9).timeout
			else:
				await player.animated_sprite.animation_finished
			return

	await player.get_tree().create_timer(0.85).timeout
