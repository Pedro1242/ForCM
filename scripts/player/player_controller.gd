class_name PlayerController
extends CharacterBody3D
## PROJECT VANGUARD: ZERO PROTOCOL — Milestone 2
## Arquitectura "Cerebro" (Input local + cámara) separado de "Cuerpo" (HealthComponent,
## StatusEffectComponent, WeaponComponent, AbilityComponent) con autoridad limpia
## (is_multiplayer_authority) para escalar sin reescrituras a ENet / servidor dedicado.

signal move_state_changed(new_state: MoveState)
signal weapon_fired(origin: Vector3, hit_points: Array[Vector3])
signal hit_confirmed(target: Node, damage: float, is_headshot: bool, hit_position: Vector3)
signal ammo_changed(current_ammo: int, max_ammo: int)
signal reload_state_changed(is_reloading: bool, duration: float)
signal core_energy_changed(current_energy: float, max_energy: float)
signal ability_activated(ability: AbilityData)
signal health_changed(current_health: float, max_health: float)
signal status_text_changed(status_text: String)
signal operator_changed(new_operator: OperatorData)
signal player_died(killer: Node)
signal player_respawned()
signal respawn_state_changed(is_dead: bool, remaining: float, total: float, killer_name: String)
signal kill_confirmed(victim: Node)
signal damage_taken_from(attacker_pos: Vector3, amount: float)
signal spread_changed(normalized_spread: float)
signal melee_performed(did_hit: bool, damage: float, stealth_empowered: bool, hit_surface: bool)
signal wall_run_state_changed(active: bool, time_left: float, max_time: float, side: int)

enum MoveState {
	IDLE,
	WALK,
	SPRINT,
	AIR,
	SLIDE,
	WALL_RUN,
}

@export_group("Datos de Operador y Equipo")
@export var operator_data: OperatorData
@export var fallback_weapon: WeaponData
@export var team_id: int = 0

@export_group("Cámara y Controles")
@export_range(0.0005, 0.01, 0.0001) var mouse_sensitivity: float = 0.0022
@export_range(0.2, 1.0, 0.05) var ads_sensitivity_scale: float = 0.65
@export_range(60.0, 110.0, 1.0) var base_fov: float = 80.0
@export_range(60.0, 89.0, 1.0) var max_pitch_deg: float = 86.0
@export var standing_eye_height: float = 1.6
@export var sliding_eye_height: float = 0.85
@export var standing_capsule_height: float = 1.8
@export var sliding_capsule_height: float = 1.0

@export_group("Movimiento Base")
@export var ground_acceleration: float = 14.0
@export var ground_deceleration: float = 16.0
@export var air_acceleration: float = 4.5
@export var coyote_time: float = 0.12
@export var jump_buffer_time: float = 0.12

@export_group("Deslizamiento (Slide)")
@export var slide_duration: float = 0.65
@export var slide_cooldown: float = 0.75
@export var slide_friction: float = 5.5
@export var slide_min_entry_speed: float = 5.8

@export_group("Wall-Running")
@export_flags_3d_physics var wall_run_layer_mask: int = 2
@export var wall_run_gravity_scale: float = 0.08
@export var wall_run_max_duration: float = 2.6
@export var wall_run_reattach_cooldown: float = 0.26
@export var wall_jump_up_velocity: float = 5.8
@export var wall_jump_away_velocity: float = 7.8
@export var wall_tilt_deg: float = 13.0

const WALL_RUN_DROP_WARN_TIME: float = 0.55
const WALL_RUN_DROP_GRAVITY_SCALE: float = 0.58

@export_group("Combate y Respawn")
@export var enable_tracer_pool: bool = true
@export_range(8, 64, 4) var tracer_pool_size: int = 24
@export var max_core_energy: float = 100.0
@export var respawn_delay: float = 5.0
@export var death_fall_duration: float = 0.85
@export var spawn_protection_time: float = 1.5

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var head_area: Area3D = get_node_or_null("HeadArea") as Area3D
@onready var ceiling_check: RayCast3D = get_node_or_null("CeilingCheck") as RayCast3D
@onready var wall_ray_left: RayCast3D = get_node_or_null("WallRayLeft") as RayCast3D
@onready var wall_ray_right: RayCast3D = get_node_or_null("WallRayRight") as RayCast3D
@onready var visual_rig: CharacterVisualRig = get_node_or_null("CharacterVisualRig") as CharacterVisualRig
@onready var weapon_view_model: WeaponViewModel = get_node_or_null("Head/Camera3D/WeaponPivot") as WeaponViewModel

# Componentes de Cuerpo compartidos (paridad con BotController)
var health_component: HealthComponent = null
var status_effects: StatusEffectComponent = null
var weapon_component: WeaponComponent = null
var ability_component: AbilityComponent = null

var gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
var move_state: MoveState = MoveState.IDLE

var _walk_speed: float = 5.5
var _sprint_speed: float = 8.4
var _jump_velocity: float = 5.2
var _slide_speed: float = 11.5
var _wall_run_speed: float = 9.2

var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _slide_timer: float = 0.0
var _slide_cooldown_timer: float = 0.0
var _slide_direction: Vector3 = Vector3.ZERO

var _wall_normal: Vector3 = Vector3.ZERO
var _last_wall_normal: Vector3 = Vector3.ZERO
var _detected_wall_normal: Vector3 = Vector3.ZERO
var _detected_wall_side: int = 0
var _wall_side: int = 0
var _wall_run_timer: float = 0.0
var _wall_reattach_timer: float = 0.0

var _pitch_rad: float = 0.0
var _camera_roll_deg: float = 0.0
var _bob_phase: float = 0.0
var _recoil_offset: Vector2 = Vector2.ZERO
var _cam_shake_rot: Vector3 = Vector3.ZERO
var _cam_shake_timer: float = 0.0
var _cam_shake_duration: float = 0.16
var _cam_shake_amp: float = 0.0
var _cam_shake_phase: float = 0.0
var _cam_shake_dir: Vector3 = Vector3(1.0, -0.7, 0.85)
var _is_ads: bool = false
var _core_was_ready: bool = false
var _was_on_floor: bool = true
var _prev_vel_y: float = 0.0
var _step_distance: float = 0.0

var _spawn_position: Vector3 = Vector3.ZERO
var _spawn_yaw: float = 0.0
var _respawn_timer: float = 0.0
var _spawn_protect_timer: float = 1.5
var _gear_modifiers: Dictionary = {}
var _last_status_text: String = ""
var _controls_locked: bool = false
var _death_fall_elapsed: float = 0.0
var _death_fall_start_y: float = 1.6
var _death_fall_start_pitch: float = 0.0
var _death_roll_sign: float = 1.0
var _last_killer_label: String = ""

# Entradas táctiles desacopladas (0 asignaciones por frame)
var _touch_move_vec: Vector2 = Vector2.ZERO
var _touch_sprint_lock: bool = false
var _touch_firing: bool = false
var _touch_ads_active: bool = false
var _dry_fire_cooldown: float = 0.0
var _autofire_timer: float = 0.0
var _autofire_target_locked: bool = false
var _autofire_query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
var _autofire_exclude: Array[RID] = []

# Telemetría de combate por partida (0 asignaciones por disparo)
var _telemetry_shots_fired: int = 0
var _telemetry_shots_hit: int = 0
var _telemetry_headshots: int = 0
var _telemetry_total_damage: float = 0.0

