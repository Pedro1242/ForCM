class_name BarrierDome
extends StaticBody3D
## Domo de Barrera de Bastion (Layer 6: Barrier, poolado sin queue_free()).
## Bloquea proyectiles enemigos desde el exterior, permite disparar a aliados a través
## y se desactiva al agotarse su duración (8 s) o su salud (500 HP).

signal dome_expired()
signal dome_destroyed()

@onready var dome_collider: CollisionShape3D = $DomeCollider
@onready var dome_mesh: MeshInstance3D = $DomeMesh
@onready var ring_mesh: MeshInstance3D = $BaseRing

var team_id: int = 0
var _health: HealthComponent = null
var _is_active: bool = false
var _time_left: float = 0.0
var _flash_timer: float = 0.0
var _dome_mat: StandardMaterial3D = null
var _base_color: Color = Color(0.22, 0.78, 1.0, 0.28)


func _ready() -> void:
	add_to_group("barrier_dome")
	collision_layer = 32 # Layer 6: Barrier
	collision_mask = 0

	_health = HealthComponent.new()
	_health.max_health = 500.0
	_health.health_regen_per_sec = 0.0
	add_child(_health)
	_health.died.connect(_on_destroyed)

	_dome_mat = StandardMaterial3D.new()
	_dome_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dome_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_dome_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dome_mat.albedo_color = _base_color
	if dome_mesh:
		dome_mesh.material_override = _dome_mat
		dome_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if ring_mesh:
		ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	deactivate()


func activate(
	world_pos: Vector3,
	p_team_id: int,
	duration: float,
	max_hp: float,
	radius: float
) -> void:
	team_id = p_team_id
	global_position = world_pos
	_time_left = duration
	_is_active = true
	_flash_timer = 0.0

	_base_color = Color(0.22, 0.78, 1.0, 0.26) if team_id == 0 else Color(1.0, 0.45, 0.2, 0.26)
	if _dome_mat:
		_dome_mat.albedo_color = _base_color

	var clamped_r: float = maxf(radius, 1.5)
	if dome_collider and dome_collider.shape is SphereShape3D:
		(dome_collider.shape as SphereShape3D).radius = clamped_r
	if dome_mesh and dome_mesh.mesh is SphereMesh:
		var sm: SphereMesh = dome_mesh.mesh as SphereMesh
		sm.radius = clamped_r
		sm.height = clamped_r * 2.0
	if ring_mesh and ring_mesh.mesh is CylinderMesh:
		var cm: CylinderMesh = ring_mesh.mesh as CylinderMesh
		cm.top_radius = clamped_r
		cm.bottom_radius = clamped_r

	_health.max_health = maxf(max_hp, 100.0)
	_health.health_regen_per_sec = 0.0
	_health.reset_vitals()

	visible = true
	if dome_collider:
		dome_collider.set_deferred("disabled", false)
	set_process(true)


func deactivate() -> void:
	_is_active = false
	_time_left = 0.0
	visible = false
	if dome_collider:
		dome_collider.set_deferred("disabled", true)
	set_process(false)


func is_active_deployable() -> bool:
	return _is_active


func _process(delta: float) -> void:
	if not _is_active:
		return

	_time_left -= delta
	if _time_left <= 0.0:
		deactivate()
		dome_expired.emit()
		return

	if _flash_timer > 0.0:
		_flash_timer = maxf(_flash_timer - delta, 0.0)
		if _dome_mat:
			var t: float = _flash_timer / 0.12
			_dome_mat.albedo_color = _base_color.lerp(Color(1.0, 1.0, 1.0, 0.55), t)
	elif _dome_mat and _time_left < 1.5:
		# Parpadeo suave antes de caducar (telegrafía limpia).
		var pulse: float = 0.16 + 0.14 * absf(sin(_time_left * 12.0))
		_dome_mat.albedo_color = Color(_base_color.r, _base_color.g, _base_color.b, pulse)


func apply_damage(amount: float, attacker: Node = null, _is_headshot: bool = false) -> bool:
	if not _is_active:
		return false
	_flash_timer = 0.12
	return _health.apply_damage(amount, attacker, false)


func _on_destroyed(_killer: Node) -> void:
	VfxPool.spawn_ability_shatter(global_position, &"barrier", 2.8)
	AudioManager.play_sfx_3d(&"barrier_shatter", global_position, -2.5, 42.0)
	deactivate()
	dome_destroyed.emit()
