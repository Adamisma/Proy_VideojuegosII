class_name HUD
extends CanvasLayer

## ====================================================================
## Proyecto Cahuide - HUD Reactivo con EventBus y Corazones Incas
## ====================================================================

signal restart_requested
signal main_menu_requested

@onready var left_stats_box: VBoxContainer = $MarginContainer/VBoxContainer/TopBar/VBoxContainer
@onready var right_stats_box: VBoxContainer = $MarginContainer/VBoxContainer/TopBar/VBoxContainer2
@onready var indicador_vida: HBoxContainer = $MarginContainer/VBoxContainer/TopBar/VBoxContainer/IndicadorVida
@onready var score_label: Label = $MarginContainer/VBoxContainer/TopBar/VBoxContainer/IndicadorScore/Label
@onready var kills_label: Label = $MarginContainer/VBoxContainer/TopBar/VBoxContainer2/KillsLabel
@onready var relic_label: Label = $MarginContainer/VBoxContainer/TopBar/VBoxContainer2/RelicLabel
@onready var objective_label: Label = get_node_or_null("MarginContainer/VBoxContainer/ObjectiveBox/ObjectiveLabel") if has_node("MarginContainer/VBoxContainer/ObjectiveBox/ObjectiveLabel") else get_node_or_null("MarginContainer/VBoxContainer/ObjectiveLabel")
@onready var weapon_indicator: Label = get_node_or_null("MarginContainer/VBoxContainer/TopBar/VBoxContainer/WeaponLabel")

@onready var game_over_panel: PanelContainer = $GameOverPanel
@onready var victory_panel: PanelContainer = $VictoryPanel

var _enemies_defeated: int = 0
var _score: int = 0
var partner_label: Label = null
var ping_label: Label = null
var seals_label: Label = null
var _boss_panel: PanelContainer = null
var _boss_name_label: Label = null
var _boss_bar: ProgressBar = null


func _ready() -> void:
	if game_over_panel:
		game_over_panel.visible = false
	if victory_panel:
		victory_panel.visible = false

	# Inicializar la barra de vida llena por defecto (20 HP = 10 corazones completos)
	update_health(20, 20)

	# Si no existe nodo dedicado de arma, crearlo dinámicamente en TopBar
	if weapon_indicator == null:
		weapon_indicator = Label.new()
		weapon_indicator.name = "WeaponLabel"
		weapon_indicator.add_theme_font_size_override("font_size", 12)
		weapon_indicator.add_theme_color_override("font_color", Color(0.4, 0.85, 1.0))
		$MarginContainer/VBoxContainer/TopBar/VBoxContainer.add_child(weapon_indicator)
	update_weapon_display("Piedra Ancestral")

	# Conexión reactiva con EventBus
	if EventBus:
		EventBus.player_damaged.connect(update_health)
		EventBus.player_died.connect(_on_eventbus_player_died)
		EventBus.score_changed.connect(update_score)
		EventBus.enemy_defeated.connect(_on_eventbus_enemy_defeated)
		EventBus.relic_collected.connect(update_relics_count)
		EventBus.ranged_weapon_swapped.connect(update_weapon_display)

	# Inicializar con GameState si existe
	if GameState:
		update_score(GameState.score)
		_enemies_defeated = GameState.enemies_killed
		_update_kills_label()

	var controls_hint := get_node_or_null("MarginContainer/VBoxContainer/ControlsHint") as Label
	var is_mobile := OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") or DisplayServer.is_touchscreen_available()
	if controls_hint:
		if is_mobile:
			controls_hint.text = "🎮 Controles táctiles activos en pantalla"
		else:
			controls_hint.text = "[A/D] Mover | [Espacio] Saltar | [Shift] Dash | [J] Ataque | [K] Disparo | [E] Arma | [P / Esc] Pausa | [F1] Táctil"

	# Botones de Game Over y Victoria con soporte táctil móvil y SFX
	var btn_restart := get_node_or_null("GameOverPanel/VBoxContainer/HBoxContainer/BtnRestart") as Button
	if btn_restart:
		btn_restart.pressed.connect(_on_restart_pressed)
		UIHelpers.setup_button(btn_restart)
	var btn_menu := get_node_or_null("GameOverPanel/VBoxContainer/HBoxContainer/BtnMenu") as Button
	if btn_menu:
		btn_menu.pressed.connect(_on_menu_pressed)
		UIHelpers.setup_button(btn_menu)

	var btn_v_restart := get_node_or_null("VictoryPanel/VBoxContainer/HBoxContainer/BtnVictoryRestart") as Button
	if btn_v_restart:
		btn_v_restart.pressed.connect(_on_victory_restart_pressed)
		UIHelpers.setup_button(btn_v_restart)
	var btn_v_menu := get_node_or_null("VictoryPanel/VBoxContainer/HBoxContainer/BtnVictoryMenu") as Button
	if btn_v_menu:
		btn_v_menu.pressed.connect(_on_menu_pressed)
		UIHelpers.setup_button(btn_v_menu)

	# Indicador de compañero en modo Multijugador LAN (US-05)
	_setup_lan_partner_indicator()

	# Estilizado Inca de alta legibilidad para placas de puntuación y textos
	_apply_inca_hud_styling()