# Estado de sincronización de red (ENet LAN o Supabase Online Relay)
var network_peer_id: int = 1
var last_attacker_peer_id: int = 0
var last_attacker_bot_name: String = ""
var _net_sync_timer: float = 0.0
var _net_target_pos: Vector3 = Vector3.ZERO
var _net_target_yaw: float = 0.0
var _net_remote_alive: bool = true


func is_local_authority() -> bool:
	if NetworkManager.is_online_relay():
		return network_peer_id == NetworkManager.get_local_peer_id()
	return is_multiplayer_authority()


func _ready() -> void:
	add_to_group("combatants")
	_spawn_position = global_position

	_init_body_components()
	set_operator_data(operator_data, false)
	_configure_wall_rays()

	if is_local_authority():
		# En el jugador local ocultamos el cuerpo 3D en 3.ª persona para su cámara FPS.
		if visual_rig:
			visual_rig.set_third_person_visible(false)
		if not NetworkManager.is_dedicated_server():
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if SettingsManager.is_touch_ui_enabled() else Input.MOUSE_MODE_CAPTURED
			if camera:
				camera.current = true
				camera.fov = base_fov
	else:
		# En clientes remotos (LAN ENet u Online Relay) mostramos el cuerpo 3D en 3.ª persona y ocultamos el arma FPS.
		_net_target_pos = global_position
		_net_target_yaw = rotation.y
		if camera:
			camera.current = false
		if weapon_view_model:
			weapon_view_model.visible = false
		if visual_rig:
			visual_rig.set_third_person_visible(true)


func _init_body_components() -> void:
	health_component = HealthComponent.new()
	health_component.name = "HealthComponent"
	add_child(health_component)
	health_component.health_changed.connect(_on_health_changed)
	health_component.died.connect(_on_died)

	status_effects = StatusEffectComponent.new()
	status_effects.name = "StatusEffectComponent"
	add_child(status_effects)
	status_effects.camouflage_changed.connect(_on_camouflage_changed)
	status_effects.revealed_changed.connect(_on_revealed_changed)

	weapon_component = WeaponComponent.new()
	weapon_component.name = "WeaponComponent"
	weapon_component.enable_tracer_pool = enable_tracer_pool
	weapon_component.tracer_pool_size = tracer_pool_size
	add_child(weapon_component)
	weapon_component.ammo_changed.connect(func(cur: int, mx: int) -> void: ammo_changed.emit(cur, mx))
	weapon_component.reload_state_changed.connect(_on_reload_state_changed)
	weapon_component.weapon_fired.connect(_on_weapon_fired)
	weapon_component.hit_confirmed.connect(_on_weapon_hit_confirmed)
	weapon_component.melee_performed.connect(_on_melee_performed)

	ability_component = AbilityComponent.new()
	ability_component.name = "AbilityComponent"
	ability_component.max_core_energy = max_core_energy
	add_child(ability_component)
	ability_component.core_energy_changed.connect(_on_core_energy_changed)
	ability_component.ability_activated.connect(_on_ability_activated)


func set_operator_data(new_op: OperatorData, preserve_energy: bool = true) -> void:
	operator_data = new_op
	if operator_data:
		_walk_speed = operator_data.walk_speed
		_sprint_speed = operator_data.sprint_speed
		_jump_velocity = operator_data.jump_velocity
		_slide_speed = operator_data.slide_speed
		_wall_run_speed = operator_data.wall_run_speed
		health_component.configure_from_operator(operator_data)
		if weapon_view_model:
			weapon_view_model.configure_for_operator(operator_data)
		if visual_rig:
			visual_rig.setup_for_operator(operator_data, team_id)
	else:
		health_component.reset_vitals()
		if visual_rig:
			visual_rig.setup_for_operator(null, team_id)

	status_effects.clear_all()
	weapon_component.setup(self, operator_data, team_id, status_effects, fallback_weapon)
	ability_component.setup(self, operator_data, team_id, status_effects, preserve_energy)
	if not _gear_modifiers.is_empty():
		apply_gear_modifiers(_gear_modifiers)
	_spawn_protect_timer = spawn_protection_time
	operator_changed.emit(operator_data)


func set_spawn_position(pos: Vector3, yaw_rad: float = 0.0) -> void:
	_spawn_position = pos
	_spawn_yaw = yaw_rad
	global_position = pos
	rotation.y = yaw_rad
	_net_target_pos = pos
	_net_target_yaw = yaw_rad
	_spawn_protect_timer = spawn_protection_time


func set_controls_locked(locked: bool) -> void:
	_controls_locked = locked
	if locked:
		velocity = Vector3.ZERO
		_is_ads = false
		_cam_shake_rot = Vector3.ZERO
		_cam_shake_timer = 0.0
		_cam_shake_amp = 0.0
		if head:
			head.rotation.y = 0.0
		reset_touch_inputs()
		if weapon_component:
			weapon_component.release_trigger()
		_wall_side = 0
		_wall_normal = Vector3.ZERO
		_last_wall_normal = Vector3.ZERO
		_wall_run_timer = 0.0
		wall_run_state_changed.emit(false, 0.0, wall_run_max_duration, 0)
		_set_move_state(MoveState.IDLE)
	if is_local_authority() and weapon_view_model:
		weapon_view_model.visible = (not locked) and is_alive()


func set_camera_active(active: bool) -> void:
	if not is_local_authority() or NetworkManager.is_dedicated_server():
		return
	if camera:
		camera.current = active
	if active and is_alive():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if SettingsManager.is_touch_ui_enabled() else Input.MOUSE_MODE_CAPTURED


# ===========================================================================
# API TÁCTIL COMPETITIVA (llamada por TouchControls, 0 asignaciones por frame)
# ===========================================================================
func set_touch_move_input(move_vec: Vector2, sprint_locked: bool) -> void:
	_touch_move_vec = move_vec.limit_length(1.0)
	_touch_sprint_lock = sprint_locked


func apply_touch_look(delta_px: Vector2) -> void:
	if not is_local_authority() or not is_alive() or _controls_locked:
		return
	var sens: float = SettingsManager.touch_sensitivity * (ads_sensitivity_scale if _is_ads else 1.0)
	rotate_y(-delta_px.x * sens)
	_pitch_rad = clampf(
		_pitch_rad - delta_px.y * sens,
		deg_to_rad(-max_pitch_deg),
		deg_to_rad(max_pitch_deg)
	)
	if weapon_view_model:
		weapon_view_model.add_look_sway(delta_px)


func set_touch_firing(active: bool) -> void:
	var fresh_press: bool = active and not _touch_firing
	_touch_firing = active
	if fresh_press and is_local_authority() and is_alive() and not _controls_locked:
		_try_trigger_dry_fire_feedback()
	if not active and weapon_component:
		weapon_component.release_trigger()


func set_touch_ads(active: bool) -> void:
	_touch_ads_active = active


func trigger_touch_jump() -> void:
	if not is_local_authority() or not is_alive() or _controls_locked:
		return
	_jump_buffer_timer = jump_buffer_time


