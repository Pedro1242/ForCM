@tool
class_name RealisticMapProps
extends RefCounted
## Batched, Forward-Mobile-optimized procedural map prop builders for
## PROJECT VANGUARD: ZERO PROTOCOL (Godot 4.8, 60 FPS on Intel UHD & Android).
##
## Design rules:
## - Every prop builder batches all instances into minimal MultiMeshInstance3D
##   nodes (1-3 draw calls per prop type regardless of prop count).
## - ZERO dynamic lights are ever spawned; beacons, lamps, and wall-run guides
##   rely purely on emissive materials.
## - Shadows are disabled (SHADOW_CASTING_SETTING_OFF) on all decorative
##   sub-parts, trim, small props, and distant skyline meshes.
## - Safe for --headless execution (DisplayServer.get_name() == "headless").
##
## Coordinate conventions:
## - Grounded props (barriers, containers, crates, barrels, HVAC, antennas,
##   light poles, skyline towers) use bottom-center origin (y = 0 at base).
## - Wall-run chevron guides use panel-center origin with +X along run direction,
##   +Y up along the wall, and +Z outward from the wall surface.
## - `build_skyline_towers` interprets transform scale as tower dimensions
##   (width, height, depth) in meters.


## Builds a Transform3D at `pos` rotated around Y by `yaw_deg` with local scale `scale_v`.
static func xf(pos: Vector3, scale_v: Vector3 = Vector3.ONE, yaw_deg: float = 0.0) -> Transform3D:
	var rot_basis: Basis = Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var scaled_basis: Basis = rot_basis * Basis.from_scale(scale_v)
	return Transform3D(scaled_basis, pos)


## Adds a batched unit BoxMesh (1x1x1, centered at origin) MultiMeshInstance3D.
static func add_box_batch(
	parent: Node3D,
	node_name: String,
	transforms: Array[Transform3D],
	mat: Material,
	cast_shadow: bool = false
) -> MultiMeshInstance3D:
	if parent == null or transforms.is_empty():
		return null
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3.ONE
	return _create_multimesh_batch(parent, node_name, mesh, transforms, mat, cast_shadow)


## Adds a batched unit CylinderMesh (diameter 1.0, height 1.0, centered at origin).
static func add_cylinder_batch(
	parent: Node3D,
	node_name: String,
	transforms: Array[Transform3D],
	mat: Material,
	radial_segments: int = 12,
	cast_shadow: bool = false
) -> MultiMeshInstance3D:
	if parent == null or transforms.is_empty():
		return null
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = 0.5
	mesh.bottom_radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = clampi(radial_segments, 6, 32)
	mesh.rings = 1
	return _create_multimesh_batch(parent, node_name, mesh, transforms, mat, cast_shadow)


## Builds concrete Jersey highway/tactical barriers using exactly 3 MultiMesh batches:
## 1) Wide concrete base plinth
## 2) Tapered trapezoidal upper concrete wall
## 3) Top hazard reflector strip
## Base size at Vector3.ONE: 2.8m (X) x 1.06m (Y) x 0.68m (Z), origin at bottom-center.
static func build_jersey_barriers(
	parent: Node3D,
	transforms: Array[Transform3D],
	body_mat: Material,
	stripe_mat: Material
) -> void:
	if parent == null or transforms.is_empty():
		return

	var count: int = transforms.size()
	var base_xfs: Array[Transform3D] = []
	var upper_xfs: Array[Transform3D] = []
	var stripe_xfs: Array[Transform3D] = []
	base_xfs.resize(count)
	upper_xfs.resize(count)
	stripe_xfs.resize(count)

	var local_base: Transform3D = _local_box(Vector3(0.0, 0.16, 0.0), Vector3(2.80, 0.32, 0.68))
	var local_upper: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.32, 0.0))
	var local_stripe: Transform3D = _local_box(Vector3(0.0, 1.03, 0.0), Vector3(2.74, 0.06, 0.28))

	for i: int in range(count):
		var t: Transform3D = transforms[i]
		base_xfs[i] = t * local_base
		upper_xfs[i] = t * local_upper
		stripe_xfs[i] = t * local_stripe

	add_box_batch(parent, "JerseyBarrierBases", base_xfs, body_mat, false)
	var tapered_mesh: ArrayMesh = _create_tapered_barrier_mesh(2.78, 0.68, 0.60, 0.26)
	_create_multimesh_batch(parent, "JerseyBarrierWalls", tapered_mesh, upper_xfs, body_mat, true)
	add_box_batch(parent, "JerseyBarrierStripes", stripe_xfs, stripe_mat, false)


