class_name AbilityComponent
extends Node
## Componente reutilizable de Energía de Núcleo y Habilidades de Operador (Cuerpo desacoplado).
## Implementa las 4 habilidades reales del MVP usando Object Pooling (0 new()/queue_free() en combate):
##   1. Vektor  -> Visor de Pulso (revela enemigos a través de muros durante 6 s)
##   2. Bastion -> Domo de Barrera (escudo físico poolado en Layer 6, 500 HP, 8 s)
##   3. Wraith  -> Camuflaje Óptico (invisibilidad + velocidad + melee potenciado con tope 135 dmg)
##   4. Volt    -> Mina de Choque (trampa poolada desplegable que ralentiza y silencia 3 s)

signal core_energy_changed(current_energy: float, max_energy: float)
signal ability_activated(ability: AbilityData)
signal ability_active_time_changed(ability: AbilityData, time_left: float)
signal ability_blocked_by_silence()

const BARRIER_DOME_SCENE: PackedScene = preload("res://scenes/abilities/barrier_dome.tscn")
const SHOCK_MINE_SCENE: PackedScene = preload("res://scenes/abilities/shock_mine.tscn")

@export var max_core_energy: float = 100.0
@export var core_energy_per_hit: float = 2.5
@export var core_energy_per_kill: float = 18.0
@export var core_energy_per_assist: float = 10.0
@export var core_energy_per_obj_second: float = 4.0
@export var post_ability_grace_cooldown: float = 2.5

var owner_body: Node3D = null
var operator_data: OperatorData = null
var status_effects: StatusEffectComponent = null
var team_id: int = 0

var core_energy: float = 0.0
var core_gain_bonus_pct: float = 0.0
var _active_ability_timer: float = 0.0
var _post_ability_lock_timer: float = 0.0
var _active_ability_ref: AbilityData = null

# Desplegables preasignados (Object Pooling: cero instanciaciones en combate)
var _pooled_barrier: Node3D = null
var _pooled_mine: Node3D = null


func setup(
	p_owner: Node3D,
	p_operator: OperatorData,
	p_team_id: int,
	p_status: StatusEffectComponent = null,
	preserve_energy: bool = false
) -> void:
	owner_body = p_owner
	operator_data = p_operator
	team_id = p_team_id
	status_effects = p_status

	max_core_energy = _get_ability_cost()
	if not preserve_energy:
		core_energy = 0.0
	else:
		core_energy = minf(core_energy, max_core_energy)
	_active_ability_timer = 0.0
	_post_ability_lock_timer = 0.0
	_active_ability_ref = null

	_ensure_pooled_deployables()
	core_energy_changed.emit(core_energy, max_core_energy)


func _ensure_pooled_deployables() -> void:
	if operator_data == null or operator_data.core_ability == null:
		return

	match operator_data.core_ability.ability_type:
		AbilityData.AbilityType.BARRIER_DOME:
			if _pooled_barrier == null:
				_pooled_barrier = BARRIER_DOME_SCENE.instantiate() as Node3D
				_pooled_barrier.top_level = true
				add_child(_pooled_barrier)
				if _pooled_barrier.has_method("deactivate"):
					_pooled_barrier.call("deactivate")
		AbilityData.AbilityType.SHOCK_MINE:
			if _pooled_mine == null:
				_pooled_mine = SHOCK_MINE_SCENE.instantiate() as Node3D
				_pooled_mine.top_level = true
				add_child(_pooled_mine)
				if _pooled_mine.has_method("deactivate"):
					_pooled_mine.call("deactivate")


func _process(delta: float) -> void:
	if _active_ability_timer > 0.0:
		_active_ability_timer = maxf(_active_ability_timer - delta, 0.0)
		ability_active_time_changed.emit(_active_ability_ref, _active_ability_timer)
		if _active_ability_timer <= 0.0:
			_active_ability_ref = null
			_post_ability_lock_timer = post_ability_grace_cooldown
		return

	if _post_ability_lock_timer > 0.0:
		_post_ability_lock_timer = maxf(_post_ability_lock_timer - delta, 0.0)
		return

	# Recarga pasiva por tiempo (solo vivo, sin habilidad activa y con gracia anti-spam).
	if owner_body and owner_body.is_multiplayer_authority() and core_energy < max_core_energy:
		var alive_now: bool = not owner_body.has_method("is_alive") or bool(owner_body.call("is_alive"))
		if alive_now and operator_data and operator_data.core_ability:
			var passive_rate: float = operator_data.core_ability.passive_core_per_sec
			if passive_rate > 0.0:
				add_core_energy(passive_rate * delta)


func add_core_energy(amount: float) -> void:
	if amount <= 0.0:
		return
	var scaled_amount: float = amount * (1.0 + maxf(core_gain_bonus_pct, 0.0))
	var prev: float = core_energy
	core_energy = minf(core_energy + scaled_amount, max_core_energy)
	if not is_equal_approx(prev, core_energy):
		core_energy_changed.emit(core_energy, max_core_energy)


func reward_hit_energy(damage: float = 0.0) -> void:
	if damage > 0.0 and operator_data and operator_data.core_ability:
		add_core_energy(operator_data.core_ability.compute_damage_core_gain(damage))
	else:
		add_core_energy(core_energy_per_hit)


func reward_kill_energy() -> void:
	add_core_energy(core_energy_per_kill)


func reward_assist_energy() -> void:
	add_core_energy(core_energy_per_assist)


func reward_objective_tick(delta: float) -> void:
	add_core_energy(core_energy_per_obj_second * delta)


