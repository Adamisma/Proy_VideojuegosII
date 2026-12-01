class_name PlayerCombat
extends RefCounted

## ====================================================================
## Proyecto Cahuide - Módulo de Combate del Jugador (Melee y Distancia)
## ====================================================================

const FX_ATTACK_WAVE_SCENE: PackedScene = preload("res://scenes/vfx/fx_attack_wave.tscn")

var player: Player


func _init(p_player: Player) -> void:
	player = p_player


func get_weapon_name(weapon_id: int) -> String:
	match weapon_id:
		0:
			return "Piedra Ígnea"
		2:
			return "Orbe Glacial"
		_:
			return "Lanza Inca"


func handle_inputs() -> void:
	if Input.is_action_just_pressed("switch_weapon"):
		swap_ranged_weapon()

	if Input.is_action_just_pressed("attack") and player.attack_timer <= 0.0 and not player.is_attacking:
		execute_melee_attack()

	if (Input.is_action_just_pressed("shoot") or Input.is_action_just_pressed("stone_shoot")) and player.shoot_timer <= 0.0:
		execute_ranged_attack()


func swap_ranged_weapon() -> void:
	# Cada héroe tiene su ataque a distancia característico fijo
	if EventBus:
		EventBus.ranged_weapon_swapped.emit(get_weapon_name(player.current_ranged_weapon))


func execute_melee_attack() -> void:
	player.attack_timer = player.attack_cooldown
	player.is_attacking = true
	player.trigger_haptic(22)
	if player.animated_sprite:
		player.animated_sprite.play("attack")

	if player.sfx_attack:
		player.sfx_attack.play()

	spawn_attack_wave()

	if NetworkManager and NetworkManager.is_multiplayer_active() and player.is_local_controlled():
		player.broadcast_remote_melee(player.facing_direction)

	await _activate_melee_hitbox_window()


func execute_remote_melee(facing: float) -> void:
	player.facing_direction = facing
	player.update_facing()
	if player.animated_sprite:
		player.animated_sprite.play("attack")
	if player.sfx_attack:
		player.sfx_attack.play()
	spawn_attack_wave()

	if player.multiplayer.is_server():
		await _activate_melee_hitbox_window()


func _activate_melee_hitbox_window() -> void:
	if player.melee_hitbox:
		player.melee_hitbox.monitoring = true
		await player.get_tree().create_timer(0.22).timeout
		if is_instance_valid(player) and player.is_inside_tree() and is_instance_valid(player.melee_hitbox):
			player.melee_hitbox.monitoring = false


func spawn_attack_wave() -> void:
	if FX_ATTACK_WAVE_SCENE and player.get_parent():
		var wave := FX_ATTACK_WAVE_SCENE.instantiate() as Node2D
		player.get_parent().add_child(wave)
		wave.global_position = player.global_position + Vector2(player.facing_direction * 36.0, -4.0)
		if wave.has_method("setup"):
			wave.setup(player.facing_direction)


func execute_ranged_attack() -> void:
	match player.current_ranged_weapon:
		0:
			throw_stone()
		2:
			cast_ice_orb()
		_:
			throw_spear()


func _compute_ranged_bonus(base_dmg: int) -> int:
	var final_dmg := maxi(1, int(round(float(base_dmg) * player.ranged_damage_mult)))
	return final_dmg - base_dmg


func _broadcast_projectile(weapon_type: int, spawn_pos: Vector2, bonus_dmg: int) -> void:
	if NetworkManager and NetworkManager.is_multiplayer_active() and player.is_local_controlled():
		player.broadcast_remote_projectile(weapon_type, spawn_pos, player.facing_direction, bonus_dmg)


func throw_stone() -> void:
	if player.stone_projectile_scene == null:
		return
	player.shoot_timer = player.shoot_cooldown

	var spawn_pos := player.global_position + Vector2(player.facing_direction * 28.0, -10.0)
	var bonus_dmg := _compute_ranged_bonus(15)
	spawn_stone_instance(spawn_pos, player.facing_direction, bonus_dmg)
	_broadcast_projectile(0, spawn_pos, bonus_dmg)


func spawn_stone_instance(spawn_pos: Vector2, dir_x: float, bonus_dmg: int) -> void:
	var stone := ProjectilePool.acquire(player.stone_projectile_scene, player.get_tree().current_scene, spawn_pos) as StoneProjectile
	if stone == null:
		return
	stone.damage = maxi(1, 15 + bonus_dmg)
	stone.launch(Vector2(dir_x * player.stone_speed_x, player.stone_speed_y))
	if AudioManager:
		AudioManager.play_sfx_named(&"throw_stone", 0.08, -1.5)


func throw_spear() -> void:
	if player.spear_projectile_scene == null:
		return
	player.shoot_timer = player.shoot_cooldown + 0.15

	var spawn_pos := player.global_position + Vector2(player.facing_direction * 32.0, -8.0)
	var bonus_dmg := _compute_ranged_bonus(30)
	spawn_spear_instance(spawn_pos, player.facing_direction, bonus_dmg)
	_broadcast_projectile(1, spawn_pos, bonus_dmg)


func spawn_spear_instance(spawn_pos: Vector2, dir_x: float, bonus_dmg: int) -> void:
	var spear := ProjectilePool.acquire(player.spear_projectile_scene, player.get_tree().current_scene, spawn_pos) as SpearProjectile
	if spear == null:
		return
	spear.damage = maxi(1, 30 + bonus_dmg)
	spear.launch(Vector2(dir_x, 0.0))
	if AudioManager:
		AudioManager.play_sfx_named(&"throw_spear", 0.08, -1.5)


func cast_ice_orb() -> void:
	if player.ice_orb_projectile_scene == null:
		return
	player.shoot_timer = player.shoot_cooldown + 0.1

	var spawn_pos := player.global_position + Vector2(player.facing_direction * 34.0, -12.0)
	var bonus_dmg := _compute_ranged_bonus(24)
	spawn_ice_orb_instance(spawn_pos, player.facing_direction, bonus_dmg)
	_broadcast_projectile(2, spawn_pos, bonus_dmg)


func spawn_ice_orb_instance(spawn_pos: Vector2, dir_x: float, bonus_dmg: int) -> void:
	var orb := ProjectilePool.acquire(player.ice_orb_projectile_scene, player.get_tree().current_scene, spawn_pos) as IceOrbProjectile
	if orb == null:
		return
	orb.damage = maxi(1, 24 + bonus_dmg)
	orb.launch(dir_x)
	if AudioManager:
		AudioManager.play_sfx_named(&"cast_ice_orb", 0.06, -1.0)


func spawn_remote_projectile(weapon_type: int, spawn_pos: Vector2, dir_x: float, bonus_dmg: int) -> void:
	match weapon_type:
		0:
			spawn_stone_instance(spawn_pos, dir_x, bonus_dmg)
		2:
			spawn_ice_orb_instance(spawn_pos, dir_x, bonus_dmg)
		_:
			spawn_spear_instance(spawn_pos, dir_x, bonus_dmg)
