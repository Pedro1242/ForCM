class_name WeaponViewModel
extends Node3D
## Controlador procedural de arma en primera persona (Milestone 5A).
## Gestiona sin AnimationPlayer pesado ni asignaciones en combate:
##   - Sway suave al mover la cámara (atenuado en ADS)
##   - Bobbing en figura de 8 al caminar/correr + impacto sutil al aterrizar
##   - Inclinación táctica en Sprint, Slide y Wall-Run
##   - Transición suave al centro de pantalla en ADS
##   - Retroceso visual (kickback + pitch + roll) y destello de boca breve
##   - Animación clara de recarga en fases (bajada, inclinación y encaje)
##   - Estocada cuerpo a cuerpo (Melee) y ajuste de silueta por operador

@export var hip_position: Vector3 = Vector3(0.24, -0.22, -0.45)
@export var ads_position: Vector3 = Vector3(0.0, -0.145, -0.35)
@export var sway_amount: float = 0.00055
@export var sway_max: float = 0.042

@onready var placeholder_gun: Node3D = get_node_or_null("WeaponSocket/PlaceholderGun") as Node3D
@onready var imported_weapon_slot: Node3D = get_node_or_null("WeaponSocket/ImportedWeaponSlot") as Node3D
@onready var muzzle_point: Marker3D = get_node_or_null("WeaponSocket/MuzzlePoint") as Marker3D
@onready var gun_body: MeshInstance3D = get_node_or_null("WeaponSocket/PlaceholderGun/GunBody") as MeshInstance3D
@onready var gun_accent: MeshInstance3D = get_node_or_null("WeaponSocket/PlaceholderGun/GunAccent") as MeshInstance3D
@onready var muzzle_flash: MeshInstance3D = get_node_or_null("WeaponSocket/MuzzlePoint/MuzzleFlash") as MeshInstance3D

var _loaded_weapon_scene_path: String = ""
var _imported_meshes: Array[MeshInstance3D] = []
var _camo_mat: StandardMaterial3D = null

var _body_mat: StandardMaterial3D = null
var _accent_mat: StandardMaterial3D = null
var _muzzle_mat: StandardMaterial3D = null

var _sway_offset: Vector2 = Vector2.ZERO
var _bob_phase: float = 0.0
var _land_dip: float = 0.0
var _kick_z: float = 0.0
var _kick_pitch: float = 0.0
var _kick_roll: float = 0.0
var _melee_timer: float = 0.0
var _melee_duration: float = 0.34
var _melee_empowered: bool = false
var _melee_rebound_z: float = 0.0
var _melee_rebound_pitch: float = 0.0
var _melee_rebound_roll: float = 0.0
var _melee_accent_flash: float = 0.0
var _muzzle_timer: float = 0.0

var _is_reloading: bool = false
var _reload_elapsed: float = 0.0
var _reload_duration: float = 1.6


func _ready() -> void:
	position = hip_position
	_init_materials()


func _init_materials() -> void:
	if gun_body:
		_body_mat = StandardMaterial3D.new()
		_body_mat.albedo_color = Color(0.16, 0.2, 0.26, 1.0)
		_body_mat.metallic = 0.52
		_body_mat.roughness = 0.34
		gun_body.material_override = _body_mat
		gun_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if gun_accent:
		_accent_mat = StandardMaterial3D.new()
		_accent_mat.albedo_color = Color(0.2, 0.82, 1.0, 1.0)
		_accent_mat.emission_enabled = true
		_accent_mat.emission = Color(0.15, 0.75, 1.0, 1.0)
		_accent_mat.emission_energy_multiplier = 1.4
		gun_accent.material_override = _accent_mat
		gun_accent.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if muzzle_flash:
		_muzzle_mat = StandardMaterial3D.new()
		_muzzle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_muzzle_mat.albedo_color = Color(0.55, 0.94, 1.0, 1.0)
		muzzle_flash.material_override = _muzzle_mat
		muzzle_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		muzzle_flash.visible = false

	_camo_mat = StandardMaterial3D.new()
	_camo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_camo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_camo_mat.albedo_color = Color(0.5, 0.85, 1.0, 0.24)


