class_name SFXLibrary
extends RefCounted

## ====================================================================
## Proyecto Cahuide - Librería de SFX Procedurales (Godot AudioStreamWAV)
## ====================================================================
## Genera efectos de sonido 16-bit PCM en memoria utilizando AudioStreamWAV
## nativo de Godot, sin dependencias externas ni archivos binarios pesados.
## Si existe un archivo real en res://assets/sounds/efectos/<nombre>.(wav|ogg|mp3),
## AudioManager lo prioriza automáticamente sobre el sonido procedural.

const SAMPLE_RATE: int = 22050
const CUSTOM_SFX_DIR: String = "res://assets/sounds/efectos/"
const CUSTOM_EXTENSIONS: PackedStringArray = ["wav", "ogg", "mp3"]

## Lista de todos los efectos disponibles en la librería
const SFX_NAMES: Array[StringName] = [
	&"jump",
	&"wall_jump",
	&"land",
	&"dash",
	&"throw_spear",
	&"throw_stone",
	&"cast_ice_orb",
	&"player_hurt",
	&"player_death",
	&"enemy_alert",
	&"enemy_attack",
	&"enemy_shoot",
	&"enemy_hit",
	&"enemy_death",
	&"projectile_impact",
	&"ice_shatter",
	&"hazard_hit",
	&"relic_pickup",
	&"powerup_sol",
	&"checkpoint",
	&"level_complete",
	&"ui_click",
]


static func load_or_generate(sfx_name: StringName) -> AudioStream:
	# 1. Priorizar archivo personalizado si el desarrollador agregó uno
	var base := String(sfx_name)
	for ext in CUSTOM_EXTENSIONS:
		var path := "%s%s.%s" % [CUSTOM_SFX_DIR, base, ext]
		if ResourceLoader.exists(path):
			var res := load(path) as AudioStream
			if res != null:
				return res

	# 2. Generar proceduralmente con AudioStreamWAV nativo de Godot
	match sfx_name:
		&"jump":
			return _gen_jump()
		&"wall_jump":
			return _gen_wall_jump()
		&"land":
			return _gen_land()
		&"dash":
			return _gen_dash()
		&"throw_spear":
			return _gen_throw_spear()
		&"throw_stone":
			return _gen_throw_stone()
		&"cast_ice_orb":
			return _gen_cast_ice_orb()
		&"player_hurt":
			return _gen_player_hurt()
		&"player_death":
			return _gen_player_death()
		&"enemy_alert":
			return _gen_enemy_alert()
		&"enemy_attack":
			return _gen_enemy_attack()
		&"enemy_shoot":
			return _gen_enemy_shoot()
		&"enemy_hit":
			return _gen_enemy_hit()
		&"enemy_death":
			return _gen_enemy_death()
		&"projectile_impact":
			return _gen_projectile_impact()
		&"ice_shatter":
			return _gen_ice_shatter()
		&"hazard_hit":
			return _gen_hazard_hit()
		&"relic_pickup":
			return _gen_relic_pickup()
		&"powerup_sol":
			return _gen_powerup_sol()
		&"checkpoint":
			return _gen_checkpoint()
		&"level_complete":
			return _gen_level_complete()
		&"ui_click":
			return _gen_ui_click()
		_:
			return null


# ====================================================================
# UTILIDADES DE SÍNTESIS PCM 16-BIT
# ====================================================================
static func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var count := samples.size()
	var data := PackedByteArray()
	data.resize(count * 2)

	for i in range(count):
		var s := clampf(samples[i], -1.0, 1.0)
		var val := int(round(s * 32767.0))
		if val < 0:
			val += 65536
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav


static func _env(t: float, duration: float, attack: float = 0.008) -> float:
	var a := clampf(t / maxf(attack, 0.001), 0.0, 1.0)
	var d := clampf(1.0 - (t / maxf(duration, 0.001)), 0.0, 1.0)
	return a * d


# ====================================================================
# GENERADORES DE EFECTOS INDIVIDUALES
# ====================================================================
static func _gen_jump() -> AudioStreamWAV:
	var dur := 0.14
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var prog := t / dur
		var freq := lerpf(210.0, 560.0, pow(prog, 0.7))
		phase += TAU * freq / SAMPLE_RATE
		var tone := sin(phase) * 0.7 + sin(phase * 2.0) * 0.18
		out[i] = tone * _env(t, dur, 0.006) * 0.42
	return _make_wav(out)


