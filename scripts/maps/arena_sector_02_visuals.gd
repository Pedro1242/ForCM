@tool
class_name ArenaSector02Visuals
extends Node3D
## Vestido industrial, cielo PBR al atardecer y props modulares para `arena_sector_02.tscn` ("Refinería Oxide").
## Optimizado para Godot 4.8 Forward Mobile (60 FPS en Intel UHD iGPU y Android arm64):
##   - Cielo atmosférico procedural (`ProceduralPBRLibrary.create_sky_material("sunset_oxide")`).
##   - Materiales PBR procedurales (albedo/roughness/normal) aplicados a la geometría estática.
##   - Skyline de rascacielos industriales + chimeneas + contenedores en plataformas exteriores.
##   - Barriles industriales, HVAC, antenas, focos y guías chevron en los 4 paneles wall-run.
##   - 0 luces dinámicas, 0 sombras en props decorativos, 0 asignaciones en `_process()`, 100 % --headless.

var _holo_outer: MeshInstance3D = null
var _holo_inner: MeshInstance3D = null
var _visual_container: Node3D = null


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_apply_realistic_sky()
	_apply_pbr_to_arena_geometry()
	_rebuild_refinery_dressing()


func _process(delta: float) -> void:
	if _holo_outer != null:
		_holo_outer.rotate_y(0.55 * delta)
	if _holo_inner != null:
		_holo_inner.rotate_y(-1.25 * delta)
		_holo_inner.position.y = 3.35 + sin(Time.get_ticks_msec() * 0.003) * 0.16


func _apply_realistic_sky() -> void:
	var world_env: WorldEnvironment = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env == null or world_env.environment == null or world_env.environment.sky == null:
		return
	world_env.environment.sky.sky_material = ProceduralPBRLibrary.create_sky_material("sunset_oxide")


func _apply_pbr_to_arena_geometry() -> void:
	var nav_region: Node = get_node_or_null("ArenaNavRegion")
	if nav_region == null:
		return

	var mat_floor: StandardMaterial3D = ProceduralPBRLibrary.get_material("metal_dark", Vector3(0.24, 0.24, 0.24))
	var mat_aetheris: StandardMaterial3D = ProceduralPBRLibrary.get_material("concrete_aetheris", Vector3(0.24, 0.24, 0.24))
	var mat_concrete: StandardMaterial3D = ProceduralPBRLibrary.get_material("concrete", Vector3(0.22, 0.22, 0.22))
	var mat_oxide_rust: StandardMaterial3D = ProceduralPBRLibrary.get_material("oxide_rust", Vector3(0.30, 0.30, 0.30))
	var mat_metal_panel: StandardMaterial3D = ProceduralPBRLibrary.get_material("metal_panel", Vector3(0.34, 0.34, 0.34))
	var mat_hazard: StandardMaterial3D = ProceduralPBRLibrary.get_material("hazard_stripe", Vector3(0.45, 0.45, 0.45))
	var mat_wallrun_amber_outer: StandardMaterial3D = ProceduralPBRLibrary.get_material("wallrun_amber", Vector3(2.2, 1.0, 1.0))
	var mat_wallrun_amber_core: StandardMaterial3D = ProceduralPBRLibrary.get_material("wallrun_amber", Vector3(1.5, 1.0, 1.0))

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
			mat_hazard,
			mat_wallrun_amber_outer,
			mat_wallrun_amber_core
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
	mat_hazard: StandardMaterial3D,
	mat_wallrun_amber_outer: StandardMaterial3D,
	mat_wallrun_amber_core: StandardMaterial3D
) -> StandardMaterial3D:
	if body_name == "Floor":
		return mat_floor

	if body.is_in_group("wall_run") or body_name.contains("WallRun"):
		if body_name.contains("Core"):
			return mat_wallrun_amber_core
		return mat_wallrun_amber_outer

	if body_name.contains("PipeSlide"):
		return mat_hazard

	if body_name.contains("Aetheris") or body_name == "CoverAsymSouthRight":
		return mat_aetheris

	if body_name == "TankFlankWestNorth" or body_name == "TankFlankEastSouth":
		return mat_oxide_rust

	if body_name.contains("TankFlank") or body_name == "CoverAsymNorthRight" or body_name == "CoverAsymSouthLeft":
		return mat_metal_panel

	if body_name == "BaseShieldNorthOxide" or body_name == "CoverAsymNorthLeft":
		return mat_oxide_rust

	if body_name.contains("Wall") or body_name.contains("Oxide"):
		return mat_concrete

	return mat_concrete


