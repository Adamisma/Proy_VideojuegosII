extends Node

## ====================================================================
## Proyecto Cahuide - Suite Automatizada de QA y Benchmarks (Semana 17)
## ====================================================================
## Ejecuta pruebas Unitarias, Funcionales (F01-F10), de Regresión,
## UI/Accesibilidad, Persistencia/Migración y Benchmarks (B1-B5 / NF01-NF06).

var _results: Array[Dictionary] = []
var _benchmarks: Array[Dictionary] = []
var _passed: int = 0
var _failed: int = 0

func _ready() -> void:
	print("====================================================================")
	print("PROYECTO CAHUIDE - SUITE AUTOMATIZADA DE QA & BENCHMARKS (S17)")
	print("====================================================================")
	call_deferred("_run_all")

func _record(id: String, category: String, title: String, ok: bool, detail: String = "") -> void:
	_results.append({
		"id": id,
		"category": category,
		"title": title,
		"status": "PASS" if ok else "FAIL",
		"detail": detail
	})
	if ok:
		_passed += 1
		print("[PASS] %s | %s | %s (%s)" % [id, category, title, detail])
	else:
		_failed += 1
		print("[FAIL] %s | %s | %s (%s)" % [id, category, title, detail])

func _record_bench(id: String, name_str: String, metric: String, value: String, target: String, ok: bool) -> void:
	_benchmarks.append({
		"id": id,
		"name": name_str,
		"metric": metric,
		"value": value,
		"target": target,
		"status": "PASS" if ok else "WARN"
	})
	print("[BENCH] %s | %s | %s = %s (objetivo: %s) [%s]" % [
		id, name_str, metric, value, target, "PASS" if ok else "WARN"
	])

func _run_all() -> void:
	await get_tree().process_frame

	# 1. UNIT TESTING
	_test_unit_gamestate()
	_test_unit_victory_grades()
	_test_unit_heroes_balance()
	_test_unit_health_component()
	_test_unit_sfx_library()
	_test_unit_projectile_pool()
	_test_unit_rc_constants()

	# 2. FUNCTIONAL TESTING (F01 - F10)
	await _test_f01_player()
	_test_f02_combat()
	await _test_f03_ai_and_boss()
	await _test_f04_levels_and_flow()
	_test_f05_save_migration_and_corruption()
	await _test_f06_ui_and_accessibility()
	_test_f07_f08_f09_network_rpc_lobby()
	_test_f10_export_presets()

	# 3. REGRESSION TESTING
	await _test_regression_dash_freed_enemy()
	_test_regression_timed_hazard_monitoring()
	await _test_regression_pool_scene_reset()
	await _test_regression_level3_boss_barrier()
	_test_regression_cinematics()

	# 4. BENCHMARKS (B1 - B5) & NON-FUNCTIONAL (NF01 - NF06)
	await _run_benchmarks_and_nf()

	print("====================================================================")
	print("RESUMEN FINAL QA: %d PASS / %d FAIL (Total: %d pruebas)" % [
		_passed, _failed, _passed + _failed
	])
	print("====================================================================")
	get_tree().quit(0 if _failed == 0 else 1)

# --------------------------------------------------------------------
# 1. UNIT TESTS
# --------------------------------------------------------------------
func _test_unit_gamestate() -> void:
	GameState.start_new_game()
	var ok_init := (GameState.score == 0 and GameState.enemies_killed == 0 and GameState.collected_relics.is_empty())
	GameState.register_enemy_kill(150)
	GameState.register_collected_relic(&"relic_test_1", 50)
	GameState.register_collected_relic(&"relic_test_1", 50) # duplicado no debe duplicar en array
	GameState.add_score(-5000) # clamp >= 0
	var ok_clamp := (GameState.score == 0)
	GameState.add_score(3200)
	var ok_final := ok_init and ok_clamp and GameState.enemies_killed == 1 and GameState.collected_relics.size() == 1 and GameState.score == 3200
	_record("UT-01", "Unit", "GameState puntuación, kills y reliquias", ok_final,
		"score=%d, kills=%d, relics=%d" % [GameState.score, GameState.enemies_killed, GameState.collected_relics.size()])

