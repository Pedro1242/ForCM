class_name WeaponComponent
extends Node
## Componente reutilizable de Armas y Cuerpo a Cuerpo (Cuerpo desacoplado Jugador/Bot).
## Garantiza 100 % paridad estadística leyendo el mismo WeaponData/OperatorData (.tres).
## Reglas técnicas:
##   - Cero asignaciones por disparo (reutiliza PhysicsRayQueryParameters3D y TracerPool).
##   - Atraviesa barreras aliadas (Layer 6) y bloquea proyectiles en barreras enemigas.
##   - Aplica tope anti-one-shot (AbilityData.compute_fair_melee_damage) en ataques melee.
##   - Autoridad preparada para multijugador futuro (is_multiplayer_authority).

signal weapon_fired(origin: Vector3, hit_points: Array[Vector3])
signal hit_confirmed(target: Node, damage: float, is_headshot: bool, hit_position: Vector3, was_killed: bool)
signal ammo_changed(current_ammo: int, max_ammo: int)
signal reload_state_changed(is_reloading: bool, duration: float)
signal melee_performed(did_hit: bool, damage: float, stealth_empowered: bool, hit_surface: bool)

## Capas impactables por raycast: World(1) + Player(4) + Bot(8) + Hurtbox(16) + Barrier(32) = 61.
@export_flags_3d_physics var shoot_collision_mask: int = 61
@export var enable_tracer_pool: bool = true
@export_range(8, 64, 4) var tracer_pool_size: int = 24
@export var melee_range: float = 2.4

var owner_body: Node3D = null
var operator_data: OperatorData = null
var weapon_data: WeaponData = null
var status_effects: StatusEffectComponent = null
var team_id: int = 0

var current_ammo: int = 30
var is_reloading: bool = false
var reload_speed_bonus_pct: float = 0.0
var spread_reduction_pct: float = 0.0
var last_hit_was_melee: bool = false

var _fire_cooldown: float = 0.0
var _reload_timer: float = 0.0
var _melee_cooldown: float = 0.0
var _semi_auto_consumed: bool = false
var _tracer_pool: TracerPool = null

# Buffers reutilizables (cero asignaciones por disparo)
var _hit_points_buffer: Array[Vector3] = []
var _ray_query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
var _exclude_rids: Array[RID] = []


func setup(
	p_owner: Node3D,
	p_operator: OperatorData,
	p_team_id: int,
	p_status: StatusEffectComponent = null,
	p_fallback_weapon: WeaponData = null
) -> void:
	owner_body = p_owner
	operator_data = p_operator
	team_id = p_team_id
	status_effects = p_status

	weapon_data = p_operator.primary_weapon if (p_operator and p_operator.primary_weapon) else p_fallback_weapon
	current_ammo = get_max_ammo()
	is_reloading = false
	_reload_timer = 0.0
	_fire_cooldown = 0.0
	_melee_cooldown = 0.0
	_semi_auto_consumed = false

	_setup_or_update_tracer_pool()
	ammo_changed.emit(current_ammo, get_max_ammo())


func _setup_or_update_tracer_pool() -> void:
	if not enable_tracer_pool:
		return
	var color: Color = operator_data.accent_color if operator_data else Color(0.35, 0.88, 1.0)
	if _tracer_pool == null:
		_tracer_pool = TracerPool.new()
		_tracer_pool.name = "TracerPool"
		_tracer_pool.pool_size = tracer_pool_size
		_tracer_pool.tracer_color = color
		add_child(_tracer_pool)
	else:
		_tracer_pool.set_tracer_color(color)


func spawn_remote_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
	if _tracer_pool != null:
		_tracer_pool.spawn_tracer(from_pos, to_pos)


func tick(delta: float) -> void:
	if _fire_cooldown > 0.0:
		_fire_cooldown = maxf(_fire_cooldown - delta, 0.0)
	if _melee_cooldown > 0.0:
		_melee_cooldown = maxf(_melee_cooldown - delta, 0.0)

	if is_reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()


func release_trigger() -> void:
	_semi_auto_consumed = false


func can_fire() -> bool:
	if is_reloading or _fire_cooldown > 0.0:
		return false
	if weapon_data and weapon_data.fire_mode == WeaponData.FireMode.SEMI_AUTO and _semi_auto_consumed:
		return false
	return current_ammo > 0


func try_start_reload() -> bool:
	if is_reloading or current_ammo >= get_max_ammo():
		return false
	is_reloading = true
	var base_reload: float = weapon_data.reload_time if weapon_data else 1.8
	_reload_timer = base_reload / maxf(1.0 + reload_speed_bonus_pct, 0.5)
	reload_state_changed.emit(true, _reload_timer)
	return true


func _finish_reload() -> void:
	is_reloading = false
	current_ammo = get_max_ammo()
	reload_state_changed.emit(false, 0.0)
	ammo_changed.emit(current_ammo, get_max_ammo())


func refill_magazine() -> void:
	is_reloading = false
	_reload_timer = 0.0
	current_ammo = get_max_ammo()
	ammo_changed.emit(current_ammo, get_max_ammo())


