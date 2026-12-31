class_name TrainingTarget
extends StaticBody3D
## Diana de pruebas para el campo greybox (Milestone 1B).
## Soporta daño al cuerpo y headshot (mediante un Area3D hijo en grupo "head_hurtbox"),
## destello visual al recibir impacto y reaparición automática tras ser destruida.

@export var max_health: float = 150.0
@export var respawn_delay: float = 2.5

@onready var body_mesh: MeshInstance3D = $BodyMesh
@onready var head_mesh: MeshInstance3D = $HeadArea/HeadMesh
@onready var body_collider: CollisionShape3D = $BodyCollider
@onready var head_area: Area3D = $HeadArea

var _health: HealthComponent
var _flash_timer: float = 0.0
var _body_mat: StandardMaterial3D
var _head_mat: StandardMaterial3D
var _base_body_color: Color = Color(0.85, 0.28, 0.18)
var _base_head_color: Color = Color(1.0, 0.72, 0.15)


func _ready() -> void:
	add_to_group("training_targets")
	_health = HealthComponent.new()
	_health.max_health = max_health
	_health.health_regen_per_sec = 0.0
	add_child(_health)
	_health.died.connect(_on_died)

	# Materiales únicos por instancia para poder hacer destellos individuales
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = _base_body_color
	_body_mat.roughness = 0.4
	if body_mesh:
		body_mesh.material_override = _body_mat

	_head_mat = StandardMaterial3D.new()
	_head_mat.albedo_color = _base_head_color
	_head_mat.emission_enabled = true
	_head_mat.emission = Color(1.0, 0.55, 0.1)
	_head_mat.emission_energy_multiplier = 0.5
	if head_mesh:
		head_mesh.material_override = _head_mat


func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer = maxf(_flash_timer - delta, 0.0)
		if _flash_timer <= 0.0 and not _health.is_dead:
			_body_mat.albedo_color = _base_body_color
			_head_mat.albedo_color = _base_head_color


func apply_damage(amount: float, attacker: Node = null, is_headshot: bool = false) -> bool:
	if _health.is_dead:
		return false
	_flash_timer = 0.1
	_body_mat.albedo_color = Color(1.0, 1.0, 1.0)
	_head_mat.albedo_color = Color(1.0, 0.95, 0.4) if is_headshot else Color(1.0, 1.0, 1.0)
	return _health.apply_damage(amount, attacker, is_headshot)


func _on_died(_killer: Node) -> void:
	visible = false
	if body_collider:
		body_collider.set_deferred("disabled", true)
	if head_area:
		head_area.set_deferred("monitoring", false)
		head_area.set_deferred("monitorable", false)

	await get_tree().create_timer(respawn_delay).timeout
	_health.reset_vitals()
	_body_mat.albedo_color = _base_body_color
	_head_mat.albedo_color = _base_head_color
	visible = true
	if body_collider:
		body_collider.disabled = false
	if head_area:
		head_area.monitoring = true
		head_area.monitorable = true


func reset_target_now() -> void:
	if _health:
		_health.reset_vitals()
	_flash_timer = 0.0
	if _body_mat:
		_body_mat.albedo_color = _base_body_color
	if _head_mat:
		_head_mat.albedo_color = _base_head_color
	visible = true
	if body_collider:
		body_collider.disabled = false
	if head_area:
		head_area.monitoring = true
		head_area.monitorable = true
