@tool
extends EditorScript
## PROJECT VANGUARD: ZERO PROTOCOL — Milestone 5C
## Herramienta de Editor: Auditor Táctico de Líneas de Tiro y Spawns (`tools/map_sightline_auditor.gd`).
##
## Cómo ejecutar en Godot 4.8:
##   1. Abre `res://scenes/maps/arena_sector_01.tscn` en el editor 3D.
##   2. Abre este script en el editor de Scripts (`tools/map_sightline_auditor.gd`).
##   3. Pulsa `Archivo -> Ejecutar` (o `Ctrl + Shift + X`).
##   4. Lee el reporte táctico completo en la pestaña `Salida (Output)` abajo.
##
## Qué audita mediante raycasts 3D en rejilla (Layer 1: World):
##   - Exposición Spawn-a-Spawn (detecta si Team0 puede disparar a Team1 desde el spawn).
##   - Exposición de cada Spawn hacia el Nodo Central (evita spawn-camping directo).
##   - Rejilla táctica alrededor del Nodo Central (calcula % de ángulos cubiertos vs expuestos).
##   - Inventario de paneles `wall_run` (verifica cobertura de flancos).

const EYE_HEIGHT: float = 1.6
const GRID_EXTENT: float = 24.0
const GRID_STEP: float = 6.0


func _run() -> void:
	var root: Node = get_editor_interface().get_edited_scene_root()
	if root == null or not (root is Node3D):
		push_warning("[SightlineAuditor] Abre primero una escena 3D (ej. arena_sector_01.tscn).")
		return

	var root_3d: Node3D = root as Node3D
	var world_3d: World3D = root_3d.get_world_3d()
	if world_3d == null:
		push_warning("[SightlineAuditor] No se encontró World3D activo en la escena.")
		return

	var space: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	var t0_spawns: Array[Node3D] = _collect_markers(root_3d, "Team0Spawns")
	var t1_spawns: Array[Node3D] = _collect_markers(root_3d, "Team1Spawns")
	var obj_zone: Node3D = root_3d.get_node_or_null("ObjectiveZone") as Node3D
	var obj_pos: Vector3 = obj_zone.global_position if obj_zone else Vector3.ZERO

	print("=================================================================")
	print("[SightlineAuditor] AUDITORÍA TÁCTICA — Escena: %s" % root_3d.name)
	print("=================================================================")

	# 1. Auditoría Spawn-a-Spawn (0 líneas directas = ideal para evitar spawn-kill).
	var exposed_spawn_pairs: int = 0
	var total_spawn_pairs: int = 0
	for s0 in t0_spawns:
		for s1 in t1_spawns:
			total_spawn_pairs += 1
			var p0: Vector3 = s0.global_position + Vector3(0.0, EYE_HEIGHT, 0.0)
			var p1: Vector3 = s1.global_position + Vector3(0.0, EYE_HEIGHT, 0.0)
			if _has_clear_sightline(space, p0, p1):
				exposed_spawn_pairs += 1
				print("  [ALERTA SPAWN-TO-SPAWN] Línea directa entre %s y %s (%.1f m)" % [s0.name, s1.name, p0.distance_to(p1)])

	if exposed_spawn_pairs == 0:
		print("  [OK] Spawns protegidos: 0/%d pares con línea de tiro directa entre bases." % total_spawn_pairs)
	else:
		print("  [REVISAR] %d/%d pares de spawns tienen visión directa; añade cobertura media." % [exposed_spawn_pairs, total_spawn_pairs])

	# 2. Auditoría Spawns -> Nodo Central.
	var spawns_seeing_obj: int = 0
	var all_spawns: Array[Node3D] = []
	all_spawns.append_array(t0_spawns)
	all_spawns.append_array(t1_spawns)
	var obj_eye: Vector3 = obj_pos + Vector3(0.0, EYE_HEIGHT, 0.0)
	for sp in all_spawns:
		var sp_eye: Vector3 = sp.global_position + Vector3(0.0, EYE_HEIGHT, 0.0)
		if _has_clear_sightline(space, sp_eye, obj_eye):
			spawns_seeing_obj += 1
			print("  [AVISO] %s (%s) tiene visión directa al centro del Nodo (%.1f m)." % [sp.name, sp.get_parent().name, sp_eye.distance_to(obj_eye)])
	if spawns_seeing_obj == 0:
		print("  [OK] Ningún spawn dispara directamente al centro del Nodo (anti-campeo de base).")

	# 3. Rejilla de líneas de tiro hacia el Nodo Central (detecta exceso de puntos de campeo).
	var grid_points: int = 0
	var clear_to_obj: int = 0
	var long_sightlines: int = 0
	var x: float = -GRID_EXTENT
	while x <= GRID_EXTENT:
		var z: float = -GRID_EXTENT
		while z <= GRID_EXTENT:
			var sample: Vector3 = obj_pos + Vector3(x, EYE_HEIGHT, z)
			var dist: float = sample.distance_to(obj_eye)
			if dist >= 6.0:
				grid_points += 1
				if _has_clear_sightline(space, sample, obj_eye):
					clear_to_obj += 1
					if dist >= 22.0:
						long_sightlines += 1
			z += GRID_STEP
		x += GRID_STEP

	var open_pct: float = (float(clear_to_obj) / maxf(float(grid_points), 1.0)) * 100.0
	print("-----------------------------------------------------------------")
	print("  Rejilla táctica hacia Nodo Central: %d/%d puntos abiertos (%.1f%% visibilidad)." % [clear_to_obj, grid_points, open_pct])
	print("  Líneas largas (>= 22 m) hacia el Nodo: %d" % long_sightlines)
	if open_pct > 55.0:
		print("  [RECOMENDACIÓN] Mapa demasiado abierto (>55%). Añade cobertura media para flanqueo.")
	elif open_pct < 18.0:
		print("  [RECOMENDACIÓN] Mapa muy cerrado (<18%). Abre algún ángulo para rifles/LMG.")
	else:
		print("  [OK] Balance de cobertura óptimo (rango recomendado: 20% – 50%).")

	# 4. Auditoría de paneles de Wall-Run.
	var wall_panels: int = _count_wall_run_nodes(root_3d)
	print("  Paneles de Wall-Run detectados (grupo 'wall_run'): %d" % wall_panels)
	print("=================================================================")


func _collect_markers(root: Node3D, container_name: String) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var container: Node = root.get_node_or_null(container_name)
	if container == null:
		return out
	for c in container.get_children():
		if c is Node3D:
			out.append(c as Node3D)
	return out


func _has_clear_sightline(space: PhysicsDirectSpaceState3D, from_pos: Vector3, to_pos: Vector3) -> bool:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from_pos, to_pos, 1)
	q.collide_with_areas = false
	q.collide_with_bodies = true
	return space.intersect_ray(q).is_empty()


func _count_wall_run_nodes(node: Node) -> int:
	var total: int = 1 if node.is_in_group("wall_run") else 0
	for child in node.get_children():
		total += _count_wall_run_nodes(child)
	return total