func trigger_touch_slide() -> void:
	if not is_local_authority() or not is_alive() or _controls_locked:
		return
	if not is_on_floor() or move_state == MoveState.SLIDE or _slide_cooldown_timer > 0.0:
		return
	var speed_mult: float = status_effects.get_speed_multiplier()
	var horiz: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var dir: Vector3 = horiz.normalized() if horiz.length() > 0.8 else (-global_transform.basis.z)
	_start_slide(dir, speed_mult)


func trigger_touch_reload() -> void:
	if not is_local_authority() or not is_alive() or _controls_locked:
		return
	weapon_component.try_start_reload()


func trigger_touch_melee() -> void:
	if not is_local_authority() or not is_alive() or _controls_locked or camera == null:
		return
	_perform_melee_attack()


func trigger_touch_ability() -> void:
	if not is_local_authority() or not is_alive() or _controls_locked or camera == null:
		return
	ability_component.try_activate(-camera.global_transform.basis.z)


func reset_touch_inputs() -> void:
	_touch_move_vec = Vector2.ZERO
	_touch_sprint_lock = false
	_touch_firing = false
	_touch_ads_active = false
	_autofire_target_locked = false


func apply_gear_modifiers(mods: Dictionary) -> void:
	_gear_modifiers = mods.duplicate()
	if operator_data and health_component:
		var hp_bonus: float = float(mods.get("max_health_bonus_pct", 0.0))
		var hp_regen_bonus: float = float(mods.get("health_regen_bonus_pct", 0.0))
		health_component.max_health = round(operator_data.max_health * (1.0 + hp_bonus))
		health_component.health_regen_per_sec = operator_data.health_regen_per_sec * (1.0 + hp_regen_bonus)
		health_component.reset_vitals()
	if weapon_component:
		weapon_component.reload_speed_bonus_pct = float(mods.get("reload_speed_bonus_pct", 0.0))
		weapon_component.spread_reduction_pct = float(mods.get("spread_reduction_pct", 0.0))
	if ability_component:
		ability_component.core_gain_bonus_pct = float(mods.get("core_gain_bonus_pct", 0.0))


func _unhandled_input(event: InputEvent) -> void:
	if not is_local_authority() or not is_alive() or _controls_locked:
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mouse_motion: InputEventMouseMotion = event as InputEventMouseMotion
		var sens: float = mouse_sensitivity * (ads_sensitivity_scale if _is_ads else 1.0)
		rotate_y(-mouse_motion.relative.x * sens)
		_pitch_rad = clampf(
			_pitch_rad - mouse_motion.relative.y * sens,
			deg_to_rad(-max_pitch_deg),
			deg_to_rad(max_pitch_deg)
		)
		if weapon_view_model:
			weapon_view_model.add_look_sway(mouse_motion.relative)

	if event.is_action_pressed("jump"):
		_jump_buffer_timer = jump_buffer_time

	if event.is_action_pressed("reload"):
		weapon_component.try_start_reload()

	if event.is_action_pressed("use_ability") and camera:
		ability_component.try_activate(-camera.global_transform.basis.z)

	if event.is_action_pressed("melee") and camera:
		_perform_melee_attack()

	if not SettingsManager.is_touch_ui_enabled() and event.is_action_released("fire"):
		weapon_component.release_trigger()