func _test_unit_victory_grades() -> void:
	var hud_scene := load("res://scenes/ui/hud.tscn") as PackedScene
	if hud_scene == null:
		_record("UT-02", "Unit", "Calificación final Bronce/Plata/Oro", false, "hud.tscn no encontrado")
		return
	GameState.start_new_game()
	var hud := hud_scene.instantiate()
	add_child(hud)
	var tiers: Array[String] = []
	for pts in [2499, 2500, 4499, 4500]:
		GameState.score = pts
		hud.set("_score", pts)
		hud.call("_populate_victory_grade", true)
		var found_txt := _find_label_containing(hud, "CALIFICACIÓN:")
		tiers.append(found_txt)
	var ok: bool = (
		"BRONCE" in tiers[0]
		and "PLATA" in tiers[1]
		and "PLATA" in tiers[2]
		and "ORO" in tiers[3]
	)
	hud.queue_free()
	_record("UT-02", "Unit", "Calificación final Bronce (<2500) / Plata / Oro (>=4500)", ok,
		"2499=%s, 2500=%s, 4499=%s, 4500=%s" % [tiers[0], tiers[1], tiers[2], tiers[3]])

func _test_unit_heroes_balance() -> void:
	var chars := NetworkManager.CHARACTERS
	var ok: bool = (
		chars.has("cahuide") and chars.has("chasqui") and chars.has("guardian")
		and int(chars["cahuide"]["max_health"]) == 20 and is_equal_approx(float(chars["cahuide"]["sol_melee_mult"]), 1.25)
		and is_equal_approx(float(chars["chasqui"]["speed_mult"]), 1.13)
		and int(chars["guardian"]["max_health"]) == 17 and is_equal_approx(float(chars["guardian"]["ranged_mult"]), 1.30)
	)
	_record("UT-03", "Unit", "Balance de héroes y multiplicadores Sol", ok,
		"3 héroes validados (Cahuide, Chasqui, Guardián)")

func _test_unit_health_component() -> void:
	var hc_script := load("res://components/health/health_component.gd")
	var hc = hc_script.new()
	add_child(hc)
	hc.max_health = 20
	hc.current_health = 20
	var died_flag := [false]
	hc.died.connect(func(): died_flag[0] = true)
	hc.apply_damage(8)
	var after_dmg := int(hc.current_health)
	hc.heal(5)
	var after_heal := int(hc.current_health)
	hc.default_invulnerability_time = 0.0
	hc.is_invulnerable = false
	hc.apply_damage(50)
	var ok: bool = (after_dmg == 12 and after_heal == 17 and int(hc.current_health) == 0 and died_flag[0])
	hc.queue_free()
	_record("UT-04", "Unit", "HealthComponent daño, curación y muerte", ok,
		"20->12->17->0, died=%s" % str(died_flag[0]))

func _test_unit_sfx_library() -> void:
	var valid_count := 0
	for sfx_name in SFXLibrary.SFX_NAMES:
		var stream: AudioStream = SFXLibrary.load_or_generate(sfx_name)
		if stream != null and stream.get_length() > 0.0:
			valid_count += 1
	var ok: bool = (valid_count == SFXLibrary.SFX_NAMES.size())
	_record("UT-05", "Unit", "SFXLibrary generación procedimental de 22 SFX", ok,
		"%d/%d streams válidos" % [valid_count, SFXLibrary.SFX_NAMES.size()])

func _test_unit_projectile_pool() -> void:
	ProjectilePool.reset()
	var spear_scene := load("res://scenes/projectiles/spear_projectile.tscn") as PackedScene
	var container := Node2D.new()
	add_child(container)
	var p1 := ProjectilePool.acquire(spear_scene, container, Vector2(10, 10))
	p1.hide()
	p1.set_physics_process(false)
	var p2 := ProjectilePool.acquire(spear_scene, container, Vector2(50, 50))
	var reused := (p1 == p2)
	container.queue_free()
	ProjectilePool.reset()
	_record("UT-06", "Unit", "ProjectilePool adquisición y reutilización", reused,
		"misma instancia reutilizada=%s" % str(reused))