## Builds industrial cargo containers (corrugated body + corner steel frames +
## roof/base rails + recessed door seam & locking bars) batched into 2 MultiMeshes.
## Base size at Vector3.ONE: 6.0m (X) x 2.6m (Y) x 2.4m (Z), origin at bottom-center.
static func build_shipping_containers(
	parent: Node3D,
	transforms: Array[Transform3D],
	body_mat: Material,
	frame_mat: Material
) -> void:
	if parent == null or transforms.is_empty():
		return

	var body_parts: Array[Transform3D] = [
		_local_box(Vector3(0.0, 1.30, 0.0), Vector3(5.84, 2.42, 2.26)),
		_local_box(Vector3(-2.30, 1.30, 0.0), Vector3(0.16, 2.28, 2.34)),
		_local_box(Vector3(-1.64, 1.30, 0.0), Vector3(0.16, 2.28, 2.34)),
		_local_box(Vector3(-0.98, 1.30, 0.0), Vector3(0.16, 2.28, 2.34)),
		_local_box(Vector3(-0.33, 1.30, 0.0), Vector3(0.16, 2.28, 2.34)),
		_local_box(Vector3(0.33, 1.30, 0.0), Vector3(0.16, 2.28, 2.34)),
		_local_box(Vector3(0.98, 1.30, 0.0), Vector3(0.16, 2.28, 2.34)),
		_local_box(Vector3(1.64, 1.30, 0.0), Vector3(0.16, 2.28, 2.34)),
		_local_box(Vector3(2.30, 1.30, 0.0), Vector3(0.16, 2.28, 2.34)),
	]

	var frame_parts: Array[Transform3D] = [
		# 4 corner steel frame beams
		_local_box(Vector3(-2.92, 1.30, -1.12), Vector3(0.16, 2.60, 0.16)),
		_local_box(Vector3(2.92, 1.30, -1.12), Vector3(0.16, 2.60, 0.16)),
		_local_box(Vector3(-2.92, 1.30, 1.12), Vector3(0.16, 2.60, 0.16)),
		_local_box(Vector3(2.92, 1.30, 1.12), Vector3(0.16, 2.60, 0.16)),
		# Roof rail frame (2 long + 2 end rails)
		_local_box(Vector3(0.0, 2.53, -1.12), Vector3(6.00, 0.14, 0.16)),
		_local_box(Vector3(0.0, 2.53, 1.12), Vector3(6.00, 0.14, 0.16)),
		_local_box(Vector3(-2.92, 2.53, 0.0), Vector3(0.16, 0.14, 2.40)),
		_local_box(Vector3(2.92, 2.53, 0.0), Vector3(0.16, 0.14, 2.40)),
		# Bottom side rails
		_local_box(Vector3(0.0, 0.07, -1.12), Vector3(6.00, 0.14, 0.16)),
		_local_box(Vector3(0.0, 0.07, 1.12), Vector3(6.00, 0.14, 0.16)),
		# Recessed door center seam ridge & dual locking rods (+X end)
		_local_box(Vector3(2.93, 1.30, 0.0), Vector3(0.08, 2.34, 0.10)),
		_local_box(Vector3(2.95, 1.30, -0.44), Vector3(0.07, 2.32, 0.07)),
		_local_box(Vector3(2.95, 1.30, 0.44), Vector3(0.07, 2.32, 0.07)),
	]

	var body_xfs: Array[Transform3D] = _expand_parts(transforms, body_parts)
	var frame_xfs: Array[Transform3D] = _expand_parts(transforms, frame_parts)

	add_box_batch(parent, "ShippingContainerBodies", body_xfs, body_mat, true)
	add_box_batch(parent, "ShippingContainerFrames", frame_xfs, frame_mat, false)


