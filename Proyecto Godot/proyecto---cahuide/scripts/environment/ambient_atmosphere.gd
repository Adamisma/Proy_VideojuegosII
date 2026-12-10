class_name AmbientAtmosphere
extends Node2D

## ====================================================================
## Proyecto Cahuide - Controlador de Vida Ambiental de Niveles
## ====================================================================
## Agrega animaciones atmosféricas ligeras sin modificar las escenas .tscn:
## 1. Bandadas de aves y cóndores andinos volando en el ParallaxBackground.
## 2. Motas de luz solar y brisa suave con CPUParticles2D.
## 3. Llamas parpadeantes con chispas en todas las antorchas (Torch*).
## 4. Vaivén orgánico por el viento en árboles, plantas y estandartes.

var _theme_name: String = "day"
var _time: float = 0.0
var _is_mobile: bool = false
var _swaying_props: Array[Dictionary] = []
var _torch_glows: Array[Dictionary] = []


func setup(level_node: Node2D, theme_name: String = "day") -> void:
	_theme_name = theme_name
	_is_mobile = OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
	if _theme_name != "interior":
		_setup_parallax_birds(level_node)
	_setup_breeze_particles(level_node)
	_setup_scenery_life(level_node)
	if _theme_name == "interior":
		_setup_interior_lighting(level_node)


func _setup_parallax_birds(level_node: Node2D) -> void:
	var parallax := level_node.get_node_or_null("ParallaxBackground") as ParallaxBackground
	if parallax == null:
		return

	if parallax.get_node_or_null("ParallaxLayer_Aves") != null:
		return

	var birds_layer := ParallaxLayer.new()
	birds_layer.name = "ParallaxLayer_Aves"
	birds_layer.motion_scale = Vector2(0.18, 0.92)
	birds_layer.motion_mirroring = Vector2(1600.0, 0.0)

	var birds := AmbientBirds.new()
	birds.name = "AmbientBirds"
	birds.span_width = 1600.0
	birds.configure_theme(_theme_name)
	birds_layer.add_child(birds)

	parallax.add_child(birds_layer)
	# Colocar entre ParallaxLayer_Cielo (0) y ParallaxLayer_Principal (1) para profundidad real
	var principal := parallax.get_node_or_null("ParallaxLayer_Principal")
	if principal != null:
		parallax.move_child(birds_layer, principal.get_index())


func _setup_breeze_particles(level_node: Node2D) -> void:
	var parallax := level_node.get_node_or_null("ParallaxBackground") as ParallaxBackground
	if parallax == null or parallax.get_node_or_null("ParallaxLayer_Brisa") != null:
		return

	var breeze_layer := ParallaxLayer.new()
	breeze_layer.name = "ParallaxLayer_Brisa"
	breeze_layer.motion_scale = Vector2(0.65, 0.9)
	breeze_layer.motion_mirroring = Vector2(1400.0, 0.0)

	# 1. Motas solares / polvo flotante suave
	var motes := CPUParticles2D.new()
	motes.name = "SolarMotes"
	motes.position = Vector2(700.0, 320.0)
	motes.amount = 10 if _is_mobile else 22
	motes.lifetime = 6.0
	motes.preprocess = 3.0
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	motes.emission_rect_extents = Vector2(700.0, 260.0)
	motes.direction = Vector2(1.0, -0.15)
	motes.spread = 22.0
	motes.gravity = Vector2(0.0, -4.0)
	motes.initial_velocity_min = 12.0
	motes.initial_velocity_max = 28.0
	motes.scale_amount_min = 1.6
	motes.scale_amount_max = 3.4

	var mote_grad := Gradient.new()
	if _theme_name == "dusk":
		mote_grad.colors = PackedColorArray([
			Color(1.0, 0.72, 0.38, 0.0),
			Color(1.0, 0.76, 0.42, 0.42),
			Color(1.0, 0.65, 0.30, 0.0),
		])
	else:
		mote_grad.colors = PackedColorArray([
			Color(1.0, 0.96, 0.78, 0.0),
			Color(1.0, 0.94, 0.70, 0.40),
			Color(1.0, 0.92, 0.62, 0.0),
		])
	mote_grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	motes.color_ramp = mote_grad
	breeze_layer.add_child(motes)

	# 2. Hojas / briznas (en exteriores) o brasas pétreas suaves (en interiores)
	var leaves := CPUParticles2D.new()
	leaves.name = "WindLeaves"
	leaves.position = Vector2(700.0, 260.0 if _theme_name == "interior" else 180.0)
	leaves.amount = 6 if _is_mobile else (12 if _theme_name == "interior" else 10)
	leaves.lifetime = 6.5 if _theme_name == "interior" else 7.5
	leaves.preprocess = 4.0
	leaves.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	leaves.emission_rect_extents = Vector2(700.0, 200.0 if _theme_name == "interior" else 160.0)
	leaves.direction = Vector2(0.25, -0.8) if _theme_name == "interior" else Vector2(1.0, 0.28)
	leaves.spread = 28.0 if _theme_name == "interior" else 16.0
	leaves.gravity = Vector2(0.0, -8.0) if _theme_name == "interior" else Vector2(4.0, 10.0)
	leaves.initial_velocity_min = 10.0 if _theme_name == "interior" else 34.0
	leaves.initial_velocity_max = 24.0 if _theme_name == "interior" else 58.0
	leaves.angular_velocity_min = -90.0
	leaves.angular_velocity_max = 90.0
	leaves.scale_amount_min = 1.8 if _theme_name == "interior" else 2.6
	leaves.scale_amount_max = 3.2 if _theme_name == "interior" else 4.6
	if _theme_name == "interior":
		leaves.color = Color(1.0, 0.65, 0.25, 0.45)
	elif _theme_name == "dusk":
		leaves.color = Color(0.76, 0.52, 0.24, 0.55)
	else:
		leaves.color = Color(0.45, 0.68, 0.32, 0.55)
	breeze_layer.add_child(leaves)

	parallax.add_child(breeze_layer)