func _exit_tree() -> void:
	if EventBus:
		if EventBus.player_damaged.is_connected(update_health):
			EventBus.player_damaged.disconnect(update_health)
		if EventBus.player_died.is_connected(_on_eventbus_player_died):
			EventBus.player_died.disconnect(_on_eventbus_player_died)
		if EventBus.score_changed.is_connected(update_score):
			EventBus.score_changed.disconnect(update_score)
		if EventBus.enemy_defeated.is_connected(_on_eventbus_enemy_defeated):
			EventBus.enemy_defeated.disconnect(_on_eventbus_enemy_defeated)
		if EventBus.relic_collected.is_connected(update_relics_count):
			EventBus.relic_collected.disconnect(update_relics_count)
		if EventBus.ranged_weapon_swapped.is_connected(update_weapon_display):
			EventBus.ranged_weapon_swapped.disconnect(update_weapon_display)
	if NetworkManager:
		if NetworkManager.partner_health_updated.is_connected(_on_partner_health_updated):
			NetworkManager.partner_health_updated.disconnect(_on_partner_health_updated)
		if NetworkManager.peer_left_match.is_connected(_on_partner_disconnected):
			NetworkManager.peer_left_match.disconnect(_on_partner_disconnected)
		if NetworkManager.latency_updated.is_connected(_on_latency_updated):
			NetworkManager.latency_updated.disconnect(_on_latency_updated)


func _on_eventbus_player_died() -> void:
	if NetworkManager and NetworkManager.is_multiplayer_active():
		return
	show_game_over()


func _on_eventbus_enemy_defeated(_pts: int) -> void:
	add_enemy_defeated()


func _setup_lan_partner_indicator() -> void:
	if NetworkManager == null or not NetworkManager.is_multiplayer_active():
		return

	partner_label = Label.new()
	partner_label.name = "PartnerStatusLabel"
	partner_label.add_theme_font_size_override("font_size", 13)
	partner_label.add_theme_color_override("font_color", Color(0.45, 0.95, 0.85))
	left_stats_box.add_child(partner_label)

	var my_id := NetworkManager.get_local_peer_id()
	var partner_id := -1
	for pid in NetworkManager.get_ordered_peer_ids():
		if pid != my_id:
			partner_id = pid
			break

	if partner_id != -1:
		var info: Dictionary = NetworkManager.get_player_info(partner_id)
		var char_data: Dictionary = NetworkManager.get_character_data(str(info.get("character", "cahuide")))
		var max_hp := int(char_data.get("max_health", 20))
		partner_label.text = "🤝 %s (%s): ❤️ %d/%d" % [
			str(info.get("name", "Compañero")),
			str(char_data.get("short", "Cahuide")),
			max_hp / 2,
			max_hp / 2
		]
	else:
		partner_label.text = "🤝 Modo LAN (Solo)"

	# Indicador de ping / latencia de red
	ping_label = Label.new()
	ping_label.name = "LanPingLabel"
	ping_label.add_theme_font_size_override("font_size", 11)
	if multiplayer.is_server():
		ping_label.text = "📶 LAN: Host (0 ms)"
		ping_label.add_theme_color_override("font_color", Color(0.3, 1.0, 0.45))
	else:
		ping_label.text = "📶 LAN: Conectando..."
		ping_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
		if not NetworkManager.latency_updated.is_connected(_on_latency_updated):
			NetworkManager.latency_updated.connect(_on_latency_updated)
	left_stats_box.add_child(ping_label)

	if not NetworkManager.partner_health_updated.is_connected(_on_partner_health_updated):
		NetworkManager.partner_health_updated.connect(_on_partner_health_updated)
	if not NetworkManager.peer_left_match.is_connected(_on_partner_disconnected):
		NetworkManager.peer_left_match.connect(_on_partner_disconnected)