## Builds tactical equipment/ammo crates (body + slightly wider beveled lid +
## metallic corner/clasp bands) batched into 2 MultiMeshes.
## Base size at Vector3.ONE: 1.4m (X) x 0.85m (Y) x 0.85m (Z), origin at bottom-center.
static func build_military_crates(
	parent: Node3D,
	transforms: Array[Transform3D],
	body_mat: Material,
	trim_mat: Material
) -> void:
	if parent == null or transforms.is_empty():
		return

	var body_parts: Array[Transform3D] = [
		# Main crate body
		_local_box(Vector3(0.0, 0.34, 0.0), Vector3(1.32, 0.68, 0.78)),
		# Slightly wider overhanging lid
		_local_box(Vector3(0.0, 0.745, 0.0), Vector3(1.40, 0.13, 0.85)),
		# Stepped top bevel cap on lid
		_local_box(Vector3(0.0, 0.83, 0.0), Vector3(1.28, 0.04, 0.74)),
	]

	var trim_parts: Array[Transform3D] = [
		# 2 metallic strapping bands
		_local_box(Vector3(-0.42, 0.39, 0.0), Vector3(0.08, 0.76, 0.82)),
		_local_box(Vector3(0.42, 0.39, 0.0), Vector3(0.08, 0.76, 0.82)),
		# 4 metallic corner guards
		_local_box(Vector3(-0.65, 0.34, -0.38), Vector3(0.09, 0.68, 0.09)),
		_local_box(Vector3(0.65, 0.34, -0.38), Vector3(0.09, 0.68, 0.09)),
		_local_box(Vector3(-0.65, 0.34, 0.38), Vector3(0.09, 0.68, 0.09)),
		_local_box(Vector3(0.65, 0.34, 0.38), Vector3(0.09, 0.68, 0.09)),
		# 2 heavy clasp latches spanning front & back lid seam
		_local_box(Vector3(-0.34, 0.66, 0.0), Vector3(0.10, 0.14, 0.87)),
		_local_box(Vector3(0.34, 0.66, 0.0), Vector3(0.10, 0.14, 0.87)),
	]

	var body_xfs: Array[Transform3D] = _expand_parts(transforms, body_parts)
	var trim_xfs: Array[Transform3D] = _expand_parts(transforms, trim_parts)

	add_box_batch(parent, "MilitaryCrateBodies", body_xfs, body_mat, false)
	add_box_batch(parent, "MilitaryCrateTrim", trim_xfs, trim_mat, false)


## Builds cylindrical fuel/coolant drums (12-segment CylinderMesh) with raised
## metallic rolling rim rings batched into 2 MultiMeshes.
## Base size at Vector3.ONE: 0.64m diameter x 0.94m height, origin at bottom-center.
static func build_industrial_barrels(
	parent: Node3D,
	transforms: Array[Transform3D],
	body_mat: Material,
	band_mat: Material
) -> void:
	if parent == null or transforms.is_empty():
		return

	var body_parts: Array[Transform3D] = [
		_local_box(Vector3(0.0, 0.47, 0.0), Vector3(0.60, 0.94, 0.60)),
	]

	var band_parts: Array[Transform3D] = [
		# Lower raised metallic rolling hoop
		_local_box(Vector3(0.0, 0.30, 0.0), Vector3(0.645, 0.055, 0.645)),
		# Upper raised metallic rolling hoop
		_local_box(Vector3(0.0, 0.64, 0.0), Vector3(0.645, 0.055, 0.645)),
		# Top chime lip ring
		_local_box(Vector3(0.0, 0.92, 0.0), Vector3(0.635, 0.04, 0.635)),
	]

	var body_xfs: Array[Transform3D] = _expand_parts(transforms, body_parts)
	var band_xfs: Array[Transform3D] = _expand_parts(transforms, band_parts)

	add_cylinder_batch(parent, "IndustrialBarrelBodies", body_xfs, body_mat, 12, false)
	add_cylinder_batch(parent, "IndustrialBarrelBands", band_xfs, band_mat, 12, false)


