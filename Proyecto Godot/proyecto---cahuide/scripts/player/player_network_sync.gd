class_name PlayerNetworkSync
extends RefCounted

## ====================================================================
## Proyecto Cahuide - Módulo de Sincronización LAN y Perfil de Héroe
## ====================================================================

const NET_ANIM_NAMES: PackedStringArray = [
	"idle", "walk", "run", "jump", "attack", "hurt", "dead", "transform", "detransform", "victory"
]
const NET_SYNC_INTERVAL: float = 0.04 # 25 Hz ligero para baja latencia LAN

var player: Player
var _net_sync_accum: float = 0.0
var _net_target_pos: Vector2 = Vector2.ZERO
var _net_last_anim_idx: int = -1
var _net_last_facing: float = 1.0
var _name_tag: Label = null


func _init(p_player: Player) -> void:
	player = p_player


func set_target_pos(pos: Vector2) -> void:
	_net_target_pos = pos


func apply_network_setup() -> void:
	var is_lan := NetworkManager != null and NetworkManager.is_multiplayer_active()
	var local_ctrl := player.is_local_controlled()

	if is_lan and NetworkManager:
		var char_data: Dictionary = NetworkManager.get_character_data(player.character_id)
		player.can_transform_sol = bool(char_data.get("can_transform", true))
		player.base_tint = char_data.get("tint", Color(1.0, 1.0, 1.0, 1.0))
		player.max_health = int(char_data.get("max_health", 20))
		player.health = player.max_health
		var speed_mult := float(char_data.get("speed_mult", 1.0))
		player._char_max_speed = player._base_max_speed * speed_mult
		player.max_speed = player._char_max_speed
		if player.movement:
			player.movement.max_speed = player.max_speed
		var melee_mult := float(char_data.get("melee_mult", 1.0))
		player._char_melee_damage = maxi(1, int(round(float(player._base_melee_damage) * melee_mult)))
		player.melee_damage = player._char_melee_damage
		if player.melee_hitbox and "damage" in player.melee_hitbox:
			player.melee_hitbox.damage = player.melee_damage
		player._char_ranged_mult = float(char_data.get("ranged_mult", 1.0))
		player.ranged_damage_mult = player._char_ranged_mult
		player._sol_speed_mult = float(char_data.get("sol_speed_mult", speed_mult))
		player._sol_melee_mult = float(char_data.get("sol_melee_mult", melee_mult * 1.25))
		player._sol_ranged_mult = float(char_data.get("sol_ranged_mult", player._char_ranged_mult * 1.25))
		player.current_ranged_weapon = int(char_data.get("start_weapon", 0))

		var frames_path: String = str(char_data.get("frames", ""))
		if not frames_path.is_empty() and ResourceLoader.exists(frames_path):
			var loaded_frames := load(frames_path) as SpriteFrames
			if loaded_frames:
				player.normal_frames = loaded_frames
				if player.animated_sprite:
					player.animated_sprite.sprite_frames = player.normal_frames
					player.animated_sprite.play("idle")

		if player.animated_sprite:
			player.animated_sprite.modulate = player.base_tint
		ensure_name_tag(char_data.get("badge_color", Color(1.0, 0.88, 0.3, 1.0)))
	else:
		player.can_transform_sol = true
		player.current_ranged_weapon = 1
		player._char_max_speed = player._base_max_speed
		player._char_melee_damage = player._base_melee_damage
		player._char_ranged_mult = 1.0
		player.ranged_damage_mult = 1.0
		player._sol_speed_mult = 1.0
		player._sol_melee_mult = 1.25
		player._sol_ranged_mult = 1.25
		if player.melee_hitbox and "damage" in player.melee_hitbox:
			player.melee_hitbox.damage = player.melee_damage

	# Solo el jugador controlado localmente activa su cámara
	if player.camera:
		player.camera.enabled = local_ctrl
		if local_ctrl:
			player.camera.make_current()

	_net_target_pos = player.global_position

	if local_ctrl:
		player.health_changed.emit(player.health, player.max_health)
		if EventBus:
			EventBus.player_damaged.emit(player.health, player.max_health)
			EventBus.ranged_weapon_swapped.emit(player.get_current_weapon_name())
		if is_lan and NetworkManager:
			NetworkManager.broadcast_local_health(player.health, player.max_health, player.is_dead)


func ensure_name_tag(badge_color: Color) -> void:
	if _name_tag == null:
		_name_tag = Label.new()
		_name_tag.name = "PlayerNameTag"
		_name_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_name_tag.position = Vector2(-70, -78)
		_name_tag.custom_minimum_size = Vector2(140, 22)
		_name_tag.add_theme_font_size_override("font_size", 13)
		_name_tag.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		_name_tag.add_theme_constant_override("outline_size", 3)
		player.add_child(_name_tag)
	_name_tag.text = "P%d · %s" % [player.player_slot, player.player_display_name]
	_name_tag.add_theme_color_override("font_color", badge_color)


func _get_current_anim_index() -> int:
	if player.animated_sprite == null:
		return 0
	var idx := NET_ANIM_NAMES.find(String(player.animated_sprite.animation))
	return idx if idx >= 0 else 0


func send_state(delta: float) -> void:
	if NetworkManager == null or not NetworkManager.is_multiplayer_active():
		return
	_net_sync_accum += delta
	var anim_idx := _get_current_anim_index()
	var changed := (anim_idx != _net_last_anim_idx) or (player.facing_direction != _net_last_facing)
	if _net_sync_accum < NET_SYNC_INTERVAL and not changed:
		return
	_net_sync_accum = 0.0
	_net_last_anim_idx = anim_idx
	_net_last_facing = player.facing_direction
	var flags: int = (1 if player.has_sol_powerup else 0) | (2 if player.is_dashing else 0) | (4 if player.is_dead else 0)
	player.send_sync_state_rpc(player.global_position, player.velocity, player.facing_direction, anim_idx, flags)


func process_remote_puppet(delta: float) -> void:
	# Corrección instantánea si hay gran desincronización (ej. respawn o teletransporte)
	if player.global_position.distance_to(_net_target_pos) > 180.0:
		player.global_position = _net_target_pos
	else:
		player.global_position = player.global_position.lerp(_net_target_pos, clampf(delta * 18.0, 0.0, 1.0))

	if player.is_dashing:
		player.process_dash_ghost_trail(delta)


func on_sync_state(pos: Vector2, vel: Vector2, facing: float, anim_idx: int, flags: int) -> void:
	_net_target_pos = pos
	player.velocity = vel
	player.facing_direction = facing
	player.update_facing()

	var sol_flag := (flags & 1) != 0
	player.is_dashing = (flags & 2) != 0
	player.is_dead = (flags & 4) != 0

	if sol_flag != player.has_sol_powerup and not player.is_transforming:
		player.has_sol_powerup = sol_flag
		if player.animated_sprite and player.can_transform_sol:
			player.animated_sprite.sprite_frames = player.sol_frames if player.has_sol_powerup else player.normal_frames
		if player.solar_sparks:
			player.solar_sparks.emitting = player.has_sol_powerup

	if player.animated_sprite and anim_idx >= 0 and anim_idx < NET_ANIM_NAMES.size():
		var target_anim := NET_ANIM_NAMES[anim_idx]
		if player.animated_sprite.animation != target_anim and player.animated_sprite.sprite_frames and player.animated_sprite.sprite_frames.has_animation(target_anim):
			player.animated_sprite.play(target_anim)
