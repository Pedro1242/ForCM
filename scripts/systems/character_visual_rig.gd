class_name CharacterVisualRig
extends Node3D
## Adaptador visual desacoplado para Personajes 3D (.glb / Mixamo) y Armas 3D (Milestone 5B).
## Jerarquía estándar esperada (en player.tscn y bot_operator.tscn):
##   CharacterVisualRig (Node3D) [script: character_visual_rig.gd]
##   ├── CharacterMeshAnchor (Node3D, altura base 1.8 m)
##   │   ├── PlaceholderRig (BodyMesh, HeadMesh, VisorMesh)
##   │   └── ImportedModelSlot (rotación Y configurable, 180° por defecto para Mixamo)
##   ├── WeaponSocket (Node3D)
##   │   ├── PlaceholderGun (MeshInstance3D)
##   │   ├── ImportedWeaponSlot (Node3D)
##   │   └── MuzzlePoint (Marker3D — origen exacto de trazador/fogonazo en 3.ª persona)
##   ├── RevealMarker (MeshInstance3D — silueta no_depth_test para Visor de Pulso)
##   └── AnimationTree (AnimationNodeStateMachine: Idle, Run, Sprint, Jump, Slide, Fire, Death)
##
## Reglas técnicas:
##   - Totalmente desacoplado de CollisionShape3D y HeadArea (cambiar .glb nunca rompe hitboxes).
##   - Fallback automático sin errores cuando OperatorData aún no tiene .glb asignado.
##   - Cero instanciaciones durante combate (solo al configurar operador al inicio/pool).

const STANDARD_STATES: Array[StringName] = [
	&"Idle",
	&"Run",
	&"Sprint",
	&"Jump",
	&"Slide",
	&"Fire",
	&"Death",
]

## Variantes comunes de nombres de animación al importar desde Mixamo/Blender.
const STATE_ALIASES: Dictionary = {
	&"Idle": ["Idle", "idle", "Rifle Idle", "Standing Idle", "mixamo_com"],
	&"Run": ["Run", "run", "Walk", "walk", "Rifle Run", "Jog Forward"],
	&"Sprint": ["Sprint", "sprint", "Fast Run", "Run Forward", "Rifle Run"],
	&"Jump": ["Jump", "jump", "Jump Loop", "Rifle Jump"],
	&"Slide": ["Slide", "slide", "Running Slide", "Crouch"],
	&"Fire": ["Fire", "fire", "Firing Rifle", "Shoot", "Shooting"],
	&"Death": ["Death", "death", "Dying", "Death From Front"],
}

@export_range(-180.0, 180.0, 15.0) var default_yaw_offset_deg: float = 180.0

@onready var mesh_anchor: Node3D = $CharacterMeshAnchor
@onready var placeholder_rig: Node3D = get_node_or_null("CharacterMeshAnchor/PlaceholderRig") as Node3D
@onready var imported_model_slot: Node3D = get_node_or_null("CharacterMeshAnchor/ImportedModelSlot") as Node3D
@onready var body_mesh: MeshInstance3D = get_node_or_null("CharacterMeshAnchor/PlaceholderRig/BodyMesh") as MeshInstance3D
@onready var head_mesh: MeshInstance3D = get_node_or_null("CharacterMeshAnchor/PlaceholderRig/HeadMesh") as MeshInstance3D
@onready var visor_mesh: MeshInstance3D = get_node_or_null("CharacterMeshAnchor/PlaceholderRig/VisorMesh") as MeshInstance3D

@onready var weapon_socket: Node3D = get_node_or_null("WeaponSocket") as Node3D
@onready var placeholder_gun: MeshInstance3D = get_node_or_null("WeaponSocket/PlaceholderGun") as MeshInstance3D
@onready var imported_weapon_slot: Node3D = get_node_or_null("WeaponSocket/ImportedWeaponSlot") as Node3D
@onready var muzzle_point: Marker3D = get_node_or_null("WeaponSocket/MuzzlePoint") as Marker3D