static func _gen_wall_jump() -> AudioStreamWAV:
	var dur := 0.13
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 102
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var prog := t / dur
		var freq := lerpf(300.0, 740.0, pow(prog, 0.65))
		phase += TAU * freq / SAMPLE_RATE
		var click := (rng.randf_range(-1.0, 1.0) * 0.35) if t < 0.018 else 0.0
		out[i] = (sin(phase) * 0.75 + click) * _env(t, dur, 0.004) * 0.42
	return _make_wav(out)


static func _gen_land() -> AudioStreamWAV:
	var dur := 0.09
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 204
	var lp := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var prog := t / dur
		var freq := lerpf(135.0, 48.0, prog)
		phase += TAU * freq / SAMPLE_RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.18)
		var env := pow(_env(t, dur, 0.004), 1.4)
		out[i] = (sin(phase) * 0.65 + lp * 0.45) * env * 0.38
	return _make_wav(out)


static func _gen_dash() -> AudioStreamWAV:
	var dur := 0.18
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 309
	var lp := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var prog := t / dur
		var freq := lerpf(380.0, 120.0, prog)
		phase += TAU * freq / SAMPLE_RATE
		var cutoff := lerpf(0.35, 0.08, prog)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), cutoff)
		var env := sin(prog * PI) * (1.0 - prog * 0.35)
		out[i] = (lp * 0.8 + sin(phase) * 0.25) * env * 0.45
	return _make_wav(out)


static func _gen_throw_spear() -> AudioStreamWAV:
	var dur := 0.16
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 411
	var lp := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var prog := t / dur
		var freq := lerpf(920.0, 310.0, pow(prog, 0.8))
		phase += TAU * freq / SAMPLE_RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), lerpf(0.45, 0.12, prog))
		var env := pow(_env(t, dur, 0.012), 1.1)
		out[i] = (lp * 0.65 + sin(phase) * 0.35) * env * 0.45
	return _make_wav(out)


static func _gen_throw_stone() -> AudioStreamWAV:
	var dur := 0.19
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 517
	var lp := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var prog := t / dur
		var freq := lerpf(280.0, 105.0, prog)
		phase += TAU * freq / SAMPLE_RATE
		var raw_noise := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, raw_noise, 0.24)
		# Chisporroteo ígneo sutil
		var crackle := (raw_noise * 0.5) if rng.randf() > 0.94 else 0.0
		var env := _env(t, dur, 0.01)
		out[i] = (lp * 0.6 + sin(phase) * 0.35 + crackle) * env * 0.46
	return _make_wav(out)


static func _gen_cast_ice_orb() -> AudioStreamWAV:
	var dur := 0.28
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var p1 := 0.0
	var p2 := 0.0
	var p3 := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 619
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var prog := t / dur
		var vib := 1.0 + sin(TAU * 16.0 * t) * 0.012
		p1 += TAU * 880.0 * vib / SAMPLE_RATE
		p2 += TAU * 1318.5 * vib / SAMPLE_RATE
		p3 += TAU * 1760.0 * (1.0 + prog * 0.06) / SAMPLE_RATE
		var shimmer := (sin(p1) * 0.45 + sin(p2) * 0.35 + sin(p3) * 0.25)
		var frost_air := rng.randf_range(-1.0, 1.0) * 0.14 * (1.0 - prog)
		var env := pow(_env(t, dur, 0.015), 1.2)
		out[i] = (shimmer + frost_air) * env * 0.42
	return _make_wav(out)


static func _gen_player_hurt() -> AudioStreamWAV:
	var dur := 0.22
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 701
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var prog := t / dur
		var freq := lerpf(210.0, 72.0, prog)
		phase += TAU * freq / SAMPLE_RATE
		var buzz := clampf(sin(phase) * 1.6, -1.0, 1.0)
		var noise := rng.randf_range(-1.0, 1.0) * 0.32 * (1.0 - prog)
		out[i] = (buzz * 0.65 + noise) * _env(t, dur, 0.004) * 0.52
	return _make_wav(out)


static func _gen_player_death() -> AudioStreamWAV:
	var dur := 0.55
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var prog := t / dur
		var freq := lerpf(320.0, 62.0, pow(prog, 0.75))
		phase += TAU * freq / SAMPLE_RATE
		var tone := sin(phase) * 0.65 + sin(phase * 0.5) * 0.35
		out[i] = tone * pow(_env(t, dur, 0.01), 1.15) * 0.50
	return _make_wav(out)