func get_max_ammo() -> int:
	return weapon_data.magazine_size if weapon_data else 30


func get_spread_deg(is_ads: bool, is_airborne: bool = false, extra_spread_deg: float = 0.0) -> float:
	var base: float = 0.5 if is_ads else 2.4
	if weapon_data:
		base = weapon_data.ads_spread_deg if is_ads else weapon_data.hip_spread_deg
	if is_airborne:
		base *= 1.45
	base *= clampf(1.0 - spread_reduction_pct, 0.6, 1.0)
	return base + maxf(extra_spread_deg, 0.0)


func _owner_has_authority() -> bool:
	if owner_body == null:
		return false
	if owner_body.has_method("is_local_authority"):
		return bool(owner_body.call("is_local_authority"))
	if owner_body is BotController:
		return NetworkManager.is_server_authority()
	return owner_body.is_multiplayer_authority()


## Dispara un cartucho completo (1 bala o N perdigones de escopeta).
## Devuelve true si el disparo se ejecutó.
func try_fire(
	origin: Vector3,
	aim_basis: Basis,
	tracer_start: Vector3,
	spread_deg: float
) -> bool:
	if not _owner_has_authority():
		return false
	if is_reloading or _fire_cooldown > 0.0:
		return false
	if weapon_data and weapon_data.fire_mode == WeaponData.FireMode.SEMI_AUTO and _semi_auto_consumed:
		return false
	if current_ammo <= 0:
		try_start_reload()
		return false

	# Disparar rompe el Camuflaje Óptico (regla justa anti-abuso).
	if status_effects and status_effects.is_camouflaged():
		status_effects.break_camouflage()

	var pellets: int = weapon_data.pellets_per_shot if weapon_data else 1
	var max_dist: float = weapon_data.max_range if weapon_data else 85.0
	var base_forward: Vector3 = -aim_basis.z
	var space_state: PhysicsDirectSpaceState3D = owner_body.get_world_3d().direct_space_state
	_hit_points_buffer.clear()
	last_hit_was_melee = false

	for _i in range(pellets):
		var shot_dir: Vector3 = _apply_spread_to_direction(base_forward, aim_basis, spread_deg)
		var target_pos: Vector3 = origin + shot_dir * max_dist
		var result: Dictionary = _cast_filtering_allies(space_state, origin, target_pos)

		if result.is_empty():
			_hit_points_buffer.append(target_pos)
			if _tracer_pool:
				_tracer_pool.spawn_tracer(tracer_start, target_pos)
			continue

		var hit_pos: Vector3 = result["position"]
		var hit_normal: Vector3 = result.get("normal", Vector3.UP)
		var collider: Object = result["collider"]
		_hit_points_buffer.append(hit_pos)
		if _tracer_pool:
			_tracer_pool.spawn_tracer(tracer_start, hit_pos)
		var impact_kind: StringName = &"wall"
		if collider is Node:
			var cnode: Node = collider as Node
			if cnode.is_in_group("head_hurtbox") or bool(cnode.get_meta("is_headshot", false)):
				impact_kind = &"crit"
			elif cnode.is_in_group("barrier_dome"):
				impact_kind = &"barrier"
		VfxPool.spawn_impact(hit_pos, hit_normal, impact_kind)
		_resolve_hit(collider, origin.distance_to(hit_pos), hit_pos)

	current_ammo -= 1
	_fire_cooldown = weapon_data.get_fire_interval() if weapon_data else 0.1
	_semi_auto_consumed = true

	ammo_changed.emit(current_ammo, get_max_ammo())
	weapon_fired.emit(origin, _hit_points_buffer)

	if current_ammo <= 0:
		try_start_reload()

	return true


## Ejecuta un golpe cuerpo a cuerpo. Si el portador está en Camuflaje Óptico (Wraith),
## aplica AbilityData.compute_fair_melee_damage() respetando el tope duro anti-one-shot (135 dmg).
func try_melee(origin: Vector3, forward_dir: Vector3) -> bool:
	if not _owner_has_authority():
		return false
	if _melee_cooldown > 0.0:
		return false

	var base_dmg: float = operator_data.base_melee_damage if operator_data else 45.0
	var final_dmg: float = base_dmg
	var stealth_empowered: bool = false

	if status_effects and status_effects.is_camouflaged():
		var camo_ability: AbilityData = status_effects.get_camo_ability()
		if camo_ability:
			final_dmg = camo_ability.compute_fair_melee_damage(base_dmg)
			stealth_empowered = final_dmg > base_dmg + 0.01
		status_effects.break_camouflage()

	_melee_cooldown = operator_data.melee_cooldown if operator_data else 0.85

	var space_state: PhysicsDirectSpaceState3D = owner_body.get_world_3d().direct_space_state
	var target_pos: Vector3 = origin + forward_dir.normalized() * melee_range
	var result: Dictionary = _cast_filtering_allies(space_state, origin, target_pos)

	if result.is_empty():
		melee_performed.emit(false, 0.0, stealth_empowered, false)
		return true

	var collider: Object = result["collider"]
	var hit_pos: Vector3 = result["position"]
	var hit_normal: Vector3 = result.get("normal", Vector3.UP)
	last_hit_was_melee = true
	var did_hit: bool = _apply_direct_damage_to_collider(collider, final_dmg, false, hit_pos)
	last_hit_was_melee = false

	var impact_kind: StringName = &"crit" if (did_hit and stealth_empowered) else &"wall"
	if collider is Node and (collider as Node).is_in_group("barrier_dome"):
		impact_kind = &"barrier"
	VfxPool.spawn_impact(hit_pos, hit_normal, impact_kind)

	melee_performed.emit(did_hit, final_dmg if did_hit else 0.0, stealth_empowered, true)
	return true