@onready var reveal_marker: MeshInstance3D = get_node_or_null("RevealMarker") as MeshInstance3D
@onready var anim_tree: AnimationTree = get_node_or_null("AnimationTree") as AnimationTree

const PULSE_REVEAL_SHADER_PATH: String = "res://assets/shaders/pulse_reveal_overlay.gdshader"

var _body_mat: StandardMaterial3D = null
var _visor_mat: StandardMaterial3D = null
var _camo_override_mat: StandardMaterial3D = null
var _hit_override_mat: StandardMaterial3D = null
var _headshot_override_mat: StandardMaterial3D = null
var _reveal_overlay_mat: ShaderMaterial = null
var _imported_meshes: Array[MeshInstance3D] = []
var _imported_weapon_meshes: Array[MeshInstance3D] = []
var _base_body_color: Color = Color(0.55, 0.22, 0.18, 1.0)
var _owner_team_id: int = 1
var _hit_flash_timer: float = 0.0
var _walk_bob_phase: float = 0.0
var _is_camouflaged: bool = false
var _is_revealed: bool = false
var _third_person_visible: bool = true

var _loaded_char_scene_path: String = ""
var _loaded_weapon_scene_path: String = ""
var _has_imported_character: bool = false
var _anim_playback: AnimationNodeStateMachinePlayback = null
var _available_states: Dictionary = {}
var _current_anim_state: StringName = &"Idle"
var _fire_anim_timer: float = 0.0
var _death_fall_progress: float = 0.0


func _ready() -> void:
	_init_placeholder_materials()
	if anim_tree:
		anim_tree.active = false
	if reveal_marker:
		reveal_marker.visible = false
		reveal_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _init_placeholder_materials() -> void:
	_body_mat = StandardMaterial3D.new()
	_body_mat.roughness = 0.45
	if body_mesh:
		body_mesh.material_override = _body_mat
	if head_mesh:
		head_mesh.material_override = _body_mat

	_visor_mat = StandardMaterial3D.new()
	_visor_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if visor_mesh:
		visor_mesh.material_override = _visor_mat
		visor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if placeholder_gun:
		placeholder_gun.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_camo_override_mat = StandardMaterial3D.new()
	_camo_override_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_camo_override_mat.albedo_color = Color(0.55, 0.85, 1.0, 0.16)
	_camo_override_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_hit_override_mat = StandardMaterial3D.new()
	_hit_override_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hit_override_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)

	_headshot_override_mat = StandardMaterial3D.new()
	_headshot_override_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_headshot_override_mat.albedo_color = Color(1.0, 0.88, 0.3, 1.0)

	if DisplayServer.get_name() != "headless":
		var sh: Shader = load(PULSE_REVEAL_SHADER_PATH) as Shader
		if sh:
			_reveal_overlay_mat = ShaderMaterial.new()
			_reveal_overlay_mat.shader = sh
			_reveal_overlay_mat.set_shader_parameter("outline_color", Color(1.0, 0.24, 0.14, 1.0))


## Configura colores, modelo .glb opcional y arma 3D opcional según OperatorData y equipo.
func setup_for_operator(op: OperatorData, team_id: int) -> void:
	_owner_team_id = team_id
	var team_tint: Color = Color(0.18, 0.45, 0.68) if team_id == 0 else Color(0.55, 0.22, 0.18)
	if op:
		_base_body_color = team_tint.lerp(op.accent_color, 0.35)
		if _visor_mat:
			_visor_mat.albedo_color = op.accent_color
	else:
		_base_body_color = team_tint
		if _visor_mat:
			_visor_mat.albedo_color = Color.WHITE

	if _body_mat and not _is_camouflaged:
		_body_mat.albedo_color = _base_body_color

	var yaw_deg: float = op.model_yaw_offset_deg if op else default_yaw_offset_deg
	var m_scale: float = op.model_scale if op else 1.0
	if imported_model_slot:
		imported_model_slot.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
		imported_model_slot.scale = Vector3.ONE * clampf(m_scale, 0.5, 2.0)

	_mount_character_model(op.character_model_scene if op else null)
	_mount_weapon_model(op.weapon_model_scene if op else null)


