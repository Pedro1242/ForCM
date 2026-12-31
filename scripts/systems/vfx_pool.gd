extends Node
## Autoload: VfxPool (sin class_name para no colisionar con el singleton).
## Object Pool centralizado para efectos visuales ligeros (0 new()/queue_free() en combate,
## 0 luces dinámicas, cast_shadow = OFF y 100 % seguro en modo --headless):
##   - Chispas de impacto en muros, escudos/barreras y críticos/headshots.
##   - Explosiones de fragmentos simples al romper Domo de Barrera o detonar Mina de Choque.

const SPARK_POOL_SIZE: int = 28
const SHARD_GROUPS: int = 4
const SHARDS_PER_GROUP: int = 6

var _is_headless: bool = false

# Pool de chispas de impacto
var _sparks: Array[MeshInstance3D] = []
var _spark_life: PackedFloat32Array = PackedFloat32Array()
var _spark_max_life: PackedFloat32Array = PackedFloat32Array()
var _spark_vel: Array[Vector3] = []
var _spark_cursor: int = 0
var _active_sparks: int = 0

# Pool de fragmentos simples para habilidades (Domo roto / Mina detonada)
var _shards: Array[MeshInstance3D] = []
var _shard_life: PackedFloat32Array = PackedFloat32Array()
var _shard_vel: Array[Vector3] = []
var _shard_cursor: int = 0
var _active_shards: int = 0

# Materiales compartidos (draw calls mínimos)
var _mat_wall: StandardMaterial3D = null
var _mat_shield: StandardMaterial3D = null
var _mat_crit: StandardMaterial3D = null
var _mat_shock: StandardMaterial3D = null


func _ready() -> void:
	_is_headless = (DisplayServer.get_name() == "headless")
	if _is_headless:
		set_process(false)
		return

	_init_shared_materials()
	_build_pools()
	set_process(false)


func _init_shared_materials() -> void:
	_mat_wall = _make_unshaded_mat(Color(0.92, 0.96, 1.0, 1.0))
	_mat_shield = _make_unshaded_mat(Color(0.28, 0.88, 1.0, 1.0))
	_mat_crit = _make_unshaded_mat(Color(1.0, 0.8, 0.18, 1.0))
	_mat_shock = _make_unshaded_mat(Color(1.0, 0.65, 0.14, 1.0))


