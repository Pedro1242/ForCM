class_name BotController
extends CharacterBody3D
## PROJECT VANGUARD: ZERO PROTOCOL — Milestone 2 & 3
## Controlador de Bot táctico justo y poolable:
##   - Paridad estricta Jugador/Bot: lee exactamente el mismo OperatorData (.tres)
##     y usa los mismos componentes de Cuerpo (Health, Status, Weapon, Ability).
##   - Reacción humana configurable (450 / 300 / 200 ms), ráfagas con pausas naturales,
##     giro suave y dispersión progresiva (cero aimbot instantáneo o daño inflado).
##   - Time-slicing escalonado (0.20 s desfasado por bot) para LOS y NavigationAgent3D.
##   - Poolable (activate_for_match / deactivate_to_pool) para Horda y 4v4 sin queue_free().

signal bot_died(bot: BotController, killer: Node)
signal bot_respawned(bot: BotController)
signal tactical_callout(bot: BotController, callout_id: StringName, message: String)

const CALLOUT_COOLDOWN_SEC: float = 8.0
const TACTICAL_CALLOUTS: Dictionary = {
	&"bastion_dome": "¡Defendiendo el nodo! Desplegando Domo de Barrera.",
	&"wraith_flank": "Flanqueando por carril lateral.",
	&"wraith_camo": "Camuflaje Óptico activo, entrando al flanco.",
	&"volt_mine": "Mina de Choque colocada en acceso de la zona.",
	&"vektor_visor": "Sin línea de visión, activando Visor de Pulso.",
}

enum Difficulty {
	EASY = 0,   ## Reacción 450 ms, ráfagas cortas, dispersión amplia
	NORMAL = 1, ## Reacción 300 ms, ráfagas equilibradas, dispersión media
	HARD = 2,   ## Reacción 200 ms, ráfagas firmes, dispersión ajustada (sin aimbot)
}

const REACTION_TIME_BY_DIFF: Dictionary = {
	Difficulty.EASY: 0.45,
	Difficulty.NORMAL: 0.30,
	Difficulty.HARD: 0.20,
}

const TURN_SPEED_DEG_BY_DIFF: Dictionary = {
	Difficulty.EASY: 120.0,
	Difficulty.NORMAL: 170.0,
	Difficulty.HARD: 235.0,
}

const INITIAL_EXTRA_SPREAD_BY_DIFF: Dictionary = {
	Difficulty.EASY: 7.5,
	Difficulty.NORMAL: 5.2,
	Difficulty.HARD: 3.0,
}

const MIN_EXTRA_SPREAD_BY_DIFF: Dictionary = {
	Difficulty.EASY: 4.2,
	Difficulty.NORMAL: 2.6,
	Difficulty.HARD: 1.3,
}

const BURST_DURATION_BY_DIFF: Dictionary = {
	Difficulty.EASY: Vector2(0.42, 0.68),
	Difficulty.NORMAL: Vector2(0.58, 0.90),
	Difficulty.HARD: Vector2(0.80, 1.15),
}

const BURST_PAUSE_BY_DIFF: Dictionary = {
	Difficulty.EASY: Vector2(0.85, 1.30),
	Difficulty.NORMAL: Vector2(0.55, 0.90),
	Difficulty.HARD: Vector2(0.30, 0.52),
}

## Desplazamientos relativos (lateral, retroceso) preasignados para búsqueda de cobertura ligera.
const COVER_PROBE_OFFSETS: Array[Vector2] = [
	Vector2(3.6, 1.2),
	Vector2(-3.6, 1.2),
	Vector2(4.4, 3.2),
	Vector2(-4.4, 3.2),
	Vector2(0.0, 4.8),
	Vector2(5.8, 2.2),
	Vector2(-5.8, 2.2),
]

static var _next_slice_slot: int = 0

@export_group("Operador y Equipo")
@export var operator_data: OperatorData
@export var team_id: int = 1
@export var difficulty: Difficulty = Difficulty.NORMAL
@export var auto_respawn: bool = true
@export var respawn_delay: float = 5.0
@export var spawn_protection_time: float = 1.5
const DEATH_CORPSE_DURATION: float = 1.35

@export_group("IA y Presupuesto CPU (Time-Slicing)")
@export_range(0.15, 0.30, 0.01) var ai_tick_interval: float = 0.20
@export var detection_range: float = 34.0
@export var camo_detection_range: float = 4.5
@export var objective_position: Vector3 = Vector3.ZERO
@export var tracer_pool_size: int = 16

@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var body_collider: CollisionShape3D = $CollisionShape3D
@onready var head_area: Area3D = $HeadArea
@onready var visual_rig: CharacterVisualRig = $CharacterVisualRig
@onready var hp_bar_fill: MeshInstance3D = $HpBarPivot/HpBarFill
@onready var hp_bar_pivot: Node3D = $HpBarPivot

var health_component: HealthComponent = null
var status_effects: StatusEffectComponent = null
var weapon_component: WeaponComponent = null
var ability_component: AbilityComponent = null

var is_pooled_inactive: bool = false
var is_boss: bool = false
var ai_paused: bool = false

