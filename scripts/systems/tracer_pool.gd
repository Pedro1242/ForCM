class_name TracerPool
extends Node3D
## Object Pool reutilizable y sin asignaciones en tiempo de ejecución para trazadores de bala.
## Preasigna un conjunto fijo de MeshInstance3D compartiendo 1 solo BoxMesh y 1 solo Material
## (sin sombras, sin Tweens y sin queue_free), evitando picos de GC/memoria en iGPU y Android.

@export_range(8, 64, 4) var pool_size: int = 24
@export_range(0.02, 0.25, 0.01) var tracer_lifetime: float = 0.055
@export_range(0.01, 0.08, 0.005) var tracer_thickness: float = 0.024
@export var tracer_color: Color = Color(0.35, 0.88, 1.0)

var _pool: Array[MeshInstance3D] = []
var _lifetimes: PackedFloat32Array = PackedFloat32Array()
var _shared_mat: StandardMaterial3D = null
var _cursor: int = 0
var _active_count: int = 0


func _ready() -> void:
	_build_pool()
	# Se desactiva _process cuando no hay trazadores visibles (0 ms de CPU en reposo).
	set_process(false)


func _build_pool() -> void:
	var shared_mesh: BoxMesh = BoxMesh.new()
	shared_mesh.size = Vector3.ONE

	_shared_mat = StandardMaterial3D.new()
	_shared_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shared_mat.albedo_color = tracer_color

	_pool.resize(pool_size)
	_lifetimes.resize(pool_size)

	for i in range(pool_size):
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = shared_mesh
		mi.material_override = _shared_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.top_level = true
		mi.visible = false
		add_child(mi)
		_pool[i] = mi
		_lifetimes[i] = 0.0


func set_tracer_color(new_color: Color) -> void:
	tracer_color = new_color
	if _shared_mat:
		_shared_mat.albedo_color = new_color


func spawn_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
	var delta_vec: Vector3 = to_pos - from_pos
	var dist: float = delta_vec.length()
	if dist < 0.25 or _pool.is_empty():
		return

	var idx: int = _cursor
	_cursor = (_cursor + 1) % pool_size

	var mi: MeshInstance3D = _pool[idx]
	if _lifetimes[idx] <= 0.0:
		_active_count += 1

	var dir: Vector3 = delta_vec / dist
	var up_ref: Vector3 = Vector3.RIGHT if absf(dir.dot(Vector3.UP)) > 0.99 else Vector3.UP

	mi.visible = true
	mi.global_position = from_pos.lerp(to_pos, 0.5)
	mi.look_at(to_pos, up_ref)
	mi.scale = Vector3(tracer_thickness, tracer_thickness, dist)
	_lifetimes[idx] = tracer_lifetime

	if not is_processing():
		set_process(true)


func _process(delta: float) -> void:
	for i in range(pool_size):
		var remaining: float = _lifetimes[i]
		if remaining > 0.0:
			remaining -= delta
			if remaining <= 0.0:
				_lifetimes[i] = 0.0
				_pool[i].visible = false
				_active_count = maxi(_active_count - 1, 0)
			else:
				_lifetimes[i] = remaining

	if _active_count <= 0:
		set_process(false)
