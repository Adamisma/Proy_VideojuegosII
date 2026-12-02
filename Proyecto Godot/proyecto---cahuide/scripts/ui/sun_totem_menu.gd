class_name SunTotemMenu
extends Control

## ====================================================================
## Proyecto Cahuide - Tótem Solar Interactivo para Menú Principal
## ====================================================================
## - Disco Solar (Inti) con rayos giratorios que reacciona al hover/focus
##   de cada botón del menú cambiando ángulo, aura y partículas.
## - Clic/Tap directo en el Tótem cambia el ciclo del cielo (Día/Tarde/Noche).
## - Muestra a Cahuide animado al pie del altar, y despliega a Chasqui y
##   Guardián al señalar "Multijugador LAN". Clic/Tap en los héroes dispara
##   su animación de ataque.

signal time_of_day_cycled(mode_index: int)

const TEX_SUN_RELIC: Texture2D = preload("res://assets/environment/inca_sun_relic.png")
const TEX_TORCH: Texture2D = preload("res://assets/environment/inca_torch.png")
const FRAMES_CAHUIDE: SpriteFrames = preload("res://scenes/player/player_frames.tres")
const FRAMES_CHASQUI: SpriteFrames = preload("res://scenes/player/player_chasqui.tres")
const FRAMES_GUARDIAN: SpriteFrames = preload("res://scenes/player/player_guardian.tres")

const TIME_LABELS: PackedStringArray = [
	"☀️ Tótem Solar · Día (clic/toca)",
	"🌅 Tótem Solar · Atardecer (clic/toca)",
	"🌙 Tótem Solar · Noche (clic/toca)"
]

var _time: float = 0.0
var _time_mode: int = 0
var _target_disc_angle: float = 0.0
var _current_disc_angle: float = 0.0
var _aura_color: Color = Color(1.0, 0.84, 0.25, 0.52)
var _target_aura_color: Color = Color(1.0, 0.84, 0.25, 0.52)
var _lan_preview_active: bool = false
var _burst_intensity: float = 0.0

var _totem_root: Node2D
var _sun_disc: Sprite2D
var _sun_aura: Sprite2D
var _sun_sparks: CPUParticles2D
var _torch_glows: Array[Sprite2D] = []

var _cahuide_sprite: AnimatedSprite2D
var _chasqui_sprite: AnimatedSprite2D
var _guardian_sprite: AnimatedSprite2D
var _hero_caption: Label
var _totem_hint: Label
var _totem_hit_btn: Button
var _hero_hit_btn: Button


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_visuals()


