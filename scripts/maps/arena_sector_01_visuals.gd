@tool
class_name ArenaSector01Visuals
extends Node3D
## Vestido arquitectónico, cielo PBR y props modulares para `arena_sector_01.tscn`.
## Optimizado para Godot 4.8 Forward Mobile (60 FPS en Intel UHD iGPU y Android arm64):
##   - Cielo atmosférico procedural con nubes (`ProceduralPBRLibrary.create_sky_material("day_aetheris")`).
##   - Materiales PBR procedurales (albedo/roughness/normal) aplicados a la geometría estática.
##   - Skyline de rascacielos acristalados + arcos de base + props tácticos batcheados con MultiMesh.
##   - Guías chevron de wall-run, antenas, HVAC, torres de foco (0 luces dinámicas, 0 sombras en props).
##   - 0 asignaciones dinámicas en `_process()` y 100 % compatible con `--headless`.

var _holo_ring: MeshInstance3D = null
var _holo_core: MeshInstance3D = null
var _visual_container: Node3D = null


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_apply_realistic_sky()
	_apply_pbr_to_arena_geometry()
	_rebuild_arena_dressing()


func _process(delta: float) -> void:
	if _holo_ring != null:
		_holo_ring.rotate_y(0.65 * delta)
	if _holo_core != null:
		_holo_core.rotate_y(-1.15 * delta)
		_holo_core.position.y = 3.15 + sin(Time.get_ticks_msec() * 0.0028) * 0.18


func _apply_realistic_sky() -> void:
	var world_env: WorldEnvironment = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env == null or world_env.environment == null or world_env.environment.sky == null:
		return
	world_env.environment.sky.sky_material = ProceduralPBRLibrary.create_sky_material("day_aetheris")


func _apply_pbr_to_arena_geometry() -> void:
	var nav_region: Node = get_node_or_null("ArenaNavRegion")
	if nav_region == null:
		return

	var mat_floor: StandardMaterial3D = ProceduralPBRLibrary.get_material("asphalt", Vector3(0.18, 0.18, 0.18))
	var mat_aetheris: StandardMaterial3D = ProceduralPBRLibrary.get_material("concrete_aetheris", Vector3(0.24, 0.24, 0.24))
	var mat_concrete: StandardMaterial3D = ProceduralPBRLibrary.get_material("concrete", Vector3(0.22, 0.22, 0.22))
	var mat_oxide_rust: StandardMaterial3D = ProceduralPBRLibrary.get_material("oxide_rust", Vector3(0.28, 0.28, 0.28))
	var mat_metal_panel: StandardMaterial3D = ProceduralPBRLibrary.get_material("metal_panel", Vector3(0.34, 0.34, 0.34))
	var mat_metal_dark: StandardMaterial3D = ProceduralPBRLibrary.get_material("metal_dark", Vector3(0.32, 0.32, 0.32))
	var mat_wallrun_cyan: StandardMaterial3D = ProceduralPBRLibrary.get_material("wallrun_cyan", Vector3(2.0, 1.0, 1.0))
	var mat_wallrun_amber: StandardMaterial3D = ProceduralPBRLibrary.get_material("wallrun_amber", Vector3(2.0, 1.0, 1.0))

	for body: Node in nav_region.get_children():
		var body_name: String = String(body.name)
		if body_name == "ObjectiveZone":
			continue

		var target_mat: StandardMaterial3D = _resolve_geometry_material(
			body,
			body_name,
			mat_floor,
			mat_aetheris,
			mat_concrete,
			mat_oxide_rust,
			mat_metal_panel,
			mat_metal_dark,
			mat_wallrun_cyan,
			mat_wallrun_amber
		)
		if target_mat == null:
			continue

		for child: Node in body.get_children():
			if child is MeshInstance3D and child.name != "ZoneDisc":
				var mesh_inst: MeshInstance3D = child as MeshInstance3D
				if mesh_inst.mesh != null and mesh_inst.mesh.get_surface_count() > 0:
					mesh_inst.set_surface_override_material(0, target_mat)