## Ajusta proporciones y color de acento según el arma del operador (0 instanciaciones).
func configure_for_operator(op: OperatorData) -> void:
	if op == null:
		return
	var accent: Color = op.accent_color
	if _accent_mat:
		_accent_mat.albedo_color = accent
		_accent_mat.emission = accent
	if _muzzle_mat:
		_muzzle_mat.albedo_color = accent.lerp(Color.WHITE, 0.55)

	var wid: StringName = op.primary_weapon.id if op.primary_weapon else &"ar_pulse_mk1"
	if gun_body:
		match wid:
			&"lmg_aegis":
				gun_body.scale = Vector3(1.32, 1.25, 1.22)
			&"sg_phantom":
				gun_body.scale = Vector3(1.18, 1.05, 0.92)
			&"smg_arc":
				gun_body.scale = Vector3(0.84, 0.92, 0.76)
			_:
				gun_body.scale = Vector3.ONE
	if gun_accent:
		gun_accent.scale = Vector3(1.0, 1.0, gun_body.scale.z if gun_body else 1.0)

	if muzzle_point:
		match wid:
			&"lmg_aegis":
				muzzle_point.position = Vector3(0.0, 0.02, -0.56)
			&"sg_phantom":
				muzzle_point.position = Vector3(0.0, 0.02, -0.48)
			&"smg_arc":
				muzzle_point.position = Vector3(0.0, 0.01, -0.39)
			_:
				muzzle_point.position = Vector3(0.0, 0.01, -0.51)

	_mount_first_person_weapon(op.weapon_model_scene)


func _mount_first_person_weapon(scene: PackedScene) -> void:
	var next_path: String = scene.resource_path if scene else ""
	if next_path == _loaded_weapon_scene_path:
		return
	_loaded_weapon_scene_path = next_path
	_imported_meshes.clear()
	if imported_weapon_slot:
		for child in imported_weapon_slot.get_children():
			child.queue_free()
	if scene == null or imported_weapon_slot == null:
		if placeholder_gun:
			placeholder_gun.visible = true
		return
	var inst: Node = scene.instantiate()
	imported_weapon_slot.add_child(inst)
	_collect_meshes(inst, _imported_meshes)
	for mi in _imported_meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if placeholder_gun:
		placeholder_gun.visible = false


func _collect_meshes(root: Node, out: Array[MeshInstance3D]) -> void:
	if root is MeshInstance3D:
		out.append(root as MeshInstance3D)
	for child in root.get_children():
		_collect_meshes(child, out)


func set_camo_active(active: bool) -> void:
	for mi in _imported_meshes:
		if is_instance_valid(mi):
			mi.material_override = _camo_mat if active else null
	if _body_mat == null:
		return
	_body_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if active else BaseMaterial3D.TRANSPARENCY_DISABLED
	_body_mat.albedo_color = Color(0.5, 0.85, 1.0, 0.28) if active else Color(0.16, 0.2, 0.26, 1.0)


func add_look_sway(mouse_relative: Vector2) -> void:
	_sway_offset.x = clampf(_sway_offset.x - mouse_relative.x * sway_amount, -sway_max, sway_max)
	_sway_offset.y = clampf(_sway_offset.y + mouse_relative.y * sway_amount, -sway_max * 0.85, sway_max * 0.85)


func trigger_landing_dip(impact_speed: float) -> void:
	_land_dip = clampf(impact_speed * 0.012, 0.02, 0.085)


func trigger_fire_kick(weapon: WeaponData) -> void:
	var kick_scale: float = 1.0
	if weapon:
		if weapon.id == &"sg_phantom":
			kick_scale = 1.65
		elif weapon.id == &"lmg_aegis":
			kick_scale = 1.15
		elif weapon.id == &"smg_arc":
			kick_scale = 0.75

	_kick_z = minf(_kick_z + 0.052 * kick_scale, 0.13)
	_kick_pitch = minf(_kick_pitch + deg_to_rad(3.2 * kick_scale), deg_to_rad(12.0))
	_kick_roll = clampf(_kick_roll + deg_to_rad(randf_range(-2.2, 2.2) * kick_scale), deg_to_rad(-6.0), deg_to_rad(6.0))

	if muzzle_flash:
		muzzle_flash.visible = true
		muzzle_flash.rotation.z = randf_range(0.0, TAU)
		var f_scale: float = randf_range(0.85, 1.25) * kick_scale
		muzzle_flash.scale = Vector3.ONE * clampf(f_scale, 0.7, 1.8)
		_muzzle_timer = 0.036


