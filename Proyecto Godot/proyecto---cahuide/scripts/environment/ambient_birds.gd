class_name AmbientBirds
extends Node2D

## ====================================================================
## Proyecto Cahuide - Aves y Cóndores Andinos en Parallax
## ====================================================================
## Dibuja bandadas de aves pequeñas y cóndores planeando en el cielo del
## ParallaxBackground con aleteo articulado en dos segmentos y ciclos de
## planeo térmico. Opcionalmente permite usar un SpriteFrames personalizado.

@export var span_width: float = 1600.0
@export var sky_min_y: float = 48.0
@export var sky_max_y: float = 215.0
@export var bird_color: Color = Color(0.18, 0.22, 0.30, 0.72)
@export var far_bird_color: Color = Color(0.28, 0.33, 0.42, 0.45)

## Opcional: si el usuario importa sprites de aves desde la Asset Library de Godot
@export var custom_bird_frames: SpriteFrames = null

var _birds: Array[Dictionary] = []
var _time: float = 0.0


func _ready() -> void:
	_spawn_flocks()


func configure_theme(theme_name: String) -> void:
	if theme_name == "dusk":
		bird_color = Color(0.14, 0.10, 0.14, 0.78)
		far_bird_color = Color(0.26, 0.18, 0.22, 0.48)
	else:
		bird_color = Color(0.17, 0.21, 0.29, 0.72)
		far_bird_color = Color(0.28, 0.34, 0.44, 0.44)
	queue_redraw()


func _spawn_flocks() -> void:
	_birds.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 42071

	# 1. Dos bandadas pequeñas en formación V suave (lejanas y rápidas)
	var flock_configs := [
		{"x": 220.0, "y": 95.0, "count": 4, "dir": 1.0, "speed": 42.0, "scale": 0.72, "far": true},
		{"x": 980.0, "y": 148.0, "count": 3, "dir": 1.0, "speed": 36.0, "scale": 0.62, "far": true},
		{"x": 1340.0, "y": 78.0, "count": 3, "dir": -1.0, "speed": 32.0, "scale": 0.58, "far": true},
	]
	for cfg in flock_configs:
		var base_x: float = cfg["x"]
		var base_y: float = cfg["y"]
		var dir: float = cfg["dir"]
		for i in range(int(cfg["count"])):
			var offset_x := -dir * i * rng.randf_range(22.0, 32.0)
			var offset_y := (i % 2 * 2 - 1) * i * rng.randf_range(6.0, 11.0)
			_birds.append({
				"pos": Vector2(fposmod(base_x + offset_x, span_width), clampf(base_y + offset_y, sky_min_y, sky_max_y)),
				"dir": dir,
				"speed": float(cfg["speed"]) + rng.randf_range(-2.5, 2.5),
				"scale": float(cfg["scale"]) * rng.randf_range(0.9, 1.1),
				"flap_speed": rng.randf_range(5.4, 6.8),
				"phase": rng.randf_range(0.0, TAU),
				"glide_cycle": rng.randf_range(5.0, 8.5),
				"glide_offset": rng.randf_range(0.0, 6.0),
				"bob_amp": rng.randf_range(2.0, 4.5),
				"far": bool(cfg["far"]),
				"is_condor": false,
			})

	# 2. Tres cóndores andinos más grandes planeando con aleteo pausado
	var condor_configs := [
		{"x": 460.0, "y": 118.0, "dir": 1.0, "speed": 26.0, "scale": 1.28},
		{"x": 1160.0, "y": 86.0, "dir": -1.0, "speed": 23.0, "scale": 1.12},
		{"x": 760.0, "y": 172.0, "dir": 1.0, "speed": 29.0, "scale": 0.96},
	]
	for cfg in condor_configs:
		_birds.append({
			"pos": Vector2(float(cfg["x"]), float(cfg["y"])),
			"dir": float(cfg["dir"]),
			"speed": float(cfg["speed"]),
			"scale": float(cfg["scale"]),
			"flap_speed": rng.randf_range(3.0, 3.8),
			"phase": rng.randf_range(0.0, TAU),
			"glide_cycle": rng.randf_range(6.5, 10.0),
			"glide_offset": rng.randf_range(0.0, 8.0),
			"bob_amp": rng.randf_range(4.0, 7.0),
			"far": false,
			"is_condor": true,
		})


func _process(delta: float) -> void:
	_time += delta
	for bird in _birds:
		var pos: Vector2 = bird["pos"]
		pos.x += float(bird["dir"]) * float(bird["speed"]) * delta
		if pos.x > span_width + 40.0:
			pos.x = -40.0
		elif pos.x < -40.0:
			pos.x = span_width + 40.0
		bird["pos"] = pos
	queue_redraw()


func _draw() -> void:
	for bird in _birds:
		var pos: Vector2 = bird["pos"]
		var dir: float = float(bird["dir"])
		var s: float = float(bird["scale"])
		var phase: float = float(bird["phase"])
		var flap_speed: float = float(bird["flap_speed"])
		var glide_t := fposmod(_time + float(bird["glide_offset"]), float(bird["glide_cycle"]))
		var is_gliding := glide_t > (float(bird["glide_cycle"]) * (0.45 if bool(bird["is_condor"]) else 0.65))

		# Transición suave entre aleteo y planeo térmico
		var raw_flap := sin(_time * flap_speed + phase)
		var flap := lerpf(raw_flap, -0.18, 0.85) if is_gliding else raw_flap
		var tip_flap := lerpf(sin(_time * flap_speed + phase - 0.65), -0.05, 0.85) if is_gliding else sin(_time * flap_speed + phase - 0.65)
		var bob_y := sin(_time * 1.3 + phase) * float(bird["bob_amp"])

		var center := pos + Vector2(0.0, bob_y)
		var col := far_bird_color if bool(bird["far"]) else bird_color
		_draw_bird_silhouette(center, dir, s, flap, tip_flap, col, bool(bird["is_condor"]))


func _draw_bird_silhouette(center: Vector2, dir: float, s: float, flap: float, tip_flap: float, col: Color, is_condor: bool) -> void:
	var wing_span := (19.0 if is_condor else 13.0) * s
	var stroke_w := (2.6 if is_condor else 1.8) * s

	# Cuerpo y pequeña cola/cabeza orientados a la dirección de vuelo
	var head := center + Vector2(dir * 5.2 * s, -0.8 * s)
	var tail := center + Vector2(-dir * 6.0 * s, 1.4 * s)
	draw_line(tail, head, col, stroke_w * 1.05, true)

	# Ala trasera (perspectiva levemente desplazada)
	var back_mid := center + Vector2(-dir * 1.5 * s - dir * wing_span * 0.42, -flap * 6.5 * s - 2.0 * s)
	var back_tip := back_mid + Vector2(-dir * wing_span * 0.48, -tip_flap * 5.8 * s + 1.5 * s)
	draw_polyline(PackedVector2Array([center, back_mid, back_tip]), col, stroke_w * 0.85, true)

	# Ala delantera (más larga y expresiva)
	var front_mid := center + Vector2(dir * 1.0 * s - dir * wing_span * 0.12, -flap * 7.5 * s - 1.0 * s)
	var front_tip := front_mid + Vector2(-dir * wing_span * 0.52, -tip_flap * 7.0 * s + 1.2 * s)
	draw_polyline(PackedVector2Array([center, front_mid, front_tip]), col, stroke_w, true)