func _build_visuals() -> void:
	_totem_root = Node2D.new()
	_totem_root.name = "TotemRoot"
	add_child(_totem_root)

	# 1. Pedestal escalonado de piedra inca
	var base_step := Polygon2D.new()
	base_step.color = Color(0.24, 0.20, 0.17, 0.96)
	base_step.polygon = PackedVector2Array([-185, 195, 185, 195, 205, 228, -205, 228])
	_totem_root.add_child(base_step)

	var mid_step := Polygon2D.new()
	mid_step.color = Color(0.32, 0.27, 0.22, 0.96)
	mid_step.polygon = PackedVector2Array([-140, 165, 140, 165, 162, 195, -162, 195])
	_totem_root.add_child(mid_step)

	var gold_step_trim := Polygon2D.new()
	gold_step_trim.color = Color(0.92, 0.74, 0.25, 0.9)
	gold_step_trim.polygon = PackedVector2Array([-140, 165, 140, 165, 140, 171, -140, 171])
	_totem_root.add_child(gold_step_trim)

	# 2. Columna central del Tótem Solar tallado
	var pillar := Polygon2D.new()
	pillar.color = Color(0.29, 0.24, 0.20, 0.96)
	pillar.polygon = PackedVector2Array([-44, -95, 44, -95, 60, 165, -60, 165])
	_totem_root.add_child(pillar)

	var pillar_inner := Polygon2D.new()
	pillar_inner.color = Color(0.20, 0.16, 0.13, 0.92)
	pillar_inner.polygon = PackedVector2Array([-26, -72, 26, -72, 36, 152, -36, 152])
	_totem_root.add_child(pillar_inner)

	# Runas / grecas doradas talladas en el tótem
	for ry in [-42.0, -4.0, 34.0, 72.0]:
		var rune := Polygon2D.new()
		rune.color = Color(0.95, 0.78, 0.28, 0.65)
		rune.polygon = PackedVector2Array([
			Vector2(0, ry - 10), Vector2(14, ry), Vector2(0, ry + 10), Vector2(-14, ry)
		])
		_totem_root.add_child(rune)

	# 3. Halo radial aditivo detrás del Disco Solar
	var glow_tex := _create_radial_glow()
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	_sun_aura = Sprite2D.new()
	_sun_aura.name = "SunAura"
	_sun_aura.position = Vector2(0, -118)
	_sun_aura.scale = Vector2(2.6, 2.6)
	_sun_aura.texture = glow_tex
	_sun_aura.material = add_mat
	_sun_aura.modulate = _aura_color
	_totem_root.add_child(_sun_aura)

	# 4. Disco Solar (Inti) giratorio
	_sun_disc = Sprite2D.new()
	_sun_disc.name = "SunDisc"
	_sun_disc.position = Vector2(0, -118)
	_sun_disc.scale = Vector2(0.74, 0.74)
	_sun_disc.texture = TEX_SUN_RELIC
	_totem_root.add_child(_sun_disc)

	# 5. Chispas solares alrededor del Tótem
	_sun_sparks = CPUParticles2D.new()
	_sun_sparks.name = "SunSparks"
	_sun_sparks.position = Vector2(0, -118)
	_sun_sparks.amount = 18
	_sun_sparks.lifetime = 1.4
	_sun_sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_sun_sparks.emission_sphere_radius = 66.0
	_sun_sparks.direction = Vector2(0, -1)
	_sun_sparks.spread = 180.0
	_sun_sparks.gravity = Vector2(0, -24)
	_sun_sparks.initial_velocity_min = 10.0
	_sun_sparks.initial_velocity_max = 32.0
	_sun_sparks.scale_amount_min = 2.0
	_sun_sparks.scale_amount_max = 4.2
	_sun_sparks.color = Color(1.0, 0.90, 0.35, 0.85)
	_sun_sparks.material = add_mat
	_totem_root.add_child(_sun_sparks)

	# 6. Dos antorchas encendidas flanqueando el altar
	for side in [-1.0, 1.0]:
		var torch := Sprite2D.new()
		torch.position = Vector2(side * 124.0, 126.0)
		torch.scale = Vector2(0.42, 0.34)
		torch.texture = TEX_TORCH
		_totem_root.add_child(torch)

		var t_glow := Sprite2D.new()
		t_glow.position = Vector2(side * 124.0, 84.0)
		t_glow.scale = Vector2(1.05, 1.05)
		t_glow.texture = glow_tex
		t_glow.material = add_mat
		t_glow.modulate = Color(1.0, 0.56, 0.16, 0.52)
		_totem_root.add_child(t_glow)
		_torch_glows.append(t_glow)

		var flame := CPUParticles2D.new()
		flame.position = Vector2(side * 124.0, 86.0)
		flame.amount = 12
		flame.lifetime = 0.5
		flame.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		flame.emission_sphere_radius = 6.0
		flame.direction = Vector2(0, -1)
		flame.spread = 22.0
		flame.gravity = Vector2(0, -85)
		flame.initial_velocity_min = 16.0
		flame.initial_velocity_max = 42.0
		flame.scale_amount_min = 2.8
		flame.scale_amount_max = 5.4
		flame.color = Color(1.0, 0.72, 0.22, 0.9)
		flame.material = add_mat
		_totem_root.add_child(flame)

	# 7. Héroes animados al pie del Tótem (Cahuide al centro, Chasqui y Guardián para LAN)
	_chasqui_sprite = _create_hero_sprite(FRAMES_CHASQUI, Vector2(-82, 118), Vector2(0.88, 0.88))
	_chasqui_sprite.modulate = Color(1, 1, 1, 0)
	_chasqui_sprite.visible = false
	_totem_root.add_child(_chasqui_sprite)

	_guardian_sprite = _create_hero_sprite(FRAMES_GUARDIAN, Vector2(82, 118), Vector2(0.88, 0.88))
	_guardian_sprite.flip_h = true
	_guardian_sprite.modulate = Color(1, 1, 1, 0)
	_guardian_sprite.visible = false
	_totem_root.add_child(_guardian_sprite)

	_cahuide_sprite = _create_hero_sprite(FRAMES_CAHUIDE, Vector2(0, 122), Vector2(0.98, 0.98))
	_totem_root.add_child(_cahuide_sprite)

	# 8. Etiquetas interactivas y botones invisibles (táctil + mouse)
	_totem_hint = Label.new()
	_totem_hint.text = TIME_LABELS[0]
	_totem_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_totem_hint.add_theme_font_size_override("font_size", 13)
	_totem_hint.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62, 0.92))
	_totem_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_totem_hint.add_theme_constant_override("outline_size", 3)
	add_child(_totem_hint)

	_hero_caption = Label.new()
	_hero_caption.text = "Guerrero Cahuide · Haz clic para saludar"
	_hero_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hero_caption.add_theme_font_size_override("font_size", 13)
	_hero_caption.add_theme_color_override("font_color", Color(0.92, 0.92, 0.92, 0.88))
	_hero_caption.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_hero_caption.add_theme_constant_override("outline_size", 3)
	add_child(_hero_caption)

	_totem_hit_btn = _create_invisible_hotspot("Clic para cambiar hora del cielo (Día / Tarde / Noche)")
	_totem_hit_btn.pressed.connect(_on_totem_clicked)
	add_child(_totem_hit_btn)
	UIHelpers.make_touch_friendly(_totem_hit_btn)

	_hero_hit_btn = _create_invisible_hotspot("Clic para animar a los héroes")
	_hero_hit_btn.pressed.connect(_on_hero_clicked)
	add_child(_hero_hit_btn)
	UIHelpers.make_touch_friendly(_hero_hit_btn)

	_layout_elements()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _totem_root != null:
		_layout_elements()