func _on_latency_updated(rtt: int) -> void:
	if ping_label == null:
		return
	var col := Color(0.3, 1.0, 0.45) if rtt < 50 else (Color(1.0, 0.85, 0.25) if rtt < 110 else Color(1.0, 0.4, 0.35))
	ping_label.text = "📶 LAN: %d ms" % rtt
	ping_label.add_theme_color_override("font_color", col)


func _on_partner_health_updated(peer_id: int, current_hp: int, max_hp: int, is_dead_flag: bool) -> void:
	if partner_label == null or NetworkManager == null:
		return
	var info: Dictionary = NetworkManager.get_player_info(peer_id)
	var char_data: Dictionary = NetworkManager.get_character_data(str(info.get("character", "cahuide")))
	var p_name := str(info.get("name", "Compañero"))
	var c_short := str(char_data.get("short", "Cahuide"))
	if is_dead_flag or current_hp <= 0:
		partner_label.text = "🤝 %s (%s): 💀 Caído (Reapareciendo...)" % [p_name, c_short]
		partner_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
	else:
		var hearts_cur := float(current_hp) / 2.0
		var hearts_max := int(max_hp / 2)
		partner_label.text = "🤝 %s (%s): ❤️ %.1f/%d" % [p_name, c_short, hearts_cur, hearts_max]
		partner_label.add_theme_color_override("font_color", Color(0.45, 0.95, 0.85))


func _on_partner_disconnected(_peer_id: int, player_name: String) -> void:
	if partner_label:
		partner_label.text = "⚠️ %s desconectado" % player_name
		partner_label.add_theme_color_override("font_color", Color(1.0, 0.65, 0.35))


func _on_victory_restart_pressed() -> void:
	if NetworkManager and NetworkManager.is_multiplayer_active():
		if multiplayer.is_server():
			NetworkManager.host_broadcast_level_change(&"level_01")
		return
	if SceneFlow:
		SceneFlow.go_to_level(&"level_01", 0.4)
	else:
		get_tree().change_scene_to_file("res://scenes/levels/level_01.tscn")


func bind_player(player_node: Node) -> void:
	if player_node == null:
		return
	if "health" in player_node and "max_health" in player_node:
		update_health(player_node.health, player_node.max_health)
	if player_node.has_signal("health_changed") and not player_node.health_changed.is_connected(update_health):
		player_node.health_changed.connect(update_health)
	var is_lan := NetworkManager != null and NetworkManager.is_multiplayer_active()
	if not is_lan and player_node.has_signal("player_died") and not player_node.player_died.is_connected(show_game_over):
		player_node.player_died.connect(show_game_over)


func set_objective_text(text: String) -> void:
	if objective_label:
		objective_label.text = text


func update_seals_count(current_seals: int, required_seals: int) -> void:
	if required_seals <= 0:
		if seals_label:
			seals_label.visible = false
		return
	if seals_label == null:
		seals_label = Label.new()
		seals_label.name = "SealsLabel"
		seals_label.add_theme_font_size_override("font_size", 15)
		seals_label.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.02, 0.96))
		seals_label.add_theme_constant_override("outline_size", 4)
		if right_stats_box:
			right_stats_box.add_child(seals_label)
	seals_label.visible = true
	if current_seals >= required_seals:
		seals_label.text = "🔓 Sellos Solares: %d/%d" % [current_seals, required_seals]
		seals_label.add_theme_color_override("font_color", Color(0.45, 1.0, 0.65))
	else:
		seals_label.text = "🔷 Sellos Solares: %d/%d" % [current_seals, required_seals]
		seals_label.add_theme_color_override("font_color", Color(0.65, 0.90, 1.0))


