class_name MainMenu
extends Control

## ====================================================================
## Proyecto Cahuide - Menú Principal Interactivo (Tótem Solar + Paralaje)
## ====================================================================

@export var level_01_scene: PackedScene = preload("res://scenes/levels/level_01.tscn")

@export_group("Audio")
@export var menu_music: AudioStream = preload("res://assets/sounds/ambiental/Menu.mp3")
@export var music_volume_db: float = -6.0

const BG_DAY: Texture2D = preload("res://assets/backgrounds/escenario_dia.jpg")
const BG_DUSK: Texture2D = preload("res://assets/backgrounds/escenario_tarde.jpg")
const BG_NIGHT: Texture2D = preload("res://assets/backgrounds/escenario_noche.jpg")

@onready var background_rect: TextureRect = $Background
@onready var background_fade: TextureRect = get_node_or_null("BackgroundFade")
@onready var sky_layer: Node2D = get_node_or_null("SkyLayer")
@onready var backdrop_tint: ColorRect = $ColorRect
@onready var sun_totem: SunTotemMenu = get_node_or_null("MarginContainer/HBoxMain/SunTotemMenu")

@onready var btn_play: Button = $MarginContainer/HBoxMain/VBoxContainer/ButtonsContainer/BtnPlay
@onready var btn_continue: Button = get_node_or_null("MarginContainer/HBoxMain/VBoxContainer/ButtonsContainer/BtnContinue")
@onready var btn_multiplayer: Button = get_node_or_null("MarginContainer/HBoxMain/VBoxContainer/ButtonsContainer/BtnMultiplayer")
@onready var btn_controls: Button = $MarginContainer/HBoxMain/VBoxContainer/ButtonsContainer/BtnControls
@onready var btn_quit: Button = $MarginContainer/HBoxMain/VBoxContainer/ButtonsContainer/BtnQuit
@onready var controls_dialog: PanelContainer = $ControlsDialog
@onready var save_info_label: Label = get_node_or_null("MarginContainer/HBoxMain/VBoxContainer/SaveInfoLabel")
@onready var ambient_music_player: AudioStreamPlayer = get_node_or_null("AmbientMusic")

var _ambient_birds: AmbientBirds = null
var _menu_time: float = 0.0
var _bg_base_offset_l: float = -30.0
var _bg_base_offset_t: float = -22.0
var _parallax_offset: Vector2 = Vector2.ZERO
var _btn_tweens: Dictionary = {}


func _ready() -> void:
	if NetworkManager and NetworkManager.is_lan_session:
		NetworkManager.disconnect_session(false)

	_setup_menu_music()
	_setup_living_background()
	_apply_stone_theme()

	controls_dialog.visible = false
	btn_play.pressed.connect(_on_btn_play_pressed)
	btn_controls.pressed.connect(_on_btn_controls_pressed)
	btn_quit.pressed.connect(_on_btn_quit_pressed)
	if btn_multiplayer:
		btn_multiplayer.pressed.connect(_on_btn_multiplayer_pressed)

	var close_btn := get_node_or_null("ControlsDialog/VBoxContainer/BtnCloseControls") as Button
	if close_btn:
		close_btn.pressed.connect(_on_close_controls_pressed)

	if btn_continue:
		btn_continue.pressed.connect(_on_btn_continue_pressed)

	if sun_totem:
		sun_totem.time_of_day_cycled.connect(_on_time_of_day_cycled)

	# Soporte táctil móvil, SFX de clic y animaciones de hover en piedra
	var button_keys := {
		btn_continue: "continue",
		btn_play: "play",
		btn_multiplayer: "multiplayer",
		btn_controls: "controls",
		btn_quit: "quit",
	}
	for btn in button_keys.keys():
		if btn != null:
			UIHelpers.setup_button(btn)
			_wire_interactive_button(btn, button_keys[btn])

	if close_btn:
		UIHelpers.setup_button(close_btn)

	_update_save_state()


func _process(delta: float) -> void:
	_menu_time += delta
	var target_offset := Vector2.ZERO
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		target_offset = Vector2(sin(_menu_time * 0.35) * 14.0, cos(_menu_time * 0.25) * 7.0)
	else:
		var vp_size := get_viewport_rect().size
		if vp_size.x > 0.0 and vp_size.y > 0.0:
			var norm := (get_viewport().get_mouse_position() / vp_size) - Vector2(0.5, 0.5)
			target_offset = Vector2(-norm.x * 36.0, -norm.y * 22.0)

	_parallax_offset = _parallax_offset.lerp(target_offset, clampf(delta * 4.0, 0.0, 1.0))

	if background_rect:
		background_rect.offset_left = _bg_base_offset_l + _parallax_offset.x
		background_rect.offset_right = -_bg_base_offset_l + _parallax_offset.x
		background_rect.offset_top = _bg_base_offset_t + _parallax_offset.y
		background_rect.offset_bottom = -_bg_base_offset_t + _parallax_offset.y
	if background_fade:
		background_fade.offset_left = _bg_base_offset_l + _parallax_offset.x
		background_fade.offset_right = -_bg_base_offset_l + _parallax_offset.x
		background_fade.offset_top = _bg_base_offset_t + _parallax_offset.y
		background_fade.offset_bottom = -_bg_base_offset_t + _parallax_offset.y
	if sky_layer:
		sky_layer.position = _parallax_offset * 0.55