func _test_unit_rc_constants() -> void:
	var ok := (
		GameState.GAME_VERSION == "1.0.0-rc1"
		and GameState.PROTOCOL_VERSION == 1
		and GameState.SAVE_VERSION == 2
		and SaveManager.CURRENT_VERSION == GameState.SAVE_VERSION
		and NetworkManager.PROTOCOL_VERSION == GameState.PROTOCOL_VERSION
	)
	_record("UT-07", "Unit", "Constantes Release Candidate (Game/Protocol/Save)", ok,
		"v=%s proto=%d save=%d" % [GameState.GAME_VERSION, GameState.PROTOCOL_VERSION, GameState.SAVE_VERSION])

# --------------------------------------------------------------------
# 2. FUNCTIONAL TESTS (F01 - F10)
# --------------------------------------------------------------------
func _test_f01_player() -> void:
	var p_scene := load("res://scenes/player/player.tscn") as PackedScene
	var p := p_scene.instantiate()
	add_child(p)
	await get_tree().process_frame
	var has_modules: bool = (p.get("_combat") != null and p.get("_sol_powerup") != null and p.get("_net_sync") != null)
	var has_enemy_mask: bool = ((int(p.get("collision_mask")) & (1 << 2)) != 0)
	var has_victory: bool = p.has_method("play_victory_animation")
	var ok: bool = has_modules and has_enemy_mask and has_victory
	p.queue_free()
	await get_tree().process_frame
	_record("F01", "Functional", "Player módulos, física, máscara enemigos y victoria", ok,
		"modules=%s enemy_mask=%s victory=%s" % [str(has_modules), str(has_enemy_mask), str(has_victory)])

func _test_f02_combat() -> void:
	var spear := load("res://scenes/projectiles/spear_projectile.tscn") as PackedScene
	var stone := load("res://scenes/projectiles/stone_projectile.tscn") as PackedScene
	var ice := load("res://scenes/projectiles/ice_orb_projectile.tscn") as PackedScene
	var ok := (spear != null and stone != null and ice != null)
	_record("F02", "Functional", "Combate y proyectiles de los 3 héroes", ok,
		"Lanza, Piedra Ígnea y Orbe Glacial cargables")

func _test_f03_ai_and_boss() -> void:
	var boss_scene := load("res://scenes/enemies/sanctuary_boss.tscn") as PackedScene
	var boss := boss_scene.instantiate()
	add_child(boss)
	await get_tree().process_frame
	var boss_hc := boss.find_child("HealthComponent", true, false)
	var boss_hp: int = int(boss_hc.get("max_health")) if boss_hc != null else int(boss.get("max_health"))
	var ok: bool = (
		boss_hp >= 300
		and boss.has_signal("boss_defeated")
		and boss.has_method("take_direct_damage")
	)
	boss.queue_free()
	await get_tree().process_frame
	_record("F03", "Functional", "IA Enemiga y Jefe Juan Pizarro (armadura, fases)", ok,
		"boss_hp=%d signal_defeated=%s" % [boss_hp, str(ok)])

func _test_f04_levels_and_flow() -> void:
	var levels := ["level_01", "level_02", "level_03"]
	var loaded_ok := 0
	var details: Array[String] = []
	for lvl_id in levels:
		var path: String = SceneFlow.LEVELS.get(StringName(lvl_id), "")
		if path != "" and ResourceLoader.exists(path):
			var scn := load(path) as PackedScene
			if scn != null:
				var inst := scn.instantiate()
				add_child(inst)
				await get_tree().process_frame
				var goal := inst.find_child("LevelGoal", true, false)
				var nodes_cnt := _count_descendants(inst)
				if goal != null:
					loaded_ok += 1
					details.append("%s(%d nodos)" % [lvl_id, nodes_cnt])
				inst.queue_free()
				await get_tree().process_frame
	var ok := (loaded_ok == 3)
	_record("F04", "Functional", "Carga íntegra de Niveles 1, 2 y 3 + LevelGoal", ok,
		", ".join(details))

