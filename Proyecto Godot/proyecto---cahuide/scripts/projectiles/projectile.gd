class_name Projectile
extends Area2D

## HU04 — Sistema de disparos y proyectiles
## Implementación de proyectiles balísticos / a distancia

@export var speed: float = 480.0
# Daño ajustado: 1 = medio corazón, 2 = 1 corazón entero
@export var damage: int = 1
@export var lifetime: float = 3.0
@export var is_enemy_projectile: bool = false
@export var knockback_force: float = 180.0

var direction: Vector2 = Vector2.RIGHT
var _time_alive: float = 0.0
var _has_impacted: bool = false # Evita doble impacto en el mismo frame
var is_pooled: bool = false
var _boss_aura: Sprite2D = null
var _boss_trail: CPUParticles2D = null

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	_update_rotation()

func activate(pos: Vector2) -> void:
	global_position = pos
	_has_impacted = false
	_time_alive = 0.0
	_reset_boss_visual()
	show()
	set_deferred("monitoring", true)
	set_deferred("monitorable", true)
	set_physics_process(true)

func recycle() -> void:
	_has_impacted = false
	_time_alive = 0.0
	_reset_boss_visual()
	hide()
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	set_physics_process(false)


## Resalta visualmente los proyectiles del Minijefe con aura roja brillante y estela
func apply_boss_visual(is_phase_2: bool = false) -> void:
	scale = Vector2(1.55, 1.55) if is_phase_2 else Vector2(1.42, 1.42)
	modulate = Color(1.9, 0.35, 0.25, 1.0) if is_phase_2 else Color(1.75, 0.48, 0.30, 1.0)

	if _boss_aura == null:
		var grad := Gradient.new()
		grad.colors = PackedColorArray([
			Color(1.0, 0.32, 0.18, 0.95),
			Color(1.0, 0.10, 0.08, 0.55),
			Color(0.9, 0.0, 0.0, 0.0),
		])
		grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		tex.width = 64
		tex.height = 64

		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

		_boss_aura = Sprite2D.new()
		_boss_aura.name = "BossRedAura"
		_boss_aura.texture = tex
		_boss_aura.material = mat
		_boss_aura.scale = Vector2(1.15, 1.15)
		_boss_aura.z_index = -1
		add_child(_boss_aura)

		_boss_trail = CPUParticles2D.new()
		_boss_trail.name = "BossRedTrail"
		_boss_trail.amount = 14
		_boss_trail.lifetime = 0.26
		_boss_trail.local_coords = false
		_boss_trail.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		_boss_trail.emission_sphere_radius = 6.0
		_boss_trail.gravity = Vector2.ZERO
		_boss_trail.scale_amount_min = 3.0
		_boss_trail.scale_amount_max = 5.5
		_boss_trail.color = Color(1.0, 0.22, 0.12, 0.9)
		_boss_trail.material = mat
		add_child(_boss_trail)

	_boss_aura.visible = true
	if _boss_trail:
		_boss_trail.emitting = true
		_boss_trail.restart()


func _reset_boss_visual() -> void:
	scale = Vector2.ONE
	modulate = Color(1.0, 1.0, 1.0, 1.0)
	if _boss_aura:
		_boss_aura.visible = false
	if _boss_trail:
		_boss_trail.emitting = false

func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta
	
	_time_alive += delta
	if _time_alive >= lifetime:
		_impact_and_destroy()

func set_direction(new_direction: Vector2) -> void:
	if new_direction != Vector2.ZERO:
		direction = new_direction.normalized()
		_update_rotation()

func _update_rotation() -> void:
	rotation = direction.angle()

func _on_body_entered(body: Node2D) -> void:
	if _has_impacted:
		return

	# Si impacta contra terreno o estructuras sólidas
	if body is TileMap or body is TileMapLayer or body is StaticBody2D:
		_has_impacted = true
		if AudioManager:
			AudioManager.play_sfx_named(&"projectile_impact", 0.12, -4.0)
		_impact_and_destroy()
		return
	
	# Si impacta contra un CharacterBody2D directamente
	if body.has_method("take_direct_damage"):
		var is_target_player = body.is_in_group("player")
		
		# Proyectil enemigo daña al jugador; proyectil del jugador daña a enemigos
		if is_enemy_projectile and is_target_player:
			_has_impacted = true
			body.take_direct_damage(damage, direction * knockback_force)
			_impact_and_destroy()
		elif not is_enemy_projectile and not is_target_player:
			_has_impacted = true
			body.take_direct_damage(damage, direction * knockback_force)
			_impact_and_destroy()

func _on_area_entered(area: Area2D) -> void:
	if _has_impacted:
		return

	if area is Hurtbox:
		var hurtbox := area as Hurtbox
		# Evitar daño a aliados
		if hurtbox.is_enemy_hurtbox == is_enemy_projectile:
			return
		
		_has_impacted = true
		hurtbox.take_damage(damage, direction * knockback_force)
		_impact_and_destroy()

func _impact_and_destroy() -> void:
	if is_pooled:
		recycle()
	else:
		queue_free()