## Builds rooftop ventilation/AC units (housing box + top fan shroud cylinder +
## dark side louver grilles + exhaust pipe) batched into 3 MultiMeshes.
## Base size at Vector3.ONE: 2.2m (X) x 1.8m (Y incl. stack) x 1.5m (Z), bottom-center.
static func build_rooftop_hvac_units(
	parent: Node3D,
	transforms: Array[Transform3D],
	body_mat: Material,
	grille_mat: Material
) -> void:
	if parent == null or transforms.is_empty():
		return

	var housing_parts: Array[Transform3D] = [
		# Mounting skids
		_local_box(Vector3(0.0, 0.05, -0.62), Vector3(2.24, 0.10, 0.16)),
		_local_box(Vector3(0.0, 0.05, 0.62), Vector3(2.24, 0.10, 0.16)),
		# Main sheet-metal housing box
		_local_box(Vector3(0.0, 0.66, 0.0), Vector3(2.16, 1.12, 1.46)),
		# Top overhanging service cover lip
		_local_box(Vector3(0.0, 1.26, 0.0), Vector3(2.22, 0.08, 1.52)),
	]

	var cylinder_parts: Array[Transform3D] = [
		# Top fan shroud cylinder
		_local_box(Vector3(-0.36, 1.42, 0.0), Vector3(0.94, 0.24, 0.94)),
		# Exhaust vent stack pipe
		_local_box(Vector3(0.68, 1.54, -0.32), Vector3(0.26, 0.48, 0.26)),
		# Exhaust rain cap
		_local_box(Vector3(0.68, 1.80, -0.32), Vector3(0.38, 0.05, 0.38)),
	]

	var grille_parts: Array[Transform3D] = [
		# 3 slatted horizontal dark intake louvers spanning both +Z and -Z faces
		_local_box(Vector3(0.0, 0.42, 0.0), Vector3(1.62, 0.14, 1.50)),
		_local_box(Vector3(0.0, 0.65, 0.0), Vector3(1.62, 0.14, 1.50)),
		_local_box(Vector3(0.0, 0.88, 0.0), Vector3(1.62, 0.14, 1.50)),
		# Side louver panel (-X face)
		_local_box(Vector3(-1.08, 0.66, 0.0), Vector3(0.06, 0.66, 0.96)),
		# Dark recessed fan core inside top shroud
		_local_box(Vector3(-0.36, 1.52, 0.0), Vector3(0.66, 0.06, 0.66)),
	]

	var housing_xfs: Array[Transform3D] = _expand_parts(transforms, housing_parts)
	var cylinder_xfs: Array[Transform3D] = _expand_parts(transforms, cylinder_parts)
	var grille_xfs: Array[Transform3D] = _expand_parts(transforms, grille_parts)

	add_box_batch(parent, "HvacHousings", housing_xfs, body_mat, false)
	add_cylinder_batch(parent, "HvacCylinders", cylinder_xfs, body_mat, 12, false)
	add_box_batch(parent, "HvacGrilles", grille_xfs, grille_mat, false)