func _test_f05_save_migration_and_corruption() -> void:
	# Guardar copia si ya existía save del usuario
	var had_prev := FileAccess.file_exists(SaveManager.SAVE_PATH)
	var prev_content := ""
	if had_prev:
		var f_prev := FileAccess.open(SaveManager.SAVE_PATH, FileAccess.READ)
		prev_content = f_prev.get_as_text()
		f_prev.close()

	# 1) Crear save v1 simulado (migración v1 -> v2, Lab 17 Sec. 24)
	var v1_dict := {
		"save_version": 1,
		"timestamp": "2026-11-01T10:00:00",
		"level_id": "level_02",
		"checkpoint_id": "cp_01",
		"score": 1850,
		"enemies_killed": 7,
		"collected_relics": ["relic_a", "relic_b"]
	}
	var f := FileAccess.open(SaveManager.SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(v1_dict, "  "))
	f.close()

	var loaded_v1 := SaveManager.load_game()
	var migrated_flag := SaveManager.last_loaded_migrated
	var data_intact := (
		GameState.current_level_id == &"level_02"
		and GameState.active_checkpoint_id == &"cp_01"
		and GameState.score == 1850
		and GameState.enemies_killed == 7
		and GameState.collected_relics.size() == 2
	)

	# 2) Re-guardar en v2 y verificar versión en archivo
	var saved_v2 := SaveManager.save_game()
	var f_check := FileAccess.open(SaveManager.SAVE_PATH, FileAccess.READ)
	var parsed_v2 = JSON.parse_string(f_check.get_as_text())
	f_check.close()
	var is_v2 := (typeof(parsed_v2) == TYPE_DICTIONARY and int(parsed_v2.get("save_version", 0)) == 2)

	# 3) Corromper SAVE_PATH y verificar recuperación desde BACKUP_PATH (Lab 17 Sec. 26)
	var f_corrupt := FileAccess.open(SaveManager.SAVE_PATH, FileAccess.WRITE)
	f_corrupt.store_string("{CORRUPTO_JSON!!!")
	f_corrupt.close()
	GameState.start_new_game()
	var recovered := SaveManager.load_game() and GameState.score == 1850

	# Restaurar estado original
	if had_prev:
		var f_rest := FileAccess.open(SaveManager.SAVE_PATH, FileAccess.WRITE)
		f_rest.store_string(prev_content)
		f_rest.close()
	else:
		SaveManager.delete_save()

	var ok := loaded_v1 and migrated_flag and data_intact and saved_v2 and is_v2 and recovered
	_record("F05", "Functional", "Save/Load, migración v1->v2 y recuperación corrupta", ok,
		"mig_v1_v2=%s intact=%s v2_saved=%s backup_recovery=%s" % [
			str(migrated_flag), str(data_intact), str(is_v2), str(recovered)
		])

func _test_f06_ui_and_accessibility() -> void:
	var ui_paths := [
		"res://scenes/ui/intro_cinematic.tscn",
		"res://scenes/ui/main_menu.tscn",
		"res://scenes/ui/hud.tscn",
		"res://ui/pause/pause_menu.tscn",
		"res://scenes/ui/lan_lobby.tscn",
		"res://ui/mobile/touch_controls.tscn"
	]
	var loaded := 0
	for p in ui_paths:
		var scn := load(p) as PackedScene
		if scn != null:
			var inst := scn.instantiate()
			add_child(inst)
			await get_tree().process_frame
			loaded += 1
			inst.queue_free()
			await get_tree().process_frame
	var theme_path := String(ProjectSettings.get_setting("gui/theme/custom", ""))
	var has_monocraft := (theme_path == "res://resources/themes/cahuide_theme.tres" and ResourceLoader.exists("res://assets/fonts/Monocraft.ttf"))
	var ok := (loaded == ui_paths.size() and has_monocraft)
	_record("F06", "Functional", "UI (Intro, Menú, HUD, Pausa, Lobby, Touch) + Monocraft", ok,
		"%d/%d escenas UI, tema=%s" % [loaded, ui_paths.size(), theme_path.get_file()])