func _make_unshaded_mat(col: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	return m


func _build_pools() -> void:
	var spark_mesh: BoxMesh = BoxMesh.new()
	spark_mesh.size = Vector3(0.11, 0.11, 0.11)

	_sparks.resize(SPARK_POOL_SIZE)
	_spark_life.resize(SPARK_POOL_SIZE)
	_spark_max_life.resize(SPARK_POOL_SIZE)
	_spark_vel.resize(SPARK_POOL_SIZE)

	for i in range(SPARK_POOL_SIZE):
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = spark_mesh
		mi.material_override = _mat_wall
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.top_level = true
		mi.visible = false
		add_child(mi)
		_sparks[i] = mi
		_spark_life[i] = 0.0
		_spark_max_life[i] = 0.14
		_spark_vel[i] = Vector3.ZERO

	var shard_mesh: BoxMesh = BoxMesh.new()
	shard_mesh.size = Vector3(0.26, 0.16, 0.08)

	var total_shards: int = SHARD_GROUPS * SHARDS_PER_GROUP
	_shards.resize(total_shards)
	_shard_life.resize(total_shards)
	_shard_vel.resize(total_shards)

	for j in range(total_shards):
		var sm: MeshInstance3D = MeshInstance3D.new()
		sm.mesh = shard_mesh
		sm.material_override = _mat_shield
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sm.top_level = true
		sm.visible = false
		add_child(sm)
		_shards[j] = sm
		_shard_life[j] = 0.0
		_shard_vel[j] = Vector3.ZERO


## Genera 2 chispas ligeras en la superficie impactada (muro, escudo/barrera o headshot).
func spawn_impact(world_pos: Vector3, surface_normal: Vector3 = Vector3.UP, kind: StringName = &"wall") -> void:
	if _is_headless or _sparks.is_empty():
		return

	var mat: StandardMaterial3D = _mat_wall
	var scale_mult: float = 0.9
	if kind == &"crit":
		mat = _mat_crit
		scale_mult = 1.35
	elif kind == &"barrier":
		mat = _mat_shield
		scale_mult = 1.25

	var n: Vector3 = surface_normal.normalized() if surface_normal.length_squared() > 0.001 else Vector3.UP
	var count: int = 2 if kind != &"wall" else 1

	for _k in range(count):
		var idx: int = _spark_cursor
		_spark_cursor = (_spark_cursor + 1) % SPARK_POOL_SIZE
		if _spark_life[idx] <= 0.0:
			_active_sparks += 1

		var mi: MeshInstance3D = _sparks[idx]
		mi.material_override = mat
		mi.global_position = world_pos + n * 0.04
		mi.rotation = Vector3(randf_range(0.0, TAU), randf_range(0.0, TAU), 0.0)
		mi.scale = Vector3.ONE * scale_mult
		mi.visible = true

		var jitter: Vector3 = Vector3(randf_range(-1.4, 1.4), randf_range(0.4, 2.2), randf_range(-1.4, 1.4))
		_spark_vel[idx] = n * 2.2 + jitter
		_spark_max_life[idx] = 0.14 if kind == &"wall" else 0.18
		_spark_life[idx] = _spark_max_life[idx]

	if not is_processing():
		set_process(true)


## Genera un estallido radial ligero de fragmentos (ej. al romperse el Domo de Bastion o detonar Mina de Volt).
func spawn_ability_shatter(world_pos: Vector3, kind: StringName = &"barrier", radius_spread: float = 1.2) -> void:
	if _is_headless or _shards.is_empty():
		return

	var mat: StandardMaterial3D = _mat_shock if kind == &"shock" else _mat_shield
	var total: int = _shards.size()

	for i in range(SHARDS_PER_GROUP):
		var idx: int = _shard_cursor
		_shard_cursor = (_shard_cursor + 1) % total
		if _shard_life[idx] <= 0.0:
			_active_shards += 1

		var angle: float = (TAU / float(SHARDS_PER_GROUP)) * float(i) + randf_range(-0.25, 0.25)
		var out_dir: Vector3 = Vector3(cos(angle), randf_range(0.35, 0.95), sin(angle)).normalized()

		var sm: MeshInstance3D = _shards[idx]
		sm.material_override = mat
		sm.global_position = world_pos + Vector3(cos(angle) * radius_spread * 0.35, 0.6, sin(angle) * radius_spread * 0.35)
		sm.rotation = Vector3(randf_range(0.0, TAU), angle, randf_range(0.0, TAU))
		sm.scale = Vector3.ONE * 1.15
		sm.visible = true

		_shard_vel[idx] = out_dir * randf_range(4.2, 6.8)
		_shard_life[idx] = 0.42

	if not is_processing():
		set_process(true)


func _process(delta: float) -> void:
	if _active_sparks > 0:
		for i in range(SPARK_POOL_SIZE):
			var rem: float = _spark_life[i]
			if rem > 0.0:
				rem -= delta
				if rem <= 0.0:
					_spark_life[i] = 0.0
					_sparks[i].visible = false
					_active_sparks = maxi(_active_sparks - 1, 0)
				else:
					_spark_life[i] = rem
					_sparks[i].global_position += _spark_vel[i] * delta
					_spark_vel[i].y -= 7.5 * delta
					var t: float = rem / maxf(_spark_max_life[i], 0.01)
					_sparks[i].scale = Vector3.ONE * (0.2 + 0.9 * t)

	if _active_shards > 0:
		for j in range(_shards.size()):
			var rem_s: float = _shard_life[j]
			if rem_s > 0.0:
				rem_s -= delta
				if rem_s <= 0.0:
					_shard_life[j] = 0.0
					_shards[j].visible = false
					_active_shards = maxi(_active_shards - 1, 0)
				else:
					_shard_life[j] = rem_s
					_shards[j].global_position += _shard_vel[j] * delta
					_shard_vel[j].y -= 9.5 * delta
					_shards[j].rotate_x(5.0 * delta)
					_shards[j].rotate_y(4.0 * delta)
					var ts: float = rem_s / 0.42
					_shards[j].scale = Vector3.ONE * (0.15 + 1.0 * ts)

	if _active_sparks <= 0 and _active_shards <= 0:
		set_process(false)
