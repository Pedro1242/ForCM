class_name TacticalCompass
extends Control
## Mini-brújula táctica superior ligera dibujada en un único Control (_draw()).
## - Muestra rumbos cardinales (N / E / S / O) e intercardinales + marcas cada 15°.
## - Muestra marcador de dirección hacia la Zona / Objetivo con tinte dinámico de control.
## - 0 TextureRect pesados y 0 asignaciones por fotograma; inactivo en modo --headless.

const HALF_FOV_RAD: float = deg_to_rad(80.0)
const TICK_STEP_DEG: int = 15
const TICK_COUNT: int = 24
const LABEL_BOX_W: float = 28.0

const BG_COLOR: Color = Color(0.035, 0.062, 0.105, 0.58)
const BORDER_COLOR: Color = Color(0.24, 0.78, 0.98, 0.30)
const RAIL_COLOR: Color = Color(0.24, 0.78, 0.98, 0.16)
const LUBBER_COLOR: Color = Color(0.92, 0.98, 1.0, 0.90)
const NORTH_COLOR: Color = Color(0.30, 0.92, 1.0, 1.0)
const CARDINAL_COLOR: Color = Color(0.88, 0.95, 1.0, 0.95)
const INTERCARDINAL_COLOR: Color = Color(0.64, 0.78, 0.90, 0.72)
const MINOR_TICK_COLOR: Color = Color(0.55, 0.72, 0.86, 0.34)
const OBJ_BACKING_COLOR: Color = Color(0.02, 0.04, 0.07, 0.88)
const OBJ_CORE_COLOR: Color = Color(0.96, 0.99, 1.0, 0.92)

var _player: Node3D = null
var _yaw_rad: float = 0.0
var _player_pos: Vector3 = Vector3.ZERO
var _has_objective: bool = false
var _objective_pos: Vector3 = Vector3.ZERO
var _objective_color: Color = Color(0.25, 0.90, 1.0, 1.0)
var _dirty: bool = true

var _font: Font = null
var _mark_radians: PackedFloat32Array = PackedFloat32Array()
var _mark_kinds: PackedInt32Array = PackedInt32Array() # 0=tick, 1=inter, 2=cardinal, 3=norte
var _mark_labels: PackedStringArray = PackedStringArray()
var _diamond_poly: PackedVector2Array = PackedVector2Array()
var _diamond_outer_poly: PackedVector2Array = PackedVector2Array()
var _lubber_poly: PackedVector2Array = PackedVector2Array()
var _arrow_poly: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = get_theme_default_font()
	if _font == null:
		_font = ThemeDB.fallback_font

	_diamond_poly.resize(4)
	_diamond_outer_poly.resize(4)
	_lubber_poly.resize(3)
	_arrow_poly.resize(3)

	_mark_radians.resize(TICK_COUNT)
	_mark_kinds.resize(TICK_COUNT)
	_mark_labels.resize(TICK_COUNT)

	for i in range(TICK_COUNT):
		var deg: int = i * TICK_STEP_DEG
		# En Godot: 0° (-Z) es Norte, 90° (+X) Este, 180° (+Z) Sur, 270° (-X) Oeste.
		_mark_radians[i] = wrapf(deg_to_rad(float(deg)), -PI, PI)
		match deg:
			0:
				_mark_kinds[i] = 3
				_mark_labels[i] = "N"
			45:
				_mark_kinds[i] = 1
				_mark_labels[i] = "NE"
			90:
				_mark_kinds[i] = 2
				_mark_labels[i] = "E"
			135:
				_mark_kinds[i] = 1
				_mark_labels[i] = "SE"
			180:
				_mark_kinds[i] = 2
				_mark_labels[i] = "S"
			225:
				_mark_kinds[i] = 1
				_mark_labels[i] = "SO"
			270:
				_mark_kinds[i] = 2
				_mark_labels[i] = "O"
			315:
				_mark_kinds[i] = 1
				_mark_labels[i] = "NO"
			_:
				_mark_kinds[i] = 0
				_mark_labels[i] = ""

	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	queue_redraw()


func set_player(player: Node3D) -> void:
	_player = player
	_dirty = true
	if DisplayServer.get_name() != "headless":
		queue_redraw()


func set_objective(world_pos: Vector3, color: Color = Color(0.25, 0.90, 1.0, 1.0), active: bool = true) -> void:
	var changed: bool = (
		_has_objective != active
		or not _objective_pos.is_equal_approx(world_pos)
		or _objective_color != color
	)
	_has_objective = active
	_objective_pos = world_pos
	_objective_color = color
	if changed:
		_dirty = true
		if DisplayServer.get_name() != "headless":
			queue_redraw()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	if get_tree().paused:
		return

	if is_instance_valid(_player):
		var fwd: Vector3 = -_player.global_transform.basis.z
		fwd.y = 0.0
		var new_yaw: float = _yaw_rad
		if fwd.length_squared() > 0.0001:
			new_yaw = atan2(fwd.x, -fwd.z)
		var new_pos: Vector3 = _player.global_position
		if (
			_dirty
			or absf(angle_difference(new_yaw, _yaw_rad)) > 0.0015
			or new_pos.distance_squared_to(_player_pos) > 0.0025
		):
			_yaw_rad = new_yaw
			_player_pos = new_pos
			_dirty = false
			queue_redraw()
	elif _dirty:
		_dirty = false
		queue_redraw()


