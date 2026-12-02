class_name ActivationSeal
extends Area2D

## ====================================================================
## Proyecto Cahuide - Sello / Altar de Activación (Puerta Final)
## ====================================================================
## Punto de activación ceremonial que contribuye a desbloquear la meta
## final del nivel (ej. 2 Sellos Solares en el Interior de Sacsayhuamán).
## Soporta sincronización LAN Host-Authoritative.

signal seal_activated(seal_id: StringName, seal_name: String)

@export var seal_id: StringName = &"seal_01"
@export var seal_display_name: String = "Altar Solar"

@onready var core_crystal: Polygon2D = get_node_or_null("CoreCrystal")
@onready var halo_glow: ColorRect = get_node_or_null("HaloGlow")
@onready var status_label: Label = get_node_or_null("StatusLabel")
@onready var sparks: CPUParticles2D = get_node_or_null("ActivationSparks")

var is_activated: bool = false


func _ready() -> void:
	add_to_group("activation_seals")
	body_entered.connect(_on_body_entered)
	_refresh_visuals(false)

	# Flotación sutil del núcleo
	if core_crystal:
		var tween := create_tween().set_loops()
		tween.tween_property(core_crystal, "position:y", -6.0, 1.0).set_trans(Tween.TRANS_SINE)
		tween.tween_property(core_crystal, "position:y", 2.0, 1.0).set_trans(Tween.TRANS_SINE)


func _on_body_entered(body: Node2D) -> void:
	if is_activated or not body.is_in_group("player"):
		return

	if NetworkManager and NetworkManager.is_multiplayer_active():
		if not multiplayer.is_server():
			return
		_rpc_activate_seal.rpc()
		return

	_do_activate()


@rpc("authority", "call_local", "reliable")
func _rpc_activate_seal() -> void:
	_do_activate()


func _do_activate() -> void:
	if is_activated:
		return
	is_activated = true
	_refresh_visuals(true)

	if AudioManager:
		AudioManager.play_sfx_named(&"powerup_sol", 0.03, -0.5)

	seal_activated.emit(seal_id, seal_display_name)


func _refresh_visuals(animate: bool) -> void:
	if is_activated:
		if core_crystal:
			core_crystal.color = Color(1.0, 0.88, 0.25, 1.0)
			if animate:
				var t := create_tween()
				t.tween_property(core_crystal, "scale", Vector2(1.45, 1.45), 0.18)
				t.tween_property(core_crystal, "scale", Vector2(1.1, 1.1), 0.2)
		if halo_glow:
			halo_glow.visible = true
			halo_glow.color = Color(1.0, 0.82, 0.22, 0.45)
		if sparks:
			sparks.emitting = true
		if status_label:
			status_label.text = "☀️ %s\n(ACTIVO)" % seal_display_name
			status_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.35))
	else:
		if core_crystal:
			core_crystal.color = Color(0.32, 0.58, 0.82, 0.92)
		if halo_glow:
			halo_glow.visible = true
			halo_glow.color = Color(0.25, 0.55, 0.85, 0.22)
		if sparks:
			sparks.emitting = false
		if status_label:
			status_label.text = "🔷 %s" % seal_display_name
			status_label.add_theme_color_override("font_color", Color(0.75, 0.90, 1.0))