func _rebuild_refinery_dressing() -> void:
	if _visual_container != null and is_instance_valid(_visual_container):
		_visual_container.queue_free()

	_visual_container = Node3D.new()
	_visual_container.name = "RefineryDressingMultiMesh"
	add_child(_visual_container)

	# Materiales PBR procedurales compartidos (world-triplanar para MultiMesh)
	var mat_steel_dark: StandardMaterial3D = _make_world_pbr("metal_dark", Vector3(0.32, 0.32, 0.32))
	var mat_oxide_rust: StandardMaterial3D = _make_world_pbr("oxide_rust", Vector3(0.34, 0.34, 0.34))
	var mat_metal_panel: StandardMaterial3D = _make_world_pbr("metal_panel", Vector3(0.45, 0.45, 0.45))
	var mat_concrete_deck: StandardMaterial3D = _make_world_pbr("concrete", Vector3(0.24, 0.24, 0.24))
	var mat_container_orange: StandardMaterial3D = _make_world_pbr("container_orange", Vector3(0.38, 0.38, 0.38))
	var mat_container_blue: StandardMaterial3D = _make_world_pbr("container_blue", Vector3(0.38, 0.38, 0.38))
	var mat_glass_facade: StandardMaterial3D = _make_world_pbr("glass_facade", Vector3(0.08, 0.08, 0.08))

	var mat_amber_glow: StandardMaterial3D = _make_unshaded(Color(1.0, 0.48, 0.12, 1.0))
	var mat_crimson_glow: StandardMaterial3D = _make_unshaded(Color(0.96, 0.22, 0.18, 1.0))
	var mat_cyan_glow: StandardMaterial3D = _make_unshaded(Color(0.20, 0.86, 1.0, 1.0))
	var mat_floor_lines: StandardMaterial3D = _make_unshaded(Color(0.36, 0.27, 0.22, 0.82))
	var mat_lamp_sodium: StandardMaterial3D = _make_unshaded(Color(1.0, 0.84, 0.58, 1.0))

	# 1. Skyline industrial acristalado + chimeneas de fundición exteriores
	var oxide_skyline_group: Node3D = _make_sub_group("SkylineRefineryOxide")
	var oxide_towers: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-48.0, -8.0, -56.0), Vector3(14.0, 52.0, 14.0), -6.0),
		RealisticMapProps.xf(Vector3(-22.0, -8.0, -68.0), Vector3(16.0, 68.0, 15.0), 4.0),
		RealisticMapProps.xf(Vector3(18.0, -8.0, -64.0), Vector3(15.0, 60.0, 14.0), -5.0),
		RealisticMapProps.xf(Vector3(48.0, -8.0, -52.0), Vector3(13.0, 48.0, 13.0), 10.0),
		RealisticMapProps.xf(Vector3(-58.0, -8.0, -14.0), Vector3(14.0, 46.0, 14.0), -8.0),
		RealisticMapProps.xf(Vector3(58.0, -8.0, -16.0), Vector3(14.0, 50.0, 13.0), 8.0),
		RealisticMapProps.xf(Vector3(-56.0, -8.0, 38.0), Vector3(13.0, 42.0, 13.0), 12.0),
		RealisticMapProps.xf(Vector3(56.0, -8.0, 36.0), Vector3(14.0, 44.0, 14.0), -10.0),
		RealisticMapProps.xf(Vector3(0.0, -8.0, -88.0), Vector3(19.0, 78.0, 16.0), 0.0),
	]
	RealisticMapProps.build_skyline_towers(oxide_skyline_group, oxide_towers, mat_glass_facade, mat_amber_glow)

	var aeth_skyline_group: Node3D = _make_sub_group("SkylineSouthHorizon")
	var south_towers: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-34.0, -8.0, 66.0), Vector3(13.0, 46.0, 13.0), 6.0),
		RealisticMapProps.xf(Vector3(4.0, -8.0, 76.0), Vector3(16.0, 58.0, 14.0), -3.0),
		RealisticMapProps.xf(Vector3(36.0, -8.0, 64.0), Vector3(13.0, 48.0, 13.0), -7.0),
	]
	RealisticMapProps.build_skyline_towers(aeth_skyline_group, south_towers, mat_glass_facade, mat_cyan_glow)

	# Chimeneas cilíndricas de refinería + anillos incandescentes en el horizonte Norte
	var smokestack_xfs: Array[Transform3D] = [
		_xf(Vector3(-34.0, 18.0, -49.0), Vector3(4.2, 46.0, 4.2)),
		_xf(Vector3(-8.0, 21.0, -52.0), Vector3(4.8, 52.0, 4.8)),
		_xf(Vector3(28.0, 19.0, -48.0), Vector3(4.4, 48.0, 4.4)),
		_xf(Vector3(-44.0, 15.0, 14.0), Vector3(3.8, 38.0, 3.8)),
	]
	RealisticMapProps.add_cylinder_batch(_visual_container, "RefinerySmokestacks", smokestack_xfs, mat_steel_dark, 14, false)

	var stack_ring_xfs: Array[Transform3D] = [
		_xf(Vector3(-34.0, 37.5, -49.0), Vector3(4.55, 0.9, 4.55)),
		_xf(Vector3(-8.0, 43.0, -52.0), Vector3(5.15, 1.0, 5.15)),
		_xf(Vector3(28.0, 39.5, -48.0), Vector3(4.75, 0.9, 4.75)),
		_xf(Vector3(-44.0, 31.0, 14.0), Vector3(4.15, 0.85, 4.15)),
	]
	RealisticMapProps.add_cylinder_batch(_visual_container, "RefineryStackRings", stack_ring_xfs, mat_amber_glow, 14, false)

	# 2. Grúas puente superiores y contrafuertes estructurales
	var heavy_steel: Array[Transform3D] = [
		_xf(Vector3(0.0, 10.5, -14.0), Vector3(58.0, 1.1, 1.4)),
		_xf(Vector3(0.0, 10.5, 14.0), Vector3(58.0, 1.1, 1.4)),
		_xf(Vector3(-29.0, 5.25, -14.0), Vector3(1.8, 10.5, 1.8)),
		_xf(Vector3(29.0, 5.25, -14.0), Vector3(1.8, 10.5, 1.8)),
		_xf(Vector3(-29.0, 5.25, 14.0), Vector3(1.8, 10.5, 1.8)),
		_xf(Vector3(29.0, 5.25, 14.0), Vector3(1.8, 10.5, 1.8)),
	]
	RealisticMapProps.add_box_batch(_visual_container, "RefineryHeavySteel", heavy_steel, mat_steel_dark, false)

	var mid_steel: Array[Transform3D] = [
		_xf(Vector3(-28.5, 5.4, 0.0), Vector3(2.4, 0.5, 24.0)),
		_xf(Vector3(28.5, 5.4, 0.0), Vector3(2.4, 0.5, 24.0)),
		_xf(Vector3(-11.5, 4.4, 0.0), Vector3(2.0, 0.45, 13.0)),
		_xf(Vector3(11.5, 4.4, 0.0), Vector3(2.0, 0.45, 13.0)),
		_xf(Vector3(0.0, 8.2, -32.5), Vector3(22.0, 1.4, 2.2)),
		_xf(Vector3(0.0, 8.2, 32.5), Vector3(22.0, 1.4, 2.2)),
	]
	RealisticMapProps.add_box_batch(_visual_container, "RefineryMidSteel", mid_steel, mat_oxide_rust, false)

	# 3. Plataformas exteriores decorativas + Contenedores industriales (100 % fuera del área jugable)
	var outer_decks: Array[Transform3D] = [
		_xf(Vector3(-36.8, 1.8, 0.0), Vector3(11.5, 3.6, 52.0)),
		_xf(Vector3(36.8, 1.8, 0.0), Vector3(11.5, 3.6, 52.0)),
		_xf(Vector3(0.0, 1.8, -41.5), Vector3(44.0, 3.6, 10.5)),
		_xf(Vector3(0.0, 1.8, 41.5), Vector3(44.0, 3.6, 10.5)),
	]
	RealisticMapProps.add_box_batch(_visual_container, "RefineryOuterPlatforms", outer_decks, mat_concrete_deck, false)

	var oxide_containers_group: Node3D = _make_sub_group("OuterContainersOxide")
	var oxide_container_xfs: Array[Transform3D] = [
		# Plataforma Oeste (apilados para leerse sobre el muro de 6.4m)
		RealisticMapProps.xf(Vector3(-35.5, 3.6, -15.0), Vector3.ONE, 90.0),
		RealisticMapProps.xf(Vector3(-35.5, 6.2, -15.0), Vector3.ONE, 90.0),
		RealisticMapProps.xf(Vector3(-35.5, 3.6, 10.0), Vector3.ONE, 90.0),
		RealisticMapProps.xf(Vector3(-38.6, 3.6, 3.0), Vector3.ONE, 90.0),
		# Plataforma Este
		RealisticMapProps.xf(Vector3(35.5, 3.6, 15.0), Vector3.ONE, -90.0),
		RealisticMapProps.xf(Vector3(35.5, 6.2, 15.0), Vector3.ONE, -90.0),
		RealisticMapProps.xf(Vector3(35.5, 3.6, -10.0), Vector3.ONE, -90.0),
		RealisticMapProps.xf(Vector3(38.6, 3.6, -3.0), Vector3.ONE, -90.0),
		# Patio Norte (Oxide)
		RealisticMapProps.xf(Vector3(-12.0, 3.6, -40.5), Vector3.ONE, 0.0),
		RealisticMapProps.xf(Vector3(-12.0, 6.2, -40.5), Vector3.ONE, 4.0),
		RealisticMapProps.xf(Vector3(12.0, 3.6, -40.5), Vector3.ONE, 180.0),
	]
	RealisticMapProps.build_shipping_containers(oxide_containers_group, oxide_container_xfs, mat_container_orange, mat_steel_dark)

	var aeth_containers_group: Node3D = _make_sub_group("OuterContainersAetheris")
	var aeth_container_xfs: Array[Transform3D] = [
		# Patio de inserción Sur (Aetheris)
		RealisticMapProps.xf(Vector3(-13.0, 3.6, 40.5), Vector3.ONE, 0.0),
		RealisticMapProps.xf(Vector3(13.0, 3.6, 40.5), Vector3.ONE, 180.0),
		RealisticMapProps.xf(Vector3(13.0, 6.2, 40.5), Vector3.ONE, 176.0),
	]
	RealisticMapProps.build_shipping_containers(aeth_containers_group, aeth_container_xfs, mat_container_blue, mat_steel_dark)

	# 4. Barriles industriales pegados a esquinas muertas y plataformas exteriores
	var barrel_xfs: Array[Transform3D] = [
		# Esquinas interiores muertas (contra muros perimetrales, lejos de spawns y carriles)
		RealisticMapProps.xf(Vector3(-28.6, 0.0, -33.6), Vector3.ONE, 0.0),
		RealisticMapProps.xf(Vector3(-27.8, 0.0, -33.8), Vector3.ONE, 30.0),
		RealisticMapProps.xf(Vector3(-28.4, 0.0, -32.8), Vector3.ONE, 60.0),
		RealisticMapProps.xf(Vector3(28.6, 0.0, -33.6), Vector3.ONE, 15.0),
		RealisticMapProps.xf(Vector3(27.8, 0.0, -33.8), Vector3.ONE, 45.0),
		RealisticMapProps.xf(Vector3(28.4, 0.0, -32.8), Vector3.ONE, 80.0),
		RealisticMapProps.xf(Vector3(-28.6, 0.0, 33.6), Vector3.ONE, 10.0),
		RealisticMapProps.xf(Vector3(-27.8, 0.0, 33.8), Vector3.ONE, 50.0),
		RealisticMapProps.xf(Vector3(28.6, 0.0, 33.6), Vector3.ONE, 20.0),
		RealisticMapProps.xf(Vector3(27.8, 0.0, 33.8), Vector3.ONE, 70.0),
		# Racimos junto a bordes de muros Norte/Sur (fuera de zona de spawn)
		RealisticMapProps.xf(Vector3(-14.5, 0.0, -33.8), Vector3.ONE, 0.0),
		RealisticMapProps.xf(Vector3(-13.8, 0.0, -33.7), Vector3.ONE, 40.0),
		RealisticMapProps.xf(Vector3(14.5, 0.0, -33.8), Vector3.ONE, 25.0),
		RealisticMapProps.xf(Vector3(13.8, 0.0, -33.7), Vector3.ONE, 65.0),
		# Plataformas exteriores junto a contenedores
		RealisticMapProps.xf(Vector3(-33.4, 3.6, -4.0), Vector3.ONE, 0.0),
		RealisticMapProps.xf(Vector3(-33.4, 3.6, -3.2), Vector3.ONE, 35.0),
		RealisticMapProps.xf(Vector3(33.4, 3.6, 4.0), Vector3.ONE, 15.0),
		RealisticMapProps.xf(Vector3(33.4, 3.6, 3.2), Vector3.ONE, 55.0),
	]
	RealisticMapProps.build_industrial_barrels(_visual_container, barrel_xfs, mat_oxide_rust, mat_metal_panel)

	# 5. Unidades HVAC / ventilación en azoteas de muros (y = 6.4) y plataformas exteriores
	var hvac_xfs: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-22.0, 6.4, -35.0), Vector3(0.72, 0.72, 0.72), 0.0),
		RealisticMapProps.xf(Vector3(-12.0, 6.4, -35.0), Vector3(0.72, 0.72, 0.72), 0.0),
		RealisticMapProps.xf(Vector3(12.0, 6.4, -35.0), Vector3(0.72, 0.72, 0.72), 0.0),
		RealisticMapProps.xf(Vector3(22.0, 6.4, -35.0), Vector3(0.72, 0.72, 0.72), 0.0),
		RealisticMapProps.xf(Vector3(-22.0, 6.4, 35.0), Vector3(0.72, 0.72, 0.72), 180.0),
		RealisticMapProps.xf(Vector3(-12.0, 6.4, 35.0), Vector3(0.72, 0.72, 0.72), 180.0),
		RealisticMapProps.xf(Vector3(12.0, 6.4, 35.0), Vector3(0.72, 0.72, 0.72), 180.0),
		RealisticMapProps.xf(Vector3(22.0, 6.4, 35.0), Vector3(0.72, 0.72, 0.72), 180.0),
		RealisticMapProps.xf(Vector3(-30.0, 6.4, -22.0), Vector3(0.72, 0.72, 0.72), 90.0),
		RealisticMapProps.xf(Vector3(-30.0, 6.4, 22.0), Vector3(0.72, 0.72, 0.72), 90.0),
		RealisticMapProps.xf(Vector3(30.0, 6.4, -22.0), Vector3(0.72, 0.72, 0.72), -90.0),
		RealisticMapProps.xf(Vector3(30.0, 6.4, 22.0), Vector3(0.72, 0.72, 0.72), -90.0),
		# Extractores pesados sobre plataformas exteriores
		RealisticMapProps.xf(Vector3(-35.5, 3.6, -2.0), Vector3(1.15, 1.15, 1.15), 90.0),
		RealisticMapProps.xf(Vector3(35.5, 3.6, 2.0), Vector3(1.15, 1.15, 1.15), -90.0),
	]
	RealisticMapProps.build_rooftop_hvac_units(_visual_container, hvac_xfs, mat_oxide_rust, mat_steel_dark)

	# 6. Antenas de comunicaciones y torres de foco industriales (0 luces dinámicas)
	var antenna_xfs: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-29.8, 6.4, -34.8), Vector3(0.95, 0.95, 0.95), 20.0),
		RealisticMapProps.xf(Vector3(29.8, 6.4, -34.8), Vector3(0.95, 0.95, 0.95), -20.0),
		RealisticMapProps.xf(Vector3(-29.8, 6.4, 34.8), Vector3(0.95, 0.95, 0.95), 160.0),
		RealisticMapProps.xf(Vector3(29.8, 6.4, 34.8), Vector3(0.95, 0.95, 0.95), -160.0),
		RealisticMapProps.xf(Vector3(-29.0, 10.5, -14.0), Vector3(0.78, 0.78, 0.78), 0.0),
		RealisticMapProps.xf(Vector3(29.0, 10.5, 14.0), Vector3(0.78, 0.78, 0.78), 180.0),
	]
	RealisticMapProps.build_comms_antennas(_visual_container, antenna_xfs, mat_steel_dark, mat_crimson_glow)

	var light_pole_xfs: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-17.0, 6.4, -34.7), Vector3(0.85, 0.85, 0.85), 0.0),
		RealisticMapProps.xf(Vector3(17.0, 6.4, -34.7), Vector3(0.85, 0.85, 0.85), 0.0),
		RealisticMapProps.xf(Vector3(-17.0, 6.4, 34.7), Vector3(0.85, 0.85, 0.85), 180.0),
		RealisticMapProps.xf(Vector3(17.0, 6.4, 34.7), Vector3(0.85, 0.85, 0.85), 180.0),
		RealisticMapProps.xf(Vector3(-29.7, 6.4, -15.0), Vector3(0.85, 0.85, 0.85), 90.0),
		RealisticMapProps.xf(Vector3(-29.7, 6.4, 15.0), Vector3(0.85, 0.85, 0.85), 90.0),
		RealisticMapProps.xf(Vector3(29.7, 6.4, -15.0), Vector3(0.85, 0.85, 0.85), -90.0),
		RealisticMapProps.xf(Vector3(29.7, 6.4, 15.0), Vector3(0.85, 0.85, 0.85), -90.0),
	]
	RealisticMapProps.build_light_poles(_visual_container, light_pole_xfs, mat_steel_dark, mat_lamp_sodium)

	# 7. Guías Chevron nítidas en los 4 paneles de Wall-Run (2 exteriores elevados + 2 de reactor)
	var wr_outer_group: Node3D = _make_sub_group("WallRunGuidesOuterAmber")
	var wr_outer_xfs: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-28.15, 2.7, 0.0), Vector3(3.25, 1.95, 1.0), 90.0),
		RealisticMapProps.xf(Vector3(28.15, 2.7, 0.0), Vector3(3.25, 1.95, 1.0), -90.0),
	]
	RealisticMapProps.build_wallrun_chevron_guides(wr_outer_group, wr_outer_xfs, mat_amber_glow)

	var wr_core_group: Node3D = _make_sub_group("WallRunGuidesCoreCrimson")
	var wr_core_xfs: Array[Transform3D] = [
		# WallRunCoreWest (ambas caras jugables)
		RealisticMapProps.xf(Vector3(-10.65, 2.0, 0.0), Vector3(1.85, 1.45, 1.0), 90.0),
		RealisticMapProps.xf(Vector3(-12.35, 2.0, 0.0), Vector3(1.85, 1.45, 1.0), -90.0),
		# WallRunCoreEast (ambas caras jugables)
		RealisticMapProps.xf(Vector3(10.65, 2.0, 0.0), Vector3(1.85, 1.45, 1.0), -90.0),
		RealisticMapProps.xf(Vector3(12.35, 2.0, 0.0), Vector3(1.85, 1.45, 1.0), 90.0),
	]
	RealisticMapProps.build_wallrun_chevron_guides(wr_core_group, wr_core_xfs, mat_crimson_glow)

	# 8. Guías luminosas de suelo y remates tácticos por facción
	var amber_strips: Array[Transform3D] = [
		_xf(Vector3(-4.0, 0.025, -16.0), Vector3(0.2, 0.04, 18.0)),
		_xf(Vector3(4.0, 0.025, -16.0), Vector3(0.2, 0.04, 18.0)),
		_xf(Vector3(0.0, 8.2, -31.2), Vector3(16.0, 0.3, 0.18)),
		_xf(Vector3(0.0, 1.32, 16.0), Vector3(6.85, 0.10, 1.24)),
	]
	RealisticMapProps.add_box_batch(_visual_container, "RefineryAmberGlow", amber_strips, mat_amber_glow, false)

	var crimson_strips: Array[Transform3D] = [
		_xf(Vector3(-6.2, 2.15, -8.5), Vector3(5.2, 0.12, 1.1)),
		_xf(Vector3(6.2, 2.15, -10.0), Vector3(4.6, 0.12, 1.1)),
		_xf(Vector3(0.0, 2.65, -22.5), Vector3(6.4, 0.14, 1.45)),
		_xf(Vector3(0.0, 1.32, -16.0), Vector3(6.85, 0.10, 1.24)),
	]
	RealisticMapProps.add_box_batch(_visual_container, "RefineryCrimsonGlow", crimson_strips, mat_crimson_glow, false)

	var cyan_strips: Array[Transform3D] = [
		_xf(Vector3(-4.0, 0.025, 16.0), Vector3(0.2, 0.04, 18.0)),
		_xf(Vector3(4.0, 0.025, 16.0), Vector3(0.2, 0.04, 18.0)),
		_xf(Vector3(0.0, 8.2, 31.2), Vector3(16.0, 0.3, 0.18)),
		_xf(Vector3(0.0, 2.65, 22.5), Vector3(6.4, 0.14, 1.45)),
		_xf(Vector3(6.2, 2.15, 8.5), Vector3(5.2, 0.12, 1.1)),
		_xf(Vector3(-6.2, 2.15, 10.0), Vector3(4.6, 0.12, 1.1)),
	]
	RealisticMapProps.add_box_batch(_visual_container, "RefineryAetherisEntry", cyan_strips, mat_cyan_glow, false)

	# 9. Rejilla de piso industrial + 4 postes del reactor central
	var floor_grid: Array[Transform3D] = []
	for z_s: int in [-28, -18, -8, 0, 8, 18, 28]:
		floor_grid.append(_xf(Vector3(0.0, 0.015, float(z_s)), Vector3(56.0, 0.02, 0.12)))
	for x_s: int in [-22, -11, 0, 11, 22]:
		floor_grid.append(_xf(Vector3(float(x_s), 0.015, 0.0), Vector3(0.12, 0.02, 66.0)))
	for cx: float in [-4.5, 4.5]:
		for cz: float in [-4.5, 4.5]:
			floor_grid.append(_xf(Vector3(cx, 0.5, cz), Vector3(0.32, 1.0, 0.32)))
	RealisticMapProps.add_box_batch(_visual_container, "RefineryFloorGrid", floor_grid, mat_floor_lines, false)

	# 10. Baliza industrial giratoria central (sin tocar ObjectiveZone/ZoneDisc)
	var ring_m: TorusMesh = TorusMesh.new()
	ring_m.inner_radius = 1.25
	ring_m.outer_radius = 1.45
	ring_m.rings = 16
	ring_m.ring_segments = 8
	var holo_mat: StandardMaterial3D = StandardMaterial3D.new()
	holo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	holo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	holo_mat.albedo_color = Color(1.0, 0.52, 0.16, 0.68)

	_holo_outer = MeshInstance3D.new()
	_holo_outer.mesh = ring_m
	_holo_outer.material_override = holo_mat
	_holo_outer.position = Vector3(0.0, 3.35, 0.0)
	_holo_outer.rotation_degrees = Vector3(26.0, 0.0, -16.0)
	_holo_outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_container.add_child(_holo_outer)

	var core_m: BoxMesh = BoxMesh.new()
	core_m.size = Vector3(0.62, 0.62, 0.62)
	_holo_inner = MeshInstance3D.new()
	_holo_inner.mesh = core_m
	_holo_inner.material_override = holo_mat
	_holo_inner.position = Vector3(0.0, 3.35, 0.0)
	_holo_inner.rotation_degrees = Vector3(45.0, 45.0, 0.0)
	_holo_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_container.add_child(_holo_inner)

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
