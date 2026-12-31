class_name MapIntroSequencer
extends Node3D
## Secuenciador cinematográfico pre-partida (100 % escalable por mapa).
##
## Cómo escalar a futuros mapas sin tocar código:
##   1. En cualquier mapa .tscn, añade un nodo `IntroWaypoints` con 2 o más hijos `Marker3D`
##      ordenados en el recorrido deseado.
##   2. Opcionalmente añade un `Marker3D` llamado `IntroFocusPoint` (si falta, apunta a
##      `ObjectiveZone` o al origen Vector3(0, 1.5, 0)).
##   3. Si un mapa no define `IntroWaypoints`, genera automáticamente una órbita aérea limpia
##      alrededor del punto focal.
##
## Presupuesto iGPU: 1 única Camera3D pre-instanciada en _ready(), 0 asignaciones en runtime
## y omitido automáticamente en servidor dedicado --headless.

signal intro_tick(remaining_seconds: float, total_seconds: float)
signal intro_finished()

@export var default_fov: float = 72.0
@export var end_fov: float = 78.0

var _camera: Camera3D = null
var _waypoints: Array[Vector3] = []
var _focus_point: Vector3 = Vector3(0.0, 1.5, 0.0)
var _duration: float = 20.0
var _elapsed: float = 0.0
var _active: bool = false
var _last_whole_sec: int = -1


func _ready() -> void:
	set_process(false)
	if NetworkManager.is_dedicated_server() or DisplayServer.get_name() == "headless":
		return
	_camera = Camera3D.new()
	_camera.name = "MapIntroCamera"
	_camera.fov = default_fov
	_camera.near = 0.1
	_camera.far = 350.0
	_camera.current = false
	add_child(_camera)


## Configura waypoints desde el mapa cargado (o genera una órbita de respaldo) e inicia la intro.
func start_intro(map_root: Node3D, duration_sec: float = 20.0, initial_elapsed: float = 0.0) -> void:
	_waypoints.clear()
	_duration = maxf(duration_sec, 1.0)
	_elapsed = clampf(initial_elapsed, 0.0, _duration)
	_last_whole_sec = -1

	_resolve_focus_and_waypoints(map_root)

	_active = true
	set_process(true)
	if _camera:
		_camera.current = true
		_update_camera_transform(_elapsed / _duration)
	intro_tick.emit(maxf(_duration - _elapsed, 0.0), _duration)


func sync_remaining_time(remaining_sec: float, total_sec: float) -> void:
	if not _active:
		return
	_duration = maxf(total_sec, 1.0)
	_elapsed = clampf(_duration - remaining_sec, 0.0, _duration)


func stop_intro(emit_completed: bool = false) -> void:
	if not _active and not emit_completed:
		return
	_active = false
	set_process(false)
	if _camera:
		_camera.current = false
	if emit_completed:
		intro_finished.emit()


func is_active() -> bool:
	return _active


func get_remaining_seconds() -> float:
	return maxf(_duration - _elapsed, 0.0)


func _process(delta: float) -> void:
	if not _active:
		return

	_elapsed += delta
	var remaining: float = maxf(_duration - _elapsed, 0.0)
	var t: float = clampf(_elapsed / _duration, 0.0, 1.0)

	if _camera:
		_update_camera_transform(t)

	# Pulso auditivo táctico en los últimos 3, 2, 1 segundos antes del despliegue.
	var whole_sec: int = int(ceil(remaining))
	if whole_sec != _last_whole_sec:
		_last_whole_sec = whole_sec
		if whole_sec >= 1 and whole_sec <= 3 and not NetworkManager.is_dedicated_server():
			AudioManager.play_sfx(&"hitmarker", -6.0, 0.0)

	intro_tick.emit(remaining, _duration)

	if remaining <= 0.0:
		stop_intro(true)


func _resolve_focus_and_waypoints(map_root: Node3D) -> void:
	_focus_point = Vector3(0.0, 1.6, 0.0)
	if map_root == null:
		_build_fallback_orbit()
		return

	var focus_node: Node3D = map_root.get_node_or_null("IntroFocusPoint") as Node3D
	if focus_node == null:
		focus_node = map_root.get_node_or_null("ObjectiveZone") as Node3D
	if focus_node:
		_focus_point = focus_node.global_position + Vector3(0.0, 1.6, 0.0)

	var wp_root: Node = map_root.get_node_or_null("IntroWaypoints")
	if wp_root:
		for child in wp_root.get_children():
			if child is Node3D:
				_waypoints.append((child as Node3D).global_position)

	if _waypoints.size() < 2:
		_waypoints.clear()
		_build_fallback_orbit()


func _build_fallback_orbit() -> void:
	var radius: float = 26.0
	var count: int = 6
	for i in range(count):
		var ang: float = (float(i) / float(count)) * TAU
		var h: float = 9.0 + sin(ang * 2.0) * 2.2
		_waypoints.append(_focus_point + Vector3(cos(ang) * radius, h, sin(ang) * radius))


func _update_camera_transform(t: float) -> void:
	if _camera == null or _waypoints.size() < 2:
		return

	# Suavizado ligero en el inicio y cierre del travelling.
	var smooth_t: float = t * t * (3.0 - 2.0 * t)
	var pos: Vector3 = _sample_catmull_rom(smooth_t)
	_camera.global_position = pos

	# Desplazamiento sutil del punto focal para darle sensación de dron cinematográfico vivo.
	var look_offset: Vector3 = Vector3(sin(t * TAU) * 2.5, sin(t * PI) * 0.9, cos(t * TAU) * 2.0)
	var target: Vector3 = _focus_point + look_offset
	if pos.distance_squared_to(target) > 0.25:
		_camera.look_at(target, Vector3.UP)

	_camera.fov = lerpf(default_fov, end_fov, smooth_t)


func _sample_catmull_rom(t: float) -> Vector3:
	var n: int = _waypoints.size()
	var seg_count: int = n - 1
	var scaled: float = clampf(t, 0.0, 1.0) * float(seg_count)
	var idx: int = mini(int(floor(scaled)), seg_count - 1)
	var local_t: float = scaled - float(idx)

	var p0: Vector3 = _waypoints[maxi(idx - 1, 0)]
	var p1: Vector3 = _waypoints[idx]
	var p2: Vector3 = _waypoints[mini(idx + 1, n - 1)]
	var p3: Vector3 = _waypoints[mini(idx + 2, n - 1)]

	var t2: float = local_t * local_t
	var t3: float = t2 * local_t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * local_t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)