func show_boss_bar(boss_name: String, current_hp: int, max_hp: int) -> void:
	if _boss_panel == null:
		_boss_panel = PanelContainer.new()
		_boss_panel.name = "BossHealthPanel"
		_boss_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_boss_panel.offset_left = -240.0
		_boss_panel.offset_right = 240.0
		_boss_panel.offset_top = -86.0
		_boss_panel.offset_bottom = -22.0

		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.12, 0.08, 0.07, 0.92)
		bg.border_color = Color(0.95, 0.72, 0.22, 0.95)
		bg.set_border_width_all(2)
		bg.set_corner_radius_all(6)
		bg.content_margin_left = 14
		bg.content_margin_right = 14
		bg.content_margin_top = 8
		bg.content_margin_bottom = 10
		_boss_panel.add_theme_stylebox_override("panel", bg)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 6)
		_boss_panel.add_child(vbox)

		_boss_name_label = Label.new()
		_boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_boss_name_label.add_theme_font_size_override("font_size", 15)
		_boss_name_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.32))
		vbox.add_child(_boss_name_label)

		_boss_bar = ProgressBar.new()
		_boss_bar.custom_minimum_size = Vector2(440, 18)
		_boss_bar.show_percentage = false
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(0.88, 0.18, 0.14, 1.0)
		fill.set_corner_radius_all(4)
		var track := StyleBoxFlat.new()
		track.bg_color = Color(0.20, 0.16, 0.16, 1.0)
		track.set_corner_radius_all(4)
		_boss_bar.add_theme_stylebox_override("fill", fill)
		_boss_bar.add_theme_stylebox_override("background", track)
		vbox.add_child(_boss_bar)

		add_child(_boss_panel)

	_boss_name_label.text = "⚔️ JEFE: %s" % boss_name.to_upper()
	_boss_bar.max_value = max_hp
	_boss_bar.value = 0.0
	_boss_panel.visible = true
	# Animación de llenado estilo Mega Man X
	var tween := create_tween()
	tween.tween_property(_boss_bar, "value", float(current_hp), 0.75)


func update_boss_health(current_hp: int, max_hp: int) -> void:
	if _boss_bar == null:
		return
	_boss_bar.max_value = max_hp
	var tween := create_tween()
	tween.tween_property(_boss_bar, "value", float(maxi(0, current_hp)), 0.14)


func _apply_inca_hud_styling() -> void:
	# Envolver paneles de estadísticas en placas de piedra oscura con borde dorado
	_wrap_in_stone_plaque(left_stats_box, "LeftStatsPlaque")
	_wrap_in_stone_plaque(right_stats_box, "RightStatsPlaque")

	if left_stats_box:
		left_stats_box.add_theme_constant_override("separation", 5)
	if right_stats_box:
		right_stats_box.add_theme_constant_override("separation", 5)

	if score_label:
		score_label.add_theme_font_size_override("font_size", 18)
		score_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.30))
		score_label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.03, 0.96))
		score_label.add_theme_constant_override("outline_size", 4)

	if kills_label:
		kills_label.add_theme_font_size_override("font_size", 15)
		kills_label.add_theme_color_override("font_color", Color(0.98, 0.93, 0.82))
		kills_label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.03, 0.96))
		kills_label.add_theme_constant_override("outline_size", 4)

	if relic_label:
		relic_label.add_theme_font_size_override("font_size", 15)
		relic_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.36))
		relic_label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.03, 0.96))
		relic_label.add_theme_constant_override("outline_size", 4)

	if weapon_indicator:
		weapon_indicator.add_theme_font_size_override("font_size", 13)
		weapon_indicator.add_theme_color_override("font_color", Color(0.55, 0.92, 1.0))
		weapon_indicator.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.03, 0.96))
		weapon_indicator.add_theme_constant_override("outline_size", 4)

	if objective_label:
		objective_label.add_theme_font_size_override("font_size", 14)
		objective_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.76))

	var controls_hint := get_node_or_null("MarginContainer/VBoxContainer/ControlsHint") as Label
	if controls_hint:
		controls_hint.add_theme_font_size_override("font_size", 12)
		controls_hint.add_theme_color_override("font_color", Color(0.94, 0.90, 0.80, 0.92))
		controls_hint.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.02, 0.95))
		controls_hint.add_theme_constant_override("outline_size", 3)


func _wrap_in_stone_plaque(box: Control, plaque_name: String) -> void:
	if box == null or box.get_parent() == null:
		return
	var parent := box.get_parent()
	if parent is PanelContainer:
		return
	var idx := box.get_index()
	var plaque := PanelContainer.new()
	plaque.name = plaque_name
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.08, 0.07, 0.80)
	sb.border_color = Color(0.88, 0.70, 0.25, 0.88)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 2)
	plaque.add_theme_stylebox_override("panel", sb)

	parent.remove_child(box)
	plaque.add_child(box)
	parent.add_child(plaque)
	parent.move_child(plaque, idx)


