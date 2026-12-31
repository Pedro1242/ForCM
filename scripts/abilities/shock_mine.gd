class_name ShockMine
extends StaticBody3D
## Mina de Choque de Volt (poolada, destructible, sin luces dinámicas ni queue_free()).
## Al detectar un enemigo en su área de proximidad, emite un pulso eléctrico que
## ralentiza (45%) y silencia habilidades (3 s) en radio de efecto.

signal mine_detonated(position: Vector3, affected_count: int)

@export var shock_damage: float = 25.0
@export var arm_delay: float = 0.45

@onready var body_collider: CollisionShape3D = $BodyCollider
@onready var mine_mesh: MeshInstance3D = $MineMesh
@onready var trigger_area: Area3D = $TriggerArea
@onready var trigger_shape: CollisionShape3D = $TriggerArea/TriggerShape
@onready var pulse_ring: MeshInstance3D = $PulseRing

var team_id: int = 1
var _owner_body: Node3D = null
var _health: HealthComponent = null
var _is_armed: bool = false
var _is_active: bool = false
var _arm_timer: float = 0.0
var _life_timer: float = 0.0
var _pulse_anim_timer: float = 0.0

var _effect_radius: float = 6.0
var _slow_factor: float = 0.45
var _silence_duration: float = 3.0


func _ready() -> void:
	collision_layer = 16 # Layer 5: Hurtbox (destructible por disparos enemigos)
	collision_mask = 0

	_health = HealthComponent.new()
	_health.max_health = 80.0
	_health.health_regen_per_sec = 0.0
	add_child(_health)
	_health.died.connect(_on_destroyed)

	if trigger_area:
		trigger_area.collision_layer = 0
		trigger_area.collision_mask = 12 # Layer 3 (Player = 4) + Layer 4 (Bot = 8)
		trigger_area.body_entered.connect(_on_body_entered)

	if mine_mesh:
		mine_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if pulse_ring:
		pulse_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pulse_ring.visible = false

	deactivate()


func activate(
	world_pos: Vector3,
	p_owner: Node3D,
	p_team_id: int,
	duration: float,
	max_hp: float,
	radius: float,
	slow_factor: float,
	silence_duration: float
) -> void:
	_owner_body = p_owner
	team_id = p_team_id
	global_position = world_pos + Vector3(0.0, 0.12, 0.0)

	_effect_radius = maxf(radius, 2.0)
	_slow_factor = slow_factor
	_silence_duration = silence_duration
	_life_timer = maxf(duration, 2.0)
	_arm_timer = arm_delay
	_is_armed = false
	_is_active = true
	_pulse_anim_timer = 0.0

	if trigger_shape and trigger_shape.shape is SphereShape3D:
		(trigger_shape.shape as SphereShape3D).radius = minf(_effect_radius * 0.65, 4.0)

	_health.max_health = maxf(max_hp, 20.0)
	_health.health_regen_per_sec = 0.0
	_health.reset_vitals()

	visible = true
	if mine_mesh:
		mine_mesh.visible = true
	if pulse_ring:
		pulse_ring.visible = false
	if body_collider:
		body_collider.set_deferred("disabled", false)
	if trigger_area:
		trigger_area.set_deferred("monitoring", true)
	set_process(true)


func deactivate() -> void:
	_is_active = false
	_is_armed = false
	_life_timer = 0.0
	_pulse_anim_timer = 0.0
	visible = false
	if pulse_ring:
		pulse_ring.visible = false
	if body_collider:
		body_collider.set_deferred("disabled", true)
	if trigger_area:
		trigger_area.set_deferred("monitoring", false)
	set_process(false)


func is_active_deployable() -> bool:
	return _is_active


func _process(delta: float) -> void:
	if _pulse_anim_timer > 0.0:
		_pulse_anim_timer = maxf(_pulse_anim_timer - delta, 0.0)
		if pulse_ring:
			var t: float = 1.0 - (_pulse_anim_timer / 0.35)
			var s: float = lerpf(0.3, _effect_radius * 2.0, t)
			pulse_ring.scale = Vector3(s, 1.0, s)
			if _pulse_anim_timer <= 0.0:
				deactivate()
		return

	if not _is_active:
		return

	if not _is_armed:
		_arm_timer -= delta
		if _arm_timer <= 0.0:
			_is_armed = true
			_check_existing_overlaps()

	_life_timer -= delta
	if _life_timer <= 0.0:
		deactivate()


func _check_existing_overlaps() -> void:
	if trigger_area == null:
		return
	for body in trigger_area.get_overlapping_bodies():
		if _is_enemy_combatant(body):
			_detonate()
			return


func _on_body_entered(body: Node3D) -> void:
	if not _is_active or not _is_armed:
		return
	if _is_enemy_combatant(body):
		_detonate()


func _is_enemy_combatant(body: Node) -> bool:
	if body == null or body == _owner_body or not body.is_in_group("combatants"):
		return false
	var target_team: int = int(body.get("team_id")) if "team_id" in body else -1
	return target_team != team_id


func _detonate() -> void:
	_is_armed = false
	_is_active = false
	if body_collider:
		body_collider.set_deferred("disabled", true)
	if trigger_area:
		trigger_area.set_deferred("monitoring", false)
	if mine_mesh:
		mine_mesh.visible = false

	var affected: int = 0
	var max_dist_sq: float = _effect_radius * _effect_radius
	for node in get_tree().get_nodes_in_group("combatants"):
		if not (node is Node3D) or not _is_enemy_combatant(node):
			continue
		if global_position.distance_squared_to((node as Node3D).global_position) <= max_dist_sq:
			if node.has_method("apply_shock_effect"):
				node.call("apply_shock_effect", _slow_factor, _silence_duration, shock_damage, _owner_body)
				affected += 1

	VfxPool.spawn_ability_shatter(global_position, &"shock", 1.8)
	AudioManager.play_sfx_3d(&"shock_detonate", global_position, -2.0, 38.0)

	# Animación corta del anillo de choque eléctrico (0 luces dinámicas).
	if pulse_ring:
		pulse_ring.visible = true
		pulse_ring.scale = Vector3(0.3, 1.0, 0.3)
		_pulse_anim_timer = 0.35
	else:
		deactivate()

	mine_detonated.emit(global_position, affected)


func apply_damage(amount: float, attacker: Node = null, _is_headshot: bool = false) -> bool:
	if not _is_active:
		return false
	return _health.apply_damage(amount, attacker, false)


func _on_destroyed(_killer: Node) -> void:
	deactivate()