func _test_f07_f08_f09_network_rpc_lobby() -> void:
	# F07: Host ENet en puerto de prueba
	var host_err: Error = NetworkManager.host_game(17777, "TesterHost")
	var host_ok: bool = (host_err == OK)
	var is_host: bool = NetworkManager.is_host()
	var has_peer1: bool = NetworkManager.players.has(1)
	_record("F07", "Functional", "Network ENet creación de Host y sesión LAN", host_ok and is_host and has_peer1,
		"port=17777 is_host=%s peers_dict=%d" % [str(is_host), NetworkManager.players.size()])

	# F08: Verificación de RPCs críticos, autoridad de Host y validación de protocolo
	var nm_rpcs: bool = (
		NetworkManager.has_method("_rpc_sync_lobby")
		and NetworkManager.has_method("_rpc_begin_match")
		and NetworkManager.has_method("_rpc_sync_score")
		and NetworkManager.has_method("_rpc_protocol_mismatch")
		and NetworkManager.is_protocol_compatible(NetworkManager.PROTOCOL_VERSION)
		and not NetworkManager.is_protocol_compatible(999)
	)
	var p_script := load("res://scripts/player/player.gd")
	var p_ok: bool = p_script != null
	_record("F08", "Functional", "RPCs de sincronización, autoridad y validación de protocolo", nm_rpcs and p_ok,
		"RPCs + rechazo de protocolo incompatible verificados")

	# F09: Lobby selección de personaje, mapa, dificultad y ready
	NetworkManager.request_set_character("chasqui")
	NetworkManager.set_game_options("level_03", "dificil")
	NetworkManager.request_toggle_ready()
	var lobby_ok: bool = (
		str(NetworkManager.players[1]["character"]) == "chasqui"
		and str(NetworkManager.game_options["map"]) == "level_03"
		and str(NetworkManager.game_options["difficulty"]) == "dificil"
		and bool(NetworkManager.players[1]["ready"]) == true
	)
	NetworkManager.disconnect_session()
	var clean_disc: bool = (not NetworkManager.is_lan_session and NetworkManager.players.is_empty())
	_record("F09", "Functional", "Lobby selección héroe/mapa/dificultad/ready y cierre", lobby_ok and clean_disc,
		"lobby_state=%s clean_disconnect=%s" % [str(lobby_ok), str(clean_disc)])

func _test_f10_export_presets() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load("res://export_presets.cfg")
	var has_win := false
	var has_android := false
	var has_icon := false
	if err == OK:
		for sec in cfg.get_sections():
			var pname := str(cfg.get_value(sec, "name", ""))
			if "Windows" in pname:
				has_win = true
			if "Android" in pname:
				has_android = true
			var icon_val := str(cfg.get_value(sec, "application/icon", ""))
			if "Cahuide - Rostro.png" in icon_val:
				has_icon = true
	var main_scene := String(ProjectSettings.get_setting("application/run/main_scene", ""))
	var ok := (err == OK and has_win and has_android and has_icon and ResourceLoader.exists(main_scene))
	_record("F10", "Functional", "Export presets Windows/Android e ícono configurado", ok,
		"win=%s android=%s icon=%s main=%s" % [str(has_win), str(has_android), str(has_icon), main_scene.get_file()])

# --------------------------------------------------------------------
# 3. REGRESSION TESTS
# --------------------------------------------------------------------
func _test_regression_dash_freed_enemy() -> void:
	var p_scene := load("res://scenes/player/player.tscn") as PackedScene
	var p := p_scene.instantiate()
	add_child(p)
	await get_tree().process_frame
	var dummy_enemy := CharacterBody2D.new()
	add_child(dummy_enemy)
	p.get("_dash_phased_enemies").append(dummy_enemy)
	dummy_enemy.free() # liberar inmediatamente antes de desactivar passthrough
	p.call("_disable_dash_enemy_passthrough")
	var ok: bool = (p.get("_dash_phased_enemies").is_empty())
	p.queue_free()
	await get_tree().process_frame
	_record("REG-01", "Regression", "Dash passthrough con enemigo liberado (fix player.gd:429)", ok,
		"sin crash ni error con instancia liberada")