func hide_boss_bar() -> void:
	if _boss_panel:
		_boss_panel.visible = false


func update_health(current_health: int, _max_health: int = 20) -> void:
	if not indicador_vida:
		return

	var corazones := indicador_vida.get_children()
	for i in range(corazones.size()):
		var heart := corazones[i] as TextureProgressBar
		if heart:
			# Cada corazón maneja 2 puntos de salud (0 = vacío, 1 = medio, 2 = lleno)
			var heart_value := clampi(current_health - (i * 2), 0, 2)
			heart.value = heart_value


func update_weapon_display(weapon_name: String) -> void:
	if weapon_indicator:
		var is_mobile := OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
		var hint := " [🔄]" if is_mobile else " [E]"
		weapon_indicator.text = "ARMA DISTANCIA: %s%s" % [weapon_name, hint]


func update_relics_count(remaining: int, total: int) -> void:
	if relic_label:
		relic_label.text = "Reliquias: %d / %d" % [total - remaining, total]


func update_score(new_score: int) -> void:
	_score = new_score
	if score_label:
		score_label.text = "SCORE %d" % _score


func add_score(amount: int) -> void:
	_score += amount
	update_score(_score)


func add_enemy_defeated() -> void:
	_enemies_defeated += 1
	_update_kills_label()


func _update_kills_label() -> void:
	if kills_label:
		kills_label.text = "Enemigos Derrotados: %d" % _enemies_defeated


func show_game_over() -> void:
	if game_over_panel:
		game_over_panel.visible = true


func show_victory(show_buttons: bool = true) -> void:
	if not victory_panel:
		return

	_populate_victory_grade(show_buttons)
	victory_panel.visible = true

	var btn_restart := get_node_or_null("VictoryPanel/VBoxContainer/HBoxContainer/BtnVictoryRestart")
	var btn_menu := get_node_or_null("VictoryPanel/VBoxContainer/HBoxContainer/BtnVictoryMenu")

	if btn_restart:
		btn_restart.visible = show_buttons

	if btn_menu:
		btn_menu.visible = show_buttons

	# Animación suave de entrada de la pantalla final
	victory_panel.modulate.a = 0.0
	victory_panel.pivot_offset = victory_panel.size * 0.5
	victory_panel.scale = Vector2(0.88, 0.88)
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(victory_panel, "modulate:a", 1.0, 0.35)
	tween.tween_property(victory_panel, "scale", Vector2.ONE, 0.42)