## Inicia animación procedural de golpe cuerpo a cuerpo en 3 fases (preparación, empuje, recuperación).
func trigger_melee_lunge(empowered: bool = false) -> void:
	_melee_empowered = empowered
	_melee_duration = 0.36 if empowered else 0.32
	_melee_timer = _melee_duration
	if empowered:
		_melee_accent_flash = 1.0


## Rebote seco al conectar un golpe cuerpo a cuerpo sobre un blanco o superficie sólida.
func trigger_melee_impact_rebound(empowered: bool = false) -> void:
	var scale_mult: float = 1.35 if empowered else 1.0
	_melee_rebound_z = 0.095 * scale_mult
	_melee_rebound_pitch = deg_to_rad(9.5 * scale_mult)
	_melee_rebound_roll = deg_to_rad(-13.5 * scale_mult)
	if empowered:
		_melee_accent_flash = 1.0


func set_reloading(active: bool, duration: float = 1.6) -> void:
	_is_reloading = active
	_reload_elapsed = 0.0
	_reload_duration = maxf(duration, 0.3)


func get_muzzle_world_position() -> Vector3:
	if muzzle_point:
		return muzzle_point.global_position
	if muzzle_flash:
		return muzzle_flash.global_position
	return global_position - global_transform.basis.z * 0.3


