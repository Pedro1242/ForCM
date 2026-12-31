class_name LobbyPreview3D
extends SubViewport
## Visor 3D ligero para el Lobby (Milestone 6).
## Muestra en vivo el modelo `.glb` del Operador (con animación Idle) y su Arma 3D `.glb`
## sobre una peana giratoria con acento de facción. Solo existe en el Lobby (0 coste en partida).

var _world_root: Node3D = null
var _camera: Camera3D = null
var _turntable: Node3D = null
var _char_holder: Node3D = null
var _weapon_showcase_holder: Node3D = null
var _pedestal_ring_mat: StandardMaterial3D = null

var _inspect_mode: String = "operator" # "operator" | "weapon"
var _spin_speed_deg: float = 24.0
var _current_op_id: StringName = &""


func _ready() -> void:
	transparent_bg = false
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	scaling_3d_scale = 0.85
	msaa_3d = Viewport.MSAA_DISABLED
	own_world_3d = true

	_build_studio()


func _build_studio() -> void:
	_world_root = Node3D.new()
	add_child(_world_root)

	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.055, 0.085, 0.135, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.68, 0.82, 1.0)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var wenv: WorldEnvironment = WorldEnvironment.new()
	wenv.environment = env
	_world_root.add_child(wenv)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-35.0, 32.0, 0.0)
	key_light.light_energy = 1.25
	key_light.shadow_enabled = false
	_world_root.add_child(key_light)

	_camera = Camera3D.new()
	_camera.fov = 38.0
	_camera.current = true
	_world_root.add_child(_camera)
	_camera.look_at_from_position(Vector3(0.0, 1.22, 3.25), Vector3(0.0, 0.95, 0.0), Vector3.UP)

	_turntable = Node3D.new()
	_world_root.add_child(_turntable)

	# Peana hexagonal/cilíndrica limpia sin sombras
	var ped_mesh: CylinderMesh = CylinderMesh.new()
	ped_mesh.top_radius = 0.88
	ped_mesh.bottom_radius = 0.98
	ped_mesh.height = 0.12
	ped_mesh.radial_segments = 24
	var ped_mat: StandardMaterial3D = StandardMaterial3D.new()
	ped_mat.albedo_color = Color(0.11, 0.15, 0.21, 1.0)
	ped_mat.metallic = 0.45
	ped_mat.roughness = 0.4
	var ped_mi: MeshInstance3D = MeshInstance3D.new()
	ped_mi.mesh = ped_mesh
	ped_mi.material_override = ped_mat
	ped_mi.position = Vector3(0.0, -0.06, 0.0)
	ped_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_turntable.add_child(ped_mi)

	var ring_mesh: CylinderMesh = CylinderMesh.new()
	ring_mesh.top_radius = 0.92
	ring_mesh.bottom_radius = 0.92
	ring_mesh.height = 0.025
	ring_mesh.radial_segments = 24
	_pedestal_ring_mat = StandardMaterial3D.new()
	_pedestal_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pedestal_ring_mat.albedo_color = Color(0.22, 0.85, 1.0, 1.0)
	var ring_mi: MeshInstance3D = MeshInstance3D.new()
	ring_mi.mesh = ring_mesh
	ring_mi.material_override = _pedestal_ring_mat
	ring_mi.position = Vector3(0.0, 0.01, 0.0)
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_turntable.add_child(ring_mi)

	_char_holder = Node3D.new()
	# Giramos 180° para que el personaje (que en Godot mira -Z) mire hacia la cámara (+Z).
	_char_holder.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	_turntable.add_child(_char_holder)

	_weapon_showcase_holder = Node3D.new()
	_weapon_showcase_holder.position = Vector3(0.0, 1.02, 0.0)
	_weapon_showcase_holder.scale = Vector3.ONE * 1.95
	_weapon_showcase_holder.visible = false
	_turntable.add_child(_weapon_showcase_holder)


func _process(delta: float) -> void:
	if _turntable:
		_turntable.rotate_y(deg_to_rad(_spin_speed_deg * delta))


func show_operator(op: OperatorData) -> void:
	if op == null or _char_holder == null:
		return
	if op.id == _current_op_id:
		return
	_current_op_id = op.id

	if _pedestal_ring_mat:
		_pedestal_ring_mat.albedo_color = op.accent_color

	for c in _char_holder.get_children():
		c.queue_free()
	for w in _weapon_showcase_holder.get_children():
		w.queue_free()

	if op.character_model_scene:
		var ch_inst: Node = op.character_model_scene.instantiate()
		_char_holder.add_child(ch_inst)
		if ch_inst is Node3D:
			(ch_inst as Node3D).rotation_degrees.y = op.model_yaw_offset_deg
			(ch_inst as Node3D).scale = Vector3.ONE * op.model_scale
		_play_idle_if_present(ch_inst)

	if op.weapon_model_scene:
		# Arma en mano derecha del personaje (vista de agente)
		var hand_w: Node = op.weapon_model_scene.instantiate()
		_char_holder.add_child(hand_w)
		if hand_w is Node3D:
			(hand_w as Node3D).position = Vector3(0.36, 1.04, -0.26)
			(hand_w as Node3D).rotation_degrees = Vector3(4.0, -6.0, 0.0)

		# Arma dedicada en primer plano para el modo "Ver Arma"
		var show_w: Node = op.weapon_model_scene.instantiate()
		_weapon_showcase_holder.add_child(show_w)
		if show_w is Node3D:
			(show_w as Node3D).rotation_degrees = Vector3(8.0, 90.0, 0.0)

	set_inspect_mode(_inspect_mode)


func set_inspect_mode(mode: String) -> void:
	_inspect_mode = "weapon" if mode == "weapon" else "operator"
	if _char_holder:
		_char_holder.visible = (_inspect_mode == "operator")
	if _weapon_showcase_holder:
		_weapon_showcase_holder.visible = (_inspect_mode == "weapon")
	if _camera:
		if _inspect_mode == "weapon":
			_camera.position = Vector3(0.0, 1.18, 2.05)
			_camera.look_at(Vector3(0.0, 1.02, 0.0), Vector3.UP)
		else:
			_camera.position = Vector3(0.0, 1.22, 3.25)
			_camera.look_at(Vector3(0.0, 0.95, 0.0), Vector3.UP)


func _play_idle_if_present(root: Node) -> void:
	var ap: AnimationPlayer = _find_anim_player(root)
	if ap == null:
		return
	for a_name in ap.get_animation_list():
		if a_name.to_lower().find("idle") >= 0:
			var anim: Animation = ap.get_animation(a_name)
			if anim:
				anim.loop_mode = Animation.LOOP_LINEAR
			ap.play(a_name)
			return


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var found: AnimationPlayer = _find_anim_player(c)
		if found:
			return found
	return null
