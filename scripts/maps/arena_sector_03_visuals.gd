@tool
class_name ArenaSector03Visuals
extends Node3D
## Visual & environmental dressing for `arena_sector_03.tscn` ("AZOTEA ZENITH").
## Target: Godot 4.8 Forward Mobile (60 FPS on Intel UHD iGPU + Android POCO F8 Pro).
## - Swaps sky to `ProceduralPBRLibrary.create_sky_material("zenith_dawn")`.
## - Applies cached 256x256 procedural PBR materials to all static arena geometry.
## - Populates batched 3D rooftop props via `RealisticMapProps` (~26 extra draw calls, 0 dynamic lights).
## - Drives a zero-allocation rotating holographic beacon over the central helipad.
## - 100% safe under `--headless` mode.

const HELIPAD_BEACON_BASE_Y: float = 3.65

var _visual_container: Node3D = null
var _holo_ring: MeshInstance3D = null
var _holo_core: MeshInstance3D = null
var _beacon_time: float = 0.0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_apply_zenith_sky()
	_apply_static_pbr_materials()
	_rebuild_rooftop_dressing()


func _process(delta: float) -> void:
	_beacon_time += delta
	if _holo_ring != null:
		_holo_ring.rotate_y(0.62 * delta)
	if _holo_core != null:
		_holo_core.rotate_y(-1.18 * delta)
		_holo_core.position.y = HELIPAD_BEACON_BASE_Y + sin(_beacon_time * 2.6) * 0.18


func _apply_zenith_sky() -> void:
	var world_env: WorldEnvironment = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env == null or world_env.environment == null:
		return
	if world_env.environment.sky == null:
		world_env.environment.sky = Sky.new()
	world_env.environment.sky.sky_material = ProceduralPBRLibrary.create_sky_material("zenith_dawn")


func _apply_static_pbr_materials() -> void:
	var nav_reg: Node3D = get_node_or_null("ArenaNavRegion") as Node3D
	if nav_reg == null:
		return

	var mat_asphalt: StandardMaterial3D = ProceduralPBRLibrary.get_material(
		"asphalt", Vector3(0.22, 0.22, 0.22)
	)
	var mat_concrete_aeth: StandardMaterial3D = ProceduralPBRLibrary.get_material(
		"concrete_aetheris", Vector3(0.30, 0.30, 0.30)
	)
	var mat_concrete: StandardMaterial3D = ProceduralPBRLibrary.get_material(
		"concrete", Vector3(0.30, 0.30, 0.30)
	)
	var mat_metal_panel: StandardMaterial3D = ProceduralPBRLibrary.get_material(
		"metal_panel", Vector3(0.45, 0.45, 0.45)
	)
	var mat_metal_dark: StandardMaterial3D = ProceduralPBRLibrary.get_material(
		"metal_dark", Vector3(0.45, 0.45, 0.45)
	)
	var mat_hazard: StandardMaterial3D = ProceduralPBRLibrary.get_material(
		"hazard_stripe", Vector3(0.65, 0.65, 0.65)
	)
	var mat_wallrun_cyan: StandardMaterial3D = ProceduralPBRLibrary.get_material(
		"wallrun_cyan", Vector3(4.0, 1.0, 1.0)
	)
	var mat_wallrun_amber: StandardMaterial3D = ProceduralPBRLibrary.get_material(
		"wallrun_amber", Vector3(4.0, 1.0, 1.0)
	)

	_set_body_material(nav_reg, "Floor", mat_asphalt)

	# South / Aetheris architectural concrete
	for aeth_name: String in [
		"WallSouthAetheris",
		"BaseBunkerSouth",
		"BaseWingSouthWest",
		"BaseWingSouthEast",
		"MidShieldSouth",
	]:
		_set_body_material(nav_reg, aeth_name, mat_concrete_aeth)

	# North / Oxide & perimeter structural concrete
	for oxide_name: String in [
		"WallNorthOxide",
		"WallWest",
		"WallEast",
		"BaseBunkerNorth",
		"BaseWingNorthWest",
		"BaseWingNorthEast",
		"MidShieldNorth",
	]:
		_set_body_material(nav_reg, oxide_name, mat_concrete)

	# Tactical metal cover blocks
	for cover_name: String in [
		"CoverMidSW",
		"CoverMidNE",
		"CoverCargoSouth",
		"CoverCargoNorth",
		"CoverEastEntrySouth",
		"CoverEastEntryNorth",
	]:
		_set_body_material(nav_reg, cover_name, mat_metal_panel)

	# Slide-under cargo gantry beam (hazard stripes) & steel support pillars
	_set_body_material(nav_reg, "SlideBeamWest", mat_hazard)
	_set_body_material(nav_reg, "SlidePillarWestOuter", mat_metal_dark)
	_set_body_material(nav_reg, "SlidePillarWestInner", mat_metal_dark)

	# Wall-run panels: Cyan (South/West) & Amber (North/East)
	_set_body_material(nav_reg, "WallRunWestOuter", mat_wallrun_cyan)
	_set_body_material(nav_reg, "WallRunEastOuterSouth", mat_wallrun_cyan)
	_set_body_material(nav_reg, "WallRunEastOuterNorth", mat_wallrun_amber)
	_set_body_material(nav_reg, "WallRunEastInner", mat_wallrun_amber)

	# Hide collider placeholder meshes for containers & Jersey barriers so
	# RealisticMapProps detailed multi-part geometry renders 1:1 with collisions.
	for replaced_name: String in [
		"ContainerWestSouthBlue",
		"ContainerWestMidOrange",
		"ContainerWestMidBlue",
		"ContainerWestNorthOrange",
		"BarrierHelipadSW",
		"BarrierHelipadSE",
		"BarrierHelipadNW",
		"BarrierHelipadNE",
		"BarrierMidSE",
		"BarrierMidNW",
	]:
		var mesh_node: MeshInstance3D = nav_reg.get_node_or_null(replaced_name + "/MeshInstance3D") as MeshInstance3D
		if mesh_node != null:
			mesh_node.visible = false


