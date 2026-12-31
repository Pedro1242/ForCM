class_name BotRoleFSM
extends RefCounted
## Máquina de Estados Finitos (FSM) táctica por rol de Operador.
## Totalmente desacoplada de la escena: recibe un contexto ligero y devuelve
## el estado táctico, punto de destino, dirección de habilidad y llamada táctica.

enum State {
	PATROL_OBJECTIVE, ## Avanzar hacia la Zona de Objetivo / patrullar carril
	ENGAGE,           ## Acercarse o mantener distancia óptima de combate
	STRAFE_DUEL,      ## Movimiento lateral táctico en enfrentamiento directo
	FLANK,            ## Desvío por carriles laterales (especialidad de Asesino / Wraith)
	EVADE_COVER,      ## Evasión táctica lateral o repliegue hacia cobertura ligera bajo fuego continuo
	RETREAT_REGEN,    ## Replegarse brevemente con poca vida para regenerar salud
}

var current_state: State = State.PATROL_OBJECTIVE
var strafe_sign: float = 1.0
var flank_lane_sign: float = 1.0
var mine_access_index: int = 0
var _strafe_flip_timer: float = 1.4

# Diccionario preasignado para evitar asignaciones de memoria durante el time-slicing.
var _result: Dictionary = {
	"state": State.PATROL_OBJECTIVE,
	"move_target": Vector3.ZERO,
	"wants_sprint": false,
	"wants_ability": false,
	"wants_melee": false,
	"ability_aim_dir": Vector3.ZERO,
	"callout_id": &"",
	"wants_evade_pace": false,
}


func reset() -> void:
	current_state = State.PATROL_OBJECTIVE
	strafe_sign = 1.0 if randf() >= 0.5 else -1.0
	flank_lane_sign = 1.0 if randf() >= 0.5 else -1.0
	mine_access_index = randi() % 3
	_strafe_flip_timer = randf_range(0.9, 1.8)


