class_name NotificationLayer
extends Control

## ====================================================================
## Proyecto Cahuide - Notificaciones Flotantes Discretas (Toasts)
## ====================================================================
## Minimalista y optimizado para no saturar la pantalla (pensado en móvil).
## Muestra una única notificación a la vez con reemplazo fluido.

@onready var container: PanelContainer = $CenterContainer/ToastPanel
@onready var label: Label = $CenterContainer/ToastPanel/Margin/Label

var active_tween: Tween

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	container.modulate.a = 0.0
	if container:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.11, 0.09, 0.08, 0.90)
		sb.border_color = Color(0.92, 0.74, 0.26, 0.95)
		sb.set_border_width_all(2)
		sb.border_width_bottom = 3
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 18
		sb.content_margin_right = 18
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10
		container.add_theme_stylebox_override("panel", sb)
	if label:
		label.add_theme_font_size_override("font_size", 15)
		label.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.02, 0.96))
		label.add_theme_constant_override("outline_size", 4)

func show_toast(message: String, accent_color: Color = Color(1.0, 0.85, 0.2, 1.0)) -> void:
	if label == null or container == null:
		return

	if active_tween and active_tween.is_valid():
		active_tween.kill()

	label.text = message
	label.add_theme_color_override("font_color", accent_color)

	container.modulate.a = 0.0
	active_tween = create_tween()
	active_tween.tween_property(container, "modulate:a", 1.0, 0.15)
	active_tween.tween_interval(1.8)
	active_tween.tween_property(container, "modulate:a", 0.0, 0.3)
