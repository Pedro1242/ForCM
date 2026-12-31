class_name ReticleFeedback
extends Control
## Indicador vectorial ligero de impactos en la retícula (0 asignaciones en combate).
## Distingue claramente:
##   - Impacto normal: aspa diagonal blanca compacta.
##   - Disparo crítico (headshot): destello dorado + aro expansivo breve + destello central.
##   - Baja confirmada: pulso doble rojo/dorado con expansión limpia.

const DIAG_DIRS: Array[Vector2] = [
	Vector2(-0.70710678, -0.70710678),
	Vector2(0.70710678, -0.70710678),
	Vector2(-0.70710678, 0.70710678),
	Vector2(0.70710678, 0.70710678),
]

const AXIAL_DIRS: Array[Vector2] = [
	Vector2(0.0, -1.0),
	Vector2(0.0, 1.0),
	Vector2(-1.0, 0.0),
	Vector2(1.0, 0.0),
]

var _hit_timer: float = 0.0
var _hit_duration: float = 0.14
var _hit_is_crit: bool = false

var _kill_timer: float = 0.0
var _kill_duration: float = 0.36
var _kill_was_crit: bool = false

var _melee_timer: float = 0.0
var _melee_duration: float = 0.18
var _melee_empowered: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func trigger_hit(is_headshot: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	# Evita que un perdigón normal en el mismo disparo opaque un headshot recién activado.
	if not is_headshot and _hit_is_crit and _hit_timer > _hit_duration - 0.03:
		return
	_hit_is_crit = is_headshot
	_hit_duration = 0.24 if is_headshot else 0.14
	_hit_timer = _hit_duration
	set_process(true)
	queue_redraw()


func trigger_kill(was_headshot: bool = false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_kill_was_crit = was_headshot
	_kill_duration = 0.36
	_kill_timer = _kill_duration
	set_process(true)
	queue_redraw()


func trigger_melee_hit(empowered: bool = false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_melee_empowered = empowered
	_melee_duration = 0.30 if empowered else 0.18
	_melee_timer = _melee_duration
	set_process(true)
	queue_redraw()


func reset_feedback() -> void:
	_hit_timer = 0.0
	_kill_timer = 0.0
	_melee_timer = 0.0
	_hit_is_crit = false
	_kill_was_crit = false
	_melee_empowered = false
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	if _hit_timer > 0.0:
		_hit_timer = maxf(_hit_timer - delta, 0.0)
		if _hit_timer <= 0.0:
			_hit_is_crit = false
	if _kill_timer > 0.0:
		_kill_timer = maxf(_kill_timer - delta, 0.0)
		if _kill_timer <= 0.0:
			_kill_was_crit = false
	if _melee_timer > 0.0:
		_melee_timer = maxf(_melee_timer - delta, 0.0)
		if _melee_timer <= 0.0:
			_melee_empowered = false

	if _hit_timer <= 0.0 and _kill_timer <= 0.0 and _melee_timer <= 0.0:
		set_process(false)
	queue_redraw()


func _draw() -> void:
	if _hit_timer <= 0.0 and _kill_timer <= 0.0 and _melee_timer <= 0.0:
		return

	var c: Vector2 = size * 0.5

	if _hit_timer > 0.0:
		var t: float = 1.0 - clampf(_hit_timer / maxf(_hit_duration, 0.01), 0.0, 1.0)
		var alpha: float = clampf((1.0 - t) * 1.15, 0.0, 1.0)
		if _hit_is_crit:
			var ease_crit: float = 1.0 - pow(1.0 - t, 2.5)
			var inner_r: float = lerpf(5.5, 11.5, ease_crit)
			var outer_r: float = lerpf(14.0, 23.0, ease_crit)
			var gold_col: Color = Color(1.0, 0.84, 0.18, alpha)
			for dir in DIAG_DIRS:
				draw_line(c + dir * inner_r, c + dir * outer_r, gold_col, 2.6, true)

			var ring_r: float = lerpf(7.0, 21.5, ease_crit)
			draw_arc(c, ring_r, 0.0, TAU, 24, Color(1.0, 0.86, 0.24, alpha * 0.82), 1.8, true)

			if t < 0.45:
				var flare_alpha: float = (1.0 - (t / 0.45)) * 0.95
				var flare_col: Color = Color(1.0, 0.96, 0.72, flare_alpha)
				for adir in AXIAL_DIRS:
					draw_line(c + adir * 3.0, c + adir * 8.5, flare_col, 1.6, true)
		else:
			var ease_hit: float = 1.0 - pow(1.0 - t, 2.0)
			var inner_r: float = lerpf(5.0, 7.5, ease_hit)
			var outer_r: float = lerpf(11.0, 14.5, ease_hit)
			var white_col: Color = Color(0.96, 0.99, 1.0, alpha * 0.92)
			for dir in DIAG_DIRS:
				draw_line(c + dir * inner_r, c + dir * outer_r, white_col, 1.8, true)

	if _kill_timer > 0.0:
		var kt: float = 1.0 - clampf(_kill_timer / maxf(_kill_duration, 0.01), 0.0, 1.0)
		var kease: float = 1.0 - pow(1.0 - kt, 2.6)
		var kalpha: float = clampf((1.0 - kt) * 1.2, 0.0, 1.0)
		var red_col: Color = Color(1.0, 0.26, 0.20, kalpha)
		var gold_accent: Color = Color(1.0, 0.84, 0.24, kalpha * (0.98 if _kill_was_crit else 0.88))

		draw_arc(c, lerpf(11.0, 27.0, kease), 0.0, TAU, 28, red_col, 2.2, true)
		draw_arc(c, lerpf(6.5, 16.5, kease), 0.0, TAU, 20, gold_accent, 1.6, true)

		var k_in: float = lerpf(12.0, 20.5, kease)
		var k_out: float = lerpf(19.0, 29.5, kease)
		for dir in DIAG_DIRS:
			draw_line(c + dir * k_in, c + dir * k_out, red_col, 2.8, true)
			draw_line(c + dir * (k_in + 1.5), c + dir * (k_in + 4.5), gold_accent, 1.6, true)

	if _melee_timer > 0.0:
		var mt: float = 1.0 - clampf(_melee_timer / maxf(_melee_duration, 0.01), 0.0, 1.0)
		var mease: float = 1.0 - pow(1.0 - mt, 2.4)
		var malpha: float = clampf((1.0 - mt) * 1.15, 0.0, 1.0)
		var slash_col: Color = Color(0.38, 0.94, 1.0, malpha) if _melee_empowered else Color(0.94, 0.98, 1.0, malpha * 0.92)
		var slash_r: float = lerpf(10.0, 26.0 if _melee_empowered else 19.0, mease)
		draw_arc(c, slash_r, deg_to_rad(-135.0), deg_to_rad(-25.0), 14, slash_col, 3.0 if _melee_empowered else 2.2, true)
		draw_arc(c, slash_r, deg_to_rad(45.0), deg_to_rad(155.0), 14, slash_col, 3.0 if _melee_empowered else 2.2, true)
		if _melee_empowered:
			var inner_gold: Color = Color(1.0, 0.86, 0.28, malpha * 0.95)
			draw_arc(c, lerpf(7.0, 19.0, mease), 0.0, TAU, 24, inner_gold, 1.8, true)
			var cut_dir: Vector2 = Vector2(0.70710678, -0.70710678)
			draw_line(c - cut_dir * lerpf(8.0, 18.0, mease), c + cut_dir * lerpf(8.0, 18.0, mease), slash_col, 2.4, true)
