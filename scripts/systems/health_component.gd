class_name HealthComponent
extends Node
## Componente reutilizable de Salud unificada (1 sola barra táctica con regeneración fuera de combate).
## Usado por el Jugador, Bots, Desplegables y Dianas de entrenamiento (paridad estricta).

signal health_changed(current_health: float, max_health: float)
signal damaged(amount: float, attacker: Node, is_headshot: bool)
signal died(killer: Node)
signal respawned()

@export var max_health: float = 220.0
@export var health_regen_per_sec: float = 16.0
@export var health_regen_delay: float = 4.5

var current_health: float = 220.0
var is_dead: bool = false

var _time_since_last_hit: float = 0.0


func _ready() -> void:
	reset_vitals()


func _process(delta: float) -> void:
	if is_dead or health_regen_per_sec <= 0.0 or current_health >= max_health:
		return
	_time_since_last_hit += delta
	if _time_since_last_hit >= health_regen_delay:
		current_health = minf(current_health + health_regen_per_sec * delta, max_health)
		health_changed.emit(current_health, max_health)


func configure_from_operator(op: OperatorData) -> void:
	if op == null:
		return
	max_health = op.max_health
	health_regen_per_sec = op.health_regen_per_sec
	health_regen_delay = op.health_regen_delay
	reset_vitals()


func reset_vitals() -> void:
	is_dead = false
	current_health = max_health
	_time_since_last_hit = 0.0
	health_changed.emit(current_health, max_health)
	respawned.emit()


## Aplica daño directo a la barra única de salud. Devuelve true si eliminó al objetivo.
func apply_damage(amount: float, attacker: Node = null, is_headshot: bool = false) -> bool:
	if is_dead or amount <= 0.0:
		return false

	_time_since_last_hit = 0.0
	current_health = maxf(current_health - amount, 0.0)

	damaged.emit(amount, attacker, is_headshot)
	health_changed.emit(current_health, max_health)

	if current_health <= 0.0:
		is_dead = true
		died.emit(attacker)
		return true

	return false