func _mount_character_model(scene: PackedScene) -> void:
	var next_path: String = scene.resource_path if scene else ""
	if next_path == _loaded_char_scene_path and _has_imported_character == (scene != null):
		return

	_loaded_char_scene_path = next_path
	_available_states.clear()
	_imported_meshes.clear()
	_anim_playback = null
	if anim_tree:
		anim_tree.active = false

	if imported_model_slot:
		for child in imported_model_slot.get_children():
			child.queue_free()

	if scene == null or imported_model_slot == null:
		_has_imported_character = false
		if placeholder_rig:
			placeholder_rig.visible = true
		return

	var inst: Node = scene.instantiate()
	imported_model_slot.add_child(inst)
	_collect_mesh_instances(inst, _imported_meshes)
	_has_imported_character = true
	if placeholder_rig:
		placeholder_rig.visible = false

	var anim_player: AnimationPlayer = _find_animation_player(inst)
	if anim_player:
		_bind_animation_tree(anim_player)


func _mount_weapon_model(scene: PackedScene) -> void:
	var next_path: String = scene.resource_path if scene else ""
	if next_path == _loaded_weapon_scene_path:
		return

	_loaded_weapon_scene_path = next_path
	_imported_weapon_meshes.clear()
	if imported_weapon_slot:
		for child in imported_weapon_slot.get_children():
			child.queue_free()

	if scene == null or imported_weapon_slot == null:
		if placeholder_gun:
			placeholder_gun.visible = true
		return

	var inst: Node = scene.instantiate()
	imported_weapon_slot.add_child(inst)
	_collect_mesh_instances(inst, _imported_weapon_meshes)
	for mi in _imported_weapon_meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if placeholder_gun:
		placeholder_gun.visible = false


func _collect_mesh_instances(root: Node, out: Array[MeshInstance3D]) -> void:
	if root is MeshInstance3D:
		out.append(root as MeshInstance3D)
	for child in root.get_children():
		_collect_mesh_instances(child, out)


func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for child in root.get_children():
		var found: AnimationPlayer = _find_animation_player(child)
		if found:
			return found
	return null


## Mapea automáticamente las animaciones de Mixamo presentes en el .glb al AnimationTree base.
func _bind_animation_tree(anim_player: AnimationPlayer) -> void:
	if anim_tree == null or anim_player == null:
		return

	var sm: AnimationNodeStateMachine = anim_tree.tree_root as AnimationNodeStateMachine
	if sm == null:
		sm = AnimationNodeStateMachine.new()
		anim_tree.tree_root = sm

	var anim_list: PackedStringArray = anim_player.get_animation_list()
	if anim_list.is_empty():
		return

	for state_name in STANDARD_STATES:
		var matched_clip: String = _match_animation_name(state_name, anim_list)
		if matched_clip.is_empty():
			continue
		var anim_res: Animation = anim_player.get_animation(matched_clip)
		if anim_res:
			var should_loop: bool = state_name in [&"Idle", &"Run", &"Sprint", &"Slide"]
			anim_res.loop_mode = Animation.LOOP_LINEAR if should_loop else Animation.LOOP_NONE
		if sm.has_node(state_name):
			var anim_node: AnimationNodeAnimation = sm.get_node(state_name) as AnimationNodeAnimation
			if anim_node:
				anim_node.animation = StringName(matched_clip)
		else:
			var new_node: AnimationNodeAnimation = AnimationNodeAnimation.new()
			new_node.animation = StringName(matched_clip)
			sm.add_node(state_name, new_node)
		_available_states[state_name] = true

	if _available_states.is_empty():
		return

	anim_tree.anim_player = anim_tree.get_path_to(anim_player)
	anim_tree.active = true
	_anim_playback = anim_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	if _anim_playback and _available_states.has(&"Idle"):
		_anim_playback.start(&"Idle")
		_current_anim_state = &"Idle"