static func _gen_enemy_alert() -> AudioStreamWAV:
	# Señal corta tensa de 2 notas ascendentes metálicas al detectar al jugador
	var dur := 0.18
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var freq := 520.0 if t < 0.075 else 780.0
		phase += TAU * freq / SAMPLE_RATE
		var tone := sin(phase) * 0.65 + sin(phase * 2.0) * 0.25
		var note_t := t if t < 0.075 else (t - 0.075)
		var note_dur := 0.075 if t < 0.075 else 0.105
		out[i] = tone * _env(note_t, note_dur, 0.005) * 0.34
	return _make_wav(out)


static func _gen_enemy_attack() -> AudioStreamWAV:
	# Tajo metálico pesado de espada/lanza española
	var dur := 0.17
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var p_low := 0.0
	var p_ring := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 812
	var lp := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var prog := t / dur
		p_low += TAU * lerpf(260.0, 95.0, prog) / SAMPLE_RATE
		p_ring += TAU * lerpf(1650.0, 1180.0, prog) / SAMPLE_RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), lerpf(0.45, 0.15, prog))
		var slash := lp * 0.55 + sin(p_low) * 0.35 + sin(p_ring) * 0.22 * exp(-t * 18.0)
		out[i] = slash * _env(t, dur, 0.008) * 0.45
	return _make_wav(out)


static func _gen_enemy_shoot() -> AudioStreamWAV:
	# Disparo de ballesta: tensión de cuerda resonante + silbido del virote
	var dur := 0.16
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var p_twang := 0.0
	var p_whistle := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 824
	var lp := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var prog := t / dur
		p_twang += TAU * lerpf(290.0, 150.0, prog) / SAMPLE_RATE
		p_whistle += TAU * lerpf(1280.0, 560.0, prog) / SAMPLE_RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.32)
		var twang := sin(p_twang) * exp(-t * 22.0) * 0.55
		var bolt := (lp * 0.5 + sin(p_whistle) * 0.25) * _env(t, dur, 0.006)
		out[i] = (twang + bolt) * 0.46
	return _make_wav(out)


static func _gen_enemy_hit() -> AudioStreamWAV:
	var dur := 0.11
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var prog := t / dur
		var freq := lerpf(190.0, 68.0, prog)
		phase += TAU * freq / SAMPLE_RATE
		var snap := rng.randf_range(-1.0, 1.0) * 0.55 * maxf(0.0, 1.0 - prog * 2.5)
		out[i] = (sin(phase) * 0.6 + snap) * _env(t, dur, 0.003) * 0.48
	return _make_wav(out)


static func _gen_enemy_death() -> AudioStreamWAV:
	# Caída grave + ruido metálico de armadura cayendo al suelo
	var dur := 0.36
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var p_body := 0.0
	var p_armor := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var lp := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var prog := t / dur
		p_body += TAU * lerpf(180.0, 44.0, pow(prog, 0.8)) / SAMPLE_RATE
		p_armor += TAU * lerpf(980.0, 620.0, prog) / SAMPLE_RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.24)
		var clatter := sin(p_armor) * 0.28 * exp(-absf(t - 0.14) * 28.0)
		var thud := (sin(p_body) * 0.6 + lp * 0.45) * pow(_env(t, dur, 0.006), 1.1)
		out[i] = (thud + clatter) * 0.50
	return _make_wav(out)


static func _gen_projectile_impact() -> AudioStreamWAV:
	# Impacto seco contra roca/madera/pared
	var dur := 0.09
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 933
	var lp := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var prog := t / dur
		phase += TAU * lerpf(210.0, 65.0, prog) / SAMPLE_RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.28)
		out[i] = (sin(phase) * 0.55 + lp * 0.5) * pow(_env(t, dur, 0.003), 1.4) * 0.42
	return _make_wav(out)