func _layout_elements() -> void:
	var center := Vector2(size.x * 0.5, size.y * 0.54)
	_totem_root.position = center

	if _totem_hint:
		_totem_hint.position = center + Vector2(-160, -225)
		_totem_hint.size = Vector2(320, 24)
	if _hero_caption:
		_hero_caption.position = center + Vector2(-180, 234)
		_hero_caption.size = Vector2(360, 24)
	if _totem_hit_btn:
		_totem_hit_btn.position = center + Vector2(-90, -205)
		_totem_hit_btn.size = Vector2(180, 175)
	if _hero_hit_btn:
		_hero_hit_btn.position = center + Vector2(-115, 45)
		_hero_hit_btn.size = Vector2(230, 145)


func _create_hero_sprite(frames: SpriteFrames, pos: Vector2, scl: Vector2) -> AnimatedSprite2D:
	var spr := AnimatedSprite2D.new()
	spr.sprite_frames = frames
	spr.position = pos
	spr.scale = scl
	if frames and frames.has_animation("idle"):
		spr.play("idle")
	spr.animation_finished.connect(func() -> void:
		if spr.sprite_frames and spr.sprite_frames.has_animation("idle"):
			spr.play("idle")
	)
	return spr


func _create_invisible_hotspot(tip: String) -> Button:
	var btn := Button.new()
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.tooltip_text = tip
	var empty := StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", empty)
	btn.add_theme_stylebox_override("pressed", empty)
	btn.add_theme_stylebox_override("focus", empty)
	return btn