func _populate_victory_grade(is_final_screen: bool) -> void:
	var vbox := get_node_or_null("VictoryPanel/VBoxContainer") as VBoxContainer
	if vbox == null:
		return

	var final_score: int = maxi(_score, GameState.score if GameState else 0)
	var final_kills: int = maxi(_enemies_defeated, GameState.enemies_killed if GameState else 0)
	var final_relics: int = GameState.collected_relics.size() if GameState else 0

	var rank_name: String = "BRONCE"
	var rank_title: String = "EXPLORADOR ANDINO"
	var rank_stars: String = "★ ☆ ☆"
	var rank_color := Color(0.86, 0.54, 0.28, 1.0)
	var rank_icon := "🥉"

	if final_score >= 4500:
		rank_name = "ORO"
		rank_title = "GUERRERO DEL INTI"
		rank_stars = "★ ★ ★"
		rank_color = Color(1.0, 0.86, 0.22, 1.0)
		rank_icon = "🥇"
	elif final_score >= 2500:
		rank_name = "PLATA"
		rank_title = "DEFENSOR DE SACSAYHUAMÁN"
		rank_stars = "★ ★ ☆"
		rank_color = Color(0.84, 0.90, 0.98, 1.0)
		rank_icon = "🥈"

	# Ajustar tamaño del panel para la tarjeta de calificación
	victory_panel.offset_left = -310.0
	victory_panel.offset_right = 310.0
	victory_panel.offset_top = -225.0
	victory_panel.offset_bottom = 225.0

	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.10, 0.08, 0.07, 0.96)
	panel_sb.border_color = rank_color
	panel_sb.set_border_width_all(3)
	panel_sb.border_width_bottom = 5
	panel_sb.set_corner_radius_all(12)
	panel_sb.content_margin_left = 26
	panel_sb.content_margin_right = 26
	panel_sb.content_margin_top = 22
	panel_sb.content_margin_bottom = 22
	panel_sb.shadow_color = Color(0, 0, 0, 0.78)
	panel_sb.shadow_size = 12
	victory_panel.add_theme_stylebox_override("panel", panel_sb)

	var grade_box := vbox.get_node_or_null("VictoryGradeCard") as PanelContainer
	if grade_box == null:
		grade_box = PanelContainer.new()
		grade_box.name = "VictoryGradeCard"
		var inner_vbox := VBoxContainer.new()
		inner_vbox.name = "GradeVBox"
		inner_vbox.add_theme_constant_override("separation", 6)
		grade_box.add_child(inner_vbox)

		var lbl_stars := Label.new()
		lbl_stars.name = "StarsLabel"
		lbl_stars.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_stars.add_theme_font_size_override("font_size", 28)
		inner_vbox.add_child(lbl_stars)

		var lbl_rank := Label.new()
		lbl_rank.name = "RankLabel"
		lbl_rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_rank.add_theme_font_size_override("font_size", 22)
		inner_vbox.add_child(lbl_rank)

		var lbl_title := Label.new()
		lbl_title.name = "RankSubtitle"
		lbl_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_title.add_theme_font_size_override("font_size", 13)
		inner_vbox.add_child(lbl_title)

		var sep := HSeparator.new()
		inner_vbox.add_child(sep)

		var lbl_stats := Label.new()
		lbl_stats.name = "StatsSummary"
		lbl_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_stats.add_theme_font_size_override("font_size", 14)
		inner_vbox.add_child(lbl_stats)

		var lbl_scale := Label.new()
		lbl_scale.name = "ScaleHint"
		lbl_scale.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_scale.add_theme_font_size_override("font_size", 11)
		lbl_scale.add_theme_color_override("font_color", Color(0.76, 0.74, 0.68, 0.9))
		inner_vbox.add_child(lbl_scale)

		vbox.add_child(grade_box)
		# Colocar justo encima de los botones (índice 2)
		vbox.move_child(grade_box, mini(2, vbox.get_child_count() - 1))

	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = Color(0.15, 0.12, 0.10, 0.92)
	card_sb.border_color = Color(rank_color.r, rank_color.g, rank_color.b, 0.75)
	card_sb.set_border_width_all(2)
	card_sb.set_corner_radius_all(8)
	card_sb.content_margin_left = 16
	card_sb.content_margin_right = 16
	card_sb.content_margin_top = 12
	card_sb.content_margin_bottom = 12
	grade_box.add_theme_stylebox_override("panel", card_sb)
	grade_box.visible = is_final_screen

	var g_vbox := grade_box.get_node("GradeVBox")
	var stars_lbl := g_vbox.get_node("StarsLabel") as Label
	stars_lbl.text = rank_stars
	stars_lbl.add_theme_color_override("font_color", rank_color)

	var rank_lbl := g_vbox.get_node("RankLabel") as Label
	rank_lbl.text = "%s CALIFICACIÓN: %s" % [rank_icon, rank_name]
	rank_lbl.add_theme_color_override("font_color", rank_color)

	var title_lbl := g_vbox.get_node("RankSubtitle") as Label
	title_lbl.text = "« %s »" % rank_title
	title_lbl.add_theme_color_override("font_color", Color(0.96, 0.92, 0.80))

	var stats_lbl := g_vbox.get_node("StatsSummary") as Label
	stats_lbl.text = "★ PUNTUACIÓN FINAL: %d\n⚔️ ENEMIGOS ABATIDOS: %d   |   🏛️ RELIQUIAS: %d" % [final_score, final_kills, final_relics]
	stats_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78))

	var scale_lbl := g_vbox.get_node("ScaleHint") as Label
	scale_lbl.text = "Bronce < 2500   ·   Plata 2500 - 4499   ·   Oro 4500+"


func _on_restart_pressed() -> void:
	restart_requested.emit()
	if SceneFlow:
		SceneFlow.reload_current()
	else:
		get_tree().reload_current_scene()


func _on_menu_pressed() -> void:
	main_menu_requested.emit()
	if NetworkManager and NetworkManager.is_lan_session:
		NetworkManager.disconnect_session(false)
	if SceneFlow:
		SceneFlow.change_to("res://scenes/ui/main_menu.tscn", 0.35)
	else:
		get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