func _resolve_geometry_material(
	body: Node,
	body_name: String,
	mat_floor: StandardMaterial3D,
	mat_aetheris: StandardMaterial3D,
	mat_concrete: StandardMaterial3D,
	mat_oxide_rust: StandardMaterial3D,
	mat_metal_panel: StandardMaterial3D,
	mat_metal_dark: StandardMaterial3D,
	mat_wallrun_cyan: StandardMaterial3D,
	mat_wallrun_amber: StandardMaterial3D
) -> StandardMaterial3D:
	if body_name == "Floor":
		return mat_floor

	if body.is_in_group("wall_run") or body_name.contains("WallRun"):
		if body_name.contains("West") or body_name.contains("Aetheris"):
			return mat_wallrun_cyan
		return mat_wallrun_amber

	if body_name.contains("SlideBeam"):
		if body_name.contains("South"):
			return mat_metal_panel
		return mat_metal_dark

	if body_name.contains("CoverMid"):
		return mat_metal_panel

	if body_name.contains("CoverFlank"):
		return mat_concrete

	if body_name.contains("Aetheris") or body_name.contains("LaneDividerS"):
		return mat_aetheris

	if body_name.contains("BaseShieldNorth") or body_name.contains("LaneDividerN"):
		return mat_oxide_rust

	if body_name.contains("Oxide") or body_name.contains("Wall"):
		return mat_concrete

	return mat_concrete