## Builds rooftop communication towers (base pedestal + tall mast cylinder +
## 2 perpendicular cross-bars + microwave dish + glowing tip beacon, ZERO dynamic lights).
## Base size at Vector3.ONE: ~7.5m tall, origin at bottom-center.
static func build_comms_antennas(
	parent: Node3D,
	transforms: Array[Transform3D],
	pole_mat: Material,
	beacon_mat: Material
) -> void:
	if parent == null or transforms.is_empty():
		return

	var frame_parts: Array[Transform3D] = [
		# Base concrete/steel pedestal
		_local_box(Vector3(0.0, 0.175, 0.0), Vector3(1.10, 0.35, 1.10)),
		_local_box(Vector3(0.0, 0.575, 0.0), Vector3(0.62, 0.45, 0.62)),
		# Lower cross-bar (X-axis) + dipole elements
		_local_box(Vector3(0.0, 4.40, 0.0), Vector3(2.10, 0.09, 0.09)),
		_local_box(Vector3(-0.96, 4.40, 0.0), Vector3(0.06, 0.86, 0.06)),
		_local_box(Vector3(0.96, 4.40, 0.0), Vector3(0.06, 0.86, 0.06)),
		# Upper cross-bar (Z-axis) + dipole elements
		_local_box(Vector3(0.0, 5.85, 0.0), Vector3(0.09, 0.09, 1.54)),
		_local_box(Vector3(0.0, 5.85, -0.70), Vector3(0.06, 0.66, 0.06)),
		_local_box(Vector3(0.0, 5.85, 0.70), Vector3(0.06, 0.66, 0.06)),
	]

	var dish_basis: Basis = Basis(Vector3.FORWARD, deg_to_rad(90.0)) * Basis.from_scale(Vector3(0.58, 0.18, 0.58))
	var mast_parts: Array[Transform3D] = [
		# Lower mast cylinder
		_local_box(Vector3(0.0, 2.50, 0.0), Vector3(0.22, 3.60, 0.22)),
		# Upper tapered mast cylinder
		_local_box(Vector3(0.0, 5.75, 0.0), Vector3(0.13, 3.00, 0.13)),
		# Side-mounted microwave relay drum
		Transform3D(dish_basis, Vector3(0.24, 3.40, 0.0)),
	]

	var beacon_parts: Array[Transform3D] = [
		# Glowing aviation warning beacon at the mast tip (emissive mesh only)
		_local_box(Vector3(0.0, 7.38, 0.0), Vector3(0.22, 0.26, 0.22)),
	]

	var frame_xfs: Array[Transform3D] = _expand_parts(transforms, frame_parts)
	var mast_xfs: Array[Transform3D] = _expand_parts(transforms, mast_parts)
	var beacon_xfs: Array[Transform3D] = _expand_parts(transforms, beacon_parts)

	add_box_batch(parent, "CommsAntennaFrames", frame_xfs, pole_mat, false)
	add_cylinder_batch(parent, "CommsAntennaMasts", mast_xfs, pole_mat, 12, false)
	add_cylinder_batch(parent, "CommsAntennaBeacons", beacon_xfs, beacon_mat, 12, false)


## Builds tactical floodlight poles (vertical mast + angled top arm + emissive
## LED floodlight head — mesh only, ZERO dynamic lights).
## Base size at Vector3.ONE: ~6.3m tall, arm & floodlight aim toward +Z, bottom-center.
static func build_light_poles(
	parent: Node3D,
	transforms: Array[Transform3D],
	pole_mat: Material,
	lamp_mat: Material
) -> void:
	if parent == null or transforms.is_empty():
		return

	var mast_parts: Array[Transform3D] = [
		# Flanged anchor base
		_local_box(Vector3(0.0, 0.225, 0.0), Vector3(0.42, 0.45, 0.42)),
		# Vertical mast cylinder
		_local_box(Vector3(0.0, 3.20, 0.0), Vector3(0.16, 5.65, 0.16)),
	]

	var arm_rot: Basis = Basis(Vector3.RIGHT, deg_to_rad(-22.0))
	var arm_parts: Array[Transform3D] = [
		# Angled support arm extending up and toward +Z
		Transform3D(arm_rot * Basis.from_scale(Vector3(0.10, 0.10, 1.45)), Vector3(0.0, 6.02, 0.64)),
		# Floodlight housing hood tilted downward toward +Z
		Transform3D(arm_rot * Basis.from_scale(Vector3(0.78, 0.14, 0.44)), Vector3(0.0, 6.32, 1.32)),
	]

	var lamp_parts: Array[Transform3D] = [
		# Emissive LED floodlight panel underneath the housing hood
		Transform3D(arm_rot * Basis.from_scale(Vector3(0.68, 0.06, 0.34)), Vector3(0.0, 6.245, 1.35)),
	]

	var mast_xfs: Array[Transform3D] = _expand_parts(transforms, mast_parts)
	var arm_xfs: Array[Transform3D] = _expand_parts(transforms, arm_parts)
	var lamp_xfs: Array[Transform3D] = _expand_parts(transforms, lamp_parts)

	add_cylinder_batch(parent, "LightPoleMasts", mast_xfs, pole_mat, 12, false)
	add_box_batch(parent, "LightPoleArms", arm_xfs, pole_mat, false)
	add_box_batch(parent, "LightPoleLamps", lamp_xfs, lamp_mat, false)