var _fsm: BotRoleFSM = BotRoleFSM.new()
var _gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
var _spawn_position: Vector3 = Vector3.ZERO
var _respawn_timer: float = 0.0
var _death_corpse_timer: float = 0.0
var _spawn_protect_timer: float = 1.5

# Estado de IA escalonada + ritmo de ráfagas humano
var _ai_timer: float = 0.0
var _current_target: Node3D = null
var _has_los_to_target: bool = false
var _reaction_timer: float = 0.0
var _tracking_time: float = 0.0
var _burst_timer: float = 0.6
var _burst_pause_timer: float = 0.0
var _decision: Dictionary = {}
var _last_seen_target: Node3D = null
var _lost_los_timer: float = 0.0
var _recent_damage_timer: float = 0.0
var _callout_cooldown: float = 0.0

# Evasión táctica y búsqueda de cobertura ligera ante fuego continuo (0 asignaciones en combate)
var _damage_window_timer: float = 0.0
var _damage_burst_accum: float = 0.0
var _damage_hit_streak: int = 0
var _evade_timer: float = 0.0
var _evade_cooldown: float = 0.0
var _evade_strafe_sign: float = 1.0
var _evade_has_cover: bool = false
var _evade_cover_pos: Vector3 = Vector3.ZERO
var _last_attacker_pos: Vector3 = Vector3.ZERO
var _has_last_attacker_pos: bool = false
var _cover_probe_pending: bool = false

var _aim_yaw: float = 0.0
var _aim_pitch: float = 0.0
var _los_query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
var _los_exclude: Array[RID] = []
var _cover_query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
var _cover_exclude: Array[RID] = []

var _hp_bar_mat: StandardMaterial3D = null

# Sincronización de red para clientes (solo cuando NetworkManager.is_networked() == true)
var _net_sync_timer: float = 0.0
var _net_target_pos: Vector3 = Vector3.ZERO
var _net_target_yaw: float = 0.0


func _ready() -> void:
	add_to_group("combatants")
	add_to_group("bots")
	_spawn_position = global_position
	_aim_yaw = rotation.y

	var slot: int = _next_slice_slot
	_next_slice_slot = (_next_slice_slot + 1) % 8
	_ai_timer = float(slot) * (ai_tick_interval / 8.0)

	_init_components()
	_init_visuals()
	_apply_operator_data()
	_reset_burst_window()
	_reset_evade_state()
	_fsm.reset()

	if nav_agent:
		nav_agent.path_desired_distance = 0.8
		nav_agent.target_desired_distance = 1.1


func _init_components() -> void:
	health_component = HealthComponent.new()
	health_component.name = "HealthComponent"
	add_child(health_component)
	health_component.health_changed.connect(_on_health_changed)
	health_component.damaged.connect(_on_damaged)
	health_component.died.connect(_on_died)

	status_effects = StatusEffectComponent.new()
	status_effects.name = "StatusEffectComponent"
	add_child(status_effects)
	status_effects.camouflage_changed.connect(_on_camouflage_changed)
	status_effects.revealed_changed.connect(_on_revealed_changed)

	weapon_component = WeaponComponent.new()
	weapon_component.name = "WeaponComponent"
	weapon_component.enable_tracer_pool = true
	weapon_component.tracer_pool_size = tracer_pool_size
	add_child(weapon_component)
	weapon_component.hit_confirmed.connect(_on_weapon_hit_confirmed)
	weapon_component.melee_performed.connect(_on_melee_performed)

	ability_component = AbilityComponent.new()
	ability_component.name = "AbilityComponent"
	add_child(ability_component)


func _init_visuals() -> void:
	if hp_bar_fill:
		_hp_bar_mat = StandardMaterial3D.new()
		_hp_bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_hp_bar_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_hp_bar_mat.billboard_keep_scale = true
		hp_bar_fill.material_override = _hp_bar_mat


func _apply_operator_data() -> void:
	if _hp_bar_mat:
		_hp_bar_mat.albedo_color = Color(0.22, 0.85, 1.0, 0.95) if team_id == 0 else Color(1.0, 0.36, 0.22, 0.95)

	if operator_data:
		health_component.configure_from_operator(operator_data)
	else:
		health_component.reset_vitals()

	if visual_rig:
		visual_rig.setup_for_operator(operator_data, team_id)
		visual_rig.set_third_person_visible(true)

	weapon_component.setup(self, operator_data, team_id, status_effects)
	ability_component.setup(self, operator_data, team_id, status_effects, false)
	_update_hp_bar_visual()