func _physics_process(delta: float) -> void:
	if not is_local_authority():
		if NetworkManager.is_networked():
			var prev_pos: Vector3 = global_position
			global_position = global_position.lerp(_net_target_pos, clampf(16.0 * delta, 0.0, 1.0))
			rotation.y = lerp_angle(rotation.y, _net_target_yaw, clampf(16.0 * delta, 0.0, 1.0))
			if visual_rig:
				var est_spd: float = Vector2(global_position.x - prev_pos.x, global_position.z - prev_pos.z).length() / maxf(delta, 0.001)
				visual_rig.update_locomotion(
					delta,
					est_spd,
					move_state != MoveState.AIR,
					move_state == MoveState.SPRINT,
					move_state == MoveState.SLIDE,
					not _net_remote_alive
				)
		return

	if _controls_locked:
		if not is_on_floor():
			velocity.y -= gravity * delta
			move_and_slide()
		return

	if not is_alive():
		_update_death_fall_camera(delta)
		_respawn_timer = maxf(_respawn_timer - delta, 0.0)
		respawn_state_changed.emit(true, _respawn_timer, respawn_delay, _last_killer_label)
		if NetworkManager.is_networked():
			_net_sync_timer += delta
			if _net_sync_timer >= 0.09:
				_net_sync_timer = 0.0
				_send_pose_sync(false)
		if _respawn_timer <= 0.0:
			_respawn()
		return

	_tick_timers(delta)
	weapon_component.tick(delta)
	_update_ads_state()

	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if _touch_move_vec.length_squared() > 0.001:
		input_vec = _touch_move_vec
	var wish_dir: Vector3 = (transform.basis * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()

	_process_movement(delta, input_vec, wish_dir)
	move_and_slide()

	_update_capsule_and_camera(delta)
	_process_weapon_fire(delta)
	_refresh_status_hud_text()

	if NetworkManager.is_networked():
		_net_sync_timer += delta
		var sync_step: float = 0.08 if NetworkManager.is_online_relay() else 0.05
		if _net_sync_timer >= sync_step:
			_net_sync_timer = 0.0
			_send_pose_sync(true)


func _send_pose_sync(alive_flag: bool) -> void:
	if NetworkManager.is_online_relay():
		NetworkManager.send_relay_message("p_pose", {
			"id": network_peer_id,
			"p": [snappedf(global_position.x, 0.01), snappedf(global_position.y, 0.01), snappedf(global_position.z, 0.01)],
			"y": snappedf(rotation.y, 0.01),
			"pt": snappedf(_pitch_rad, 0.01),
			"st": int(move_state),
			"al": alive_flag,
		})
	elif NetworkManager.is_lan_enet():
		rpc_sync_pose.rpc(global_position, rotation.y, _pitch_rad, int(move_state), alive_flag)


func apply_remote_relay_pose(pos: Vector3, yaw: float, pitch: float, state_id: int, alive_flag: bool) -> void:
	rpc_sync_pose(pos, yaw, pitch, state_id, alive_flag)


func apply_remote_relay_damage(
	amount: float,
	is_headshot: bool,
	attacker_pos: Vector3,
	attacker_pid: int = 0,
	attacker_bot_name: String = ""
) -> void:
	if not is_local_authority() or _controls_locked or not is_alive() or _spawn_protect_timer > 0.0:
		return
	last_attacker_peer_id = attacker_pid
	last_attacker_bot_name = attacker_bot_name
	health_component.apply_damage(amount, null, is_headshot)
	AudioManager.play_sfx(&"damage_taken", -5.5, 0.06)
	damage_taken_from.emit(attacker_pos, amount)


func trigger_remote_kill_reward(victim_node: Node = null) -> void:
	if not is_local_authority():
		return
	if ability_component:
		ability_component.reward_kill_energy()
	AudioManager.play_hit_feedback(false, true)
	kill_confirmed.emit(victim_node)


@rpc("authority", "call_remote", "unreliable_ordered")
func rpc_sync_pose(pos: Vector3, yaw: float, pitch: float, state_id: int, alive_flag: bool = true) -> void:
	_net_target_pos = pos
	_net_target_yaw = yaw
	_pitch_rad = pitch
	move_state = state_id as MoveState
	if alive_flag != _net_remote_alive:
		if alive_flag and visual_rig:
			visual_rig.reset_death_pose()
		if collision_shape:
			collision_shape.set_deferred("disabled", not alive_flag)
		if head_area:
			head_area.set_deferred("monitoring", alive_flag)
			head_area.set_deferred("monitorable", alive_flag)
	_net_remote_alive = alive_flag


@rpc("any_peer", "call_local", "reliable")
func rpc_apply_network_damage(
	amount: float,
	is_headshot: bool,
	attacker_pos: Vector3,
	attacker_pid: int = 0,
	attacker_bot_name: String = ""
) -> void:
	if not is_local_authority():
		return
	if _controls_locked or not is_alive() or _spawn_protect_timer > 0.0:
		return
	last_attacker_peer_id = attacker_pid
	last_attacker_bot_name = attacker_bot_name
	health_component.apply_damage(amount, null, is_headshot)
	AudioManager.play_sfx(&"damage_taken", -5.5, 0.06)
	damage_taken_from.emit(attacker_pos, amount)


# ===========================================================================
# MOVIMIENTO (afectado por StatusEffectComponent: Camo boost / Shock Mine slow)
# ===========================================================================
func _process_movement(delta: float, input_vec: Vector2, wish_dir: Vector3) -> void:
	var speed_mult: float = status_effects.get_speed_multiplier()
	var on_floor_now: bool = is_on_floor()
	if on_floor_now:
		_coyote_timer = coyote_time
		_last_wall_normal = Vector3.ZERO
	else:
		_coyote_timer = maxf(_coyote_timer - delta, 0.0)

	if move_state == MoveState.SLIDE:
		_slide_timer -= delta
		velocity.y -= gravity * delta
		var horiz: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
		horiz = horiz.move_toward(Vector3.ZERO, slide_friction * delta)
		velocity.x = horiz.x
		velocity.z = horiz.z

		if _jump_buffer_timer > 0.0 and on_floor_now and not _has_ceiling_overhead():
			_perform_jump()
			_end_slide()
			return

		if _slide_timer <= 0.0 or horiz.length() < 2.2 or not on_floor_now:
			if not _has_ceiling_overhead():
				_end_slide()
		return

	if move_state == MoveState.WALL_RUN:
		_wall_run_timer = maxf(_wall_run_timer - delta, 0.0)

		if _jump_buffer_timer > 0.0:
			_perform_wall_jump()
			return

		var sustain_wall: bool = (
			input_vec.y < -0.05
			or _touch_sprint_lock
			or (Input.is_action_pressed("jump") and input_vec.y <= 0.1)
		)
		if not _detect_runnable_wall() or on_floor_now or not sustain_wall or _wall_run_timer <= 0.0:
			_exit_wall_run()
		else:
			_wall_normal = _detected_wall_normal
			_wall_side = _detected_wall_side
			var wall_forward: Vector3 = _compute_wall_forward(_wall_normal)
			var wr_speed: float = _wall_run_speed * speed_mult
			velocity.x = wall_forward.x * wr_speed
			velocity.z = wall_forward.z * wr_speed
			var drop_t: float = clampf((WALL_RUN_DROP_WARN_TIME - _wall_run_timer) / WALL_RUN_DROP_WARN_TIME, 0.0, 1.0)
			var drop_smooth: float = drop_t * drop_t * (3.0 - 2.0 * drop_t)
			var eff_grav_scale: float = lerpf(wall_run_gravity_scale, WALL_RUN_DROP_GRAVITY_SCALE, drop_smooth)
			var max_wall_fall: float = lerpf(-1.4, -3.5, drop_smooth)
			velocity.y = maxf(velocity.y - gravity * eff_grav_scale * delta, max_wall_fall)
			wall_run_state_changed.emit(true, _wall_run_timer, wall_run_max_duration, _wall_side)
			return

	var pushing_forward: bool = (input_vec.y < -0.15 or _touch_sprint_lock) and not _is_ads
	var jump_assist_attach: bool = (_jump_buffer_timer > 0.0 or Input.is_action_pressed("jump")) and input_vec.y <= 0.1
	if not on_floor_now and (pushing_forward or jump_assist_attach):
		if _detect_runnable_wall():
			var has_last_wall: bool = _last_wall_normal.length_squared() > 0.25
			var is_same_wall: bool = has_last_wall and _last_wall_normal.dot(_detected_wall_normal) >= 0.5
			var can_reattach: bool = (not is_same_wall) and (_wall_reattach_timer <= 0.0 or has_last_wall)
			if can_reattach:
				_enter_wall_run(_detected_wall_normal, _detected_wall_side)
				return

	if on_floor_now and Input.is_action_just_pressed("crouch_slide") and _slide_cooldown_timer <= 0.0:
		var horizontal_speed: float = Vector3(velocity.x, 0.0, velocity.z).length()
		if horizontal_speed >= slide_min_entry_speed * speed_mult and wish_dir.length() > 0.1:
			_start_slide(wish_dir, speed_mult)
			return

	if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
		_perform_jump()

	if not on_floor_now:
		velocity.y -= gravity * delta

	var wants_sprint: bool = (Input.is_action_pressed("sprint") or _touch_sprint_lock) and input_vec.y < -0.1 and not _is_ads and not weapon_component.is_reloading
	var target_speed: float = (_sprint_speed if wants_sprint else _walk_speed) * speed_mult
	if _is_ads:
		var ads_mult: float = weapon_component.weapon_data.ads_move_speed_multiplier if weapon_component.weapon_data else 0.72
		target_speed *= ads_mult

	var target_vel: Vector3 = wish_dir * target_speed
	var accel: float = ground_acceleration if on_floor_now else air_acceleration
	if on_floor_now and wish_dir == Vector3.ZERO:
		accel = ground_deceleration

	velocity.x = lerpf(velocity.x, target_vel.x, clampf(accel * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, target_vel.z, clampf(accel * delta, 0.0, 1.0))

	if not on_floor_now:
		_set_move_state(MoveState.AIR)
	elif wish_dir.length() < 0.05:
		_set_move_state(MoveState.IDLE)
	elif wants_sprint:
		_set_move_state(MoveState.SPRINT)
	else:
		_set_move_state(MoveState.WALK)


func _perform_jump() -> void:
	velocity.y = _jump_velocity
	_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	_set_move_state(MoveState.AIR)


func _start_slide(dir: Vector3, speed_mult: float) -> void:
	_slide_direction = dir.normalized()
	_slide_timer = slide_duration
	_slide_cooldown_timer = slide_cooldown
	velocity.x = _slide_direction.x * _slide_speed * speed_mult
	velocity.z = _slide_direction.z * _slide_speed * speed_mult
	_set_move_state(MoveState.SLIDE)
	AudioManager.play_sfx(&"slide", -5.0, 0.06)


func _end_slide() -> void:
	_slide_timer = 0.0
	_set_move_state(MoveState.WALK if is_on_floor() else MoveState.AIR)


func _enter_wall_run(normal: Vector3, side: int) -> void:
	_wall_normal = normal
	_wall_side = side
	_wall_run_timer = wall_run_max_duration
	_jump_buffer_timer = 0.0
	if velocity.y < 0.35:
		velocity.y = 0.35
	_set_move_state(MoveState.WALL_RUN)
	wall_run_state_changed.emit(true, _wall_run_timer, wall_run_max_duration, _wall_side)
	AudioManager.play_sfx(&"wall_run", -6.0, 0.06)
	if is_local_authority():
		SettingsManager.trigger_haptic(10, 0.2)


func _exit_wall_run() -> void:
	if _wall_normal.length_squared() > 0.25:
		_last_wall_normal = _wall_normal
	_wall_side = 0
	_wall_normal = Vector3.ZERO
	_wall_run_timer = 0.0
	_wall_reattach_timer = wall_run_reattach_cooldown
	_set_move_state(MoveState.AIR)
	wall_run_state_changed.emit(false, 0.0, wall_run_max_duration, 0)


func _perform_wall_jump() -> void:
	var forward: Vector3 = _compute_wall_forward(_wall_normal)
	var jump_dir: Vector3 = (_wall_normal * wall_jump_away_velocity) + (forward * (_wall_run_speed * 0.65))
	velocity.x = jump_dir.x
	velocity.z = jump_dir.z
	velocity.y = wall_jump_up_velocity
	_jump_buffer_timer = 0.0
	AudioManager.play_sfx(&"wall_run", -7.5, 0.12)
	if is_local_authority():
		SettingsManager.trigger_haptic(10, 0.2)
	_exit_wall_run()


func _detect_runnable_wall() -> bool:
	if _wall_side == -1:
		if _check_wall_ray(wall_ray_left, -1):
			return true
		if _check_wall_ray(wall_ray_right, 1):
			return true
	else:
		if _check_wall_ray(wall_ray_right, 1):
			return true
		if _check_wall_ray(wall_ray_left, -1):
			return true
	_detected_wall_normal = Vector3.ZERO
	_detected_wall_side = 0
	return false


func _check_wall_ray(ray: RayCast3D, side: int) -> bool:
	if ray == null or not ray.is_colliding():
		return false
	var col: Object = ray.get_collider()
	var nrm: Vector3 = ray.get_collision_normal()
	if _is_valid_wall_run_surface(col, nrm):
		_detected_wall_normal = nrm
		_detected_wall_side = side
		return true
	return false


func _is_valid_wall_run_surface(collider: Object, normal: Vector3) -> bool:
	if collider == null or absf(normal.y) > 0.25:
		return false
	if collider is Node and (collider as Node).is_in_group("wall_run"):
		return true
	if collider is CollisionObject3D:
		return ((collider as CollisionObject3D).collision_layer & wall_run_layer_mask) != 0
	return false


func _compute_wall_forward(wall_normal: Vector3) -> Vector3:
	var wall_tangent: Vector3 = wall_normal.cross(Vector3.UP).normalized()
	var player_forward: Vector3 = -global_transform.basis.z
	if wall_tangent.dot(player_forward) < 0.0:
		wall_tangent = -wall_tangent
	return wall_tangent


func _has_ceiling_overhead() -> bool:
	return ceiling_check != null and ceiling_check.is_colliding()


# ===========================================================================
# CÁMARA SUAVE Y DISPARO DELEGADO A WeaponComponent
# ===========================================================================
func _update_capsule_and_camera(delta: float) -> void:
	var target_capsule_h: float = sliding_capsule_height if move_state == MoveState.SLIDE else standing_capsule_height
	if collision_shape and collision_shape.shape is CapsuleShape3D:
		var cap: CapsuleShape3D = collision_shape.shape as CapsuleShape3D
		cap.height = lerpf(cap.height, target_capsule_h, clampf(14.0 * delta, 0.0, 1.0))
		collision_shape.position.y = cap.height * 0.5

	_recoil_offset = _recoil_offset.lerp(Vector2.ZERO, clampf(10.0 * delta, 0.0, 1.0))
	_cam_shake_rot = _cam_shake_rot.lerp(Vector3.ZERO, clampf(15.0 * delta, 0.0, 1.0))
	var shake_osc: Vector3 = Vector3.ZERO
	if _cam_shake_timer > 0.0:
		_cam_shake_timer = maxf(_cam_shake_timer - delta, 0.0)
		_cam_shake_phase += delta * 58.0
		var fade: float = clampf(_cam_shake_timer / maxf(_cam_shake_duration, 0.01), 0.0, 1.0)
		shake_osc = _cam_shake_dir * (sin(_cam_shake_phase) * _cam_shake_amp * fade)
		if _cam_shake_timer <= 0.0:
			_cam_shake_amp = 0.0

	var on_floor_now: bool = is_on_floor()
	var horiz_speed: float = Vector3(velocity.x, 0.0, velocity.z).length()
	if on_floor_now and not _was_on_floor and _prev_vel_y < -2.5:
		if weapon_view_model:
			weapon_view_model.trigger_landing_dip(absf(_prev_vel_y))
		AudioManager.play_sfx(&"step_ground", -8.0, 0.08)
	_was_on_floor = on_floor_now
	_prev_vel_y = velocity.y

	# Pasos procedurales ligeros al caminar, esprintar o correr en muro
	if (on_floor_now or move_state == MoveState.WALL_RUN) and horiz_speed > 1.2 and move_state != MoveState.SLIDE:
		_step_distance += horiz_speed * delta
		var is_wr: bool = move_state == MoveState.WALL_RUN
		var stride: float = 2.15 if is_wr else (2.9 if move_state == MoveState.SPRINT else 2.2)
		if _step_distance >= stride:
			_step_distance = 0.0
			var step_sfx: StringName = &"step_wall" if is_wr else &"step_ground"
			AudioManager.play_sfx(step_sfx, -10.5 if is_wr else -12.5, 0.12)
	else:
		_step_distance = 0.0

	if weapon_view_model:
		var ads_spd: float = weapon_component.weapon_data.ads_transition_speed if weapon_component.weapon_data else 12.0
		weapon_view_model.update_procedural_motion(delta, _is_ads, int(move_state), horiz_speed, on_floor_now, _wall_side, ads_spd)

	var target_roll: float = wall_tilt_deg * float(_wall_side) if move_state == MoveState.WALL_RUN else 0.0
	_camera_roll_deg = lerpf(_camera_roll_deg, target_roll, clampf(10.0 * delta, 0.0, 1.0))

	var bob_y: float = 0.0
	if on_floor_now and (move_state == MoveState.WALK or move_state == MoveState.SPRINT):
		_bob_phase += delta * horiz_speed * 1.45
		var amp: float = 0.018 if _is_ads else 0.042
		bob_y = sin(_bob_phase) * amp

	if head:
		var target_eye_h: float = sliding_eye_height if move_state == MoveState.SLIDE else standing_eye_height
		head.position.y = lerpf(head.position.y, target_eye_h + bob_y, clampf(14.0 * delta, 0.0, 1.0))
		head.rotation.x = clampf(_pitch_rad + deg_to_rad(_recoil_offset.y + _cam_shake_rot.x + shake_osc.x), deg_to_rad(-max_pitch_deg), deg_to_rad(max_pitch_deg))
		head.rotation.y = deg_to_rad(_cam_shake_rot.y + shake_osc.y)
		head.rotation.z = deg_to_rad(_camera_roll_deg + _cam_shake_rot.z + shake_osc.z)

	if camera:
		var target_fov: float = base_fov
		if _is_ads:
			target_fov = weapon_component.weapon_data.ads_fov if weapon_component.weapon_data else 55.0
		elif move_state == MoveState.SPRINT or move_state == MoveState.SLIDE or move_state == MoveState.WALL_RUN:
			target_fov = base_fov + 6.0
		var fov_speed: float = weapon_component.weapon_data.ads_transition_speed if weapon_component.weapon_data else 12.0
		camera.fov = lerpf(camera.fov, target_fov, clampf(fov_speed * delta, 0.0, 1.0))


func _process_weapon_fire(delta: float) -> void:
	var is_airborne: bool = (move_state == MoveState.AIR or move_state == MoveState.WALL_RUN)
	var live_spread: float = weapon_component.get_spread_deg(_is_ads, is_airborne, 0.0)
	spread_changed.emit(clampf(live_spread / 6.0, 0.08, 1.0))

	var auto_fire_now: bool = _evaluate_touch_auto_fire(delta)
	var touch_mode: bool = SettingsManager.is_touch_ui_enabled()
	if not touch_mode and Input.is_action_just_pressed("fire"):
		_try_trigger_dry_fire_feedback()
	var wants_fire: bool = (_touch_firing or auto_fire_now) if touch_mode else Input.is_action_pressed("fire")
	if not wants_fire or camera == null:
		return

	var spread_deg: float = live_spread
	var origin: Vector3 = camera.global_position
	var aim_basis: Basis = camera.global_transform.basis
	var tracer_start: Vector3 = weapon_view_model.get_muzzle_world_position() if weapon_view_model else (origin - aim_basis.y * 0.12 + aim_basis.x * 0.12)

	if weapon_component.try_fire(origin, aim_basis, tracer_start, spread_deg):
		var recoil_p: float = weapon_component.weapon_data.recoil_pitch_deg if weapon_component.weapon_data else 0.85
		var recoil_y: float = weapon_component.weapon_data.recoil_yaw_deg if weapon_component.weapon_data else 0.35
		_recoil_offset.y += recoil_p
		rotate_y(deg_to_rad(randf_range(-recoil_y, recoil_y)))

		if weapon_view_model:
			weapon_view_model.trigger_fire_kick(weapon_component.weapon_data)
		var wid: StringName = weapon_component.weapon_data.id if weapon_component.weapon_data else &"ar_pulse_mk1"
		AudioManager.play_weapon_fire(wid)
		SettingsManager.trigger_haptic(12, 0.25)

	var norm_spread: float = clampf(spread_deg / 6.0, 0.08, 1.0)
	spread_changed.emit(norm_spread)


func _on_weapon_fired(origin: Vector3, hit_points: Array[Vector3]) -> void:
	if is_local_authority():
		_telemetry_shots_fired += maxi(hit_points.size(), 1)
		if NetworkManager.is_online_relay() and not hit_points.is_empty():
			var hp: Vector3 = hit_points[0]
			NetworkManager.send_relay_message("p_fire", {
				"id": network_peer_id,
				"o": [snappedf(origin.x, 0.05), snappedf(origin.y, 0.05), snappedf(origin.z, 0.05)],
				"h": [snappedf(hp.x, 0.05), snappedf(hp.y, 0.05), snappedf(hp.z, 0.05)],
				"wid": str(weapon_component.weapon_data.id) if (weapon_component and weapon_component.weapon_data) else "ar_pulse_mk1",
			})
	weapon_fired.emit(origin, hit_points)


func _on_weapon_hit_confirmed(target: Node, damage: float, is_headshot: bool, hit_pos: Vector3, was_killed: bool) -> void:
	var killed_valid_target: bool = false
	var from_melee: bool = weapon_component != null and weapon_component.last_hit_was_melee
	if is_local_authority():
		if damage > 0.0:
			_telemetry_total_damage += damage
		if not from_melee:
			_telemetry_shots_hit += 1
			if is_headshot:
				_telemetry_headshots += 1
	if target == null or not target.is_in_group("barrier_dome"):
		ability_component.reward_hit_energy(damage)
		if was_killed:
			ability_component.reward_kill_energy()
			killed_valid_target = true
			kill_confirmed.emit(target)
	AudioManager.play_hit_feedback(is_headshot, killed_valid_target)
	if is_local_authority():
		if killed_valid_target:
			SettingsManager.trigger_haptic(36, 0.68)
		elif is_headshot:
			SettingsManager.trigger_haptic(20, 0.48)
	hit_confirmed.emit(target, damage, is_headshot, hit_pos)


func _on_reload_state_changed(is_rel: bool, duration: float) -> void:
	if weapon_view_model:
		weapon_view_model.set_reloading(is_rel, duration)
	AudioManager.play_sfx(&"reload_start" if is_rel else &"reload_done", -5.0, 0.04)
	reload_state_changed.emit(is_rel, duration)


func _perform_melee_attack() -> void:
	if camera == null or weapon_component == null:
		return
	var was_camo: bool = is_camouflaged()
	if weapon_component.try_melee(camera.global_position, -camera.global_transform.basis.z):
		if weapon_view_model:
			weapon_view_model.trigger_melee_lunge(was_camo)
		_trigger_directional_camera_shake(Vector3(-1.3, 1.6, -2.0), 0.28 if was_camo else 0.18, 0.10)


func _trigger_directional_camera_shake(kick_deg: Vector3, osc_amp_deg: float, duration: float) -> void:
	if NetworkManager.is_dedicated_server() or DisplayServer.get_name() == "headless":
		return
	_cam_shake_rot += kick_deg
	_cam_shake_rot.x = clampf(_cam_shake_rot.x, -7.5, 7.5)
	_cam_shake_rot.y = clampf(_cam_shake_rot.y, -7.5, 7.5)
	_cam_shake_rot.z = clampf(_cam_shake_rot.z, -8.5, 8.5)
	if osc_amp_deg > 0.0 and duration > 0.0:
		_cam_shake_amp = maxf(_cam_shake_amp, osc_amp_deg)
		_cam_shake_duration = duration
		_cam_shake_timer = duration
		_cam_shake_phase = 0.0
		_cam_shake_dir = kick_deg.normalized() if kick_deg.length_squared() > 0.001 else Vector3(1.0, -0.7, 0.8)


func _on_melee_performed(did_hit: bool, damage: float, stealth_empowered: bool, hit_surface: bool) -> void:
	if did_hit:
		var sfx_id: StringName = &"melee_hit_empowered" if stealth_empowered else &"melee_hit"
		AudioManager.play_sfx(sfx_id, -2.0 if stealth_empowered else -2.8, 0.04)
		if weapon_view_model:
			weapon_view_model.trigger_melee_impact_rebound(stealth_empowered)
		if stealth_empowered:
			_trigger_directional_camera_shake(Vector3(4.2, -3.8, 5.2), 1.65, 0.18)
		else:
			_trigger_directional_camera_shake(Vector3(2.8, -2.4, 3.4), 1.05, 0.14)
	elif hit_surface:
		AudioManager.play_sfx(&"melee_hit", -8.0, 0.10)
		if weapon_view_model:
			weapon_view_model.trigger_melee_impact_rebound(false)
		_trigger_directional_camera_shake(Vector3(1.5, -1.2, 1.8), 0.55, 0.10)
	else:
		AudioManager.play_sfx(&"melee_swing", -4.0, 0.05)
	melee_performed.emit(did_hit, damage, stealth_empowered, hit_surface)


func _on_core_energy_changed(cur_e: float, max_e: float) -> void:
	var ready_now: bool = cur_e >= max_e
	if ready_now and not _core_was_ready:
		AudioManager.play_sfx(&"core_ready", -4.5, 0.02)
		AudioManager.play_announcer(&"core_ready", 4000)
	_core_was_ready = ready_now
	core_energy_changed.emit(cur_e, max_e)


func _on_ability_activated(ability: AbilityData) -> void:
	AudioManager.play_sfx(&"ability_activate", -3.5, 0.04)
	if is_local_authority():
		SettingsManager.trigger_haptic(42, 0.75)
	ability_activated.emit(ability)


# ===========================================================================
# INTERFAZ COMÚN DE COMBATIENTE (Paridad Jugador / Bots)
# ===========================================================================
func apply_damage(amount: float, attacker: Node = null, is_headshot: bool = false) -> bool:
	if _controls_locked:
		return false
	var atk_pos: Vector3 = (attacker as Node3D).global_position if (attacker is Node3D) else (global_position - global_transform.basis.z * 5.0)
	if NetworkManager.is_networked() and not is_local_authority():
		if not _net_remote_alive:
			return false
		var aid: int = 0
		var bot_lbl: String = ""
		if attacker is PlayerController:
			aid = (attacker as PlayerController).network_peer_id
		elif attacker is BotController:
			var bc: BotController = attacker as BotController
			var op_b: String = bc.operator_data.display_name if bc.operator_data else "Bot"
			bot_lbl = "JEFE %s" % op_b if bc.is_boss else "Bot %s" % op_b
		if NetworkManager.is_online_relay():
			NetworkManager.send_relay_message("p_dmg", {
				"tid": network_peer_id,
				"aid": aid,
				"an": bot_lbl,
				"dmg": amount,
				"hs": is_headshot,
				"pos": [snappedf(atk_pos.x, 0.05), snappedf(atk_pos.y, 0.05), snappedf(atk_pos.z, 0.05)],
			})
		elif NetworkManager.is_lan_enet():
			rpc_apply_network_damage.rpc_id(get_multiplayer_authority(), amount, is_headshot, atk_pos, aid, bot_lbl)
		if visual_rig:
			visual_rig.trigger_hit_flash(is_headshot)
		return false
	if not is_alive() or _spawn_protect_timer > 0.0:
		return false
	if attacker is PlayerController:
		last_attacker_peer_id = (attacker as PlayerController).network_peer_id
		last_attacker_bot_name = ""
	elif attacker is BotController:
		var bc2: BotController = attacker as BotController
		var op_b2: String = bc2.operator_data.display_name if bc2.operator_data else "Bot"
		last_attacker_peer_id = 0
		last_attacker_bot_name = "JEFE %s" % op_b2 if bc2.is_boss else "Bot %s" % op_b2
	var killed: bool = health_component.apply_damage(amount, attacker, is_headshot)
	AudioManager.play_sfx(&"damage_taken", -5.5, 0.06)
	damage_taken_from.emit(atk_pos, amount)
	return killed


func apply_pulse_reveal(duration: float) -> void:
	status_effects.apply_reveal(duration)


func apply_shock_effect(slow_factor: float, silence_duration: float, shock_damage: float, attacker: Node = null) -> void:
	status_effects.apply_slow(slow_factor, silence_duration)
	status_effects.apply_silence(silence_duration)
	if shock_damage > 0.0:
		apply_damage(shock_damage, attacker, false)


func get_eye_position() -> Vector3:
	return camera.global_position if camera else (global_position + Vector3(0.0, 1.6, 0.0))


func get_body_center() -> Vector3:
	return global_position + Vector3(0.0, 0.95, 0.0)


func is_alive() -> bool:
	if NetworkManager.is_networked() and not is_local_authority():
		return _net_remote_alive
	return health_component != null and not health_component.is_dead


func is_camouflaged() -> bool:
	return status_effects != null and status_effects.is_camouflaged()


func is_revealed() -> bool:
	return status_effects != null and status_effects.is_revealed()


func add_core_energy(amount: float) -> void:
	ability_component.add_core_energy(amount)


func reward_kill_energy() -> void:
	ability_component.reward_kill_energy()


func reward_assist_energy() -> void:
	ability_component.reward_assist_energy()


func reward_objective_tick(delta: float) -> void:
	ability_component.reward_objective_tick(delta)


func get_current_ammo() -> int:
	return weapon_component.current_ammo if weapon_component else 0


func get_max_ammo() -> int:
	return weapon_component.get_max_ammo() if weapon_component else 30


func get_core_energy() -> float:
	return ability_component.core_energy if ability_component else 0.0


func get_max_core_energy() -> float:
	return ability_component.max_core_energy if ability_component else max_core_energy


func reset_combat_telemetry() -> void:
	_telemetry_shots_fired = 0
	_telemetry_shots_hit = 0
	_telemetry_headshots = 0
	_telemetry_total_damage = 0.0


func get_combat_telemetry() -> Dictionary:
	var valid_hits: int = mini(_telemetry_shots_hit, _telemetry_shots_fired)
	var accuracy_pct: float = (
		(float(valid_hits) / float(_telemetry_shots_fired)) * 100.0
		if _telemetry_shots_fired > 0
		else 0.0
	)
	return {
		"shots_fired": _telemetry_shots_fired,
		"shots_hit": valid_hits,
		"accuracy_pct": clampf(accuracy_pct, 0.0, 100.0),
		"headshots": _telemetry_headshots,
		"total_damage": int(round(_telemetry_total_damage)),
	}


func _on_health_changed(cur_hp: float, max_hp: float) -> void:
	health_changed.emit(cur_hp, max_hp)


func _on_died(killer: Node) -> void:
	_respawn_timer = respawn_delay
	_death_fall_elapsed = 0.0
	_death_fall_start_y = head.position.y if head else standing_eye_height
	_death_fall_start_pitch = head.rotation.x if head else _pitch_rad
	_death_roll_sign = -1.0 if (randf() < 0.5) else 1.0
	_last_killer_label = _resolve_killer_display_name(killer)

	velocity = Vector3.ZERO
	_is_ads = false
	_wall_side = 0
	_wall_normal = Vector3.ZERO
	_last_wall_normal = Vector3.ZERO
	_wall_run_timer = 0.0
	if weapon_component:
		weapon_component.release_trigger()
	if weapon_view_model:
		weapon_view_model.visible = false
	status_effects.clear_all()
	status_text_changed.emit("")
	wall_run_state_changed.emit(false, 0.0, wall_run_max_duration, 0)
	respawn_state_changed.emit(true, _respawn_timer, respawn_delay, _last_killer_label)
	player_died.emit(killer)


func _update_death_fall_camera(delta: float) -> void:
	if head == null:
		return
	var dur: float = maxf(death_fall_duration, 0.2)
	_death_fall_elapsed = minf(_death_fall_elapsed + delta, dur)
	var t: float = _death_fall_elapsed / dur

	# Caída con aceleración gravitatoria y micro-rebote amortiguado al golpear el suelo.
	var fall_curve: float = 0.0
	if t < 0.78:
		var u: float = t / 0.78
		fall_curve = u * u
	else:
		var b: float = (t - 0.78) / 0.22
		fall_curve = 1.0 - sin(b * PI) * 0.075

	var floor_eye_y: float = 0.26
	head.position.y = lerpf(_death_fall_start_y, floor_eye_y, clampf(fall_curve, 0.0, 1.0))

	# Inclinación lateral al caer de costado + mirada ligera hacia arriba desde el piso.
	var rot_ease: float = 1.0 - pow(1.0 - t, 3.0)
	head.rotation.z = lerpf(deg_to_rad(_camera_roll_deg), deg_to_rad(68.0 * _death_roll_sign), rot_ease)
	head.rotation.x = lerpf(_death_fall_start_pitch, deg_to_rad(14.0), rot_ease)


func _resolve_killer_display_name(killer: Node) -> String:
	if killer == null:
		if last_attacker_peer_id > 0 and NetworkManager.players_roster.has(last_attacker_peer_id):
			var info: Dictionary = NetworkManager.players_roster[last_attacker_peer_id] as Dictionary
			return str(info.get("callsign", "Operador"))
		if not last_attacker_bot_name.is_empty():
			return last_attacker_bot_name
		return "Fuego hostil"
	if killer is BotController:
		var bc: BotController = killer as BotController
		var op_b: String = bc.operator_data.display_name if bc.operator_data else "Bot"
		return "JEFE %s" % op_b if bc.is_boss else "Bot %s" % op_b
	if killer is PlayerController:
		var pc: PlayerController = killer as PlayerController
		if NetworkManager.is_networked() and NetworkManager.players_roster.has(pc.network_peer_id):
			var pinfo: Dictionary = NetworkManager.players_roster[pc.network_peer_id] as Dictionary
			return str(pinfo.get("callsign", pc.name))
		return pc.operator_data.display_name if pc.operator_data else pc.name
	return killer.name


func _respawn() -> void:
	global_position = _spawn_position
	rotation.y = _spawn_yaw
	velocity = Vector3.ZERO
	_pitch_rad = 0.0
	_camera_roll_deg = 0.0
	_recoil_offset = Vector2.ZERO
	_cam_shake_rot = Vector3.ZERO
	_cam_shake_timer = 0.0
	_cam_shake_amp = 0.0
	_slide_timer = 0.0
	_wall_side = 0
	_wall_normal = Vector3.ZERO
	_last_wall_normal = Vector3.ZERO
	_wall_run_timer = 0.0
	_wall_reattach_timer = 0.0
	_is_ads = false
	_spawn_protect_timer = spawn_protection_time
	last_attacker_peer_id = 0
	last_attacker_bot_name = ""
	_set_move_state(MoveState.IDLE)
	if collision_shape and collision_shape.shape is CapsuleShape3D:
		var cap: CapsuleShape3D = collision_shape.shape as CapsuleShape3D
		cap.height = standing_capsule_height
		collision_shape.position.y = cap.height * 0.5
	if head:
		head.position.y = standing_eye_height
		head.rotation = Vector3.ZERO
	if camera:
		camera.fov = base_fov
	if is_local_authority() and weapon_view_model:
		weapon_view_model.visible = not _controls_locked
	if visual_rig:
		visual_rig.reset_death_pose()
	health_component.reset_vitals()
	weapon_component.refill_magazine()
	status_effects.clear_all()
	status_text_changed.emit("")
	wall_run_state_changed.emit(false, 0.0, wall_run_max_duration, 0)
	respawn_state_changed.emit(false, 0.0, respawn_delay, "")
	player_respawned.emit()


func _on_camouflage_changed(active: bool) -> void:
	if weapon_view_model:
		weapon_view_model.set_camo_active(active)
	if visual_rig:
		visual_rig.set_camo_active(active)


func _on_revealed_changed(active: bool) -> void:
	if visual_rig:
		visual_rig.set_revealed_active(active)


func _refresh_status_hud_text() -> void:
	var txt: String = status_effects.get_status_summary()
	if ability_component.get_active_time_left() > 0.0 and operator_data and operator_data.core_ability:
		var ab_name: String = operator_data.core_ability.display_name.to_upper()
		var ab_part: String = "%s %.1fs" % [ab_name, ability_component.get_active_time_left()]
		txt = ab_part if txt.is_empty() else "%s | %s" % [ab_part, txt]
	if txt != _last_status_text:
		_last_status_text = txt
		status_text_changed.emit(txt)


func _configure_wall_rays() -> void:
	for ray in [wall_ray_left, wall_ray_right]:
		if ray:
			ray.collision_mask = wall_run_layer_mask
			ray.enabled = true


func _evaluate_touch_auto_fire(delta: float) -> bool:
	if not SettingsManager.touch_auto_fire or not SettingsManager.is_touch_ui_enabled() or camera == null:
		_autofire_target_locked = false
		return false
	_autofire_timer -= delta
	if _autofire_timer > 0.0:
		return _autofire_target_locked
	_autofire_timer = 0.08
	_autofire_target_locked = false

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	_autofire_exclude.clear()
	_autofire_exclude.append(get_rid())
	var max_dist: float = weapon_component.weapon_data.max_range if weapon_component.weapon_data else 55.0
	_autofire_query.from = camera.global_position
	_autofire_query.to = camera.global_position + (-camera.global_transform.basis.z) * max_dist
	_autofire_query.collision_mask = 1 | 8 | 16 | 32
	_autofire_query.exclude = _autofire_exclude
	_autofire_query.collide_with_areas = true
	_autofire_query.collide_with_bodies = true
	var hit: Dictionary = space_state.intersect_ray(_autofire_query)
	if hit.is_empty():
		return false

	var col: Object = hit.get("collider", null)
	if col is Node:
		var node: Node = col as Node
		var combatant: Node = node if node.is_in_group("combatants") else (node.get_parent() if node.get_parent() and node.get_parent().is_in_group("combatants") else null)
		if combatant and combatant != self and "team_id" in combatant and int(combatant.get("team_id")) != team_id:
			if combatant.has_method("is_alive") and bool(combatant.call("is_alive")):
				_autofire_target_locked = true
	return _autofire_target_locked


func _update_ads_state() -> void:
	var ads_input: bool = _touch_ads_active if SettingsManager.is_touch_ui_enabled() else Input.is_action_pressed("ads")
	_is_ads = ads_input and not weapon_component.is_reloading and move_state != MoveState.SPRINT


func _try_trigger_dry_fire_feedback() -> void:
	if _dry_fire_cooldown > 0.0 or weapon_component == null:
		return
	if weapon_component.current_ammo > 0:
		return
	_dry_fire_cooldown = 0.16
	AudioManager.play_sfx(&"dry_fire", -4.0, 0.04)


func _tick_timers(delta: float) -> void:
	_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)
	_slide_cooldown_timer = maxf(_slide_cooldown_timer - delta, 0.0)
	_wall_reattach_timer = maxf(_wall_reattach_timer - delta, 0.0)
	_spawn_protect_timer = maxf(_spawn_protect_timer - delta, 0.0)
	_dry_fire_cooldown = maxf(_dry_fire_cooldown - delta, 0.0)


func _set_move_state(new_state: MoveState) -> void:
	if move_state == new_state:
		return
	move_state = new_state
	move_state_changed.emit(new_state)