func _setup_living_background() -> void:
	if sky_layer == null:
		return

	# Aves andinas volando por el cielo del menú
	_ambient_birds = AmbientBirds.new()
	_ambient_birds.name = "MenuAmbientBirds"
	_ambient_birds.span_width = 1400.0
	_ambient_birds.sky_min_y = 42.0
	_ambient_birds.sky_max_y = 220.0
	_ambient_birds.configure_theme("day")
	sky_layer.add_child(_ambient_birds)

	# Motas solares doradas flotando suavemente
	var motes := CPUParticles2D.new()
	motes.name = "MenuSolarMotes"
	motes.position = Vector2(640.0, 360.0)
	motes.amount = 24
	motes.lifetime = 6.5
	motes.preprocess = 3.0
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	motes.emission_rect_extents = Vector2(640.0, 340.0)
	motes.direction = Vector2(1.0, -0.25)
	motes.spread = 28.0
	motes.gravity = Vector2(0.0, -6.0)
	motes.initial_velocity_min = 10.0
	motes.initial_velocity_max = 26.0
	motes.scale_amount_min = 1.8
	motes.scale_amount_max = 3.8
	motes.color = Color(1.0, 0.92, 0.55, 0.45)
	sky_layer.add_child(motes)


func _on_time_of_day_cycled(mode_index: int) -> void:
	var target_tex: Texture2D = BG_DAY
	var target_tint := Color(0.05, 0.04, 0.03, 0.38)
	var bird_theme := "day"

	match mode_index:
		1:
			target_tex = BG_DUSK
			target_tint = Color(0.10, 0.04, 0.02, 0.34)
			bird_theme = "dusk"
		2:
			target_tex = BG_NIGHT
			target_tint = Color(0.02, 0.03, 0.08, 0.42)
			bird_theme = "dusk"

	if _ambient_birds:
		_ambient_birds.configure_theme(bird_theme)

	if backdrop_tint:
		var t_tint := create_tween()
		t_tint.tween_property(backdrop_tint, "color", target_tint, 0.55)

	if background_fade and background_rect:
		background_fade.texture = target_tex
		background_fade.visible = true
		background_fade.modulate.a = 0.0
		var t_bg := create_tween()
		t_bg.tween_property(background_fade, "modulate:a", 1.0, 0.55)
		t_bg.tween_callback(func() -> void:
			background_rect.texture = target_tex
			background_fade.visible = false
			background_fade.modulate.a = 0.0
		)
	elif background_rect:
		background_rect.texture = target_tex


# ====================================================================
# ESTILO PIEDRA INCA + MICRO-INTERACCIONES DE BOTONES
# ====================================================================
func _apply_stone_theme() -> void:
	var normal_style := _make_stone_box(Color(0.18, 0.15, 0.13, 0.90), Color(0.68, 0.54, 0.24, 0.78), 2, 4)
	var hover_style := _make_stone_box(Color(0.28, 0.22, 0.16, 0.96), Color(1.0, 0.85, 0.30, 1.0), 3, 5)
	var pressed_style := _make_stone_box(Color(0.36, 0.27, 0.15, 0.98), Color(1.0, 0.94, 0.55, 1.0), 3, 2)
	var disabled_style := _make_stone_box(Color(0.14, 0.13, 0.12, 0.55), Color(0.38, 0.35, 0.30, 0.40), 1, 2)

	var close_btn := get_node_or_null("ControlsDialog/VBoxContainer/BtnCloseControls") as Button
	for btn in [btn_continue, btn_play, btn_multiplayer, btn_controls, btn_quit, close_btn]:
		if btn == null:
			continue
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_stylebox_override("normal", normal_style)
		btn.add_theme_stylebox_override("hover", hover_style)
		btn.add_theme_stylebox_override("focus", hover_style)
		btn.add_theme_stylebox_override("pressed", pressed_style)
		btn.add_theme_stylebox_override("disabled", disabled_style)
		btn.add_theme_color_override("font_color", Color(0.96, 0.92, 0.82))
		btn.add_theme_color_override("font_hover_color", Color(1.0, 0.93, 0.52))
		btn.add_theme_color_override("font_focus_color", Color(1.0, 0.93, 0.52))
		btn.add_theme_color_override("font_disabled_color", Color(0.55, 0.53, 0.48, 0.7))

	if controls_dialog:
		var dlg_style := _make_stone_box(Color(0.13, 0.11, 0.10, 0.95), Color(0.92, 0.74, 0.26, 0.92), 3, 6)
		dlg_style.content_margin_left = 26
		dlg_style.content_margin_right = 26
		dlg_style.content_margin_top = 22
		dlg_style.content_margin_bottom = 22
		controls_dialog.add_theme_stylebox_override("panel", dlg_style)