## Activa y reconfigura este bot desde el pool para una partida 4v4 u oleada de Horda.
func activate_for_match(
	p_op: OperatorData,
	p_team_id: int,
	p_difficulty: Difficulty,
	p_spawn_pos: Vector3,
	p_objective_pos: Vector3,
	p_auto_respawn: bool = true,
	p_visual_scale: float = 1.0,
	p_is_boss: bool = false
) -> void:
	is_pooled_inactive = false
	is_boss = p_is_boss
	operator_data = p_op
	team_id = p_team_id
	difficulty = p_difficulty
	auto_respawn = p_auto_respawn
	_spawn_position = p_spawn_pos
	objective_position = p_objective_pos
	global_position = p_spawn_pos
	velocity = Vector3.ZERO
	_current_target = null
	_has_los_to_target = false
	_last_seen_target = null
	_lost_los_timer = 0.0
	_recent_damage_timer = 0.0
	_callout_cooldown = 0.0
	_tracking_time = 0.0
	_spawn_protect_timer = spawn_protection_time
	_reset_evade_state()

	var clamped_scale: float = clampf(p_visual_scale, 0.85, 1.5)
	_death_corpse_timer = 0.0
	if visual_rig:
		visual_rig.scale = Vector3.ONE * clamped_scale
		visual_rig.reset_death_pose()
		visual_rig.visible = true
	if hp_bar_pivot:
		hp_bar_pivot.position.y = 2.04 * clamped_scale
		hp_bar_pivot.visible = true

	status_effects.clear_all()
	ability_component.deactivate_deployables()
	_apply_operator_data()
	_reset_burst_window()
	_fsm.reset()

	visible = true
	if body_collider:
		body_collider.set_deferred("disabled", false)
	if head_area:
		head_area.set_deferred("monitoring", true)
		head_area.set_deferred("monitorable", true)
	set_physics_process(true)


## Devuelve el bot al pool sin usar queue_free().
func deactivate_to_pool() -> void:
	is_pooled_inactive = true
	is_boss = false
	_current_target = null
	_last_seen_target = null
	_lost_los_timer = 0.0
	_recent_damage_timer = 0.0
	_callout_cooldown = 0.0
	_reset_evade_state()
	velocity = Vector3.ZERO
	if status_effects:
		status_effects.clear_all()
	if ability_component:
		ability_component.deactivate_deployables()
	visible = false
	if visual_rig:
		visual_rig.visible = false
	if hp_bar_pivot:
		hp_bar_pivot.visible = false
	if body_collider:
		body_collider.set_deferred("disabled", true)
	if head_area:
		head_area.set_deferred("monitoring", false)
		head_area.set_deferred("monitorable", false)
	set_physics_process(false)


func set_ai_paused(paused: bool) -> void:
	ai_paused = paused
	if paused:
		velocity = Vector3.ZERO
		if weapon_component:
			weapon_component.release_trigger()


func _physics_process(delta: float) -> void:
	if is_pooled_inactive:
		return
	if not NetworkManager.is_server_authority():
		if NetworkManager.is_networked():
			var prev_pos: Vector3 = global_position
			global_position = global_position.lerp(_net_target_pos, clampf(14.0 * delta, 0.0, 1.0))
			rotation.y = lerp_angle(rotation.y, _net_target_yaw, clampf(14.0 * delta, 0.0, 1.0))
			var est_spd: float = Vector2(global_position.x - prev_pos.x, global_position.z - prev_pos.z).length() / maxf(delta, 0.001)
			if visual_rig:
				visual_rig.update_locomotion(delta, est_spd, true, est_spd > 6.5, false, not visible)
		return

	if ai_paused:
		if not is_on_floor():
			velocity.y -= _gravity * delta
			move_and_slide()
		if visual_rig:
			visual_rig.update_locomotion(delta, 0.0, true, false, false, false)
		return

	if _spawn_protect_timer > 0.0:
		_spawn_protect_timer = maxf(_spawn_protect_timer - delta, 0.0)

	if not is_alive():
		if _death_corpse_timer > 0.0:
			_death_corpse_timer -= delta
			if visual_rig:
				visual_rig.update_locomotion(delta, 0.0, true, false, false, true)
			if _death_corpse_timer <= 0.0:
				if visual_rig:
					visual_rig.visible = false
				if NetworkManager.is_lan_enet():
					rpc_sync_bot_pose.rpc(global_position, rotation.y, 0.0, health_component.max_health, false, team_id)
				if not auto_respawn:
					deactivate_to_pool()
					return
		if auto_respawn:
			_respawn_timer -= delta
			if _respawn_timer <= 0.0:
				_respawn()
		return

	weapon_component.tick(delta)

	if global_position.distance_squared_to(objective_position) <= 16.0:
		ability_component.reward_objective_tick(delta)

	_ai_timer -= delta
	if _ai_timer <= 0.0:
		_ai_timer = ai_tick_interval
		_run_ai_slice(ai_tick_interval)

	_process_navigation_movement(delta)
	_process_aim_and_combat(delta)

	if NetworkManager.is_lan_enet():
		_net_sync_timer += delta
		if _net_sync_timer >= 0.066:
			_net_sync_timer = 0.0
			rpc_sync_bot_pose.rpc(global_position, rotation.y, health_component.current_health, health_component.max_health, visible, team_id)


func apply_remote_relay_state(
	pos: Vector3,
	yaw: float,
	cur_hp: float,
	max_hp: float,
	is_vis: bool,
	p_team_id: int,
	op_id: String = ""
) -> void:
	if not op_id.is_empty() and (operator_data == null or str(operator_data.id) != op_id):
		var new_op: OperatorData = null
		if op_id == "boss_titan":
			new_op = load("res://data/operators/boss_titan.tres") as OperatorData
		else:
			new_op = SaveManager.OPERATOR_RESOURCES.get(op_id, null) as OperatorData
		if new_op != null:
			operator_data = new_op
			is_boss = (op_id == "boss_titan")
			if visual_rig:
				visual_rig.scale = Vector3.ONE * (1.35 if is_boss else 1.0)
				visual_rig.setup_for_operator(operator_data, p_team_id)
			if hp_bar_pivot:
				hp_bar_pivot.position.y = 2.04 * (1.35 if is_boss else 1.0)
	if is_vis and not visible and visual_rig:
		visual_rig.reset_death_pose()
	rpc_sync_bot_pose(pos, yaw, cur_hp, max_hp, is_vis, p_team_id)


