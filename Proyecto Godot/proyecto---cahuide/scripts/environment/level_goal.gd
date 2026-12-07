class_name LevelGoal
extends Area2D

## ====================================================================
## Proyecto Cahuide - Trofeo Sagrado / Meta de Fin de Nivel
## ====================================================================
## Recoger este trofeo en la parte final completa la misión y otorga la victoria.

signal goal_reached
signal goal_locked_touched(current_seals: int, required_seals: int)
signal goal_unlocked

@export var next_level_id: StringName = &""
@export var bonus_score: int = 500
@export var required_seals: int = 0
@export var require_boss_defeated: bool = false

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D")
@onready var glow_node: ColorRect = get_node_or_null("Glow")
var is_reached: bool = false
var _activated_seals: Dictionary = {}
var _boss_defeated: bool = false
var _lock_label: Label = null
var _locked_hint_cooldown_ms: int = 0


func _ready() -> void:
	body_entered.connect(_on_body_entered)

	# Animación de levitación y resplandor continuo
	if sprite:
		var tween := create_tween().set_loops()
		tween.tween_property(sprite, "position:y", -8.0, 0.9).set_trans(Tween.TRANS_SINE)
		tween.tween_property(sprite, "position:y", 4.0, 0.9).set_trans(Tween.TRANS_SINE)

	if required_seals > 0 or require_boss_defeated:
		_ensure_lock_label()
		_update_lock_visuals()

	# Si requiere derrotar al Minijefe, la medalla permanece oculta e inactiva hasta vencerlo
	if require_boss_defeated and not _boss_defeated:
		visible = false
		set_deferred("monitoring", false)
		set_deferred("monitorable", false)


func is_unlocked() -> bool:
	var seals_ok := _activated_seals.size() >= required_seals
	var boss_ok := (not require_boss_defeated) or _boss_defeated
	return seals_ok and boss_ok


func notify_boss_defeated() -> void:
	if _boss_defeated:
		return
	_boss_defeated = true
	visible = true
	set_deferred("monitoring", true)
	set_deferred("monitorable", true)
	_update_lock_visuals()

	# Efecto triunfal de aparición de la última medalla
	var target_scale := scale
	scale = Vector2(0.05, 0.05)
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", target_scale, 0.55)
	if AudioManager:
		AudioManager.play_sfx_named(&"powerup_sol", 0.02, 0.0)
	if is_unlocked():
		goal_unlocked.emit()


func get_activated_seal_count() -> int:
	return _activated_seals.size()


func register_seal_activation(seal_id: StringName) -> bool:
	if _activated_seals.has(seal_id):
		return false
	var was_unlocked := is_unlocked()
	_activated_seals[seal_id] = true
	_update_lock_visuals()

	if not was_unlocked and is_unlocked():
		goal_unlocked.emit()
		if AudioManager:
			AudioManager.play_sfx_named(&"checkpoint", 0.02, 0.0)
	return true


func _ensure_lock_label() -> void:
	if _lock_label != null:
		return
	_lock_label = Label.new()
	_lock_label.name = "SealLockLabel"
	_lock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lock_label.position = Vector2(-110, -82)
	_lock_label.custom_minimum_size = Vector2(220, 26)
	_lock_label.add_theme_font_size_override("font_size", 16)
	_lock_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	_lock_label.add_theme_constant_override("outline_size", 4)
	add_child(_lock_label)


func _update_lock_visuals() -> void:
	if required_seals <= 0:
		return
	var unlocked := is_unlocked()
	if _lock_label:
		if unlocked:
			_lock_label.text = "✨ ¡Santuario Desbloqueado!"
			_lock_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.35))
		else:
			_lock_label.text = "🔒 Sellos Solares: %d/%d" % [_activated_seals.size(), required_seals]
			_lock_label.add_theme_color_override("font_color", Color(0.75, 0.88, 1.0))

	if sprite:
		sprite.modulate = Color(1.0, 1.0, 1.0, 1.0) if unlocked else Color(0.42, 0.48, 0.62, 0.72)
	if glow_node:
		glow_node.color = Color(1.0, 0.85, 0.2, 0.42) if unlocked else Color(0.3, 0.45, 0.75, 0.25)


func _on_body_entered(body: Node2D) -> void:
	if is_reached or not body.is_in_group("player"):
		return

	if not is_unlocked():
		var now := Time.get_ticks_msec()
		if now - _locked_hint_cooldown_ms >= 1500:
			_locked_hint_cooldown_ms = now
			if AudioManager:
				AudioManager.play_sfx_named(&"ui_click", 0.05, -2.0)
			goal_locked_touched.emit(_activated_seals.size(), required_seals)
		return

	if NetworkManager and NetworkManager.is_multiplayer_active():
		if not multiplayer.is_server():
			return
		_rpc_trigger_goal.rpc()
		return

	_do_trigger_goal()

@rpc("authority", "call_local", "reliable")
func _rpc_trigger_goal() -> void:
	_do_trigger_goal()

func _do_trigger_goal() -> void:
	if is_reached:
		return
	is_reached = true
	if AudioManager:
		AudioManager.play_sfx_named(&"level_complete", 0.0, 0.0)
	goal_reached.emit()

	if GameState:
		GameState.add_score(bonus_score)
		GameState.active_checkpoint_id = &""
		if NetworkManager and NetworkManager.is_multiplayer_active() and multiplayer.is_server():
			NetworkManager.host_broadcast_score(GameState.score, GameState.enemies_killed)

	if SaveManager and (NetworkManager == null or not NetworkManager.is_multiplayer_active()):
		SaveManager.save_game()

	if EventBus:
		EventBus.level_completed.emit(GameState.current_level_id if GameState else &"level_01")

	# Animación de recogida triunfal
	var tween := create_tween()
	tween.tween_property(self, "scale", scale * 1.6, 0.4)
	tween.parallel().tween_property(self, "modulate", Color(2.5, 2.2, 0.8, 0.0), 0.5)
