class_name StatusEffectComponent
extends Node
## Componente reutilizable de estados tácticos para Jugador y Bots (Cuerpo desacoplado).
## Gestiona:
##   - Ralentización y Silencio (ej. Mina de Choque de Volt)
##   - Camuflaje Óptico + velocidad + melee potenciado (ej. Wraith)
##   - Revelado a través de muros (ej. Visor de Pulso de Vektor)
## Cero asignaciones por frame; desactiva _process() cuando no hay estados activos.

signal status_changed()
signal camouflage_changed(active: bool)
signal revealed_changed(active: bool)
signal silenced_changed(active: bool)

var _slow_timer: float = 0.0
var _slow_factor: float = 0.0

var _silence_timer: float = 0.0

var _camo_timer: float = 0.0
var _camo_speed_multiplier: float = 1.0
var _camo_ability_ref: AbilityData = null

var _reveal_timer: float = 0.0


func _ready() -> void:
	set_process(false)


func _process(delta: float) -> void:
	var changed: bool = false
	var any_active: bool = false

	if _slow_timer > 0.0:
		_slow_timer = maxf(_slow_timer - delta, 0.0)
		if _slow_timer <= 0.0:
			_slow_factor = 0.0
			changed = true
		else:
			any_active = true

	if _silence_timer > 0.0:
		_silence_timer = maxf(_silence_timer - delta, 0.0)
		if _silence_timer <= 0.0:
			silenced_changed.emit(false)
			changed = true
		else:
			any_active = true

	if _camo_timer > 0.0:
		_camo_timer = maxf(_camo_timer - delta, 0.0)
		if _camo_timer <= 0.0:
			_camo_speed_multiplier = 1.0
			_camo_ability_ref = null
			camouflage_changed.emit(false)
			changed = true
		else:
			any_active = true

	if _reveal_timer > 0.0:
		_reveal_timer = maxf(_reveal_timer - delta, 0.0)
		if _reveal_timer <= 0.0:
			revealed_changed.emit(false)
			changed = true
		else:
			any_active = true

	if changed:
		status_changed.emit()

	if not any_active:
		set_process(false)


func apply_slow(factor: float, duration: float) -> void:
	if duration <= 0.0 or factor <= 0.0:
		return
	_slow_factor = maxf(_slow_factor, clampf(factor, 0.0, 0.8))
	_slow_timer = maxf(_slow_timer, duration)
	set_process(true)
	status_changed.emit()


func apply_silence(duration: float) -> void:
	if duration <= 0.0:
		return
	var was_silenced: bool = _silence_timer > 0.0
	_silence_timer = maxf(_silence_timer, duration)
	set_process(true)
	if not was_silenced:
		silenced_changed.emit(true)
	status_changed.emit()


func apply_camouflage(duration: float, speed_mult: float, ability_ref: AbilityData) -> void:
	if duration <= 0.0:
		return
	var was_camo: bool = _camo_timer > 0.0
	_camo_timer = maxf(_camo_timer, duration)
	_camo_speed_multiplier = maxf(speed_mult, 1.0)
	_camo_ability_ref = ability_ref
	set_process(true)
	if not was_camo:
		camouflage_changed.emit(true)
	status_changed.emit()


func break_camouflage() -> void:
	if _camo_timer <= 0.0:
		return
	_camo_timer = 0.0
	_camo_speed_multiplier = 1.0
	_camo_ability_ref = null
	camouflage_changed.emit(false)
	status_changed.emit()


func apply_reveal(duration: float) -> void:
	if duration <= 0.0:
		return
	var was_revealed: bool = _reveal_timer > 0.0
	_reveal_timer = maxf(_reveal_timer, duration)
	set_process(true)
	if not was_revealed:
		revealed_changed.emit(true)
	status_changed.emit()


func clear_all() -> void:
	var was_camo: bool = _camo_timer > 0.0
	var was_revealed: bool = _reveal_timer > 0.0
	var was_silenced: bool = _silence_timer > 0.0

	_slow_timer = 0.0
	_slow_factor = 0.0
	_silence_timer = 0.0
	_camo_timer = 0.0
	_camo_speed_multiplier = 1.0
	_camo_ability_ref = null
	_reveal_timer = 0.0
	set_process(false)

	if was_camo:
		camouflage_changed.emit(false)
	if was_revealed:
		revealed_changed.emit(false)
	if was_silenced:
		silenced_changed.emit(false)
	status_changed.emit()


func is_slowed() -> bool:
	return _slow_timer > 0.0


func is_silenced() -> bool:
	return _silence_timer > 0.0


func is_camouflaged() -> bool:
	return _camo_timer > 0.0


func is_revealed() -> bool:
	return _reveal_timer > 0.0


func get_speed_multiplier() -> float:
	var mult: float = _camo_speed_multiplier if _camo_timer > 0.0 else 1.0
	if _slow_timer > 0.0:
		mult *= (1.0 - _slow_factor)
	return maxf(mult, 0.25)


func get_camo_ability() -> AbilityData:
	return _camo_ability_ref if _camo_timer > 0.0 else null


func get_camo_time_left() -> float:
	return _camo_timer


func get_silence_time_left() -> float:
	return _silence_timer


func get_slow_time_left() -> float:
	return _slow_timer


func get_reveal_time_left() -> float:
	return _reveal_timer


func get_status_summary() -> String:
	var parts: PackedStringArray = PackedStringArray()
	if _camo_timer > 0.0:
		parts.append("CAMUFLAJE %.1fs" % _camo_timer)
	if _slow_timer > 0.0:
		parts.append("RALENTIZADO %.1fs" % _slow_timer)
	if _silence_timer > 0.0:
		parts.append("SILENCIADO %.1fs" % _silence_timer)
	if _reveal_timer > 0.0:
		parts.append("REVELADO %.1fs" % _reveal_timer)
	return " | ".join(parts)