func is_ready() -> bool:
	var cost: float = _get_ability_cost()
	if core_energy < cost:
		return false
	if status_effects and status_effects.is_silenced():
		return false
	return true


func get_active_time_left() -> float:
	return _active_ability_timer


func has_active_deployable() -> bool:
	if operator_data == null or operator_data.core_ability == null:
		return false
	match operator_data.core_ability.ability_type:
		AbilityData.AbilityType.BARRIER_DOME:
			return _pooled_barrier != null and _pooled_barrier.has_method("is_active_deployable") and bool(_pooled_barrier.call("is_active_deployable"))
		AbilityData.AbilityType.SHOCK_MINE:
			return _pooled_mine != null and _pooled_mine.has_method("is_active_deployable") and bool(_pooled_mine.call("is_active_deployable"))
		_:
			return false


func try_activate(aim_forward: Vector3) -> bool:
	if owner_body == null or not owner_body.is_multiplayer_authority():
		return false
	if operator_data == null or operator_data.core_ability == null:
		return false

	if status_effects and status_effects.is_silenced():
		ability_blocked_by_silence.emit()
		return false

	var ability: AbilityData = operator_data.core_ability
	if core_energy < ability.core_energy_cost or _active_ability_timer > 0.0:
		return false

	core_energy = maxf(core_energy - ability.core_energy_cost, 0.0)
	core_energy_changed.emit(core_energy, max_core_energy)

	_execute_ability(ability, aim_forward)
	_active_ability_ref = ability
	# Para Mina de Choque (trampa persistente de 15s) bloqueamos recarga solo 4s en vez de 15s.
	_active_ability_timer = 4.0 if ability.ability_type == AbilityData.AbilityType.SHOCK_MINE else ability.duration_seconds
	ability_activated.emit(ability)
	ability_active_time_changed.emit(ability, _active_ability_timer)
	return true


func deactivate_deployables() -> void:
	if _pooled_barrier and _pooled_barrier.has_method("deactivate"):
		_pooled_barrier.call("deactivate")
	if _pooled_mine and _pooled_mine.has_method("deactivate"):
		_pooled_mine.call("deactivate")


func _execute_ability(ability: AbilityData, aim_forward: Vector3) -> void:
	match ability.ability_type:
		AbilityData.AbilityType.PULSE_VISOR:
			_activate_pulse_visor(ability)
		AbilityData.AbilityType.BARRIER_DOME:
			_activate_barrier_dome(ability)
		AbilityData.AbilityType.OPTICAL_CAMO:
			_activate_optical_camo(ability)
		AbilityData.AbilityType.SHOCK_MINE:
			_activate_shock_mine(ability, aim_forward)


func _activate_pulse_visor(ability: AbilityData) -> void:
	var origin: Vector3 = owner_body.global_position
	var max_dist_sq: float = ability.effect_radius * ability.effect_radius
	var combatants: Array[Node] = get_tree().get_nodes_in_group("combatants")
	for node in combatants:
		if node == owner_body or not (node is Node3D):
			continue
		var target_team: int = int(node.get("team_id")) if "team_id" in node else -1
		if target_team == team_id:
			continue
		var dist_sq: float = origin.distance_squared_to((node as Node3D).global_position)
		if dist_sq <= max_dist_sq:
			if node.has_method("apply_pulse_reveal"):
				node.call("apply_pulse_reveal", ability.duration_seconds)


func _activate_barrier_dome(ability: AbilityData) -> void:
	_ensure_pooled_deployables()
	if _pooled_barrier and _pooled_barrier.has_method("activate"):
		var deploy_pos: Vector3 = owner_body.global_position
		_pooled_barrier.call(
			"activate",
			deploy_pos,
			team_id,
			ability.duration_seconds,
			ability.deployable_health,
			ability.effect_radius
		)


func _activate_optical_camo(ability: AbilityData) -> void:
	if status_effects:
		status_effects.apply_camouflage(ability.duration_seconds, ability.speed_multiplier, ability)


func _activate_shock_mine(ability: AbilityData, aim_forward: Vector3) -> void:
	_ensure_pooled_deployables()
	if _pooled_mine == null or not _pooled_mine.has_method("activate"):
		return

	# Despliegue táctico ~3.5 m al frente proyectado hacia el suelo (Layer 1: World).
	var flat_fwd: Vector3 = Vector3(aim_forward.x, 0.0, aim_forward.z)
	if flat_fwd.length_squared() < 0.001:
		flat_fwd = -owner_body.global_transform.basis.z
	flat_fwd = flat_fwd.normalized()

	var probe_start: Vector3 = owner_body.global_position + Vector3(0.0, 1.2, 0.0) + flat_fwd * 3.2
	var probe_end: Vector3 = probe_start + Vector3(0.0, -5.0, 0.0)
	var space_state: PhysicsDirectSpaceState3D = owner_body.get_world_3d().direct_space_state
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(probe_start, probe_end, 1)
	var hit: Dictionary = space_state.intersect_ray(q)
	var deploy_pos: Vector3 = hit["position"] if not hit.is_empty() else owner_body.global_position + flat_fwd * 2.2

	_pooled_mine.call(
		"activate",
		deploy_pos,
		owner_body,
		team_id,
		ability.duration_seconds,
		ability.deployable_health,
		ability.effect_radius,
		ability.slow_factor,
		ability.silence_duration
	)


func _get_ability_cost() -> float:
	if operator_data and operator_data.core_ability:
		return operator_data.core_ability.core_energy_cost
	return max_core_energy
