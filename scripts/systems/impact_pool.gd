class_name ImpactPool
extends Node3D
## Object Pool sin asignaciones para destellos/chispas de impacto de bala.
## Comparte 1 solo BoxMesh y 2 materiales unshaded (normal y headshot/crítico), sin sombras ni luces.
## Desactiva _process() cuando no hay chispas activas (0 ms CPU en reposo).

@export_range(8, 40, 4) var pool_size: int = 20
@export_range(0.05, 0.25, 0.01) var spark_lifetime: float = 0.11

var _pool: Array[MeshInstance3D] = []
var _lifetimes: PackedFloat32Array = PackedFloat32Array()
var _mat_normal: StandardMaterial3D = null
var _mat_crit: StandardMaterial3D = null
var _cursor: int = 0
var _active_count: int = 0


func _ready() -> void:
	_build_pool()
	set_process(false)


func _build_pool() -> void:
	var shared_mesh: BoxMesh = BoxMesh.new()
	shared_mesh.size = Vector3(0.14, 0.14, 0.14)

	_mat_normal = StandardMaterial3D.new()
	_mat_normal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_normal.albedo_color = Color(0.85, 0.96, 1.0, 1.0)

	_mat_crit = StandardMaterial3D.new()
	_mat_crit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_crit.albedo_color = Color(1.0, 0.8, 0.2, 1.0)

	_pool.resize(pool_size)
	_lifetimes.resize(pool_size)

	for i in range(pool_size):
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = shared_mesh
		mi.material_override = _mat_normal
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.top_level = true
		mi.visible = false
		add_child(mi)
		_pool[i] = mi
		_lifetimes[i] = 0.0


func spawn_impact(world_pos: Vector3, is_crit: bool = false) -> void:
	if _pool.is_empty():
		return
	var idx: int = _cursor
	_cursor = (_cursor + 1) % pool_size

	var mi: MeshInstance3D = _pool[idx]
	if _lifetimes[idx] <= 0.0:
		_active_count += 1

	mi.material_override = _mat_crit if is_crit else _mat_normal
	mi.global_position = world_pos
	mi.rotation = Vector3(randf_range(0.0, TAU), randf_range(0.0, TAU), 0.0)
	mi.scale = Vector3.ONE * (1.35 if is_crit else 0.95)
	mi.visible = true
	_lifetimes[idx] = spark_lifetime

	if not is_processing():
		set_process(true)


func _process(delta: float) -> void:
	for i in range(pool_size):
		var rem: float = _lifetimes[i]
		if rem > 0.0:
			rem -= delta
			if rem <= 0.0:
				_lifetimes[i] = 0.0
				_pool[i].visible = false
				_active_count = maxi(_active_count - 1, 0)
			else:
				_lifetimes[i] = rem
				var t: float = rem / spark_lifetime
				_pool[i].scale = Vector3.ONE * (0.25 + 0.9 * t)

	if _active_count <= 0:
		set_process(false)