## Builds distant skyline skyscrapers (lit glass facade tower + rooftop parapet
## crown + penthouse + glowing trim/antenna accent strip) batched into 2 MultiMeshes.
## Transform scale defines tower (width, height, depth) in meters; origin at bottom-center.
static func build_skyline_towers(
	parent: Node3D,
	transforms: Array[Transform3D],
	facade_mat: Material,
	roof_trim_mat: Material
) -> void:
	if parent == null or transforms.is_empty():
		return

	var facade_xfs: Array[Transform3D] = []
	var trim_xfs: Array[Transform3D] = []

	for i: int in range(transforms.size()):
		var t: Transform3D = transforms[i]
		var w: float = t.basis.x.length()
		var h: float = t.basis.y.length()
		var d: float = t.basis.z.length()
		if w < 0.001 or h < 0.001 or d < 0.001:
			continue

		var rot_basis: Basis = Basis(t.basis.x / w, t.basis.y / h, t.basis.z / d)
		var base_xf: Transform3D = Transform3D(rot_basis, t.origin)

		var min_wd: float = minf(w, d)
		var parapet_h: float = minf(h * 0.035, 2.2)
		var overhang: float = minf(min_wd * 0.03, 0.75)
		var band_h: float = minf(h * 0.02, 1.6)
		var pent_h: float = minf(h * 0.075, 6.5)
		var spire_w: float = minf(min_wd * 0.032, 0.70)
		var spire_h: float = minf(h * 0.16, 16.0)

		# Lit glass facade tower + mechanical penthouse block
		facade_xfs.append(base_xf * _local_box(Vector3(0.0, h * 0.5, 0.0), Vector3(w, h, d)))
		facade_xfs.append(
			base_xf * _local_box(
				Vector3(0.0, h + parapet_h + pent_h * 0.5, 0.0),
				Vector3(w * 0.56, pent_h, d * 0.56)
			)
		)

		# Rooftop parapet crown + glowing upper facade accent strip + penthouse crown + antenna spire
		trim_xfs.append(
			base_xf * _local_box(
				Vector3(0.0, h + parapet_h * 0.5, 0.0),
				Vector3(w + overhang, parapet_h, d + overhang)
			)
		)
		trim_xfs.append(
			base_xf * _local_box(
				Vector3(0.0, h - band_h * 1.1, 0.0),
				Vector3(w + overhang * 1.2, band_h, d + overhang * 1.2)
			)
		)
		trim_xfs.append(
			base_xf * _local_box(
				Vector3(0.0, h + parapet_h + pent_h + band_h * 0.35, 0.0),
				Vector3(w * 0.60, band_h * 0.7, d * 0.60)
			)
		)
		trim_xfs.append(
			base_xf * _local_box(
				Vector3(0.0, h + parapet_h + pent_h + spire_h * 0.5, 0.0),
				Vector3(spire_w, spire_h, spire_w)
			)
		)

	add_box_batch(parent, "SkylineTowerFacades", facade_xfs, facade_mat, false)
	add_box_batch(parent, "SkylineTowerRoofTrim", trim_xfs, roof_trim_mat, false)