func _make_stone_box(bg_col: Color, border_col: Color, border_w: int, bottom_depth: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.border_width_left = border_w + 2
	sb.border_width_right = border_w
	sb.border_width_top = border_w
	sb.border_width_bottom = border_w + bottom_depth
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_left = 6
	sb.corner_radius_bottom_right = 6
	sb.content_margin_left = 18
	sb.content_margin_right = 16
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 3)
	return sb


func _wire_interactive_button(btn: Button, option_key: String) -> void:
	var on_enter := func() -> void:
		if btn.disabled:
			return
		_animate_button_slide(btn, 14.0)
		if sun_totem:
			sun_totem.focus_option(option_key)
		if AudioManager:
			AudioManager.play_sfx_named(&"ui_click", 0.04, -10.0)

	var on_exit := func() -> void:
		_animate_button_slide(btn, 0.0)

	btn.mouse_entered.connect(on_enter)
	btn.focus_entered.connect(on_enter)
	btn.mouse_exited.connect(on_exit)
	btn.focus_exited.connect(on_exit)


func _animate_button_slide(btn: Button, target_x: float) -> void:
	if _btn_tweens.has(btn) and is_instance_valid(_btn_tweens[btn]):
		(_btn_tweens[btn] as Tween).kill()
	var t := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(btn, "position:x", target_x, 0.14)
	_btn_tweens[btn] = t


# ====================================================================
# ESTADO DE GUARDADO Y ACCIONES DE NAVEGACIÓN
# ====================================================================
func _update_save_state() -> void:
	var has_save: bool = SaveManager.has_save() if SaveManager else false

	if btn_continue:
		btn_continue.disabled = not has_save

	if save_info_label and SaveManager:
		if has_save:
			var info: Dictionary = SaveManager.get_save_info()
			var cp_str: String = (" (Checkpoint Activo)") if info.get("checkpoint_id", "") != "" else ""
			save_info_label.text = "Progreso Guardado: Puntos %d%s" % [info.get("score", 0), cp_str]
			save_info_label.modulate = Color(1.0, 0.88, 0.3)
			if btn_continue and not (OS.has_feature("mobile") or OS.has_feature("android")):
				btn_continue.grab_focus()
		else:
			save_info_label.text = "Comienza una nueva aventura en Sacsayhuamán."
			save_info_label.modulate = Color(0.82, 0.80, 0.74)
			if btn_play and not (OS.has_feature("mobile") or OS.has_feature("android")):
				btn_play.grab_focus()


func _on_btn_play_pressed() -> void:
	if sun_totem:
		sun_totem.trigger_launch_burst()
	if GameState:
		GameState.start_new_game()
	if SaveManager:
		SaveManager.save_game()

	if SceneFlow:
		SceneFlow.go_to_level(&"level_01", 0.35)
	elif level_01_scene:
		get_tree().change_scene_to_packed(level_01_scene)
	else:
		get_tree().change_scene_to_file("res://scenes/levels/level_01.tscn")


func _on_btn_continue_pressed() -> void:
	if sun_totem:
		sun_totem.trigger_launch_burst()
	if SaveManager and SaveManager.load_game():
		var target: StringName = GameState.current_level_id if GameState else &"level_01"
		if SceneFlow:
			SceneFlow.go_to_level(target, 0.35)
		else:
			get_tree().change_scene_to_file("res://scenes/levels/level_01.tscn")
	else:
		_on_btn_play_pressed()


func _on_btn_multiplayer_pressed() -> void:
	if SceneFlow:
		SceneFlow.change_to("res://scenes/ui/lan_lobby.tscn", 0.3)
	else:
		get_tree().change_scene_to_file("res://scenes/ui/lan_lobby.tscn")


func _on_btn_controls_pressed() -> void:
	controls_dialog.visible = true


func _on_close_controls_pressed() -> void:
	controls_dialog.visible = false


func _on_btn_quit_pressed() -> void:
	get_tree().quit()


func _setup_menu_music() -> void:
	if menu_music == null:
		return

	if AudioManager:
		AudioManager.play_music(menu_music, 0.6, music_volume_db)
		return

	if menu_music is AudioStreamMP3:
		(menu_music as AudioStreamMP3).loop = true

	if ambient_music_player == null:
		ambient_music_player = AudioStreamPlayer.new()
		ambient_music_player.name = "AmbientMusic"
		ambient_music_player.bus = &"Music"
		ambient_music_player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(ambient_music_player)

	ambient_music_player.stream = menu_music
	ambient_music_player.volume_db = music_volume_db
	if not ambient_music_player.playing:
		ambient_music_player.play()