func _match_animation_name(state_name: StringName, available_clips: PackedStringArray) -> String:
	var aliases: Array = STATE_ALIASES.get(state_name, [String(state_name)])
	for alias in aliases:
		var a_low: String = String(alias).to_lower()
		for clip in available_clips:
			if clip.to_lower() == a_low or clip.to_lower().ends_with("/" + a_low):
				return clip
	# Coincidencia parcial segura como respaldo (ej. "Armature|Run").
	var state_low: String = String(state_name).to_lower()
	for clip in available_clips:
		if clip.to_lower().find(state_low) >= 0:
			return clip
	return ""


## Controla visibilidad del cuerpo 3D (oculto para la cámara FPS local, visible para ENet y bots).
func set_third_person_visible(is_visible: bool) -> void:
	_third_person_visible = is_visible
	if mesh_anchor:
		mesh_anchor.visible = is_visible
	if weapon_socket:
		weapon_socket.visible = is_visible


func get_muzzle_position() -> Vector3:
	if muzzle_point:
		return muzzle_point.global_position
	return global_position + Vector3(0.0, 1.25, 0.0)


func trigger_hit_flash(is_headshot: bool) -> void:
	_hit_flash_timer = 0.09
	if _is_camouflaged:
		return
	if _has_imported_character:
		var flash_mat: StandardMaterial3D = _headshot_override_mat if is_headshot else _hit_override_mat
		_apply_override_to_imported(flash_mat)
	elif _body_mat:
		_body_mat.albedo_color = Color(1.0, 0.95, 0.7) if is_headshot else Color(1.0, 1.0, 1.0)


func trigger_fire_anim() -> void:
	_fire_anim_timer = 0.16
	if _anim_playback and _available_states.has(&"Fire"):
		_travel_to_state(&"Fire")


func set_camo_active(active: bool) -> void:
	_is_camouflaged = active
	if _has_imported_character:
		_apply_override_to_imported(_camo_override_mat if active else null)
	if _body_mat:
		if active:
			_body_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_body_mat.albedo_color = Color(0.6, 0.8, 0.95, 0.16)
		else:
			_body_mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			_body_mat.albedo_color = _base_body_color


func _apply_override_to_imported(mat: Material) -> void:
	for mi in _imported_meshes:
		if is_instance_valid(mi):
			mi.material_override = mat
	for wmi in _imported_weapon_meshes:
		if is_instance_valid(wmi):
			wmi.material_override = mat


func set_revealed_active(active: bool) -> void:
	_is_revealed = active
	# Mantenemos oculta la vieja cápsula roja para no tapar los modelos 3D reales (.glb).
	if reveal_marker:
		reveal_marker.visible = false

	# Solo mostramos la silueta wallhack en enemigos del jugador local (nunca envolver aliados en rojo).
	var show_enemy_silhouette: bool = active and _third_person_visible and _is_enemy_of_local_player()
	var overlay_mat: Material = _reveal_overlay_mat if show_enemy_silhouette else null

	if _has_imported_character:
		for mi in _imported_meshes:
			if is_instance_valid(mi):
				mi.material_overlay = overlay_mat
	else:
		if body_mesh:
			body_mesh.material_overlay = overlay_mat
		if head_mesh:
			head_mesh.material_overlay = overlay_mat


func _is_enemy_of_local_player() -> bool:
	var local_team: int = 0
	if get_tree():
		for node in get_tree().get_nodes_in_group("combatants"):
			if node is PlayerController and (node as PlayerController).is_multiplayer_authority():
				local_team = (node as PlayerController).team_id
				break
	return _owner_team_id != local_team