func update_procedural_motion(
	delta: float,
	is_ads: bool,
	move_state: int,
	horiz_speed: float,
	on_floor: bool,
	wall_side: int,
	ads_speed: float
) -> void:
	# Recuperación suave de impulsos y sway
	_sway_offset = _sway_offset.lerp(Vector2.ZERO, clampf(11.0 * delta, 0.0, 1.0))
	_land_dip = lerpf(_land_dip, 0.0, clampf(10.0 * delta, 0.0, 1.0))
	_kick_z = lerpf(_kick_z, 0.0, clampf(16.0 * delta, 0.0, 1.0))
	_kick_pitch = lerpf(_kick_pitch, 0.0, clampf(14.0 * delta, 0.0, 1.0))
	_kick_roll = lerpf(_kick_roll, 0.0, clampf(14.0 * delta, 0.0, 1.0))
	_melee_rebound_z = lerpf(_melee_rebound_z, 0.0, clampf(16.0 * delta, 0.0, 1.0))
	_melee_rebound_pitch = lerpf(_melee_rebound_pitch, 0.0, clampf(16.0 * delta, 0.0, 1.0))
	_melee_rebound_roll = lerpf(_melee_rebound_roll, 0.0, clampf(16.0 * delta, 0.0, 1.0))

	if _melee_accent_flash > 0.0:
		_melee_accent_flash = maxf(_melee_accent_flash - delta * 3.8, 0.0)
		if _accent_mat:
			_accent_mat.emission_energy_multiplier = lerpf(1.4, 3.8, _melee_accent_flash)

	var melee_pos: Vector3 = Vector3.ZERO
	var melee_rot: Vector3 = Vector3.ZERO
	var is_melee_active: bool = _melee_timer > 0.0
	if is_melee_active:
		_melee_timer = maxf(_melee_timer - delta, 0.0)
		var mt: float = 1.0 - clampf(_melee_timer / maxf(_melee_duration, 0.01), 0.0, 1.0)
		var emp_mult: float = 1.18 if _melee_empowered else 1.0
		if mt < 0.18:
			# Fase 1: Preparación rápida (pull-back & cock)
			var w: float = sin((mt / 0.18) * (PI * 0.5))
			melee_pos = Vector3(0.055 * w, 0.018 * w, 0.075 * w)
			melee_rot = Vector3(deg_to_rad(9.0 * w), deg_to_rad(-16.0 * w), deg_to_rad(-18.0 * w))
		elif mt < 0.44:
			# Fase 2: Empuje / tajo diagonal hacia el centro
			var s: float = (mt - 0.18) / 0.26
			var strike: float = 1.0 - pow(1.0 - s, 2.2)
			var p_from: Vector3 = Vector3(0.055, 0.018, 0.075)
			var p_to: Vector3 = Vector3(-0.16 * emp_mult, -0.045, -0.34 * emp_mult)
			var r_from: Vector3 = Vector3(deg_to_rad(9.0), deg_to_rad(-16.0), deg_to_rad(-18.0))
			var r_to: Vector3 = Vector3(deg_to_rad(-19.0 * emp_mult), deg_to_rad(44.0 * emp_mult), deg_to_rad(36.0 * emp_mult))
			melee_pos = p_from.lerp(p_to, strike)
			melee_rot = r_from.lerp(r_to, strike)
		else:
			# Fase 3: Recuperación suave
			var rec: float = (mt - 0.44) / 0.56
			var fade: float = pow(1.0 - clampf(rec, 0.0, 1.0), 1.8)
			melee_pos = Vector3(-0.16 * emp_mult, -0.045, -0.34 * emp_mult) * fade
			melee_rot = Vector3(deg_to_rad(-19.0 * emp_mult), deg_to_rad(44.0 * emp_mult), deg_to_rad(36.0 * emp_mult)) * fade

	melee_pos.z += _melee_rebound_z
	melee_rot.x += _melee_rebound_pitch
	melee_rot.z += _melee_rebound_roll

	if _muzzle_timer > 0.0:
		_muzzle_timer = maxf(_muzzle_timer - delta, 0.0)
		if _muzzle_timer <= 0.0 and muzzle_flash:
			muzzle_flash.visible = false

	# Bobbing en figura de 8 al moverse por suelo o en wall-run
	var bob_offset: Vector3 = Vector3.ZERO
	if (on_floor or move_state == PlayerController.MoveState.WALL_RUN) and horiz_speed > 0.4 and move_state != PlayerController.MoveState.SLIDE:
		_bob_phase += delta * horiz_speed * 1.55
		var amp: float = 0.004 if is_ads else (0.017 if move_state == PlayerController.MoveState.SPRINT else 0.011)
		bob_offset.x = cos(_bob_phase * 0.5) * amp
		bob_offset.y = -absf(sin(_bob_phase)) * amp * 1.15

	# Posición base (Cadera vs ADS)
	var target_pos: Vector3 = ads_position if (is_ads and not is_melee_active) else hip_position
	var target_rot: Vector3 = Vector3(_kick_pitch, 0.0, _kick_roll) + melee_rot

	# Posturas tácticas (Sprint / Slide / Wall-Run)
	if not is_melee_active:
		if move_state == PlayerController.MoveState.SPRINT and not is_ads and not _is_reloading:
			target_pos += Vector3(-0.045, -0.045, 0.035)
			target_rot += Vector3(deg_to_rad(-11.0), deg_to_rad(14.0), deg_to_rad(12.0))
		elif move_state == PlayerController.MoveState.SLIDE and not is_ads:
			target_pos += Vector3(-0.03, -0.05, 0.02)
			target_rot += Vector3(deg_to_rad(-4.0), 0.0, deg_to_rad(18.0))
		elif move_state == PlayerController.MoveState.WALL_RUN and not is_ads:
			target_rot.z += deg_to_rad(-10.0 * float(wall_side))

	# Animación clara de recarga en 3 fases (bajada -> cambio de cargador -> encaje)
	if _is_reloading:
		_reload_elapsed = minf(_reload_elapsed + delta, _reload_duration)
		var t: float = _reload_elapsed / _reload_duration
		var dip_curve: float = sin(clampf(t, 0.0, 1.0) * PI)
		target_pos += Vector3(-0.03 * dip_curve, -0.17 * dip_curve, 0.05 * dip_curve)
		target_rot += Vector3(deg_to_rad(-34.0 * dip_curve), deg_to_rad(12.0 * dip_curve), deg_to_rad(24.0 * dip_curve))
		# Pequeño golpe seco de encaje al 85 % de la recarga
		if t > 0.80 and t < 0.94:
			target_pos.y += 0.025

	var sway_mult: float = 0.25 if is_ads else 1.0
	target_pos += Vector3(
		_sway_offset.x * sway_mult + bob_offset.x + melee_pos.x,
		_sway_offset.y * sway_mult + bob_offset.y - _land_dip + melee_pos.y,
		_kick_z + melee_pos.z
	)

	var base_interp_spd: float = maxf(ads_speed, 26.0 if is_melee_active else 12.0)
	var interp: float = clampf(base_interp_spd * delta, 0.0, 1.0)
	var rot_interp: float = clampf((28.0 if is_melee_active else 15.0) * delta, 0.0, 1.0)
	position = position.lerp(target_pos, interp)
	rotation = Vector3(
		lerpf(rotation.x, target_rot.x, rot_interp),
		lerpf(rotation.y, target_rot.y, rot_interp),
		lerpf(rotation.z, target_rot.z, rot_interp)
	)