static func _gen_ice_shatter() -> AudioStreamWAV:
	# Estallido cristalino helado al impactar el Orbe Glacial
	var dur := 0.18
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var p1 := 0.0
	var p2 := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 945
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var prog := t / dur
		p1 += TAU * lerpf(2200.0, 1480.0, prog) / SAMPLE_RATE
		p2 += TAU * lerpf(3150.0, 2090.0, prog) / SAMPLE_RATE
		var crystal := (sin(p1) * 0.45 + sin(p2) * 0.35) * exp(-t * 16.0)
		var crunch := rng.randf_range(-1.0, 1.0) * 0.38 * exp(-t * 24.0)
		out[i] = (crystal + crunch) * clampf(t / 0.003, 0.0, 1.0) * 0.44
	return _make_wav(out)


static func _gen_hazard_hit() -> AudioStreamWAV:
	var dur := 0.16
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var p_low := 0.0
	var p_metal := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var prog := t / dur
		p_low += TAU * lerpf(160.0, 60.0, prog) / SAMPLE_RATE
		p_metal += TAU * 1240.0 / SAMPLE_RATE
		var ring := sin(p_metal) * 0.4 * exp(-t * 24.0)
		var thud := sin(p_low) * 0.65
		out[i] = (thud + ring) * _env(t, dur, 0.003) * 0.48
	return _make_wav(out)


static func _gen_relic_pickup() -> AudioStreamWAV:
	# Arpegio pentatónico andino ascendente (Re5, Fa5, La5, Re6)
	var notes: Array[float] = [587.33, 698.46, 880.0, 1174.66]
	var step := 0.075
	var dur := 0.42
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var sum := 0.0
		for idx in range(notes.size()):
			var start := idx * step
			if t >= start:
				var lt := t - start
				var note_env := exp(-lt * 10.0) * clampf(lt / 0.005, 0.0, 1.0)
				sum += (sin(TAU * notes[idx] * lt) * 0.7 + sin(TAU * notes[idx] * 2.0 * lt) * 0.2) * note_env
		out[i] = sum * 0.34
	return _make_wav(out)


static func _gen_powerup_sol() -> AudioStreamWAV:
	# Acorde solar brillante ascendente (Do5, Mi5, Sol5, Do6)
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.50]
	var step := 0.07
	var dur := 0.52
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var sum := 0.0
		for idx in range(notes.size()):
			var start := idx * step
			if t >= start:
				var lt := t - start
				var vib := 1.0 + sin(TAU * 7.0 * lt) * 0.008
				var note_env := exp(-lt * 5.5) * clampf(lt / 0.008, 0.0, 1.0)
				sum += (sin(TAU * notes[idx] * vib * lt) * 0.65 + sin(TAU * notes[idx] * 2.0 * lt) * 0.22) * note_env
		out[i] = sum * 0.32
	return _make_wav(out)


static func _gen_checkpoint() -> AudioStreamWAV:
	# Campana ceremonial cálida (La4 + Mi5 + La5)
	var dur := 0.55
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var a := clampf(t / 0.006, 0.0, 1.0)
		var f1 := sin(TAU * 440.0 * t) * exp(-t * 5.0) * 0.55
		var f2 := sin(TAU * 659.25 * t) * exp(-t * 6.5) * 0.35
		var f3 := sin(TAU * 880.0 * t) * exp(-t * 9.0) * 0.25
		out[i] = (f1 + f2 + f3) * a * 0.42
	return _make_wav(out)


static func _gen_level_complete() -> AudioStreamWAV:
	# Fanfarria de victoria de 4 notas (Do5, Mi5, Sol5, Do6 sostenido)
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.50]
	var starts: Array[float] = [0.0, 0.11, 0.22, 0.34]
	var dur := 0.78
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var sum := 0.0
		for idx in range(notes.size()):
			var st := starts[idx]
			if t >= st:
				var lt := t - st
				var decay := 3.8 if idx == 3 else 8.5
				var note_env := exp(-lt * decay) * clampf(lt / 0.008, 0.0, 1.0)
				sum += (sin(TAU * notes[idx] * lt) * 0.65 + sin(TAU * notes[idx] * 2.0 * lt) * 0.2) * note_env
		out[i] = sum * 0.34
	return _make_wav(out)


static func _gen_ui_click() -> AudioStreamWAV:
	var dur := 0.045
	var n := int(SAMPLE_RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var prog := t / dur
		var freq := lerpf(540.0, 280.0, prog)
		phase += TAU * freq / SAMPLE_RATE
		out[i] = sin(phase) * pow(_env(t, dur, 0.003), 1.3) * 0.28
	return _make_wav(out)
