class_name UIHelpers
extends RefCounted

## ====================================================================
## Proyecto Cahuide - Utilidades Compartidas de Interfaz (UIHelpers)
## ====================================================================
## Elimina duplicación de soporte táctil móvil y conecta feedback sonoro
## de botones de forma centralizada.

const _META_LAST_PRESS: StringName = &"_ui_last_press_ms"
const _META_TOUCH_WIRED: StringName = &"_ui_touch_wired"
const _META_SFX_WIRED: StringName = &"_ui_sfx_wired"


## Habilita respuesta táctil directa en dispositivos móviles (evita fallos de
## emulación de mouse en Android) y opcionalmente reproduce sonido de clic.
static func setup_button(btn: BaseButton, with_click_sfx: bool = true) -> void:
	if btn == null:
		return
	if with_click_sfx:
		connect_click_sfx(btn)
	make_touch_friendly(btn)


static func connect_click_sfx(btn: BaseButton) -> void:
	if btn == null or btn.has_meta(_META_SFX_WIRED):
		return
	btn.set_meta(_META_SFX_WIRED, true)
	btn.pressed.connect(func() -> void:
		if AudioManager:
			AudioManager.play_sfx_named(&"ui_click")
	)


static func make_touch_friendly(btn: BaseButton) -> void:
	if btn == null or btn.has_meta(_META_TOUCH_WIRED):
		return
	if not (OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")):
		return

	btn.set_meta(_META_TOUCH_WIRED, true)
	btn.pressed.connect(func() -> void:
		btn.set_meta(_META_LAST_PRESS, Time.get_ticks_msec())
	)
	btn.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventScreenTouch and not event.pressed:
			var now := Time.get_ticks_msec()
			var last: int = int(btn.get_meta(_META_LAST_PRESS, -99999))
			if now - last > 300:
				btn.set_meta(_META_LAST_PRESS, now)
				if not btn.disabled and Rect2(Vector2.ZERO, btn.size).has_point(event.position):
					btn.accept_event()
					btn.pressed.emit()
	)