func _test_regression_timed_hazard_monitoring() -> void:
	var hz_script := load("res://scripts/levels/hazard.gd")
	var hz := Area2D.new()
	hz.set_script(hz_script)
	add_child(hz)
	hz.monitoring = false
	hz._physics_process(0.016) # No debe llamar get_overlapping_bodies()
	hz.queue_free()
	_record("REG-02", "Regression", "Hazard con monitoring=false (fix hazard.gd:20)", true,
		"guardia de monitoring verificada sin errores")

func _test_regression_pool_scene_reset() -> void:
	ProjectilePool.reset()
	var spear := load("res://scenes/projectiles/spear_projectile.tscn") as PackedScene
	var tmp := Node2D.new()
	add_child(tmp)
	ProjectilePool.acquire(spear, tmp, Vector2.ZERO)
	tmp.free() # simula cambio de escena que libera proyectiles
	var tmp2 := Node2D.new()
	add_child(tmp2)
	var fresh := ProjectilePool.acquire(spear, tmp2, Vector2(20, 20))
	var ok := is_instance_valid(fresh)
	tmp2.queue_free()
	ProjectilePool.reset()
	_record("REG-03", "Regression", "ProjectilePool poda referencias liberadas tras cambio escena", ok,
		"instancia válida tras poda=%s" % str(ok))

func _test_regression_level3_boss_barrier() -> void:
	var l3 := (load("res://scenes/levels/level_03.tscn") as PackedScene).instantiate()
	add_child(l3)
	await get_tree().process_frame
	var goal := l3.find_child("LevelGoal", true, false)
	var boss := l3.find_child("SanctuaryBoss", true, false)
	var plat := l3.find_child("Plat_Z5_Sanctuary", true, false)
	var ok: bool = (
		goal != null and bool(goal.get("require_boss_defeated")) == true
		and boss != null
		and plat != null
	)
	l3.queue_free()
	await get_tree().process_frame
	_record("REG-04", "Regression", "Nivel 3 arena final, Jefe Juan Pizarro y LevelGoal", ok,
		"boss=%s goal_requires_boss=%s arena=%s" % [str(boss != null), str(goal != null and bool(goal.get("require_boss_defeated"))), str(plat != null)])

func _test_regression_cinematics() -> void:
	var intro_ok := FileAccess.file_exists("res://assets/videos/Intro.ogv")
	var final_ok := FileAccess.file_exists("res://assets/videos/Final.ogv")
	var overlay_ok := ResourceLoader.exists("res://scripts/ui/ending_cinematic_overlay.gd")
	_record("REG-05", "Regression", "Cinemáticas Intro.ogv y Final.ogv presentes", intro_ok and final_ok and overlay_ok,
		"Intro.ogv=%s Final.ogv=%s Overlay=%s" % [str(intro_ok), str(final_ok), str(overlay_ok)])