## Places glowing horizontal guide rails and slanted directional chevron markers
## along wall-run surfaces in a single MultiMeshInstance3D (ZERO dynamic lights).
## Base size at Vector3.ONE: 6.0m run length (+X) x 1.6m height (+Y) x 0.06m depth (+Z).
## Scaling X automatically extends the rails and spaces undistorted `>` chevrons evenly.
static func build_wallrun_chevron_guides(
	parent: Node3D,
	transforms: Array[Transform3D],
	glow_mat: Material
) -> void:
	if parent == null or transforms.is_empty():
		return

	var guide_xfs: Array[Transform3D] = []
	var upper_angle: float = deg_to_rad(-38.0)
	var lower_angle: float = deg_to_rad(38.0)
	var upper_rot: Basis = Basis(Vector3.BACK, upper_angle)
	var lower_rot: Basis = Basis(Vector3.BACK, lower_angle)

	for i: int in range(transforms.size()):
		var t: Transform3D = transforms[i]
		var sx: float = t.basis.x.length()
		var sy: float = t.basis.y.length()
		var sz: float = t.basis.z.length()
		if sx < 0.001 or sy < 0.001 or sz < 0.001:
			continue

		var rot_basis: Basis = Basis(t.basis.x / sx, t.basis.y / sy, t.basis.z / sz)
		var base_xf: Transform3D = Transform3D(rot_basis, t.origin)

		var run_len: float = 6.0 * sx
		var band_h: float = 1.6 * sy
		var depth: float = 0.06 * sz
		var rail_h: float = clampf(band_h * 0.055, 0.05, 0.14)
		var rail_y: float = band_h * 0.46

		# Top and bottom horizontal glowing guide rails
		guide_xfs.append(base_xf * _local_box(Vector3(0.0, rail_y, 0.0), Vector3(run_len, rail_h, depth)))
		guide_xfs.append(base_xf * _local_box(Vector3(0.0, -rail_y, 0.0), Vector3(run_len, rail_h, depth)))

		# Evenly spaced undistorted directional `>` chevrons pointing toward +X
		var chevron_count: int = clampi(roundi(run_len / 1.9), 1, 16)
		var chevron_h: float = band_h * 0.62
		var bar_len: float = chevron_h * 0.66
		var bar_thick: float = clampf(band_h * 0.075, 0.06, 0.16)
		var half_y_off: float = chevron_h * 0.21
		var usable_len: float = maxf(run_len - bar_len * 1.4, 0.0)

		for c: int in range(chevron_count):
			var frac: float = 0.5 if chevron_count == 1 else float(c) / float(chevron_count - 1)
			var cx: float = (frac - 0.5) * usable_len

			var upper_xf: Transform3D = Transform3D(
				upper_rot * Basis.from_scale(Vector3(bar_len, bar_thick, depth)),
				Vector3(cx, half_y_off, 0.0)
			)
			var lower_xf: Transform3D = Transform3D(
				lower_rot * Basis.from_scale(Vector3(bar_len, bar_thick, depth)),
				Vector3(cx, -half_y_off, 0.0)
			)
			guide_xfs.append(base_xf * upper_xf)
			guide_xfs.append(base_xf * lower_xf)

	add_box_batch(parent, "WallRunChevronGuides", guide_xfs, glow_mat, false)


static func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


static func _local_box(pos: Vector3, size_v: Vector3) -> Transform3D:
	return Transform3D(Basis.from_scale(size_v), pos)


static func _expand_parts(
	root_transforms: Array[Transform3D],
	local_parts: Array[Transform3D]
) -> Array[Transform3D]:
	var root_count: int = root_transforms.size()
	var part_count: int = local_parts.size()
	var out: Array[Transform3D] = []
	out.resize(root_count * part_count)
	var idx: int = 0
	for i: int in range(root_count):
		var root_xf: Transform3D = root_transforms[i]
		for j: int in range(part_count):
			out[idx] = root_xf * local_parts[j]
			idx += 1
	return out


