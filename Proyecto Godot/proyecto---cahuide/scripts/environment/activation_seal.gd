class_name ActivationSeal
extends Area2D

## ====================================================================
## Proyecto Cahuide - Sello / Altar de Activación (Puma / Alpaca)
## ====================================================================
## Punto de activación ceremonial con haz luminoso, aura pulsante y
## partículas para destacar antes y después de activarse.

signal seal_activated(seal_id: StringName, seal_name: String)

@export var seal_id: StringName = &"seal_01"
@export var seal_display_name: String = "Altar Solar"
@export var seal_texture: Texture2D = null

@onready var seal_sprite: Sprite2D = get_node_or_null("SealSprite")
@onready var core_crystal: Polygon2D = get_node_or_null("CoreCrystal")
@onready var halo_glow: ColorRect = get_node_or_null("HaloGlow")
@onready var status_label: Label = get_node_or_null("StatusLabel")
@onready var sparks: CPUParticles2D = get_node_or_null("ActivationSparks")

var is_activated: bool = false
var _base_sprite_scale: Vector2 = Vector2(0.62, 0.62)
var _time: float = 0.0
var _beacon_beam: Polygon2D = null
var _radial_aura: Sprite2D = null


func _ready() -> void:
	add_to_group("activation_seals")
	body_entered.connect(_on_body_entered)
	_build_attention_fx()

	var visual_target: Node2D = core_crystal
	if seal_sprite and seal_texture != null:
		seal_sprite.texture = seal_texture
		seal_sprite.visible = true
		_base_sprite_scale = seal_sprite.scale
		if core_crystal:
			core_crystal.visible = false
		visual_target = seal_sprite
	elif seal_sprite:
		seal_sprite.visible = false

	_refresh_visuals(false)

	# Flotación sutil del emblema del altar
	if visual_target:
		var base_y := visual_target.position.y
		var tween := create_tween().set_loops()
		tween.tween_property(visual_target, "position:y", base_y - 7.0, 0.95).set_trans(Tween.TRANS_SINE)
		tween.tween_property(visual_target, "position:y", base_y + 2.0, 0.95).set_trans(Tween.TRANS_SINE)


func _build_attention_fx() -> void:
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	# Haz vertical sutil para ubicar el altar desde lejos
	_beacon_beam = Polygon2D.new()
	_beacon_beam.name = "BeaconBeam"
	_beacon_beam.z_index = -1
	_beacon_beam.material = add_mat
	_beacon_beam.color = Color(0.35, 0.82, 1.0, 0.24)
	_beacon_beam.polygon = PackedVector2Array([-26, 26, 26, 26, 12, -160, -12, -160])
	add_child(_beacon_beam)

	# Aura radial pulsante detrás del sprite
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.95),
		Color(0.55, 0.90, 1.0, 0.45),
		Color(0.20, 0.65, 1.0, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 128
	tex.height = 128

	_radial_aura = Sprite2D.new()
	_radial_aura.name = "RadialAura"
	_radial_aura.position = Vector2(0, -6)
	_radial_aura.scale = Vector2(1.15, 1.15)
	_radial_aura.texture = tex
	_radial_aura.material = add_mat
	_radial_aura.z_index = -1
	add_child(_radial_aura)


func _process(delta: float) -> void:
	_time += delta
	var pulse := 0.5 + 0.5 * sin(_time * 4.2)

	if _radial_aura:
		var scl := (1.18 if is_activated else 1.05) + pulse * 0.28
		_radial_aura.scale = Vector2(scl, scl)
		if is_activated:
			_radial_aura.modulate = Color(1.0, 0.86, 0.25, 0.55 + pulse * 0.25)
		else:
			_radial_aura.modulate = Color(0.35, 0.88, 1.0, 0.45 + pulse * 0.35)

	if _beacon_beam:
		if is_activated:
			_beacon_beam.color = Color(1.0, 0.86, 0.28, 0.16 + pulse * 0.10)
		else:
			_beacon_beam.color = Color(0.32, 0.86, 1.0, 0.18 + pulse * 0.16)

	if not is_activated and seal_sprite and seal_texture != null:
		var glow_boost := 1.05 + pulse * 0.25
		seal_sprite.modulate = Color(glow_boost * 0.92, glow_boost * 1.02, glow_boost * 1.15, 1.0)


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
	var using_sprite := seal_sprite != null and seal_texture != null

	if is_activated:
		if using_sprite:
			seal_sprite.modulate = Color(1.38, 1.24, 0.78, 1.0)
			if animate:
				var t := create_tween()
				t.tween_property(seal_sprite, "scale", _base_sprite_scale * 1.35, 0.18)
				t.tween_property(seal_sprite, "scale", _base_sprite_scale * 1.08, 0.2)
		elif core_crystal:
			core_crystal.color = Color(1.0, 0.88, 0.25, 1.0)
		if halo_glow:
			halo_glow.visible = true
			halo_glow.color = Color(1.0, 0.82, 0.22, 0.42)
		if sparks:
			sparks.emitting = true
			sparks.amount = 18
			sparks.color = Color(1.0, 0.88, 0.25, 0.95)
		if status_label:
			status_label.text = "☀️ %s\n(ACTIVO)" % seal_display_name
			status_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.35))
	else:
		if using_sprite:
			seal_sprite.modulate = Color(1.05, 1.15, 1.28, 1.0)
		elif core_crystal:
			core_crystal.color = Color(0.35, 0.85, 1.0, 0.95)
		if halo_glow:
			halo_glow.visible = true
			halo_glow.color = Color(0.28, 0.82, 1.0, 0.32)
		if sparks:
			# Chispas celestes suaves incluso antes de activarlo para llamar la atención
			sparks.emitting = true
			sparks.amount = 10
			sparks.color = Color(0.45, 0.92, 1.0, 0.85)
		if status_label:
			status_label.text = "✨ %s\n(ACTIVAR)" % seal_display_name
			status_label.add_theme_color_override("font_color", Color(0.55, 0.95, 1.0))