func _set_body_material(nav_reg: Node3D, body_name: String, mat: Material) -> void:
	var mesh_node: MeshInstance3D = nav_reg.get_node_or_null(body_name + "/MeshInstance3D") as MeshInstance3D
	if mesh_node != null:
		mesh_node.set_surface_override_material(0, mat)


func _rebuild_rooftop_dressing() -> void:
	if _visual_container != null and is_instance_valid(_visual_container):
		_visual_container.queue_free()

	_visual_container = Node3D.new()
	_visual_container.name = "ZenithRooftopDressing"
	add_child(_visual_container)

	# Shared PBR & emissive materials (0 dynamic lights)
	var mat_concrete: StandardMaterial3D = ProceduralPBRLibrary.get_material(
		"concrete", Vector3(0.45, 0.45, 0.45)
	)
	var mat_hazard: StandardMaterial3D = ProceduralPBRLibrary.get_material(
		"hazard_stripe", Vector3(0.90, 0.90, 0.90)
	)
	var mat_cont_blue: StandardMaterial3D = ProceduralPBRLibrary.get_material(
		"container_blue", Vector3(0.50, 0.50, 0.50)
	)
	var mat_cont_orange: StandardMaterial3D = ProceduralPBRLibrary.get_material(
		"container_orange", Vector3(0.50, 0.50, 0.50)
	)
	var mat_cont_olive: StandardMaterial3D = ProceduralPBRLibrary.get_material(
		"container_olive", Vector3(0.85, 0.85, 0.85)
	)
	var mat_metal_dark: StandardMaterial3D = ProceduralPBRLibrary.get_material(
		"metal_dark", Vector3(0.55, 0.55, 0.55)
	)
	var mat_metal_panel: StandardMaterial3D = ProceduralPBRLibrary.get_material(
		"metal_panel", Vector3(0.55, 0.55, 0.55)
	)
	var mat_oxide_rust: StandardMaterial3D = ProceduralPBRLibrary.get_material(
		"oxide_rust", Vector3(0.85, 0.85, 0.85)
	)
	var mat_helipad_deck: StandardMaterial3D = ProceduralPBRLibrary.get_material(
		"helipad_deck", Vector3(0.28, 0.28, 0.28)
	)
	var mat_glass_facade: StandardMaterial3D = ProceduralPBRLibrary.get_material(
		"glass_facade", Vector3(0.075, 0.075, 0.075)
	)

	var mat_grille_dark: StandardMaterial3D = _make_flat_pbr(Color(0.08, 0.09, 0.11), 0.35, 0.82)
	var mat_cyan_glow: StandardMaterial3D = _make_emissive(Color(0.14, 0.90, 1.0, 1.0))
	var mat_amber_glow: StandardMaterial3D = _make_emissive(Color(1.0, 0.56, 0.14, 1.0))
	var mat_beacon_red: StandardMaterial3D = _make_emissive(Color(1.0, 0.20, 0.14, 1.0))
	var mat_led_lamp: StandardMaterial3D = _make_emissive(Color(0.96, 0.98, 1.0, 1.0))
	var mat_helipad_paint: StandardMaterial3D = _make_emissive(Color(0.96, 0.82, 0.26, 0.95))

	# 1. Shipping Containers (1:1 aligned with West Lane StaticBody3D colliders)
	var blue_containers: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-21.5, 0.0, 13.5), Vector3.ONE, -90.0),
		RealisticMapProps.xf(Vector3(-16.2, 0.0, -5.8), Vector3.ONE, -90.0),
	]
	RealisticMapProps.build_shipping_containers(
		_visual_container, blue_containers, mat_cont_blue, mat_metal_dark
	)

	var orange_containers: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-16.2, 0.0, 4.2), Vector3.ONE, 90.0),
		RealisticMapProps.xf(Vector3(-21.5, 0.0, -14.5), Vector3.ONE, 90.0),
	]
	RealisticMapProps.build_shipping_containers(
		_visual_container, orange_containers, mat_cont_orange, mat_metal_dark
	)

	# 2. Jersey Concrete Barriers (1:1 aligned with 4 helipad + 2 mid barrier colliders)
	var jersey_barriers: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-6.8, 0.0, 6.8), Vector3.ONE, -45.0),
		RealisticMapProps.xf(Vector3(6.8, 0.0, 6.8), Vector3.ONE, 45.0),
		RealisticMapProps.xf(Vector3(-6.8, 0.0, -6.8), Vector3.ONE, 45.0),
		RealisticMapProps.xf(Vector3(6.8, 0.0, -6.8), Vector3.ONE, -45.0),
		RealisticMapProps.xf(Vector3(9.2, 0.0, 12.2), Vector3.ONE, 0.0),
		RealisticMapProps.xf(Vector3(-9.2, 0.0, -12.2), Vector3.ONE, 0.0),
	]
	RealisticMapProps.build_jersey_barriers(
		_visual_container, jersey_barriers, mat_concrete, mat_hazard
	)

	# 3. Military Crates clustered beside containers and base staging areas
	var military_crates: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-22.0, 0.0, 17.4), Vector3.ONE, 12.0),
		RealisticMapProps.xf(Vector3(-20.4, 0.0, 17.6), Vector3.ONE, -8.0),
		RealisticMapProps.xf(Vector3(-14.2, 0.0, 6.2), Vector3.ONE, 88.0),
		RealisticMapProps.xf(Vector3(-14.2, 0.0, -4.8), Vector3.ONE, 92.0),
		RealisticMapProps.xf(Vector3(-22.0, 0.0, -18.4), Vector3.ONE, -10.0),
		RealisticMapProps.xf(Vector3(-20.4, 0.0, -18.6), Vector3.ONE, 6.0),
		RealisticMapProps.xf(Vector3(-14.4, 0.0, 26.2), Vector3.ONE, 5.0),
		RealisticMapProps.xf(Vector3(14.4, 0.0, 26.2), Vector3.ONE, -5.0),
		RealisticMapProps.xf(Vector3(-14.4, 0.0, -26.2), Vector3.ONE, -5.0),
		RealisticMapProps.xf(Vector3(14.4, 0.0, -26.2), Vector3.ONE, 5.0),
	]
	RealisticMapProps.build_military_crates(
		_visual_container, military_crates, mat_cont_olive, mat_metal_dark
	)

	# 4. Industrial Fuel/Coolant Barrels tucked beside containers & bunkers
	var industrial_barrels: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-23.2, 0.0, 11.4)),
		RealisticMapProps.xf(Vector3(-23.3, 0.0, 12.2)),
		RealisticMapProps.xf(Vector3(-23.2, 0.0, -12.4)),
		RealisticMapProps.xf(Vector3(-23.3, 0.0, -13.2)),
		RealisticMapProps.xf(Vector3(-18.0, 0.0, 6.6)),
		RealisticMapProps.xf(Vector3(-18.1, 0.0, 5.8)),
		RealisticMapProps.xf(Vector3(-18.0, 0.0, -7.8)),
		RealisticMapProps.xf(Vector3(-18.1, 0.0, -7.0)),
		RealisticMapProps.xf(Vector3(-6.7, 0.0, 24.4)),
		RealisticMapProps.xf(Vector3(6.7, 0.0, 24.4)),
		RealisticMapProps.xf(Vector3(-6.7, 0.0, -24.4)),
		RealisticMapProps.xf(Vector3(6.7, 0.0, -24.4)),
	]
	RealisticMapProps.build_industrial_barrels(
		_visual_container, industrial_barrels, mat_oxide_rust, mat_metal_panel
	)

	# 5. Rooftop HVAC Units perched on bunker roofs & outer mechanical corners
	var hvac_units: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-3.4, 3.4, 23.5), Vector3.ONE, 0.0),
		RealisticMapProps.xf(Vector3(3.4, 3.4, 23.5), Vector3.ONE, 180.0),
		RealisticMapProps.xf(Vector3(-3.4, 3.4, -23.5), Vector3.ONE, 180.0),
		RealisticMapProps.xf(Vector3(3.4, 3.4, -23.5), Vector3.ONE, 0.0),
		RealisticMapProps.xf(Vector3(-27.8, 0.0, 33.8), Vector3.ONE, 0.0),
		RealisticMapProps.xf(Vector3(27.8, 0.0, -33.8), Vector3.ONE, 180.0),
		RealisticMapProps.xf(Vector3(-27.8, 0.0, -33.8), Vector3.ONE, 90.0),
		RealisticMapProps.xf(Vector3(27.8, 0.0, 33.8), Vector3.ONE, -90.0),
	]
	RealisticMapProps.build_rooftop_hvac_units(
		_visual_container, hvac_units, mat_metal_panel, mat_grille_dark
	)

	# 6. Rooftop Comms Antennas perched on bunkers & perimeter wall tops
	var comms_antennas: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(0.0, 3.4, 23.5), Vector3.ONE, 0.0),
		RealisticMapProps.xf(Vector3(0.0, 3.4, -23.5), Vector3.ONE, 180.0),
		RealisticMapProps.xf(Vector3(-29.2, 5.2, -36.8), Vector3.ONE, 35.0),
		RealisticMapProps.xf(Vector3(29.2, 5.2, 36.8), Vector3.ONE, -145.0),
		RealisticMapProps.xf(Vector3(29.2, 5.2, -36.8), Vector3.ONE, -45.0),
		RealisticMapProps.xf(Vector3(-29.2, 5.2, 36.8), Vector3.ONE, 135.0),
	]
	RealisticMapProps.build_comms_antennas(
		_visual_container, comms_antennas, mat_metal_dark, mat_beacon_red
	)

	# 7. Tactical Floodlight Poles (emissive LED panels only, 0 dynamic lights)
	var light_poles: Array[Transform3D] = [
		RealisticMapProps.xf(Vector3(-13.2, 0.0, -13.8), Vector3.ONE, 42.0),
		RealisticMapProps.xf(Vector3(13.2, 0.0, -13.8), Vector3.ONE, -42.0),
		RealisticMapProps.xf(Vector3(-13.2, 0.0, 13.8), Vector3.ONE, 138.0),
		RealisticMapProps.xf(Vector3(13.2, 0.0, 13.8), Vector3.ONE, -138.0),
		RealisticMapProps.xf(Vector3(-11.0, 0.0, 35.4), Vector3.ONE, 180.0),
		RealisticMapProps.xf(Vector3(11.0, 0.0, 35.4), Vector3.ONE, 180.0),
		RealisticMapProps.xf(Vector3(-11.0, 0.0, -35.4), Vector3.ONE, 0.0),
		RealisticMapProps.xf(Vector3(11.0, 0.0, -35.4), Vector3.ONE, 0.0),
	]
	RealisticMapProps.build_light_poles(
		_visual_container, light_poles, mat_metal_dark, mat_led_lamp
	)

	# 8. Glowing 3D Wall-Run Chevron Guides (`>>>` cyan & amber on all 4 wall-run panels)
	var cyan_chevrons: Array[Transform3D] = [
		# West Outer Wall-Run inner face (X = -29.5, normal +X)
		RealisticMapProps.xf(Vector3(-29.46, 2.35, 0.0), Vector3(2.50, 1.15, 1.0), 90.0),
		# East Outer South Wall-Run inner face (X = +29.5, normal -X)
		RealisticMapProps.xf(Vector3(29.46, 2.35, 10.5), Vector3(2.50, 1.15, 1.0), -90.0),
		# East Inner Divider West face facing Helipad (X = +15.8, normal -X)
		RealisticMapProps.xf(Vector3(15.76, 2.35, 0.0), Vector3(2.50, 1.15, 1.0), -90.0),
	]
	RealisticMapProps.build_wallrun_chevron_guides(_visual_container, cyan_chevrons, mat_cyan_glow)

	var amber_chevrons: Array[Transform3D] = [
		# East Outer North Wall-Run inner face (X = +29.5, normal -X)
		RealisticMapProps.xf(Vector3(29.46, 2.35, -10.5), Vector3(2.50, 1.15, 1.0), -90.0),
		# East Inner Divider East face facing Wall-Run Transit Corridor (X = +16.6, normal +X)
		RealisticMapProps.xf(Vector3(16.64, 2.35, 0.0), Vector3(2.50, 1.15, 1.0), 90.0),
	]
	RealisticMapProps.build_wallrun_chevron_guides(_visual_container, amber_chevrons, mat_amber_glow)

	# 9. Futuristic Skyport Skyline Towers encircling the rooftop (±48..±85 m)
	var skyline_towers: Array[Transform3D] = [
		# North Horizon
		RealisticMapProps.xf(Vector3(-48.0, -44.0, -68.0), Vector3(18.0, 96.0, 18.0), 8.0),
		RealisticMapProps.xf(Vector3(-18.0, -48.0, -78.0), Vector3(22.0, 128.0, 20.0), 0.0),
		RealisticMapProps.xf(Vector3(16.0, -46.0, -74.0), Vector3(20.0, 114.0, 18.0), -6.0),
		RealisticMapProps.xf(Vector3(50.0, -42.0, -64.0), Vector3(16.0, 92.0, 16.0), 12.0),
		# South Horizon
		RealisticMapProps.xf(Vector3(-46.0, -42.0, 66.0), Vector3(17.0, 88.0, 17.0), -10.0),
		RealisticMapProps.xf(Vector3(-14.0, -48.0, 80.0), Vector3(22.0, 122.0, 22.0), 4.0),
		RealisticMapProps.xf(Vector3(20.0, -46.0, 74.0), Vector3(19.0, 108.0, 19.0), 0.0),
		RealisticMapProps.xf(Vector3(52.0, -44.0, 62.0), Vector3(16.0, 94.0, 16.0), -8.0),
		# West Horizon
		RealisticMapProps.xf(Vector3(-64.0, -46.0, -34.0), Vector3(18.0, 112.0, 20.0), 5.0),
		RealisticMapProps.xf(Vector3(-74.0, -50.0, 2.0), Vector3(22.0, 134.0, 22.0), 0.0),
		RealisticMapProps.xf(Vector3(-62.0, -44.0, 36.0), Vector3(17.0, 98.0, 18.0), -7.0),
		RealisticMapProps.xf(Vector3(-82.0, -48.0, -16.0), Vector3(16.0, 118.0, 16.0), 14.0),
		# East Horizon
		RealisticMapProps.xf(Vector3(64.0, -46.0, -30.0), Vector3(18.0, 106.0, 19.0), -5.0),
		RealisticMapProps.xf(Vector3(76.0, -50.0, 6.0), Vector3(24.0, 138.0, 22.0), 0.0),
		RealisticMapProps.xf(Vector3(62.0, -44.0, 34.0), Vector3(18.0, 96.0, 17.0), 9.0),
		RealisticMapProps.xf(Vector3(82.0, -48.0, 22.0), Vector3(16.0, 116.0, 16.0), -12.0),
	]
	RealisticMapProps.build_skyline_towers(
		_visual_container, skyline_towers, mat_glass_facade, mat_metal_panel
	)

	# 10. Central Helipad Deck + Painted 'H' Touchdown Markings
	var deck_mesh: CylinderMesh = CylinderMesh.new()
	deck_mesh.top_radius = 7.4
	deck_mesh.bottom_radius = 7.6
	deck_mesh.height = 0.05
	deck_mesh.radial_segments = 36
	deck_mesh.rings = 1
	var deck_node: MeshInstance3D = MeshInstance3D.new()
	deck_node.name = "HelipadDeck"
	deck_node.mesh = deck_mesh
	deck_node.material_override = mat_helipad_deck
	deck_node.position = Vector3(0.0, 0.025, 0.0)
	deck_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	deck_node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_visual_container.add_child(deck_node)

	var helipad_marks: Array[Transform3D] = [
		# Bold 'H' emblem centered on the helipad
		RealisticMapProps.xf(Vector3(-1.55, 0.053, 0.0), Vector3(0.55, 0.012, 4.6)),
		RealisticMapProps.xf(Vector3(1.55, 0.053, 0.0), Vector3(0.55, 0.012, 4.6)),
		RealisticMapProps.xf(Vector3(0.0, 0.053, 0.0), Vector3(3.10, 0.012, 0.55)),
		# 8 radial landing-zone alignment ticks around the outer apron
		RealisticMapProps.xf(Vector3(0.0, 0.053, 6.85), Vector3(1.8, 0.012, 0.24), 0.0),
		RealisticMapProps.xf(Vector3(0.0, 0.053, -6.85), Vector3(1.8, 0.012, 0.24), 0.0),
		RealisticMapProps.xf(Vector3(6.85, 0.053, 0.0), Vector3(1.8, 0.012, 0.24), 90.0),
		RealisticMapProps.xf(Vector3(-6.85, 0.053, 0.0), Vector3(1.8, 0.012, 0.24), 90.0),
		RealisticMapProps.xf(Vector3(4.84, 0.053, 4.84), Vector3(1.4, 0.012, 0.22), 45.0),
		RealisticMapProps.xf(Vector3(-4.84, 0.053, 4.84), Vector3(1.4, 0.012, 0.22), -45.0),
		RealisticMapProps.xf(Vector3(4.84, 0.053, -4.84), Vector3(1.4, 0.012, 0.22), -45.0),
		RealisticMapProps.xf(Vector3(-4.84, 0.053, -4.84), Vector3(1.4, 0.012, 0.22), 45.0),
	]
	RealisticMapProps.add_box_batch(
		_visual_container, "HelipadMarkings", helipad_marks, mat_helipad_paint, false
	)

	# 11. Rotating Holographic Beacon above Central Helipad (animated with 0 allocations)
	var holo_mat: StandardMaterial3D = StandardMaterial3D.new()
	holo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	holo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	holo_mat.albedo_color = Color(0.22, 0.90, 1.0, 0.68)

	var ring_mesh: TorusMesh = TorusMesh.new()
	ring_mesh.inner_radius = 1.32
	ring_mesh.outer_radius = 1.50
	ring_mesh.rings = 18
	ring_mesh.ring_segments = 8

	_holo_ring = MeshInstance3D.new()
	_holo_ring.name = "HelipadHoloRing"
	_holo_ring.mesh = ring_mesh
	_holo_ring.material_override = holo_mat
	_holo_ring.position = Vector3(0.0, HELIPAD_BEACON_BASE_Y, 0.0)
	_holo_ring.rotation_degrees = Vector3(24.0, 0.0, -14.0)
	_holo_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holo_ring.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_visual_container.add_child(_holo_ring)

	var core_mesh: BoxMesh = BoxMesh.new()
	core_mesh.size = Vector3(0.60, 0.60, 0.60)

	_holo_core = MeshInstance3D.new()
	_holo_core.name = "HelipadHoloCore"
	_holo_core.mesh = core_mesh
	_holo_core.material_override = holo_mat
	_holo_core.position = Vector3(0.0, HELIPAD_BEACON_BASE_Y, 0.0)
	_holo_core.rotation_degrees = Vector3(45.0, 45.0, 0.0)
	_holo_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holo_core.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_visual_container.add_child(_holo_core)


func _make_flat_pbr(col: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	return m


func _make_emissive(col: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	if col.a < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m