@rpc("authority", "call_remote", "unreliable_ordered")
func rpc_sync_bot_pose(pos: Vector3, yaw: float, cur_hp: float, max_hp: float, is_vis: bool, p_team_id: int) -> void:
	_net_target_pos = pos
	_net_target_yaw = yaw
	_spawn_protect_timer = 0.0
	team_id = p_team_id
	if visible != is_vis:
		visible = is_vis
		if visual_rig:
			visual_rig.visible = is_vis
		if hp_bar_pivot:
			hp_bar_pivot.visible = is_vis
		if body_collider:
			body_collider.set_deferred("disabled", not is_vis)
		if head_area:
			head_area.set_deferred("monitoring", is_vis)
			head_area.set_deferred("monitorable", is_vis)
	if _hp_bar_mat:
		_hp_bar_mat.albedo_color = Color(0.22, 0.85, 1.0, 0.95) if team_id == 0 else Color(1.0, 0.36, 0.22, 0.95)
	if health_component:
		health_component.current_health = cur_hp
		health_component.max_health = max_hp
		health_component.is_dead = (cur_hp <= 0.0 or not is_vis)
		_update_hp_bar_visual()


@rpc("any_peer", "call_local", "reliable")
func rpc_request_bot_damage(amount: float, is_headshot: bool) -> void:
	if not NetworkManager.is_server_authority():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var atk_node: Node = get_parent().get_node_or_null("Player_%d" % sender_id) if (sender_id > 0 and get_parent()) else null
	apply_damage(amount, atk_node, is_headshot)


func _run_ai_slice(dt_slice: float) -> void:
	_recent_damage_timer = maxf(_recent_damage_timer - dt_slice, 0.0)
	_callout_cooldown = maxf(_callout_cooldown - dt_slice, 0.0)
	_evade_cooldown = maxf(_evade_cooldown - dt_slice, 0.0)
	if _damage_window_timer > 0.0:
		_damage_window_timer = maxf(_damage_window_timer - dt_slice, 0.0)
		if _damage_window_timer <= 0.0:
			_damage_burst_accum = 0.0
			_damage_hit_streak = 0
	if _evade_timer > 0.0:
		_evade_timer = maxf(_evade_timer - dt_slice, 0.0)
		if _evade_timer <= 0.0:
			_evade_has_cover = false
			_cover_probe_pending = false
	if _lost_los_timer > 0.0:
		_lost_los_timer = maxf(_lost_los_timer - dt_slice, 0.0)

	var had_target_los: bool = is_instance_valid(_current_target) and _has_los_to_target
	var prev_target: Node3D = _current_target
	_acquire_best_target()

	if _current_target != prev_target:
		_reaction_timer = float(REACTION_TIME_BY_DIFF.get(difficulty, 0.30))
		_tracking_time = 0.0
		_reset_burst_window()

	if is_instance_valid(_current_target) and _has_los_to_target:
		_last_seen_target = _current_target
		_lost_los_timer = 0.0
	elif had_target_los:
		_lost_los_timer = 3.0
	elif is_instance_valid(_last_seen_target) and _lost_los_timer > 0.0:
		var last_alive: bool = not _last_seen_target.has_method("is_alive") or bool(_last_seen_target.call("is_alive"))
		if not last_alive:
			_last_seen_target = null
			_lost_los_timer = 0.0

	var role: OperatorData.Role = operator_data.role if operator_data else OperatorData.Role.ATTACKER
	var target_pos: Vector3 = _current_target.global_position if is_instance_valid(_current_target) else objective_position
	var threat_pos: Vector3 = target_pos if is_instance_valid(_current_target) else (_last_attacker_pos if _has_last_attacker_pos else objective_position)
	if _evade_timer > 0.0 and _cover_probe_pending:
		_cover_probe_pending = false
		_find_light_cover_position(threat_pos)

	var hp_ratio: float = health_component.current_health / maxf(health_component.max_health, 1.0)
	var lost_los_now: bool = (_lost_los_timer > 0.0) or (is_instance_valid(_current_target) and not _has_los_to_target)

	_decision = _fsm.evaluate(
		role,
		global_position,
		objective_position,
		_spawn_position,
		target_pos,
		is_instance_valid(_current_target),
		_has_los_to_target,
		hp_ratio,
		ability_component.is_ready(),
		status_effects.is_camouflaged(),
		dt_slice,
		ability_component.has_active_deployable(),
		lost_los_now,
		_recent_damage_timer > 0.0,
		_evade_timer > 0.0,
		_evade_has_cover,
		_evade_cover_pos,
		_evade_strafe_sign,
		threat_pos
	)

	if nav_agent and _decision.has("move_target"):
		var raw_target: Vector3 = _decision["move_target"]
		var nav_map: RID = nav_agent.get_navigation_map()
		if nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0:
			raw_target = NavigationServer3D.map_get_closest_point(nav_map, raw_target)
		if _evade_timer > 0.0 and not _evade_has_cover and _decision.get("state") == BotRoleFSM.State.EVADE_COVER:
			var flat_step_sq: float = Vector2(raw_target.x - global_position.x, raw_target.z - global_position.z).length_squared()
			if flat_step_sq < 1.96:
				_evade_strafe_sign = -_evade_strafe_sign
		nav_agent.target_position = raw_target

	var wants_ab: bool = bool(_decision.get("wants_ability", false))
	var ability_activated: bool = false
	if wants_ab:
		var aim_dir: Vector3 = _decision.get("ability_aim_dir", Vector3.ZERO)
		if aim_dir.length_squared() < 0.001:
			aim_dir = -global_transform.basis.z
		ability_activated = ability_component.try_activate(aim_dir)

	var callout_id: StringName = _decision.get("callout_id", &"")
	if callout_id != &"" and _callout_cooldown <= 0.0:
		if not wants_ab or ability_activated:
			_emit_tactical_callout(callout_id, CALLOUT_COOLDOWN_SEC if ability_activated else CALLOUT_COOLDOWN_SEC * 1.5)