func reset_death_pose() -> void:
	_death_fall_progress = 0.0
	if mesh_anchor:
		mesh_anchor.position = Vector3.ZERO
		mesh_anchor.rotation = Vector3.ZERO
	if weapon_socket:
		weapon_socket.visible = _third_person_visible
	if _anim_playback and _available_states.has(&"Idle"):
		_anim_playback.start(&"Idle")
		_current_anim_state = &"Idle"


## Actualiza AnimationTree (si hay .glb animado) o movimiento procedural de pasos en el placeholder.
func update_locomotion(
	delta: float,
	horiz_speed: float,
	on_floor: bool,
	is_sprinting: bool,
	is_sliding: bool,
	is_dead: bool
) -> void:
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(_hit_flash_timer - delta, 0.0)
		if _hit_flash_timer <= 0.0 and not _is_camouflaged:
			if _has_imported_character:
				_apply_override_to_imported(null)
			elif _body_mat:
				_body_mat.albedo_color = _base_body_color

	if _fire_anim_timer > 0.0:
		_fire_anim_timer = maxf(_fire_anim_timer - delta, 0.0)

	if not _third_person_visible:
		return

	if is_dead:
		if weapon_socket:
			weapon_socket.visible = false
		if _anim_playback and _available_states.has(&"Death"):
			_travel_to_state(&"Death")
			return
		# Caída procedural al piso si el modelo no trae clip Death o es placeholder.
		_death_fall_progress = minf(_death_fall_progress + delta * 2.1, 1.0)
		var ease_fall: float = _death_fall_progress * _death_fall_progress
		if mesh_anchor:
			mesh_anchor.rotation.x = lerpf(0.0, deg_to_rad(-86.0), ease_fall)
			mesh_anchor.position.y = lerpf(0.0, 0.22, ease_fall)
		return

	if _death_fall_progress > 0.0:
		reset_death_pose()

	if _anim_playback and not _available_states.is_empty():
		var target_state: StringName = &"Idle"
		if not on_floor:
			target_state = &"Jump"
		elif is_sliding:
			target_state = &"Slide"
		elif _fire_anim_timer > 0.0 and _available_states.has(&"Fire"):
			target_state = &"Fire"
		elif horiz_speed > 0.45:
			target_state = &"Sprint" if (is_sprinting and _available_states.has(&"Sprint")) else &"Run"
		_travel_to_state(target_state)
		return

	# Fallback procedural limpio sobre CharacterMeshAnchor cuando se usa el placeholder greybox.
	if mesh_anchor == null:
		return
	if on_floor and horiz_speed > 0.35:
		_walk_bob_phase += delta * horiz_speed * 2.1
		var bob_y: float = absf(sin(_walk_bob_phase)) * 0.075
		var sway_z: float = sin(_walk_bob_phase) * deg_to_rad(3.2)
		mesh_anchor.position.y = lerpf(mesh_anchor.position.y, bob_y, clampf(14.0 * delta, 0.0, 1.0))
		mesh_anchor.rotation.z = lerpf(mesh_anchor.rotation.z, sway_z, clampf(12.0 * delta, 0.0, 1.0))
	else:
		mesh_anchor.position.y = lerpf(mesh_anchor.position.y, 0.0, clampf(10.0 * delta, 0.0, 1.0))
		mesh_anchor.rotation.z = lerpf(mesh_anchor.rotation.z, 0.0, clampf(10.0 * delta, 0.0, 1.0))


func _travel_to_state(state_name: StringName) -> void:
	if _anim_playback == null or state_name == _current_anim_state:
		return
	var resolved: StringName = state_name if _available_states.has(state_name) else &"Idle"
	if not _available_states.has(resolved):
		return
	_anim_playback.travel(resolved)
	_current_anim_state = resolved
