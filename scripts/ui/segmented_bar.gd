class_name SegmentedBar
extends Control
## Barra táctica vectorial dibujada con segmentos inclinados (estilo hero-shooter).
## - Divide la vida cada 20 HP (o la Energía de Núcleo en bloques de carga).
## - Incluye estela suave de daño reciente (damage trail) y 0 asignaciones en _draw().
## - Se desactiva _process() cuando la estela ya alcanzó el valor actual (0 ms CPU).

@export var max_value: float = 220.0
@export var value: float = 220.0
@export var segment_value: float = 20.0
@export var segment_gap: float = 3.0
@export var skew_px: float = 5.0

@export var fill_color: Color = Color(0.22, 0.88, 0.54, 1.0)
@export var trail_color: Color = Color(1.0, 0.92, 0.65, 0.85)
@export var empty_color: Color = Color(0.08, 0.12, 0.17, 0.82)
@export var border_color: Color = Color(0.32, 0.52, 0.66, 0.45)

var _display_trail: float = 220.0
var _poly_buf: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	_poly_buf.resize(4)
	_display_trail = value
	set_process(false)
	queue_redraw()


func set_values(cur: float, mx: float) -> void:
	var new_max: float = maxf(mx, 1.0)
	var new_val: float = clampf(cur, 0.0, new_max)
	if is_equal_approx(new_val, value) and is_equal_approx(new_max, max_value):
		return

	if new_val > _display_trail or not is_equal_approx(new_max, max_value):
		_display_trail = new_val
	else:
		set_process(true)

	max_value = new_max
	value = new_val
	queue_redraw()


func set_fill_color(col: Color) -> void:
	if fill_color == col:
		return
	fill_color = col
	queue_redraw()


func _process(delta: float) -> void:
	if _display_trail > value:
		_display_trail = maxf(_display_trail - max_value * 0.45 * delta, value)
		queue_redraw()
		if _display_trail <= value:
			set_process(false)
	else:
		set_process(false)


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w <= 8.0 or h <= 4.0:
		return

	var seg_step: float = maxf(segment_value, 1.0)
	var seg_count: int = clampi(int(ceil(max_value / seg_step)), 2, 24)
	var usable_w: float = w - skew_px - float(seg_count - 1) * segment_gap
	var cell_w: float = maxf(usable_w / float(seg_count), 3.0)

	for i in range(seg_count):
		var seg_start_val: float = float(i) * seg_step
		var seg_end_val: float = minf(seg_start_val + seg_step, max_value)
		var seg_span: float = maxf(seg_end_val - seg_start_val, 0.001)

		var x0: float = float(i) * (cell_w + segment_gap)
		var x1: float = x0 + cell_w

		# Fondo del segmento
		_draw_skew_quad(x0, x1, h, empty_color)

		# Estela de daño reciente
		var trail_ratio: float = clampf((_display_trail - seg_start_val) / seg_span, 0.0, 1.0)
		if trail_ratio > 0.001:
			_draw_skew_quad(x0, x0 + cell_w * trail_ratio, h, trail_color)

		# Relleno actual
		var fill_ratio: float = clampf((value - seg_start_val) / seg_span, 0.0, 1.0)
		if fill_ratio > 0.001:
			_draw_skew_quad(x0, x0 + cell_w * fill_ratio, h, fill_color)
			# Brillo sutil superior para acabado táctico dibujado
			var hi_col: Color = Color(1.0, 1.0, 1.0, 0.18)
			_draw_skew_quad_top(x0, x0 + cell_w * fill_ratio, h * 0.34, hi_col)

		# Contorno ligero del segmento
		_draw_skew_outline(x0, x1, h, border_color)


func _draw_skew_quad(x0: float, x1: float, h: float, col: Color) -> void:
	_poly_buf[0] = Vector2(x0 + skew_px, 0.0)
	_poly_buf[1] = Vector2(x1 + skew_px, 0.0)
	_poly_buf[2] = Vector2(x1, h)
	_poly_buf[3] = Vector2(x0, h)
	draw_colored_polygon(_poly_buf, col)


func _draw_skew_quad_top(x0: float, x1: float, top_h: float, col: Color) -> void:
	var s_bot: float = skew_px * (1.0 - (top_h / maxf(size.y, 1.0)))
	_poly_buf[0] = Vector2(x0 + skew_px, 0.0)
	_poly_buf[1] = Vector2(x1 + skew_px, 0.0)
	_poly_buf[2] = Vector2(x1 + s_bot, top_h)
	_poly_buf[3] = Vector2(x0 + s_bot, top_h)
	draw_colored_polygon(_poly_buf, col)


func _draw_skew_outline(x0: float, x1: float, h: float, col: Color) -> void:
	var p0: Vector2 = Vector2(x0 + skew_px, 0.0)
	var p1: Vector2 = Vector2(x1 + skew_px, 0.0)
	var p2: Vector2 = Vector2(x1, h)
	var p3: Vector2 = Vector2(x0, h)
	draw_line(p0, p1, col, 1.0)
	draw_line(p1, p2, col, 1.0)
	draw_line(p2, p3, col, 1.0)
	draw_line(p3, p0, col, 1.0)