func _emit_tactical_callout(callout_id: StringName, cooldown_sec: float) -> void:
	if not TACTICAL_CALLOUTS.has(callout_id):
		return
	_callout_cooldown = cooldown_sec
	var op_name: String = operator_data.display_name if operator_data else "Unidad"
	var msg: String = "%s: %s" % [op_name, str(TACTICAL_CALLOUTS[callout_id])]
	tactical_callout.emit(self, callout_id, msg)


func _acquire_best_target() -> void:
	var best_node: Node3D = null
	var best_score: float = INF
	var best_los: bool = false
	var my_eye: Vector3 = get_eye_position()
	var max_range_sq: float = detection_range * detection_range
	var camo_range_sq: float = camo_detection_range * camo_detection_range

	for node in get_tree().get_nodes_in_group("combatants"):
		if node == self or not (node is Node3D):
			continue
		if node is BotController and (node as BotController).is_pooled_inactive:
			continue
		var target_team: int = int(node.get("team_id")) if "team_id" in node else -1
		if target_team == team_id:
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue

		var target_3d: Node3D = node as Node3D
		var dist_sq: float = global_position.distance_squared_to(target_3d.global_position)
		if dist_sq > max_range_sq:
			continue

		var target_camo: bool = node.has_method("is_camouflaged") and bool(node.call("is_camouflaged"))
		var target_revealed: bool = node.has_method("is_revealed") and bool(node.call("is_revealed"))
		if target_camo and not target_revealed and dist_sq > camo_range_sq:
			continue

		var target_center: Vector3 = target_3d.call("get_body_center") if target_3d.has_method("get_body_center") else (target_3d.global_position + Vector3(0.0, 1.0, 0.0))
		var los: bool = _check_line_of_sight(my_eye, target_center)

		if not los and not target_revealed and dist_sq > 144.0:
			continue

		var score: float = dist_sq * (0.55 if los else 1.35)
		if score < best_score:
			best_score = score
			best_node = target_3d
			best_los = los

	_current_target = best_node
	_has_los_to_target = best_los


func _check_line_of_sight(from_pos: Vector3, to_pos: Vector3) -> bool:
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	_los_exclude.clear()
	_los_exclude.append(get_rid())
	_los_query.from = from_pos
	_los_query.to = to_pos
	_los_query.collision_mask = 1
	_los_query.exclude = _los_exclude
	_los_query.collide_with_areas = false
	_los_query.collide_with_bodies = true
	var hit: Dictionary = space_state.intersect_ray(_los_query)
	return hit.is_empty()