static func _create_multimesh_batch(
	parent: Node3D,
	node_name: String,
	mesh: Mesh,
	transforms: Array[Transform3D],
	mat: Material,
	cast_shadow: bool
) -> MultiMeshInstance3D:
	if parent == null or transforms.is_empty():
		return null

	var mm: MultiMesh = MultiMesh.new()
	mm.mesh = mesh
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = false
	mm.use_custom_data = false
	var count: int = transforms.size()
	mm.instance_count = count
	for i: int in range(count):
		mm.set_instance_transform(i, transforms[i])

	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	if _is_headless():
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		mmi.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if cast_shadow
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		if mat != null:
			mmi.material_override = mat

	parent.add_child(mmi)
	return mmi


static func _create_tapered_barrier_mesh(
	length_x: float,
	height_y: float,
	bottom_depth_z: float,
	top_depth_z: float
) -> ArrayMesh:
	var hx: float = length_x * 0.5
	var h: float = height_y
	var hzb: float = bottom_depth_z * 0.5
	var hzt: float = top_depth_z * 0.5

	var b_fl: Vector3 = Vector3(-hx, 0.0, hzb)
	var b_fr: Vector3 = Vector3(hx, 0.0, hzb)
	var b_br: Vector3 = Vector3(hx, 0.0, -hzb)
	var b_bl: Vector3 = Vector3(-hx, 0.0, -hzb)

	var t_fl: Vector3 = Vector3(-hx, h, hzt)
	var t_fr: Vector3 = Vector3(hx, h, hzt)
	var t_br: Vector3 = Vector3(hx, h, -hzt)
	var t_bl: Vector3 = Vector3(-hx, h, -hzt)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var slope_y: float = hzb - hzt
	var front_n: Vector3 = Vector3(0.0, slope_y, h).normalized()
	var back_n: Vector3 = Vector3(0.0, slope_y, -h).normalized()
	var slope_len: float = sqrt(h * h + slope_y * slope_y)

	# Front (+Z) and Back (-Z) tapered faces
	_add_quad(st, t_fl, t_fr, b_fr, b_fl, front_n, Vector2(length_x, slope_len))
	_add_quad(st, t_br, t_bl, b_bl, b_br, back_n, Vector2(length_x, slope_len))
	# Top (+Y) and Bottom (-Y) faces
	_add_quad(st, t_bl, t_br, t_fr, t_fl, Vector3.UP, Vector2(length_x, top_depth_z))
	_add_quad(st, b_fl, b_fr, b_br, b_bl, Vector3.DOWN, Vector2(length_x, bottom_depth_z))
	# Right (+X) and Left (-X) trapezoidal end caps
	_add_quad(st, t_fr, t_br, b_br, b_fr, Vector3.RIGHT, Vector2(bottom_depth_z, h))
	_add_quad(st, t_bl, t_fl, b_fl, b_bl, Vector3.LEFT, Vector2(bottom_depth_z, h))

	return st.commit()


static func _add_quad(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	normal: Vector3,
	uv_size: Vector2
) -> void:
	var a: Vector3 = p0
	var b: Vector3 = p1
	var c: Vector3 = p2
	var d: Vector3 = p3
	# Godot front faces use clockwise winding when viewed from outside:
	# (c - a).cross(b - a) aligns with outward normal.
	if (c - a).cross(b - a).dot(normal) < 0.0:
		var tmp: Vector3 = b
		b = d
		d = tmp

	var uv0: Vector2 = Vector2(0.0, 0.0)
	var uv1: Vector2 = Vector2(uv_size.x, 0.0)
	var uv2: Vector2 = Vector2(uv_size.x, uv_size.y)
	var uv3: Vector2 = Vector2(0.0, uv_size.y)

	st.set_normal(normal)
	st.set_uv(uv0)
	st.add_vertex(a)
	st.set_normal(normal)
	st.set_uv(uv1)
	st.add_vertex(b)
	st.set_normal(normal)
	st.set_uv(uv2)
	st.add_vertex(c)

	st.set_normal(normal)
	st.set_uv(uv0)
	st.add_vertex(a)
	st.set_normal(normal)
	st.set_uv(uv2)
	st.add_vertex(c)
	st.set_normal(normal)
	st.set_uv(uv3)
	st.add_vertex(d)