func _rebuild_arena_dressing() -> void:
	if _visual_container != null and is_instance_valid(_visual_container):
		_visual_container.queue_free()

	_visual_container = Node3D.new()
	_visual_container.name = "ArenaDressingMultiMesh"
	add_child(_visual_container)

	# Materiales PBR procedurales compartidos (world-triplanar para escalado uniforme en MultiMesh)
	var mat_aetheris_arch: StandardMaterial3D = _make_world_pbr("concrete_aetheris", Vector3(0.24, 0.24, 0.24))
	var mat_oxide_arch: StandardMaterial3D = _make_world_pbr("metal_dark", Vector3(0.28, 0.28, 0.28))
	var mat_concrete_prop: StandardMaterial3D = _make_world_pbr("concrete", Vector3(0.35, 0.35, 0.35))
	var mat_hazard_prop: StandardMaterial3D = _make_world_pbr("hazard_stripe", Vector3(0.55, 0.55, 0.55))
	var mat_metal_panel_prop: StandardMaterial3D = _make_world_pbr("metal_panel", Vector3(0.45, 0.45, 0.45))
	var mat_metal_dark_prop: StandardMaterial3D = _make_world_pbr("metal_dark", Vector3(0.45, 0.45, 0.45))
	var mat_crate_body: StandardMaterial3D = _make_world_pbr("container_olive", Vector3(0.55, 0.55, 0.55))
	var mat_glass_facade: StandardMaterial3D = _make_world_pbr("glass_facade", Vector3(0.08, 0.08, 0.08))

	var mat_cyan_glow: StandardMaterial3D = _make_unshaded(Color(0.18, 0.88, 1.0, 1.0))
	var mat_amber_glow: StandardMaterial3D = _make_unshaded(Color(1.0, 0.50, 0.14, 1.0))
	var mat_grid_line: StandardMaterial3D = _make_unshaded(Color(0.26, 0.33, 0.42, 0.82))
	var mat_beacon_red: StandardMaterial3D = _make_unshaded(Color(1.0, 0.18, 0.14, 1.0))
	var mat_lamp_white: StandardMaterial3D = _make_unshaded(Color(0.96, 0.98, 1.0, 1.0))

	# 1. Skyline realista de rascacielos acristalados (Sur Aetheris vs Norte Oxide)
	var aeth_skyline_group: Node3D = _make_sub_group("SkylineAetheris")
	var aeth_towers: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-42.0, -8.0, 62.0), Vector3(13.0, 46.0, 13.0), 8.0),
		RealisticMapProps.xf(Vector3(-18.0, -8.0, 72.0), Vector3(15.0, 68.0, 14.0), -4.0),
		RealisticMapProps.xf(Vector3(16.0, -8.0, 68.0), Vector3(14.0, 58.0, 14.0), 5.0),
		RealisticMapProps.xf(Vector3(42.0, -8.0, 58.0), Vector3(12.0, 44.0, 12.0), -10.0),
		RealisticMapProps.xf(Vector3(-56.0, -8.0, 32.0), Vector3(14.0, 50.0, 13.0), 12.0),
		RealisticMapProps.xf(Vector3(56.0, -8.0, 28.0), Vector3(13.0, 48.0, 14.0), -8.0),
		RealisticMapProps.xf(Vector3(-2.0, -8.0, 92.0), Vector3(18.0, 82.0, 16.0), 0.0),
		RealisticMapProps.xf(Vector3(34.0, -8.0, 86.0), Vector3(15.0, 62.0, 14.0), 6.0),
	]
	RealisticMapProps.build_skyline_towers(aeth_skyline_group, aeth_towers, mat_glass_facade, mat_cyan_glow)

	var oxide_skyline_group: Node3D = _make_sub_group("SkylineOxide")
	var oxide_towers: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-44.0, -8.0, -60.0), Vector3(14.0, 42.0, 13.0), -6.0),
		RealisticMapProps.xf(Vector3(-16.0, -8.0, -70.0), Vector3(16.0, 62.0, 14.0), 4.0),
		RealisticMapProps.xf(Vector3(15.0, -8.0, -66.0), Vector3(15.0, 54.0, 15.0), -5.0),
		RealisticMapProps.xf(Vector3(40.0, -8.0, -56.0), Vector3(13.0, 46.0, 12.0), 10.0),
		RealisticMapProps.xf(Vector3(-56.0, -8.0, -28.0), Vector3(14.0, 44.0, 14.0), -12.0),
		RealisticMapProps.xf(Vector3(56.0, -8.0, -32.0), Vector3(14.0, 48.0, 13.0), 8.0),
		RealisticMapProps.xf(Vector3(2.0, -8.0, -90.0), Vector3(18.0, 74.0, 16.0), 0.0),
		RealisticMapProps.xf(Vector3(-34.0, -8.0, -84.0), Vector3(14.0, 52.0, 14.0), -7.0),
	]
	RealisticMapProps.build_skyline_towers(oxide_skyline_group, oxide_towers, mat_glass_facade, mat_amber_glow)

	# 2. Arcos monumentales de base y pilares estructurales en divisores
	var aeth_arch_transforms: Array[Transform3D] = [
		_xf(Vector3(-9.5, 4.5, 34.0), Vector3(2.2, 9.0, 2.2)),
		_xf(Vector3(9.5, 4.5, 34.0), Vector3(2.2, 9.0, 2.2)),
		_xf(Vector3(0.0, 8.6, 34.0), Vector3(21.5, 1.4, 2.4)),
		_xf(Vector3(-13.0, 3.0, 4.0), Vector3(2.2, 6.0, 1.6)),
		_xf(Vector3(13.0, 3.0, 4.0), Vector3(2.2, 6.0, 1.6)),
		_xf(Vector3(-13.0, 3.0, 22.0), Vector3(2.2, 6.0, 1.6)),
		_xf(Vector3(13.0, 3.0, 22.0), Vector3(2.2, 6.0, 1.6)),
	]
	RealisticMapProps.add_box_batch(_visual_container, "AetherisArchitecture", aeth_arch_transforms, mat_aetheris_arch, false)

	var oxide_arch_transforms: Array[Transform3D] = [
		_xf(Vector3(-9.5, 4.5, -34.0), Vector3(2.4, 9.0, 2.4)),
		_xf(Vector3(9.5, 4.5, -34.0), Vector3(2.4, 9.0, 2.4)),
		_xf(Vector3(0.0, 8.6, -34.0), Vector3(22.0, 1.6, 2.6)),
		_xf(Vector3(-13.0, 3.0, -4.0), Vector3(2.2, 6.0, 1.6)),
		_xf(Vector3(13.0, 3.0, -4.0), Vector3(2.2, 6.0, 1.6)),
		_xf(Vector3(-13.0, 3.0, -22.0), Vector3(2.2, 6.0, 1.6)),
		_xf(Vector3(13.0, 3.0, -22.0), Vector3(2.2, 6.0, 1.6)),
	]
	RealisticMapProps.add_box_batch(_visual_container, "OxideArchitecture", oxide_arch_transforms, mat_oxide_arch, false)

	# 3. Props tácticos de azotea y perímetro (cero bloqueo de carriles ni NavMesh)
	var hvac_xfs: Array[Transform3D] = [
		# Azoteas de muros perimetrales (y = 6.0)
		RealisticMapProps.xf(Vector3(-24.0, 6.0, -38.0), Vector3(0.72, 0.72, 0.72), 0.0),
		RealisticMapProps.xf(Vector3(-14.0, 6.0, -38.0), Vector3(0.72, 0.72, 0.72), 0.0),
		RealisticMapProps.xf(Vector3(14.0, 6.0, -38.0), Vector3(0.72, 0.72, 0.72), 0.0),
		RealisticMapProps.xf(Vector3(24.0, 6.0, -38.0), Vector3(0.72, 0.72, 0.72), 0.0),
		RealisticMapProps.xf(Vector3(-24.0, 6.0, 38.0), Vector3(0.72, 0.72, 0.72), 180.0),
		RealisticMapProps.xf(Vector3(-14.0, 6.0, 38.0), Vector3(0.72, 0.72, 0.72), 180.0),
		RealisticMapProps.xf(Vector3(14.0, 6.0, 38.0), Vector3(0.72, 0.72, 0.72), 180.0),
		RealisticMapProps.xf(Vector3(24.0, 6.0, 38.0), Vector3(0.72, 0.72, 0.72), 180.0),
		RealisticMapProps.xf(Vector3(-32.0, 6.0, -24.0), Vector3(0.72, 0.72, 0.72), 90.0),
		RealisticMapProps.xf(Vector3(-32.0, 6.0, 24.0), Vector3(0.72, 0.72, 0.72), 90.0),
		RealisticMapProps.xf(Vector3(32.0, 6.0, -24.0), Vector3(0.72, 0.72, 0.72), -90.0),
		RealisticMapProps.xf(Vector3(32.0, 6.0, 24.0), Vector3(0.72, 0.72, 0.72), -90.0),
		# Unidades HVAC sobre divisores de carril (y = 4.4)
		RealisticMapProps.xf(Vector3(-13.0, 4.4, -13.0), Vector3(0.75, 0.75, 0.75), 90.0),
		RealisticMapProps.xf(Vector3(13.0, 4.4, -13.0), Vector3(0.75, 0.75, 0.75), -90.0),
		RealisticMapProps.xf(Vector3(-13.0, 4.4, 13.0), Vector3(0.75, 0.75, 0.75), 90.0),
		RealisticMapProps.xf(Vector3(13.0, 4.4, 13.0), Vector3(0.75, 0.75, 0.75), -90.0),
	]
	RealisticMapProps.build_rooftop_hvac_units(_visual_container, hvac_xfs, mat_metal_panel_prop, mat_metal_dark_prop)

	var antenna_xfs: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-31.8, 6.0, -37.8), Vector3(0.95, 0.95, 0.95), 25.0),
		RealisticMapProps.xf(Vector3(31.8, 6.0, -37.8), Vector3(0.95, 0.95, 0.95), -25.0),
		RealisticMapProps.xf(Vector3(-31.8, 6.0, 37.8), Vector3(0.95, 0.95, 0.95), 155.0),
		RealisticMapProps.xf(Vector3(31.8, 6.0, 37.8), Vector3(0.95, 0.95, 0.95), -155.0),
		RealisticMapProps.xf(Vector3(-9.5, 9.3, 34.0), Vector3(0.75, 0.75, 0.75), 0.0),
		RealisticMapProps.xf(Vector3(9.5, 9.3, -34.0), Vector3(0.75, 0.75, 0.75), 180.0),
	]
	RealisticMapProps.build_comms_antennas(_visual_container, antenna_xfs, mat_metal_dark_prop, mat_beacon_red)

	var light_pole_xfs: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-19.0, 6.0, -37.7), Vector3(0.85, 0.85, 0.85), 0.0),
		RealisticMapProps.xf(Vector3(19.0, 6.0, -37.7), Vector3(0.85, 0.85, 0.85), 0.0),
		RealisticMapProps.xf(Vector3(-19.0, 6.0, 37.7), Vector3(0.85, 0.85, 0.85), 180.0),
		RealisticMapProps.xf(Vector3(19.0, 6.0, 37.7), Vector3(0.85, 0.85, 0.85), 180.0),
		RealisticMapProps.xf(Vector3(-31.7, 6.0, -15.0), Vector3(0.85, 0.85, 0.85), 90.0),
		RealisticMapProps.xf(Vector3(-31.7, 6.0, 15.0), Vector3(0.85, 0.85, 0.85), 90.0),
		RealisticMapProps.xf(Vector3(31.7, 6.0, -15.0), Vector3(0.85, 0.85, 0.85), -90.0),
		RealisticMapProps.xf(Vector3(31.7, 6.0, 15.0), Vector3(0.85, 0.85, 0.85), -90.0),
	]
	RealisticMapProps.build_light_poles(_visual_container, light_pole_xfs, mat_metal_dark_prop, mat_lamp_white)

	# Barreras Jersey y cajas militares pegadas a muros de base/esquinas (fuera de carriles)
	var barrier_xfs: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-16.5, 0.0, 36.95), Vector3.ONE, 180.0),
		RealisticMapProps.xf(Vector3(-13.5, 0.0, 36.95), Vector3.ONE, 180.0),
		RealisticMapProps.xf(Vector3(13.5, 0.0, 36.95), Vector3.ONE, 180.0),
		RealisticMapProps.xf(Vector3(16.5, 0.0, 36.95), Vector3.ONE, 180.0),
		RealisticMapProps.xf(Vector3(-16.5, 0.0, -36.95), Vector3.ONE, 0.0),
		RealisticMapProps.xf(Vector3(-13.5, 0.0, -36.95), Vector3.ONE, 0.0),
		RealisticMapProps.xf(Vector3(13.5, 0.0, -36.95), Vector3.ONE, 0.0),
		RealisticMapProps.xf(Vector3(16.5, 0.0, -36.95), Vector3.ONE, 0.0),
		RealisticMapProps.xf(Vector3(-30.95, 0.0, -18.0), Vector3.ONE, 90.0),
		RealisticMapProps.xf(Vector3(-30.95, 0.0, 18.0), Vector3.ONE, 90.0),
		RealisticMapProps.xf(Vector3(30.95, 0.0, -18.0), Vector3.ONE, -90.0),
		RealisticMapProps.xf(Vector3(30.95, 0.0, 18.0), Vector3.ONE, -90.0),
	]
	RealisticMapProps.build_jersey_barriers(_visual_container, barrier_xfs, mat_concrete_prop, mat_hazard_prop)

	var crate_scale: Vector3 = Vector3(0.85, 0.85, 0.85)
	var crate_xfs: Array[Transform3D] = [
		# Esquina SO (Aetheris)
		RealisticMapProps.xf(Vector3(-29.8, 0.0, 36.2), crate_scale, 4.0),
		RealisticMapProps.xf(Vector3(-28.4, 0.0, 36.3), crate_scale, -8.0),
		RealisticMapProps.xf(Vector3(-29.6, 0.72, 36.2), crate_scale, 12.0),
		# Esquina SE (Aetheris)
		RealisticMapProps.xf(Vector3(29.8, 0.0, 36.2), crate_scale, -4.0),
		RealisticMapProps.xf(Vector3(28.4, 0.0, 36.3), crate_scale, 7.0),
		RealisticMapProps.xf(Vector3(29.6, 0.72, 36.2), crate_scale, -11.0),
		# Esquina NO (Oxide)
		RealisticMapProps.xf(Vector3(-29.8, 0.0, -36.2), crate_scale, -5.0),
		RealisticMapProps.xf(Vector3(-28.4, 0.0, -36.3), crate_scale, 9.0),
		RealisticMapProps.xf(Vector3(-29.6, 0.72, -36.2), crate_scale, -14.0),
		# Esquina NE (Oxide)
		RealisticMapProps.xf(Vector3(29.8, 0.0, -36.2), crate_scale, 5.0),
		RealisticMapProps.xf(Vector3(28.4, 0.0, -36.3), crate_scale, -7.0),
		RealisticMapProps.xf(Vector3(29.6, 0.72, -36.2), crate_scale, 10.0),
	]
	RealisticMapProps.build_military_crates(_visual_container, crate_xfs, mat_crate_body, mat_metal_dark_prop)

	# 4. Guías Chevron luminosas en ambos paneles de Wall-Run
	var wr_cyan_group: Node3D = _make_sub_group("WallRunGuidesCyan")
	var wr_cyan_xfs: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-30.15, 2.2, 0.0), Vector3(2.85, 1.9, 1.0), 90.0),
	]
	RealisticMapProps.build_wallrun_chevron_guides(wr_cyan_group, wr_cyan_xfs, mat_cyan_glow)

	var wr_amber_group: Node3D = _make_sub_group("WallRunGuidesAmber")
	var wr_amber_xfs: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(30.15, 2.2, 0.0), Vector3(2.85, 1.9, 1.0), -90.0),
	]
	RealisticMapProps.build_wallrun_chevron_guides(wr_amber_group, wr_amber_xfs, mat_amber_glow)

	# 5. Tiras luminosas tácticas AETHERIS (cian — suelo, coberturas, slide beam y arco)
	var cyan_strips: Array[Transform3D] = [
		_xf(Vector3(-3.2, 0.02, 16.5), Vector3(0.18, 0.04, 18.0)),
		_xf(Vector3(3.2, 0.02, 16.5), Vector3(0.18, 0.04, 18.0)),
		_xf(Vector3(-22.0, 0.02, 16.0), Vector3(0.22, 0.04, 24.0)),
		_xf(Vector3(22.0, 0.02, 16.0), Vector3(0.22, 0.04, 24.0)),
		_xf(Vector3(-5.5, 2.15, 9.5), Vector3(5.05, 0.12, 1.06)),
		_xf(Vector3(5.5, 2.15, 9.5), Vector3(5.05, 0.12, 1.06)),
		_xf(Vector3(0.0, 2.62, 24.5), Vector3(6.05, 0.14, 1.46)),
		_xf(Vector3(0.0, 1.38, 17.5), Vector3(6.45, 0.10, 1.24)),
		_xf(Vector3(0.0, 8.6, 32.7), Vector3(16.0, 0.28, 0.16)),
		_xf(Vector3(-22.0, 2.02, 0.0), Vector3(4.55, 0.12, 1.05)),
		_xf(Vector3(-8.5, 0.025, 6.2), Vector3(6.0, 0.03, 0.16)),
		_xf(Vector3(8.5, 0.025, 6.2), Vector3(6.0, 0.03, 0.16)),
	]
	RealisticMapProps.add_box_batch(_visual_container, "AetherisGlowStrips", cyan_strips, mat_cyan_glow, false)

	# 6. Tiras luminosas tácticas OXIDE (ámbar — suelo, coberturas, slide beam y pórtico)
	var amber_strips: Array[Transform3D] = [
		_xf(Vector3(-3.2, 0.02, -16.5), Vector3(0.18, 0.04, 18.0)),
		_xf(Vector3(3.2, 0.02, -16.5), Vector3(0.18, 0.04, 18.0)),
		_xf(Vector3(-22.0, 0.02, -16.0), Vector3(0.22, 0.04, 24.0)),
		_xf(Vector3(22.0, 0.02, -16.0), Vector3(0.22, 0.04, 24.0)),
		_xf(Vector3(-5.5, 2.15, -9.5), Vector3(5.05, 0.12, 1.06)),
		_xf(Vector3(5.5, 2.15, -9.5), Vector3(5.05, 0.12, 1.06)),
		_xf(Vector3(0.0, 2.62, -24.5), Vector3(6.05, 0.14, 1.46)),
		_xf(Vector3(0.0, 1.38, -17.5), Vector3(6.45, 0.10, 1.24)),
		_xf(Vector3(0.0, 8.6, -32.6), Vector3(16.0, 0.30, 0.16)),
		_xf(Vector3(22.0, 2.02, 0.0), Vector3(4.55, 0.12, 1.05)),
		_xf(Vector3(-8.5, 0.025, -6.2), Vector3(6.0, 0.03, 0.16)),
		_xf(Vector3(8.5, 0.025, -6.2), Vector3(6.0, 0.03, 0.16)),
	]
	RealisticMapProps.add_box_batch(_visual_container, "OxideGlowStrips", amber_strips, mat_amber_glow, false)

	# 7. Rejilla táctica de suelo + 4 balizas esquineras del Nodo Central
	var grid_lines: Array[Transform3D] = []
	for z_step: int in [-30, -20, -10, 0, 10, 20, 30]:
		grid_lines.append(_xf(Vector3(0.0, 0.015, float(z_step)), Vector3(60.0, 0.02, 0.12)))
	for x_step: int in [-24, -12, 0, 12, 24]:
		grid_lines.append(_xf(Vector3(float(x_step), 0.015, 0.0), Vector3(0.12, 0.02, 72.0)))
	for cx: float in [-4.4, 4.4]:
		for cz: float in [-4.4, 4.4]:
			grid_lines.append(_xf(Vector3(cx, 0.45, cz), Vector3(0.28, 0.9, 0.28)))
	RealisticMapProps.add_box_batch(_visual_container, "TacticalFloorGrid", grid_lines, mat_grid_line, false)

	# 8. Holograma central flotante sobre ObjectiveZone (sin tocar ObjectiveZone/ZoneDisc)
	var ring_m: TorusMesh = TorusMesh.new()
	ring_m.inner_radius = 1.15
	ring_m.outer_radius = 1.32
	ring_m.rings = 16
	ring_m.ring_segments = 8
	var holo_mat: StandardMaterial3D = StandardMaterial3D.new()
	holo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	holo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	holo_mat.albedo_color = Color(0.25, 0.9, 1.0, 0.62)

	_holo_ring = MeshInstance3D.new()
	_holo_ring.mesh = ring_m
	_holo_ring.material_override = holo_mat
	_holo_ring.position = Vector3(0.0, 3.15, 0.0)
	_holo_ring.rotation_degrees = Vector3(22.0, 0.0, 14.0)
	_holo_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_container.add_child(_holo_ring)

	var core_m: BoxMesh = BoxMesh.new()
	core_m.size = Vector3(0.55, 0.55, 0.55)
	_holo_core = MeshInstance3D.new()
	_holo_core.mesh = core_m
	_holo_core.material_override = holo_mat
	_holo_core.position = Vector3(0.0, 3.15, 0.0)
	_holo_core.rotation_degrees = Vector3(45.0, 45.0, 0.0)
	_holo_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_container.add_child(_holo_core)

	# Garantiza cast_shadow = OFF en todos los props decorativos (ahorro de shadow pass)
	_disable_decorative_shadows(_visual_container)


func _make_sub_group(group_name: String) -> Node3D:
	var n: Node3D = Node3D.new()
	n.name = group_name
	_visual_container.add_child(n)
	return n


func _disable_decorative_shadows(root: Node) -> void:
	for child: Node in root.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if child.get_child_count() > 0:
			_disable_decorative_shadows(child)


func _xf(pos: Vector3, scl: Vector3) -> Transform3D:
	return Transform3D(Basis.from_scale(scl), pos)


func _make_world_pbr(mat_id: String, uv_scale: Vector3) -> StandardMaterial3D:
	var m: StandardMaterial3D = ProceduralPBRLibrary.get_material(mat_id, uv_scale)
	if m.uv1_triplanar:
		m.uv1_world_triplanar = true
	return m


func _make_unshaded(col: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	if col.a < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m