func _process_navigation_movement(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	var move_dir: Vector3 = Vector3.ZERO
	if nav_agent and NavigationServer3D.map_get_iteration_id(nav_agent.get_navigation_map()) > 0 and not nav_agent.is_navigation_finished():
		var next_pos: Vector3 = nav_agent.get_next_path_position()
		var to_next: Vector3 = next_pos - global_position
		to_next.y = 0.0
		if to_next.length_squared() > 0.04:
			move_dir = to_next.normalized()

	var walk_spd: float = operator_data.walk_speed if operator_data else 5.5
	var sprint_spd: float = operator_data.sprint_speed if operator_data else 8.4
	# Ritmo táctico justo: nunca corre a sprint máximo mientras dispara y mantiene inercia legible.
	var in_gunfight: bool = is_instance_valid(_current_target) and _has_los_to_target and _reaction_timer <= 0.0
	var wants_sprint: bool = bool(_decision.get("wants_sprint", false)) and not weapon_component.is_reloading and not in_gunfight
	var wants_evade_pace: bool = bool(_decision.get("wants_evade_pace", false))
	var gunfight_scale: float = 0.88 if wants_evade_pace else 0.72
	var normal_scale: float = 1.0 if wants_evade_pace else 0.92
	var base_speed: float = sprint_spd if wants_sprint else (walk_spd * (gunfight_scale if in_gunfight else normal_scale))
	var target_speed: float = base_speed * status_effects.get_speed_multiplier()

	var desired_vel: Vector3 = move_dir * target_speed
	var accel_rate: float = 7.5 if wants_evade_pace else 5.5
	velocity.x = lerpf(velocity.x, desired_vel.x, clampf(accel_rate * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, desired_vel.z, clampf(accel_rate * delta, 0.0, 1.0))
	move_and_slide()
	if visual_rig:
		var h_spd: float = Vector2(velocity.x, velocity.z).length()
		visual_rig.update_locomotion(delta, h_spd, is_on_floor(), wants_sprint, false, false)


func _process_aim_and_combat(delta: float) -> void:
	var turn_rad_sec: float = deg_to_rad(float(TURN_SPEED_DEG_BY_DIFF.get(difficulty, 170.0)))
	var desired_dir: Vector3 = Vector3.ZERO

	if is_instance_valid(_current_target) and _has_los_to_target:
		var target_center: Vector3 = _current_target.call("get_body_center") if _current_target.has_method("get_body_center") else (_current_target.global_position + Vector3(0.0, 1.0, 0.0))
		desired_dir = target_center - get_eye_position()
	elif Vector2(velocity.x, velocity.z).length_squared() > 0.2:
		desired_dir = Vector3(velocity.x, 0.0, velocity.z)

	if desired_dir.length_squared() > 0.001:
		var flat_dir: Vector3 = Vector3(desired_dir.x, 0.0, desired_dir.z).normalized()
		var target_yaw: float = atan2(-flat_dir.x, -flat_dir.z)
		_aim_yaw = _rotate_toward_angle(_aim_yaw, target_yaw, turn_rad_sec * delta)
		rotation.y = _aim_yaw

		var horiz_len: float = maxf(Vector2(desired_dir.x, desired_dir.z).length(), 0.001)
		var target_pitch: float = clampf(atan2(desired_dir.y, horiz_len), deg_to_rad(-55.0), deg_to_rad(55.0))
		_aim_pitch = move_toward(_aim_pitch, target_pitch, turn_rad_sec * delta)

	if not is_instance_valid(_current_target) or not _has_los_to_target:
		_tracking_time = maxf(_tracking_time - delta * 1.5, 0.0)
		weapon_component.release_trigger()
		return

	if _reaction_timer > 0.0:
		_reaction_timer = maxf(_reaction_timer - delta, 0.0)
		return

	_tracking_time = minf(_tracking_time + delta, 2.4)

	var aim_basis: Basis = Basis.from_euler(Vector3(_aim_pitch, _aim_yaw, 0.0))
	var aim_forward: Vector3 = -aim_basis.z
	var to_enemy_norm: Vector3 = ((_current_target.call("get_body_center") if _current_target.has_method("get_body_center") else _current_target.global_position) - get_eye_position()).normalized()

	if aim_forward.dot(to_enemy_norm) < 0.90:
		return

	if bool(_decision.get("wants_melee", false)):
		weapon_component.try_melee(get_eye_position(), aim_forward)
		return

	# Disciplina de ráfagas humana: dispara una ráfaga controlada y hace una breve pausa de re-apuntado.
	if _burst_pause_timer > 0.0:
		_burst_pause_timer = maxf(_burst_pause_timer - delta, 0.0)
		weapon_component.release_trigger()
		return

	_burst_timer -= delta
	if _burst_timer <= 0.0:
		var pause_range: Vector2 = BURST_PAUSE_BY_DIFF.get(difficulty, Vector2(0.55, 0.90))
		_burst_pause_timer = randf_range(pause_range.x, pause_range.y)
		_reset_burst_window()
		weapon_component.release_trigger()
		return

	var init_spread: float = float(INITIAL_EXTRA_SPREAD_BY_DIFF.get(difficulty, 5.2))
	var min_spread: float = float(MIN_EXTRA_SPREAD_BY_DIFF.get(difficulty, 2.6))
	var settle_t: float = clampf(_tracking_time / 2.2, 0.0, 1.0)
	var progressive_extra: float = lerpf(init_spread, min_spread, settle_t)
	var total_spread: float = weapon_component.get_spread_deg(false, not is_on_floor(), progressive_extra)

	var origin: Vector3 = get_eye_position()
	var tracer_start: Vector3 = visual_rig.get_muzzle_position() if visual_rig else (origin + aim_basis.x * 0.24 - aim_basis.y * 0.16)
	if weapon_component.try_fire(origin, aim_basis, tracer_start, total_spread):
		if visual_rig:
			visual_rig.trigger_fire_anim()
		var wid: StringName = weapon_component.weapon_data.id if weapon_component.weapon_data else &"ar_pulse_mk1"
		AudioManager.play_weapon_fire_3d(wid, tracer_start)
	weapon_component.release_trigger()


func _reset_burst_window() -> void:
	var burst_range: Vector2 = BURST_DURATION_BY_DIFF.get(difficulty, Vector2(0.58, 0.90))
	_burst_timer = randf_range(burst_range.x, burst_range.y)


func _reset_evade_state() -> void:
	_damage_window_timer = 0.0
	_damage_burst_accum = 0.0
	_damage_hit_streak = 0
	_evade_timer = 0.0
	_evade_cooldown = 0.0
	_evade_strafe_sign = 1.0 if randf() >= 0.5 else -1.0
	_evade_has_cover = false
	_evade_cover_pos = Vector3.ZERO
	_has_last_attacker_pos = false
	_cover_probe_pending = false


## Busca un punto de cobertura ligera cercano usando consultas preasignadas (0 asignaciones).
func _find_light_cover_position(threat_pos: Vector3) -> void:
	_evade_has_cover = false
	var away_dir: Vector3 = global_position - threat_pos
	away_dir.y = 0.0
	if away_dir.length_squared() < 0.001:
		away_dir = global_transform.basis.z
		away_dir.y = 0.0
	if away_dir.length_squared() < 0.001:
		away_dir = Vector3(0.0, 0.0, 1.0)
	else:
		away_dir = away_dir.normalized()

	var right_dir: Vector3 = Vector3(-away_dir.z, 0.0, away_dir.x)
	var nav_map: RID = nav_agent.get_navigation_map() if nav_agent else RID()
	var has_nav_map: bool = nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var bot_chest: Vector3 = global_position + Vector3(0.0, 1.05, 0.0)
	var threat_eye: Vector3 = threat_pos + Vector3(0.0, 1.15, 0.0)

	_cover_exclude.clear()
	_cover_exclude.append(get_rid())
	_cover_query.collision_mask = 1
	_cover_query.exclude = _cover_exclude
	_cover_query.collide_with_areas = false
	_cover_query.collide_with_bodies = true

	var best_score: float = -INF
	var best_pos: Vector3 = Vector3.ZERO
	var found: bool = false

	for i in range(COVER_PROBE_OFFSETS.size()):
		var probe: Vector2 = COVER_PROBE_OFFSETS[i]
		var lateral: float = probe.x * _evade_strafe_sign
		var raw_cand: Vector3 = global_position + right_dir * lateral + away_dir * probe.y
		var cand: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, raw_cand) if has_nav_map else raw_cand
		var flat_dist_sq: float = Vector2(cand.x - global_position.x, cand.z - global_position.z).length_squared()
		if flat_dist_sq < 2.25 or flat_dist_sq > 64.0:
			continue
		if absf(cand.y - global_position.y) > 1.2:
			continue

		var cand_chest: Vector3 = cand + Vector3(0.0, 1.05, 0.0)
		_cover_query.from = bot_chest
		_cover_query.to = cand_chest
		if not space_state.intersect_ray(_cover_query).is_empty():
			continue

		_cover_query.from = cand_chest
		_cover_query.to = threat_eye
		var hit_cover: Dictionary = space_state.intersect_ray(_cover_query)
		if hit_cover.is_empty():
			continue

		var hit_pos: Vector3 = hit_cover.get("position", cand_chest)
		var cover_dist_sq: float = cand_chest.distance_squared_to(hit_pos)
		if cover_dist_sq > 30.25:
			continue

		var score: float = 20.0 - sqrt(flat_dist_sq) * 1.35 - minf(cover_dist_sq, 16.0) * 0.55
		if score > best_score:
			best_score = score
			best_pos = cand
			found = true

	if found:
		_evade_has_cover = true
		_evade_cover_pos = best_pos


func _rotate_toward_angle(from_ang: float, to_ang: float, max_step: float) -> float:
	var diff: float = wrapf(to_ang - from_ang, -PI, PI)
	return from_ang + clampf(diff, -max_step, max_step)


# ===========================================================================
# INTERFAZ COMÚN DE COMBATIENTE
# ===========================================================================
func apply_damage(amount: float, attacker: Node = null, is_headshot: bool = false) -> bool:
	if is_pooled_inactive or not visible:
		return false
	if NetworkManager.is_online_relay() and not NetworkManager.is_server_authority():
		if health_component and health_component.current_health <= 0.0:
			return false
		NetworkManager.send_relay_message("b_dmg", {
			"bn": name,
			"dmg": amount,
			"hs": is_headshot,
			"aid": NetworkManager.get_local_peer_id(),
		})
		if visual_rig:
			visual_rig.trigger_hit_flash(is_headshot)
		return false
	if NetworkManager.is_lan_enet() and not NetworkManager.is_server_authority():
		if health_component and health_component.current_health <= 0.0:
			return false
		rpc_request_bot_damage.rpc_id(1, amount, is_headshot)
		if visual_rig:
			visual_rig.trigger_hit_flash(is_headshot)
		return false
	if not is_alive() or _spawn_protect_timer > 0.0:
		return false
	if visual_rig:
		visual_rig.trigger_hit_flash(is_headshot)
	return health_component.apply_damage(amount, attacker, is_headshot)


func apply_pulse_reveal(duration: float) -> void:
	status_effects.apply_reveal(duration)


func apply_shock_effect(slow_factor: float, silence_duration: float, shock_damage: float, attacker: Node = null) -> void:
	status_effects.apply_slow(slow_factor, silence_duration)
	status_effects.apply_silence(silence_duration)
	if shock_damage > 0.0:
		apply_damage(shock_damage, attacker, false)


func get_eye_position() -> Vector3:
	return global_position + Vector3(0.0, 1.5, 0.0)


func get_body_center() -> Vector3:
	return global_position + Vector3(0.0, 0.95, 0.0)


func is_alive() -> bool:
	return not is_pooled_inactive and health_component != null and not health_component.is_dead


func is_camouflaged() -> bool:
	return status_effects != null and status_effects.is_camouflaged()


func is_revealed() -> bool:
	return status_effects != null and status_effects.is_revealed()


func _on_weapon_hit_confirmed(target: Node, dmg: float, _headshot: bool, _pos: Vector3, was_killed: bool) -> void:
	if target == null or not target.is_in_group("barrier_dome"):
		ability_component.reward_hit_energy(dmg)
		if was_killed:
			ability_component.reward_kill_energy()


func _on_melee_performed(did_hit: bool, _damage: float, stealth_empowered: bool, hit_surface: bool) -> void:
	if visual_rig:
		visual_rig.trigger_fire_anim()
	if did_hit:
		var sfx_id: StringName = &"melee_hit_empowered" if stealth_empowered else &"melee_hit"
		AudioManager.play_sfx_3d(sfx_id, get_eye_position(), -2.5, 22.0, 0.06)
	elif hit_surface:
		AudioManager.play_sfx_3d(&"melee_hit", get_eye_position(), -8.5, 16.0, 0.10)
	else:
		AudioManager.play_sfx_3d(&"melee_swing", get_eye_position(), -7.0, 14.0, 0.06)


func _on_health_changed(_cur_hp: float, _max_hp: float) -> void:
	_update_hp_bar_visual()


func _on_damaged(amount: float, attacker: Node, _is_headshot: bool) -> void:
	_recent_damage_timer = 3.5
	if attacker is Node3D and attacker != self:
		var atk_3d: Node3D = attacker as Node3D
		_last_attacker_pos = atk_3d.global_position
		_has_last_attacker_pos = true
		if not is_instance_valid(_current_target):
			var atk_team: int = int(attacker.get("team_id")) if "team_id" in attacker else -1
			if atk_team != team_id:
				_current_target = atk_3d
				_reaction_timer = float(REACTION_TIME_BY_DIFF.get(difficulty, 0.30))

	if _damage_window_timer <= 0.0:
		_damage_burst_accum = 0.0
		_damage_hit_streak = 0
	_damage_window_timer = 1.15
	_damage_burst_accum += amount
	_damage_hit_streak += 1

	var max_hp: float = maxf(health_component.max_health, 1.0) if health_component else 220.0
	var continuous_fire: bool = (_damage_hit_streak >= 2) or (_damage_burst_accum >= max_hp * 0.16)
	if continuous_fire and _evade_cooldown <= 0.0:
		_evade_timer = randf_range(0.95, 1.35)
		_evade_cooldown = randf_range(1.85, 2.45)
		if randf() < 0.72:
			_evade_strafe_sign = -_evade_strafe_sign
		_cover_probe_pending = true
		_evade_has_cover = false


func _on_died(killer: Node) -> void:
	_respawn_timer = respawn_delay
	_death_corpse_timer = DEATH_CORPSE_DURATION
	velocity = Vector3.ZERO
	_current_target = null
	_reset_evade_state()
	status_effects.clear_all()
	# Mantenemos visual_rig visible durante DEATH_CORPSE_DURATION para reproducir la caída al piso.
	if visual_rig:
		visual_rig.visible = true
		visual_rig.update_locomotion(0.016, 0.0, true, false, false, true)
	if hp_bar_pivot:
		hp_bar_pivot.visible = false
	if body_collider:
		body_collider.set_deferred("disabled", true)
	if head_area:
		head_area.set_deferred("monitoring", false)
		head_area.set_deferred("monitorable", false)
	bot_died.emit(self, killer)


func _respawn() -> void:
	global_position = _spawn_position
	velocity = Vector3.ZERO
	_last_seen_target = null
	_lost_los_timer = 0.0
	_recent_damage_timer = 0.0
	_callout_cooldown = 0.0
	_death_corpse_timer = 0.0
	_spawn_protect_timer = spawn_protection_time
	_reset_evade_state()
	health_component.reset_vitals()
	weapon_component.refill_magazine()
	status_effects.clear_all()
	_reset_burst_window()
	_fsm.reset()
	if visual_rig:
		visual_rig.reset_death_pose()
		visual_rig.visible = true
	if hp_bar_pivot:
		hp_bar_pivot.visible = true
	if body_collider:
		body_collider.set_deferred("disabled", false)
	if head_area:
		head_area.set_deferred("monitoring", true)
		head_area.set_deferred("monitorable", true)
	_update_hp_bar_visual()
	bot_respawned.emit(self)


func _on_camouflage_changed(active: bool) -> void:
	if visual_rig:
		visual_rig.set_camo_active(active)
	if hp_bar_pivot:
		hp_bar_pivot.visible = not active or status_effects.is_revealed()


func _on_revealed_changed(active: bool) -> void:
	if visual_rig:
		visual_rig.set_revealed_active(active)
	if hp_bar_pivot:
		hp_bar_pivot.visible = active or not status_effects.is_camouflaged()


func _update_hp_bar_visual() -> void:
	if hp_bar_fill == null or health_component == null:
		return
	var ratio: float = clampf(health_component.current_health / maxf(health_component.max_health, 1.0), 0.01, 1.0)
	hp_bar_fill.scale.x = ratio