func _setup_scenery_life(level_node: Node2D) -> void:
	var scenery := level_node.get_node_or_null("SceneryProps")
	if scenery == null:
		return

	var glow_tex := _create_radial_glow_texture()

	for child in scenery.get_children():
		if not (child is Sprite2D):
			continue
		var spr := child as Sprite2D
		var lower := spr.name.to_lower()

		if lower.contains("torch"):
			_attach_torch_flame(spr, glow_tex)
		elif lower.contains("planta") or lower.contains("bush"):
			_register_sway(spr, 0.042, 2.2)
		elif lower.contains("banner") or lower.contains("estandarte"):
			_register_sway(spr, 0.032, 2.6)
		elif lower.contains("tree"):
			_register_sway(spr, 0.015, 1.35)


func _register_sway(node: Sprite2D, amp: float, speed: float) -> void:
	_swaying_props.append({
		"node": node,
		"base_rot": node.rotation,
		"amp": amp,
		"speed": speed,
		"phase": node.position.x * 0.013,
	})


func _attach_torch_flame(torch: Sprite2D, glow_tex: Texture2D) -> void:
	if torch.get_node_or_null("TorchFlameFX") != null:
		return

	var tex_h := float(torch.texture.get_height()) if torch.texture else 120.0
	var flame_y := -tex_h * 0.38

	# Halo cálido parpadeante en mezcla aditiva
	var glow := Sprite2D.new()
	glow.name = "TorchGlow"
	glow.texture = glow_tex
	glow.position = Vector2(0.0, flame_y)
	glow.scale = Vector2(1.4, 1.4)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = mat
	glow.modulate = Color(1.0, 0.58, 0.16, 0.45)
	torch.add_child(glow)
	_torch_glows.append({
		"node": glow,
		"phase": torch.position.x * 0.07,
	})

	# En niveles interiores (escritorio), añadir luz real PointLight2D cálida parpadeante
	# En móvil se omite PointLight2D decorativo por antorcha para preservar 60 FPS (conservando TorchGlow y luces de gameplay)
	if _theme_name == "interior" and not _is_mobile and torch.get_node_or_null("TorchPointLight") == null:
		var light := PointLight2D.new()
		light.name = "TorchPointLight"
		light.position = Vector2(0.0, flame_y)
		light.texture = glow_tex
		light.texture_scale = 3.8
		light.energy = 1.15
		light.color = Color(1.0, 0.68, 0.28, 1.0)
		torch.add_child(light)
		_torch_glows.append({
			"light": light,
			"phase": torch.position.x * 0.07,
		})

	# Partículas de fuego y chispas ascendentes
	var flame := CPUParticles2D.new()
	flame.name = "TorchFlameFX"
	flame.position = Vector2(0.0, flame_y)
	flame.amount = 6 if _is_mobile else 14
	flame.lifetime = 0.55
	flame.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	flame.emission_sphere_radius = 8.0
	flame.direction = Vector2(0.0, -1.0)
	flame.spread = 24.0
	flame.gravity = Vector2(0.0, -90.0)
	flame.initial_velocity_min = 18.0
	flame.initial_velocity_max = 46.0
	flame.scale_amount_min = 3.2
	flame.scale_amount_max = 6.2
	flame.material = mat

	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(1.0, 0.96, 0.62, 0.95),
		Color(1.0, 0.50, 0.10, 0.85),
		Color(0.85, 0.16, 0.04, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	flame.color_ramp = grad
	torch.add_child(flame)


func _create_radial_glow_texture() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(1.0, 0.88, 0.50, 0.95),
		Color(1.0, 0.52, 0.12, 0.42),
		Color(1.0, 0.30, 0.04, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])

	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 96
	tex.height = 96
	return tex