func _create_radial_glow() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(1.0, 0.94, 0.65, 1.0),
		Color(1.0, 0.68, 0.18, 0.42),
		Color(1.0, 0.45, 0.08, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 128
	tex.height = 128
	return tex


# ====================================================================
# API DE INTERACCIÓN CON EL MENÚ PRINCIPAL
# ====================================================================
func focus_option(option_key: String) -> void:
	match option_key:
		"continue":
			_target_disc_angle = 0.0
			_target_aura_color = Color(1.0, 0.88, 0.30, 0.58)
			set_lan_preview(false)
			if _hero_caption:
				_hero_caption.text = "Retoma la travesía de Cahuide"
		"play":
			_target_disc_angle = deg_to_rad(45.0)
			_target_aura_color = Color(1.0, 0.65, 0.22, 0.62)
			set_lan_preview(false)
			if _hero_caption:
				_hero_caption.text = "Guerrero Cahuide · Lanza Inca y Poder Solar"
		"multiplayer":
			_target_disc_angle = deg_to_rad(90.0)
			_target_aura_color = Color(0.32, 0.92, 0.86, 0.62)
			set_lan_preview(true)
			if _hero_caption:
				_hero_caption.text = "Cooperativo LAN · Cahuide, Chasqui y Guardián"
		"controls":
			_target_disc_angle = deg_to_rad(135.0)
			_target_aura_color = Color(0.50, 0.78, 1.0, 0.56)
			set_lan_preview(false)
			if _hero_caption:
				_hero_caption.text = "Domina salto en muro, dash y armas sagradas"
		"quit":
			_target_disc_angle = deg_to_rad(180.0)
			_target_aura_color = Color(0.95, 0.38, 0.28, 0.50)
			set_lan_preview(false)
			if _hero_caption:
				_hero_caption.text = "Sacsayhuamán aguardará tu regreso"


func set_lan_preview(enabled: bool) -> void:
	if _lan_preview_active == enabled:
		return
	_lan_preview_active = enabled
	for partner in [_chasqui_sprite, _guardian_sprite]:
		if partner == null:
			continue
		if enabled:
			partner.visible = true
			var t := create_tween()
			t.tween_property(partner, "modulate:a", 1.0, 0.24)
		else:
			var t := create_tween()
			t.tween_property(partner, "modulate:a", 0.0, 0.20)
			t.tween_callback(func() -> void:
				if not _lan_preview_active and is_instance_valid(partner):
					partner.visible = false
			)


func trigger_launch_burst() -> void:
	_burst_intensity = 1.0
	if _sun_sparks:
		_sun_sparks.amount = 36
	if _cahuide_sprite and _cahuide_sprite.sprite_frames.has_animation("attack"):
		_cahuide_sprite.play("attack")


func _on_totem_clicked() -> void:
	_time_mode = (_time_mode + 1) % 3
	_target_disc_angle += deg_to_rad(60.0)
	_burst_intensity = 0.85
	if _totem_hint:
		_totem_hint.text = TIME_LABELS[_time_mode]
	if AudioManager:
		AudioManager.play_sfx_named(&"powerup_sol", 0.04, -2.5)
	if _sun_disc:
		var t := create_tween()
		t.tween_property(_sun_disc, "scale", Vector2(0.88, 0.88), 0.12)
		t.tween_property(_sun_disc, "scale", Vector2(0.74, 0.74), 0.22)
	time_of_day_cycled.emit(_time_mode)


func _on_hero_clicked() -> void:
	if AudioManager:
		AudioManager.play_sfx_named(&"throw_spear", 0.08, -2.0)
	var heroes: Array[AnimatedSprite2D] = [_cahuide_sprite]
	if _lan_preview_active:
		heroes.append(_chasqui_sprite)
		heroes.append(_guardian_sprite)
	for h in heroes:
		if h and h.sprite_frames and h.sprite_frames.has_animation("attack"):
			h.play("attack")


func _process(delta: float) -> void:
	_time += delta
	_burst_intensity = maxf(0.0, _burst_intensity - delta * 2.2)

	# Giro suave + respiración del Disco Solar
	_current_disc_angle = lerpf(_current_disc_angle, _target_disc_angle, clampf(delta * 5.5, 0.0, 1.0))
	if _sun_disc:
		_sun_disc.rotation = _current_disc_angle + sin(_time * 0.8) * 0.05
		_sun_disc.position.y = -118.0 + sin(_time * 1.9) * 4.5

	# Transición suave del aura solar
	_aura_color = _aura_color.lerp(_target_aura_color, clampf(delta * 4.5, 0.0, 1.0))
	if _sun_aura:
		var pulse := 1.0 + sin(_time * 2.6) * 0.08 + _burst_intensity * 0.45
		_sun_aura.scale = Vector2(2.6 * pulse, 2.6 * pulse)
		_sun_aura.modulate = Color(
			_aura_color.r,
			_aura_color.g,
			_aura_color.b,
			clampf(_aura_color.a + _burst_intensity * 0.35, 0.2, 0.95)
		)

	# Parpadeo de las antorchas del altar
	for idx in range(_torch_glows.size()):
		var g := _torch_glows[idx]
		if is_instance_valid(g):
			var fl := 0.9 + 0.14 * sin(_time * 12.0 + idx * 2.4)
			g.scale = Vector2(1.05 * fl, 1.05 * fl)
			g.modulate.a = clampf(0.45 * fl, 0.25, 0.65)

	# Cahuide mira hacia la posición del cursor en PC
	if _cahuide_sprite and not (OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")):
		var mouse_x := get_local_mouse_position().x
		_cahuide_sprite.flip_h = (mouse_x < _totem_root.position.x - 16.0)