## Evalúa el siguiente estado y destino en el tick escalonado (time-slicing) de la IA.
func evaluate(
	role: OperatorData.Role,
	bot_pos: Vector3,
	objective_pos: Vector3,
	retreat_pos: Vector3,
	target_pos: Vector3,
	has_target: bool,
	has_los: bool,
	hp_ratio: float,
	ability_ready: bool,
	is_camouflaged: bool,
	dt_slice: float,
	has_active_deployable: bool = false,
	lost_los_recently: bool = false,
	recently_damaged: bool = false,
	is_evading: bool = false,
	has_evade_cover: bool = false,
	evade_cover_pos: Vector3 = Vector3.ZERO,
	evade_strafe_sign: float = 1.0,
	threat_pos: Vector3 = Vector3.ZERO
) -> Dictionary:
	_strafe_flip_timer -= dt_slice
	if _strafe_flip_timer <= 0.0:
		strafe_sign = -strafe_sign
		_strafe_flip_timer = randf_range(1.0, 2.1)

	var map_fwd: Vector3 = objective_pos - retreat_pos
	map_fwd.y = 0.0
	if map_fwd.length_squared() < 1.0:
		map_fwd = Vector3(0.0, 0.0, -1.0)
	else:
		map_fwd = map_fwd.normalized()
	var map_right: Vector3 = map_fwd.cross(Vector3.UP).normalized()

	var dist_to_obj: float = bot_pos.distance_to(objective_pos)
	var dist_to_target: float = bot_pos.distance_to(target_pos) if has_target else 999.0
	var wants_ability: bool = false
	var wants_melee: bool = false
	var wants_sprint: bool = false
	var wants_evade_pace: bool = false
	var move_target: Vector3 = objective_pos
	var ability_aim_dir: Vector3 = Vector3.ZERO
	var callout_id: StringName = &""

	# 1. Gestión crítica de vida por rol:
	#    Bastion planta Domo al bajar de 60 % de vida para sostener la zona en lugar de abandonarla.
	if role == OperatorData.Role.DEFENDER:
		if hp_ratio < 0.60 and ability_ready and not has_active_deployable and (has_target or recently_damaged or dist_to_obj <= 6.0):
			wants_ability = true
			callout_id = &"bastion_dome"
		elif hp_ratio < 0.22 and not has_active_deployable and not ability_ready:
			current_state = State.RETREAT_REGEN
			return _fill_result(retreat_pos, true, false, false, Vector3.ZERO, &"", false)
	else:
		if hp_ratio < 0.32 and not is_camouflaged:
			current_state = State.RETREAT_REGEN
			return _fill_result(retreat_pos, true, false, false, Vector3.ZERO, &"", false)

	var to_target: Vector3 = target_pos - bot_pos
	to_target.y = 0.0
	var dir_to_target: Vector3 = to_target.normalized() if to_target.length_squared() > 0.001 else map_fwd
	var right_vec: Vector3 = dir_to_target.cross(Vector3.UP).normalized()

	var threat_origin: Vector3 = target_pos if has_target else threat_pos
	var to_threat: Vector3 = threat_origin - bot_pos
	to_threat.y = 0.0
	var dir_to_threat: Vector3 = to_threat.normalized() if to_threat.length_squared() > 0.001 else dir_to_target
	var evade_right: Vector3 = dir_to_threat.cross(Vector3.UP).normalized()

	# 2. Toma de decisiones táctica diferenciada por rol.
	match role:
		OperatorData.Role.DEFENDER:
			# Bastion: prioriza defender el interior de la zona y plantar Domo si < 60 % vida.
			if has_target and dist_to_target <= 2.35 and has_los:
				wants_melee = true
			if is_evading and not wants_ability and dist_to_obj <= 6.5:
				current_state = State.EVADE_COVER
				wants_evade_pace = true
				if has_evade_cover and evade_cover_pos.distance_to(objective_pos) <= 6.5:
					move_target = evade_cover_pos
					wants_sprint = not has_los
				else:
					move_target = objective_pos + evade_right * (evade_strafe_sign * 2.8) - map_fwd * 0.6
					var evade_off: Vector3 = move_target - objective_pos
					evade_off.y = 0.0
					if evade_off.length() > 3.4:
						move_target = objective_pos + evade_off.normalized() * 3.4
			elif dist_to_obj > 3.8:
				current_state = State.PATROL_OBJECTIVE
				move_target = objective_pos
				wants_sprint = dist_to_obj > (8.5 if has_target else 6.5) and not (has_target and has_los)
			elif not has_target:
				current_state = State.PATROL_OBJECTIVE
				move_target = objective_pos + map_right * (strafe_sign * 1.4) - map_fwd * 0.8
			else:
				current_state = State.STRAFE_DUEL
				move_target = objective_pos + right_vec * (strafe_sign * 2.0) - map_fwd * 0.6
				var obj_off: Vector3 = move_target - objective_pos
				obj_off.y = 0.0
				if obj_off.length() > 3.2:
					move_target = objective_pos + obj_off.normalized() * 3.2

		OperatorData.Role.ASSASSIN:
			# Wraith: flanquea por carriles laterales, activa Camuflaje y remata de cerca/melee.
			var lateral_pos: float = (bot_pos - objective_pos).dot(map_right)
			if has_target and dist_to_target <= 2.40 and has_los:
				wants_melee = true
			if is_evading:
				if ability_ready and hp_ratio < 0.68 and (not has_target or dist_to_target <= 22.0):
					wants_ability = true
					callout_id = &"wraith_camo"
				current_state = State.EVADE_COVER
				wants_evade_pace = true
				if has_evade_cover:
					move_target = evade_cover_pos
					wants_sprint = not has_los or (hp_ratio < 0.55 and bot_pos.distance_to(evade_cover_pos) > 2.0)
				else:
					move_target = bot_pos + evade_right * (evade_strafe_sign * 4.4) - dir_to_threat * 2.2
					wants_sprint = is_camouflaged
			elif not has_target:
				current_state = State.FLANK
				if absf(lateral_pos) < 11.0 and dist_to_obj > 8.0:
					move_target = objective_pos - map_fwd * 4.0 + map_right * (flank_lane_sign * 19.5)
					callout_id = &"wraith_flank"
				else:
					var fwd_progress: float = (bot_pos - objective_pos).dot(map_fwd)
					if fwd_progress < 4.0:
						move_target = objective_pos + map_fwd * 6.0 + map_right * (flank_lane_sign * 16.5)
					else:
						move_target = objective_pos + map_right * (flank_lane_sign * 3.5)
				wants_sprint = true
			else:
				if ability_ready and dist_to_target <= 18.0 and dist_to_target >= 4.0:
					wants_ability = true
					callout_id = &"wraith_camo"
				if dist_to_target > 8.0 or not has_los:
					current_state = State.FLANK
					if absf(lateral_pos) < 10.5 and dist_to_target > 13.0:
						move_target = target_pos.lerp(objective_pos, 0.35) + map_right * (flank_lane_sign * 16.5)
					else:
						move_target = target_pos + map_right * (flank_lane_sign * 4.2) - dir_to_target * 2.5
					wants_sprint = true
					if callout_id == &"":
						callout_id = &"wraith_flank"
				else:
					current_state = State.STRAFE_DUEL
					move_target = target_pos + right_vec * (strafe_sign * 2.8)
					wants_sprint = is_camouflaged

		OperatorData.Role.SPECIALIST:
			# Volt: coloca Minas de Choque en accesos de la zona y controla el perímetro corto-medio.
			var access_pos: Vector3 = _get_zone_access_point(objective_pos, map_fwd, map_right, mine_access_index)
			if ability_ready and not has_active_deployable:
				if bot_pos.distance_to(access_pos) <= 5.2:
					wants_ability = true
					ability_aim_dir = Vector3(access_pos.x - bot_pos.x, 0.0, access_pos.z - bot_pos.z)
					callout_id = &"volt_mine"
					mine_access_index = (mine_access_index + 1) % 3
				elif has_target and has_los and dist_to_target <= 10.0:
					wants_ability = true
					ability_aim_dir = dir_to_target
					callout_id = &"volt_mine"

			if is_evading:
				current_state = State.EVADE_COVER
				wants_evade_pace = true
				if has_evade_cover:
					move_target = evade_cover_pos
					wants_sprint = not has_los or (hp_ratio < 0.55 and bot_pos.distance_to(evade_cover_pos) > 2.0)
				else:
					move_target = bot_pos + evade_right * (evade_strafe_sign * 4.2) - dir_to_threat * 2.0
			elif not has_target:
				current_state = State.PATROL_OBJECTIVE
				if ability_ready and not has_active_deployable:
					move_target = access_pos - map_fwd * 2.6
					wants_sprint = bot_pos.distance_to(move_target) > 6.5
				else:
					move_target = objective_pos + map_right * (strafe_sign * 4.2) - map_fwd * 2.5
					wants_sprint = dist_to_obj > 9.0
			else:
				if not has_los or dist_to_target > 13.5:
					current_state = State.ENGAGE
					move_target = target_pos.lerp(access_pos, 0.38)
					wants_sprint = not has_los
				else:
					current_state = State.STRAFE_DUEL
					move_target = bot_pos + right_vec * (strafe_sign * 4.0)
					if dist_to_target < 6.5:
						move_target -= dir_to_target * 3.0

		_:
			# Vektor (ATTACKER): cubre ángulos medios (11–18 m) y usa Visor al perder línea de visión.
			if ability_ready and (lost_los_recently or (has_target and not has_los)):
				wants_ability = true
				callout_id = &"vektor_visor"

			if is_evading:
				current_state = State.EVADE_COVER
				wants_evade_pace = true
				if has_evade_cover:
					move_target = evade_cover_pos
					wants_sprint = not has_los or (hp_ratio < 0.55 and bot_pos.distance_to(evade_cover_pos) > 2.0)
				else:
					move_target = bot_pos + evade_right * (evade_strafe_sign * 4.2) - dir_to_threat * 2.2
			elif not has_target:
				current_state = State.PATROL_OBJECTIVE
				if dist_to_obj > 16.0:
					move_target = objective_pos - map_fwd * 7.5 + map_right * (flank_lane_sign * 5.5)
				else:
					move_target = objective_pos - map_fwd * 6.5 + map_right * (strafe_sign * 5.8)
				wants_sprint = bot_pos.distance_to(move_target) > 9.0
			else:
				if not has_los or dist_to_target > 18.0:
					current_state = State.ENGAGE
					move_target = target_pos - dir_to_target * 12.5 + right_vec * (strafe_sign * 2.5)
					wants_sprint = not has_los and dist_to_target > 14.0
				else:
					current_state = State.STRAFE_DUEL
					move_target = bot_pos + right_vec * (strafe_sign * 4.5)
					if dist_to_target < 8.5:
						move_target -= dir_to_target * 3.8

	return _fill_result(move_target, wants_sprint, wants_ability, wants_melee, ability_aim_dir, callout_id, wants_evade_pace)


func _get_zone_access_point(
	objective_pos: Vector3,
	map_fwd: Vector3,
	map_right: Vector3,
	idx: int
) -> Vector3:
	match idx % 3:
		0:
			return objective_pos + map_fwd * 5.8
		1:
			return objective_pos + map_fwd * 3.8 + map_right * 5.0
		_:
			return objective_pos + map_fwd * 3.8 - map_right * 5.0


func _fill_result(
	move_target: Vector3,
	wants_sprint: bool,
	wants_ability: bool,
	wants_melee: bool,
	ability_aim_dir: Vector3,
	callout_id: StringName,
	wants_evade_pace: bool = false
) -> Dictionary:
	_result["state"] = current_state
	_result["move_target"] = move_target
	_result["wants_sprint"] = wants_sprint
	_result["wants_ability"] = wants_ability
	_result["wants_melee"] = wants_melee
	_result["ability_aim_dir"] = ability_aim_dir
	_result["callout_id"] = callout_id
	_result["wants_evade_pace"] = wants_evade_pace
	return _result