func _draw() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var w: float = size.x
	var h: float = size.y
	if w <= 28.0 or h <= 14.0:
		return

	var cx: float = w * 0.5
	var usable_half_w: float = (w - 26.0) * 0.5
	var rail_y: float = h - 5.5

	# Fondo ligero y líneas tácticas horizontales
	draw_rect(Rect2(0.0, 0.0, w, h), BG_COLOR, true)
	draw_line(Vector2(0.0, 0.5), Vector2(w, 0.5), BORDER_COLOR, 1.0)
	draw_line(Vector2(0.0, h - 0.5), Vector2(w, h - 0.5), BORDER_COLOR, 1.0)
	draw_line(Vector2(8.0, rail_y), Vector2(w - 8.0, rail_y), RAIL_COLOR, 1.0)

	# Indicador central superior de rumbo actual
	_lubber_poly[0] = Vector2(cx - 3.5, 1.0)
	_lubber_poly[1] = Vector2(cx + 3.5, 1.0)
	_lubber_poly[2] = Vector2(cx, 5.0)
	draw_colored_polygon(_lubber_poly, LUBBER_COLOR)

	# Cinta de rumbos N / E / S / O y marcas cada 15°
	for i in range(TICK_COUNT):
		var delta: float = wrapf(_mark_radians[i] - _yaw_rad, -PI, PI)
		if absf(delta) > HALF_FOV_RAD:
			continue
		var nx: float = delta / HALF_FOV_RAD
		var px: float = cx + nx * usable_half_w
		var edge_alpha: float = clampf((1.0 - absf(nx)) / 0.18, 0.0, 1.0)
		if edge_alpha <= 0.02:
			continue

		var kind: int = _mark_kinds[i]
		if kind == 0:
			var tc: Color = MINOR_TICK_COLOR
			tc.a *= edge_alpha
			draw_line(Vector2(px, 2.0), Vector2(px, 5.0), tc, 1.0)
			continue

		var label_txt: String = _mark_labels[i]
		var col: Color
		var fsize: int
		var tick_len: float
		if kind == 3:
			col = NORTH_COLOR
			fsize = 12
			tick_len = 5.5
		elif kind == 2:
			col = CARDINAL_COLOR
			fsize = 12
			tick_len = 5.5
		else:
			col = INTERCARDINAL_COLOR
			fsize = 9
			tick_len = 4.5
		col.a *= edge_alpha

		draw_line(Vector2(px, 1.5), Vector2(px, tick_len), col, 1.4 if kind >= 2 else 1.0)
		if _font:
			draw_string(
				_font,
				Vector2(px - LABEL_BOX_W * 0.5, 14.5 if kind >= 2 else 13.5),
				label_txt,
				HORIZONTAL_ALIGNMENT_CENTER,
				LABEL_BOX_W,
				fsize,
				col
			)

	# Marcador de dirección hacia la Zona / Objetivo en el riel inferior
	if _has_objective:
		var to_obj: Vector3 = _objective_pos - _player_pos
		to_obj.y = 0.0
		var ox: float = cx
		var off_tape_dir: int = 0

		if to_obj.length_squared() > 0.09:
			var obj_bearing: float = atan2(to_obj.x, -to_obj.z)
			var obj_delta: float = wrapf(obj_bearing - _yaw_rad, -PI, PI)
			if obj_delta < -HALF_FOV_RAD:
				off_tape_dir = -1
			elif obj_delta > HALF_FOV_RAD:
				off_tape_dir = 1
			var clamped_ratio: float = clampf(obj_delta / HALF_FOV_RAD, -1.0, 1.0)
			ox = cx + clamped_ratio * usable_half_w

		_draw_diamond(Vector2(ox, rail_y), 5.6, OBJ_BACKING_COLOR, _diamond_outer_poly)
		_draw_diamond(Vector2(ox, rail_y), 4.0, _objective_color, _diamond_poly)
		draw_circle(Vector2(ox, rail_y), 1.3, OBJ_CORE_COLOR)

		if off_tape_dir != 0:
			var tip_x: float = ox + float(off_tape_dir) * 8.5
			var base_x: float = ox + float(off_tape_dir) * 5.0
			_arrow_poly[0] = Vector2(tip_x, rail_y)
			_arrow_poly[1] = Vector2(base_x, rail_y - 3.0)
			_arrow_poly[2] = Vector2(base_x, rail_y + 3.0)
			draw_colored_polygon(_arrow_poly, _objective_color)


func _draw_diamond(center: Vector2, r: float, col: Color, buf: PackedVector2Array) -> void:
	buf[0] = Vector2(center.x, center.y - r)
	buf[1] = Vector2(center.x + r, center.y)
	buf[2] = Vector2(center.x, center.y + r)
	buf[3] = Vector2(center.x - r, center.y)
	draw_colored_polygon(buf, col)
