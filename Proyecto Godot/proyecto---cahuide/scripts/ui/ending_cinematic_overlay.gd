class_name EndingCinematicOverlay
extends CanvasLayer

## ====================================================================
## Proyecto Cahuide - Overlay de Cinemática Final (Final.ogv)
## ====================================================================
## Se reproduce con fade suave tras la animación de victoria del jugador
## y antes de mostrar la Pantalla de Victoria Final con calificación.
## Permite omitir con clic (PC), tap táctil (móvil) o teclado.

signal cinematic_finished

const FINAL_VIDEO_PATH: String = "res://assets/videos/Final.ogv"
const SKIP_GRACE_TIME: float = 0.35

var _root: Control
var _backdrop: ColorRect
var _video_player: VideoStreamPlayer
var _skip_label: Label
var _elapsed: float = 0.0
var _is_closing: bool = false


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0, 0, 0, 1)
	_backdrop.modulate.a = 0.0
	_root.add_child(_backdrop)

	_video_player = VideoStreamPlayer.new()
	_video_player.set_anchors_preset(Control.PRESET_FULL_RECT)
	_video_player.expand = true
	_video_player.modulate.a = 0.0
	_video_player.bus = AudioManager.BUS_MUSIC if AudioManager else &"Master"
	_video_player.finished.connect(_finish_cinematic)
	_root.add_child(_video_player)

	_skip_label = Label.new()
	_skip_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip_label.offset_left = -380.0
	_skip_label.offset_top = -50.0
	_skip_label.offset_right = -24.0
	_skip_label.offset_bottom = -16.0
	_skip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_skip_label.add_theme_font_size_override("font_size", 15)
	_skip_label.add_theme_color_override("font_color", Color(0.96, 0.90, 0.72, 1.0))
	_skip_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	_skip_label.add_theme_constant_override("outline_size", 4)
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		_skip_label.text = "Toca la pantalla para omitir ›"
	else:
		_skip_label.text = "Haz clic o pulsa una tecla para omitir ›"
	_skip_label.modulate.a = 0.0
	_root.add_child(_skip_label)


func play_ending(video_path: String = FINAL_VIDEO_PATH) -> void:
	if not ResourceLoader.exists(video_path):
		cinematic_finished.emit()
		queue_free()
		return

	var stream := load(video_path) as VideoStream
	if stream == null:
		cinematic_finished.emit()
		queue_free()
		return

	if AudioManager:
		AudioManager.stop_music(0.45)

	# Fade suave a negro antes de iniciar el video final
	var fade_in := create_tween()
	fade_in.tween_property(_backdrop, "modulate:a", 1.0, 0.45)
	await fade_in.finished
	if not is_inside_tree():
		return

	_elapsed = 0.0
	_video_player.stream = stream
	_video_player.modulate.a = 1.0
	_video_player.play()

	var hint_tw := create_tween()
	hint_tw.tween_interval(0.7)
	hint_tw.tween_property(_skip_label, "modulate:a", 0.85, 0.6)


func _process(delta: float) -> void:
	_elapsed += delta


func _input(event: InputEvent) -> void:
	if _is_closing or _elapsed < SKIP_GRACE_TIME or _video_player == null or not _video_player.is_playing():
		return

	if event is InputEventScreenTouch and event.pressed:
		get_viewport().set_input_as_handled()
		_finish_cinematic()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		_finish_cinematic()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
			get_viewport().set_input_as_handled()
			_finish_cinematic()


func _finish_cinematic() -> void:
	if _is_closing:
		return
	_is_closing = true

	if _video_player and _video_player.is_playing():
		_video_player.stop()

	var fade_out := create_tween().set_parallel(true)
	fade_out.tween_property(_video_player, "modulate:a", 0.0, 0.35)
	fade_out.tween_property(_skip_label, "modulate:a", 0.0, 0.25)
	fade_out.tween_property(_backdrop, "modulate:a", 0.0, 0.45)
	await fade_out.finished

	cinematic_finished.emit()
	queue_free()