func _cast_filtering_allies(
	space_state: PhysicsDirectSpaceState3D,
	from_pos: Vector3,
	to_pos: Vector3
) -> Dictionary:
	_exclude_rids.clear()
	if owner_body is CollisionObject3D:
		_exclude_rids.append((owner_body as CollisionObject3D).get_rid())

	# Máximo 3 pasadas para atravesar barreras aliadas o hurtboxes propias sin asignar arrays nuevos.
	for _attempt in range(3):
		_ray_query.from = from_pos
		_ray_query.to = to_pos
		_ray_query.collision_mask = shoot_collision_mask
		_ray_query.exclude = _exclude_rids
		_ray_query.collide_with_areas = true
		_ray_query.collide_with_bodies = true

		var result: Dictionary = space_state.intersect_ray(_ray_query)
		if result.is_empty():
			return result

		var collider: Object = result["collider"]
		if _should_pass_through(collider):
			if collider is CollisionObject3D:
				_exclude_rids.append((collider as CollisionObject3D).get_rid())
				continue
		return result

	return {}


func _should_pass_through(collider: Object) -> bool:
	if not (collider is Node):
		return false
	var node: Node = collider as Node

	# Ignorar propias áreas (head_hurtbox del mismo dueño).
	if node == owner_body or node.get_parent() == owner_body:
		return true

	# Las barreras aliadas permiten disparar a través de ellas; las enemigas bloquean el disparo.
	if node.is_in_group("barrier_dome"):
		var barrier_team: int = int(node.get("team_id")) if "team_id" in node else -1
		if barrier_team == team_id:
			return true

	# No disparar a aliados del mismo equipo.
	var receiver: Node = _resolve_damage_receiver(node)
	if receiver != null and receiver != owner_body and "team_id" in receiver:
		var receiver_team: int = int(receiver.get("team_id"))
		if receiver_team == team_id and not node.is_in_group("barrier_dome"):
			return true

	return false


func _resolve_hit(collider: Object, distance: float, hit_pos: Vector3) -> void:
	if not (collider is Node):
		return
	var node: Node = collider as Node
	var is_headshot: bool = node.is_in_group("head_hurtbox") or bool(node.get_meta("is_headshot", false))
	var dmg: float = weapon_data.compute_damage_at_distance(distance, is_headshot) if weapon_data else (27.0 if is_headshot else 18.0)
	_apply_direct_damage_to_collider(collider, dmg, is_headshot, hit_pos)


func _apply_direct_damage_to_collider(
	collider: Object,
	dmg: float,
	is_headshot: bool,
	hit_pos: Vector3
) -> bool:
	if not (collider is Node):
		return false
	var node: Node = collider as Node
	var receiver: Node = _resolve_damage_receiver(node)
	if receiver == null or receiver == owner_body:
		return false

	# Bloquear fuego amigo (excepto dianas neutrales con team_id = -1).
	if "team_id" in receiver:
		var receiver_team: int = int(receiver.get("team_id"))
		if receiver_team >= 0 and receiver_team == team_id:
			return false

	if receiver.has_method("is_alive") and not bool(receiver.call("is_alive")):
		return false

	if receiver.has_method("apply_damage"):
		var was_killed_var: Variant = receiver.call("apply_damage", dmg, owner_body, is_headshot)
		var was_killed: bool = (was_killed_var is bool and was_killed_var)
		hit_confirmed.emit(receiver, dmg, is_headshot, hit_pos, was_killed)
		return true

	return false


func _resolve_damage_receiver(node: Node) -> Node:
	if node.has_method("apply_damage"):
		return node
	var parent_node: Node = node.get_parent()
	if parent_node and parent_node.has_method("apply_damage"):
		return parent_node
	return null


func _apply_spread_to_direction(forward: Vector3, aim_basis: Basis, spread_deg: float) -> Vector3:
	if spread_deg <= 0.0:
		return forward
	var spread_rad: float = deg_to_rad(spread_deg)
	var yaw: float = randf_range(-spread_rad, spread_rad)
	var pitch: float = randf_range(-spread_rad, spread_rad)
	return forward.rotated(aim_basis.y, yaw).rotated(aim_basis.x, pitch).normalized()