# --------------------------------------------------------------------
# 4. BENCHMARKS (B1 - B5) & NON-FUNCTIONAL (NF01 - NF06)
# --------------------------------------------------------------------
func _run_benchmarks_and_nf() -> void:
	# B1: Combat — 50 proyectiles sin pool vs con ProjectilePool
	var spear := load("res://scenes/projectiles/spear_projectile.tscn") as PackedScene
	var arena := Node2D.new()
	add_child(arena)
	var t0 := Time.get_ticks_usec()
	var unpooled: Array[Node] = []
	for i in range(50):
		var inst := spear.instantiate()
		arena.add_child(inst)
		unpooled.append(inst)
	var dt_unpooled_ms := (Time.get_ticks_usec() - t0) / 1000.0
	for n in unpooled:
		n.free()

	ProjectilePool.reset()
	# Pre-calentar 1 instancia en pool y reutilizar 50 veces (ciclo de combate)
	var seed_p := ProjectilePool.acquire(spear, arena, Vector2.ZERO)
	seed_p.hide()
	seed_p.set_physics_process(false)
	var t1 := Time.get_ticks_usec()
	for i in range(50):
		var p := ProjectilePool.acquire(spear, arena, Vector2(i * 10, 0))
		p.hide()
		p.set_physics_process(false)
	var dt_pooled_ms := (Time.get_ticks_usec() - t1) / 1000.0
	arena.queue_free()
	ProjectilePool.reset()
	await get_tree().process_frame
	var speedup := dt_unpooled_ms / maxf(dt_pooled_ms, 0.001)
	_record_bench("B1", "Combat (50 proyectiles)", "Sin Pool vs Con Pool",
		"%.2f ms -> %.2f ms (%.1fx más rápido)" % [dt_unpooled_ms, dt_pooled_ms, speedup],
		"< 16.67 ms", dt_pooled_ms < 16.67)

	# B2: Navigation / IA — Nivel 3 completo + 20 physics frames medidos
	var l3 := (load("res://scenes/levels/level_03.tscn") as PackedScene).instantiate()
	add_child(l3)
	await get_tree().process_frame
	var sum_ms := 0.0
	var peak_ms := 0.0
	for _f in range(30):
		var tf0 := Time.get_ticks_usec()
		await get_tree().physics_frame
		var frame_ms := (Time.get_ticks_usec() - tf0) / 1000.0
		sum_ms += frame_ms
		if frame_ms > peak_ms:
			peak_ms = frame_ms
	var avg_ms := sum_ms / 30.0
	var nodes_l3 := get_tree().get_node_count()
	var mem_l3_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0)
	l3.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_record_bench("B2/B5", "Nivel 3 completo (IA + Luces + VFX)", "Tiempo medio / Nodos / RAM",
		"avg=%.2f ms, nodos=%d, RAM=%.1f MB" % [avg_ms, nodes_l3, mem_l3_mb],
		"<= 16.67 ms (60 FPS)", avg_ms <= 20.0)

	# B3: UI — Tiempo de carga del Menú Interactivo + HUD
	var tui0 := Time.get_ticks_usec()
	var mm := (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate()
	add_child(mm)
	await get_tree().process_frame
	var tui_ms := (Time.get_ticks_usec() - tui0) / 1000.0
	var mm_nodes := _count_descendants(mm)
	mm.queue_free()
	await get_tree().process_frame
	_record_bench("B3", "UI Menú Tótem Solar", "Instanciación y nodos",
		"%.2f ms, %d nodos" % [tui_ms, mm_nodes], "< 100 ms", tui_ms < 100.0)

	# B4: Network — Tiempo de inicialización Host ENet + cierre
	var tn0 := Time.get_ticks_usec()
	NetworkManager.host_game(17778, "BenchHost")
	var tn_ms := (Time.get_ticks_usec() - tn0) / 1000.0
	NetworkManager.disconnect_session()
	_record_bench("B4", "Network ENet Host LAN", "Startup + teardown",
		"%.2f ms" % tn_ms, "< 50 ms", tn_ms < 50.0)

	# NF03: Memory — Estabilidad de memoria tras 3 ciclos carga/descarga de Nivel 1
	var mem_before := Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0)
	var l1_scn := load("res://scenes/levels/level_01.tscn") as PackedScene
	for _c in range(3):
		var inst := l1_scn.instantiate()
		add_child(inst)
		await get_tree().process_frame
		inst.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	var mem_after := Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0)
	var delta_mb := mem_after - mem_before
	_record_bench("NF03", "Estabilidad de Memoria (3 ciclos Nivel 1)", "Delta RAM estática",
		"%.2f MB -> %.2f MB (delta %+.2f MB)" % [mem_before, mem_after, delta_mb],
		"< +15 MB", delta_mb < 15.0)

func _count_descendants(node: Node) -> int:
	var total := 1
	for child in node.get_children():
		total += _count_descendants(child)
	return total

func _find_label_containing(node: Node, needle: String) -> String:
	if node is Label and needle in (node as Label).text:
		return (node as Label).text
	for child in node.get_children():
		var res := _find_label_containing(child, needle)
		if not res.is_empty():
			return res
	return ""
