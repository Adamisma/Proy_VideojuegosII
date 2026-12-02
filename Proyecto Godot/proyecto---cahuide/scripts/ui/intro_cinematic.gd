class_name IntroCinematic
extends Control

## ====================================================================
## Proyecto Cahuide - Cinemática Introductoria previa al Menú Principal
## ====================================================================
## Reproduce res://assets/videos/Intro.ogv a pantalla completa y permite
## omitir mediante clic (PC), toque táctil (Android/iOS) o teclado.

const MAIN_MENU_PATH: String = "res://scenes/ui/main_menu.tscn"
const SKIP_GRACE_TIME: float = 0.35

@onready var video_player: VideoStreamPlayer = $VideoStreamPlayer
@onready var skip_label: Label = $SkipHint

var _elapsed: float = 0.0
var _is_leaving: bool = false


func _ready() -> void:
	if AudioManager:
		AudioManager.stop_music(0.1)

	if skip_label:
		if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
			skip_label.text = "Toca la pantalla para omitir ›"
		else:
			skip_label.text = "Haz clic o pulsa una tecla para omitir ›"
		skip_label.modulate.a = 0.0
		var tween := create_tween()
		tween.tween_interval(0.6)
		tween.tween_property(skip_label, "modulate:a", 0.82, 0.7)

	if video_player:
		video_player.bus = AudioManager.BUS_MUSIC if AudioManager else &"Master"
		video_player.finished.connect(_go_to_main_menu)
		if video_player.stream != null:
			video_player.play()
		else:
			_go_to_main_menu()
	else:
		_go_to_main_menu()


func _process(delta: float) -> void:
	_elapsed += delta


func _input(event: InputEvent) -> void:
	if _is_leaving or _elapsed < SKIP_GRACE_TIME:
		return

	if event is InputEventScreenTouch and event.pressed:
		get_viewport().set_input_as_handled()
		_go_to_main_menu()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		_go_to_main_menu()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
			get_viewport().set_input_as_handled()
			_go_to_main_menu()


func _go_to_main_menu() -> void:
	if _is_leaving:
		return
	_is_leaving = true

	if video_player and video_player.is_playing():
		video_player.stop()

	if SceneFlow:
		SceneFlow.change_to(MAIN_MENU_PATH, 0.45)
	else:
		get_tree().change_scene_to_file(MAIN_MENU_PATH)