func _process(delta: float) -> void:
	_time += delta

	# Vaivén suave de vegetación y estandartes
	for item in _swaying_props:
		var spr: Sprite2D = item["node"]
		if is_instance_valid(spr):
			var wave := sin(_time * float(item["speed"]) + float(item["phase"]))
			spr.rotation = float(item["base_rot"]) + wave * float(item["amp"])

	# Parpadeo cálido en halos y luces PointLight2D de antorchas
	for item in _torch_glows:
		var p := float(item["phase"])
		var flicker := 0.88 + 0.14 * sin(_time * 11.0 + p) + 0.08 * sin(_time * 19.3 + p * 1.7)
		if item.has("node"):
			var glow: Sprite2D = item["node"]
			if is_instance_valid(glow):
				glow.scale = Vector2(1.35 * flicker, 1.35 * flicker)
				glow.modulate.a = clampf(0.38 * flicker, 0.25, 0.58)
		elif item.has("light"):
			var light: PointLight2D = item["light"]
			if is_instance_valid(light):
				light.energy = 1.12 * flicker


func _setup_interior_lighting(level_node: Node2D) -> void:
	if level_node.get_node_or_null("InteriorModulate") == null:
		var mod := CanvasModulate.new()
		mod.name = "InteriorModulate"
		mod.color = Color(0.68, 0.62, 0.58, 1.0)
		level_node.add_child(mod)

	var light_tex := _create_radial_glow_texture()

	# Luz sutil alrededor de los Sellos Solares
	for node in level_node.get_tree().get_nodes_in_group("activation_seals"):
		if node is Node2D and node.get_node_or_null("SealLight") == null:
			var sl := PointLight2D.new()
			sl.name = "SealLight"
			sl.texture = light_tex
			sl.texture_scale = 3.2
			sl.energy = 0.95
			sl.color = Color(0.65, 0.88, 1.0, 1.0)
			node.add_child(sl)

	# Luz dorada sobre la Medalla Final
	var goal_node := level_node.get_node_or_null("LevelGoal") as Node2D
	if goal_node and goal_node.get_node_or_null("GoalLight") == null:
		var gl := PointLight2D.new()
		gl.name = "GoalLight"
		gl.texture = light_tex
		gl.texture_scale = 4.2
		gl.energy = 1.25
		gl.color = Color(1.0, 0.88, 0.35, 1.0)
		goal_node.add_child(gl)

	# Aura sutil de visibilidad alrededor de cada jugador
	for p in level_node.get_tree().get_nodes_in_group("player"):
		if p is Node2D and p.get_node_or_null("PlayerLanternLight") == null:
			var pl := PointLight2D.new()
			pl.name = "PlayerLanternLight"
			pl.texture = light_tex
			pl.texture_scale = 2.9
			pl.energy = 0.55
			pl.color = Color(1.0, 0.94, 0.82, 1.0)
			p.add_child(pl)
