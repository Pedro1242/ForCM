class_name TouchControlsLayer
extends CanvasLayer
## Capa Modular de Controles Táctiles Competitivos (Bloque 6B).
## - Activación automática en pantallas táctiles + simulación en PC (SettingsManager.simulate_touch_controls).
## - Multitáctil real por índice de dedo (event.index): moverse, girar cámara, disparar (con Drag-to-Aim)
##   y saltar/deslizar simultáneamente sin robos de foco.
## - Presets rápidos (2 Pulgares / 4 Dedos Claw), escala, opacidad y editor drag-and-drop persistente.
## - Presupuesto iGPU/Android: 0 new() por frame, dibujo vectorial limpio en 1 Control + iconos SVG.

signal pause_requested()
signal edit_mode_closed()

const PRESET_TWO_THUMBS: Dictionary = {
	"fire_right": Vector2(0.86, 0.72),
	"ads": Vector2(0.74, 0.79),
	"jump": Vector2(0.91, 0.50),
	"slide": Vector2(0.79, 0.57),
	"reload": Vector2(0.76, 0.89),
	"melee": Vector2(0.69, 0.67),
	"ability": Vector2(0.88, 0.29),
	"fire_left": Vector2(0.11, 0.34),
	"pause": Vector2(0.045, 0.085),
}

const PRESET_FOUR_FINGER_CLAW: Dictionary = {
	"fire_left": Vector2(0.12, 0.24),
	"ads": Vector2(0.88, 0.24),
	"fire_right": Vector2(0.87, 0.73),
	"jump": Vector2(0.77, 0.36),
	"slide": Vector2(0.76, 0.56),
	"reload": Vector2(0.72, 0.77),
	"melee": Vector2(0.79, 0.84),
	"ability": Vector2(0.88, 0.48),
	"pause": Vector2(0.045, 0.085),
}

const BASE_RADII: Dictionary = {
	"fire_right": 44.0,
	"fire_left": 38.0,
	"ads": 31.0,
	"jump": 32.0,
	"slide": 30.0,
	"reload": 26.0,
	"melee": 26.0,
	"ability": 34.0,
	"pause": 22.0,
}

const BUTTON_ICON_PATHS: Dictionary = {
	"fire_right": "res://assets/ui/icons/touch_fire.svg",
	"fire_left": "res://assets/ui/icons/touch_fire.svg",
	"ads": "res://assets/ui/icons/touch_ads.svg",
	"jump": "res://assets/ui/icons/touch_jump.svg",
	"slide": "res://assets/ui/icons/touch_slide.svg",
	"reload": "res://assets/ui/icons/touch_reload.svg",
	"melee": "res://assets/ui/icons/touch_melee.svg",
	"ability": "res://assets/ui/icons/core.svg",
	"pause": "res://assets/ui/icons/touch_pause.svg",
}

var _button_icons: Dictionary = {}

const BUTTON_LABELS: Dictionary = {
	"fire_right": "FUEGO",
	"fire_left": "CLAW",
	"ads": "ADS",
	"jump": "SALTO",
	"slide": "SLIDE",
	"reload": "REC",
	"melee": "MELEE",
	"ability": "NÚCLEO",
	"pause": "",
}

const JOY_BASE_NORM: Vector2 = Vector2(0.15, 0.72)
const JOY_MAX_RADIUS: float = 64.0
const MOUSE_VIRTUAL_INDEX: int = -1

@onready var canvas: Control = $TouchCanvas
@onready var edit_bar: PanelContainer = $EditBar
@onready var btn_save_layout: Button = $EditBar/Margin/Row/BtnSaveLayout
@onready var btn_reset_layout: Button = $EditBar/Margin/Row/BtnResetLayout
@onready var btn_cancel_layout: Button = $EditBar/Margin/Row/BtnCancelLayout

var _bound_player: PlayerController = null
var _combat_hidden: bool = false
var _edit_mode: bool = false
var _button_positions: Dictionary = {} # key -> Vector2 (normalizado 0..1)
var _button_pressed: Dictionary = {}   # key -> bool

# Seguimiento multitáctil estricto por índice de dedo (event.index)
var _joy_touch_id: int = -999
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_knob: Vector2 = Vector2.ZERO
var _joy_sprint_lock: bool = false

var _look_touch_id: int = -999
var _right_fire_touch_id: int = -999
var _left_fire_touch_id: int = -999
var _ads_touch_id: int = -999
var _ads_toggled_on: bool = false
var _mouse_down_sim: bool = false

# Estado de arrastre en modo edición de layout
var _drag_edit_key: String = ""
var _drag_edit_touch_id: int = -999

# Estado visual de habilidad de núcleo (sin asignaciones)
var _core_ratio: float = 0.0
var _core_pulse_t: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 15

	if canvas:
		canvas.draw.connect(_on_canvas_draw)
	if edit_bar:
		edit_bar.visible = false
	if btn_save_layout:
		btn_save_layout.pressed.connect(_on_save_layout_pressed)
	if btn_reset_layout:
		btn_reset_layout.pressed.connect(_on_reset_layout_pressed)
	if btn_cancel_layout:
		btn_cancel_layout.pressed.connect(_on_cancel_layout_pressed)

	if DisplayServer.get_name() != "headless":
		for k in BUTTON_ICON_PATHS.keys():
			_button_icons[k] = load(str(BUTTON_ICON_PATHS[k])) as Texture2D

	SettingsManager.touch_settings_changed.connect(_on_touch_settings_changed)
	_reload_layout_from_settings()
	_refresh_visibility()


func bind_to_player(player: PlayerController) -> void:
	_bound_player = player
	if player:
		player.core_energy_changed.connect(_on_player_core_changed)
		player.respawn_state_changed.connect(_on_player_respawn_changed)
		_on_player_core_changed(player.get_core_energy(), player.get_max_core_energy())


func set_combat_hidden(hidden: bool) -> void:
	_combat_hidden = hidden
	if hidden:
		_release_all_touches()
	_refresh_visibility()


func enter_layout_edit_mode() -> void:
	if not SettingsManager.is_touch_ui_enabled():
		SettingsManager.set_simulate_touch_controls(true)
	_release_all_touches()
	_edit_mode = true
	_drag_edit_key = ""
	_drag_edit_touch_id = -999
	if edit_bar:
		edit_bar.visible = true
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if canvas:
		canvas.queue_redraw()


func _exit_edit_mode(save_changes: bool) -> void:
	if save_changes:
		SettingsManager.save_touch_custom_positions(_button_positions)
	else:
		_reload_layout_from_settings()
	_edit_mode = false
	_drag_edit_key = ""
	_drag_edit_touch_id = -999
	if edit_bar:
		edit_bar.visible = false
	get_tree().paused = false
	_refresh_visibility()
	edit_mode_closed.emit()


func _on_save_layout_pressed() -> void:
	_exit_edit_mode(true)


func _on_reset_layout_pressed() -> void:
	SettingsManager.reset_touch_custom_positions()
	_reload_layout_from_settings()
	if canvas:
		canvas.queue_redraw()


func _on_cancel_layout_pressed() -> void:
	_exit_edit_mode(false)


func _on_touch_settings_changed() -> void:
	_reload_layout_from_settings()
	_refresh_visibility()
	if is_instance_valid(_bound_player) and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if SettingsManager.is_touch_ui_enabled() else Input.MOUSE_MODE_CAPTURED


func _reload_layout_from_settings() -> void:
	var base_preset: Dictionary = (
		PRESET_FOUR_FINGER_CLAW
		if SettingsManager.touch_layout_preset == SettingsManager.TouchLayoutPreset.FOUR_FINGER_CLAW
		else PRESET_TWO_THUMBS
	)
	_button_positions.clear()
	for k in base_preset.keys():
		_button_positions[k] = base_preset[k]
		if not _button_pressed.has(k):
			_button_pressed[k] = false

	for ck in SettingsManager.touch_custom_positions.keys():
		var val: Variant = SettingsManager.touch_custom_positions[ck]
		if val is Vector2 and _button_positions.has(ck):
			_button_positions[ck] = val


func _refresh_visibility() -> void:
	if _edit_mode:
		visible = true
		if canvas:
			canvas.queue_redraw()
		return
	var should_show: bool = (
		SettingsManager.is_touch_ui_enabled()
		and not _combat_hidden
		and not NetworkManager.is_dedicated_server()
	)
	visible = should_show
	if not should_show:
		_release_all_touches()
	elif canvas:
		canvas.queue_redraw()


func _on_player_core_changed(cur_e: float, max_e: float) -> void:
	_core_ratio = clampf(cur_e / maxf(max_e, 1.0), 0.0, 1.0)
	if visible and canvas:
		canvas.queue_redraw()


func _on_player_respawn_changed(is_dead: bool, _rem: float, _tot: float, _killer: String) -> void:
	if is_dead:
		_release_all_touches()
	if canvas:
		canvas.queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	if _core_ratio >= 0.995 and not get_tree().paused:
		_core_pulse_t += delta * 5.5
		if canvas:
			canvas.queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return

	# Modo edición de layout (arrastrar botones para personalizar posiciones).
	if _edit_mode:
		_handle_edit_mode_input(event)
		return

	if get_tree().paused or not is_instance_valid(_bound_player) or not _bound_player.is_alive():
		return

	# 1. Eventos táctiles reales (Android / pantallas táctiles).
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			_handle_touch_down(st.index, st.position)
		else:
			_handle_touch_up(st.index)
		get_viewport().set_input_as_handled()
		return

	if event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		_handle_touch_drag(sd.index, sd.position, sd.relative)
		get_viewport().set_input_as_handled()
		return

	# 2. Simulación en PC con ratón cuando SettingsManager.simulate_touch_controls == true.
	if SettingsManager.simulate_touch_controls and not DisplayServer.is_touchscreen_available():
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_mouse_down_sim = true
					_handle_touch_down(MOUSE_VIRTUAL_INDEX, mb.position)
				else:
					_mouse_down_sim = false
					_handle_touch_up(MOUSE_VIRTUAL_INDEX)
				get_viewport().set_input_as_handled()
		elif event is InputEventMouseMotion and _mouse_down_sim:
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			_handle_touch_drag(MOUSE_VIRTUAL_INDEX, mm.position, mm.relative)
			get_viewport().set_input_as_handled()


func _handle_edit_mode_input(event: InputEvent) -> void:
	# Dejamos pasar clics sobre la barra superior de Guardar/Restablecer/Cancelar.
	if edit_bar and edit_bar.visible:
		var bar_rect: Rect2 = edit_bar.get_global_rect()
		if event is InputEventMouseButton and bar_rect.has_point((event as InputEventMouseButton).position):
			return
		if event is InputEventScreenTouch and bar_rect.has_point((event as InputEventScreenTouch).position):
			return

	var vp_size: Vector2 = _get_vp_size()
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed and _drag_edit_key.is_empty():
			var hit_k: String = _hit_test_button(st.position)
			if not hit_k.is_empty():
				_drag_edit_key = hit_k
				_drag_edit_touch_id = st.index
		elif not st.pressed and st.index == _drag_edit_touch_id:
			_drag_edit_key = ""
			_drag_edit_touch_id = -999
		if canvas:
			canvas.queue_redraw()
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		if sd.index == _drag_edit_touch_id and not _drag_edit_key.is_empty():
			_button_positions[_drag_edit_key] = Vector2(
				clampf(sd.position.x / maxf(vp_size.x, 1.0), 0.04, 0.96),
				clampf(sd.position.y / maxf(vp_size.y, 1.0), 0.08, 0.92)
			)
			if canvas:
				canvas.queue_redraw()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var hit_k: String = _hit_test_button(mb.position)
				if not hit_k.is_empty():
					_drag_edit_key = hit_k
					_drag_edit_touch_id = MOUSE_VIRTUAL_INDEX
			else:
				_drag_edit_key = ""
				_drag_edit_touch_id = -999
			if canvas:
				canvas.queue_redraw()
	elif event is InputEventMouseMotion and _drag_edit_touch_id == MOUSE_VIRTUAL_INDEX and not _drag_edit_key.is_empty():
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_button_positions[_drag_edit_key] = Vector2(
			clampf(mm.position.x / maxf(vp_size.x, 1.0), 0.04, 0.96),
			clampf(mm.position.y / maxf(vp_size.y, 1.0), 0.08, 0.92)
		)
		if canvas:
			canvas.queue_redraw()


func _handle_touch_down(idx: int, pos: Vector2) -> void:
	var hit_key: String = _hit_test_button(pos)
	if not hit_key.is_empty():
		_button_pressed[hit_key] = true
		match hit_key:
			"pause":
				_button_pressed[hit_key] = false
				_release_all_touches()
				pause_requested.emit()
			"fire_right":
				_right_fire_touch_id = idx
				_update_player_firing()
			"fire_left":
				_left_fire_touch_id = idx
				_update_player_firing()
			"ads":
				if SettingsManager.touch_ads_toggle:
					_ads_toggled_on = not _ads_toggled_on
					_bound_player.set_touch_ads(_ads_toggled_on)
				else:
					_ads_touch_id = idx
					_bound_player.set_touch_ads(true)
			"jump":
				_bound_player.trigger_touch_jump()
				SettingsManager.trigger_haptic(12, 0.25)
			"slide":
				_bound_player.trigger_touch_slide()
				SettingsManager.trigger_haptic(14, 0.30)
			"reload":
				_bound_player.trigger_touch_reload()
				SettingsManager.trigger_haptic(14, 0.25)
			"melee":
				_bound_player.trigger_touch_melee()
				SettingsManager.trigger_haptic(22, 0.45)
			"ability":
				_bound_player.trigger_touch_ability()
				SettingsManager.trigger_haptic(34, 0.70)
		if canvas:
			canvas.queue_redraw()
		return

	var vp_size: Vector2 = _get_vp_size()
	# Mitad izquierda libre -> joystick flotante virtual.
	if pos.x < vp_size.x * 0.45 and _joy_touch_id == -999:
		_joy_touch_id = idx
		_joy_origin = pos
		_joy_knob = pos
		_joy_sprint_lock = false
		_bound_player.set_touch_move_input(Vector2.ZERO, false)
	# Mitad derecha libre -> giro fluido de cámara.
	elif pos.x >= vp_size.x * 0.45 and _look_touch_id == -999:
		_look_touch_id = idx

	if canvas:
		canvas.queue_redraw()


func _handle_touch_drag(idx: int, pos: Vector2, relative: Vector2) -> void:
	if idx == _joy_touch_id:
		var delta_v: Vector2 = pos - _joy_origin
		var max_r: float = JOY_MAX_RADIUS * SettingsManager.touch_scale
		# Zona superior de bloqueo de Sprint automático al empujar arriba.
		_joy_sprint_lock = delta_v.y < -max_r * 0.85 and absf(delta_v.x) < max_r * 0.72
		var clamped: Vector2 = delta_v.limit_length(max_r)
		_joy_knob = _joy_origin + clamped
		var raw_vec: Vector2 = clamped / maxf(max_r, 1.0)
		var mag: float = raw_vec.length()
		var dz: float = clampf(SettingsManager.touch_joystick_deadzone, 0.04, 0.30)
		var norm_vec: Vector2 = Vector2.ZERO
		if mag > dz:
			var scaled_mag: float = clampf((mag - dz) / maxf(1.0 - dz, 0.05), 0.0, 1.0)
			norm_vec = (raw_vec / mag) * scaled_mag
		_bound_player.set_touch_move_input(norm_vec, _joy_sprint_lock)
		if canvas:
			canvas.queue_redraw()
		return

	# Drag-to-Aim en el botón de disparo derecho O arrastre en zona de cámara derecha.
	if idx == _right_fire_touch_id or idx == _look_touch_id:
		_bound_player.apply_touch_look(relative)


func _handle_touch_up(idx: int) -> void:
	if idx == _joy_touch_id:
		_joy_touch_id = -999
		_joy_sprint_lock = false
		if is_instance_valid(_bound_player):
			_bound_player.set_touch_move_input(Vector2.ZERO, false)

	if idx == _look_touch_id:
		_look_touch_id = -999

	if idx == _right_fire_touch_id:
		_right_fire_touch_id = -999
		_button_pressed["fire_right"] = false
		_update_player_firing()

	if idx == _left_fire_touch_id:
		_left_fire_touch_id = -999
		_button_pressed["fire_left"] = false
		_update_player_firing()

	if idx == _ads_touch_id:
		_ads_touch_id = -999
		_button_pressed["ads"] = false
		if is_instance_valid(_bound_player) and not SettingsManager.touch_ads_toggle:
			_bound_player.set_touch_ads(false)

	for one_shot_k in ["jump", "slide", "reload", "melee", "ability"]:
		_button_pressed[one_shot_k] = false

	if canvas:
		canvas.queue_redraw()


func _update_player_firing() -> void:
	if not is_instance_valid(_bound_player):
		return
	var any_fire: bool = (_right_fire_touch_id != -999) or (_left_fire_touch_id != -999)
	_bound_player.set_touch_firing(any_fire)


func _release_all_touches() -> void:
	_joy_touch_id = -999
	_joy_sprint_lock = false
	_look_touch_id = -999
	_right_fire_touch_id = -999
	_left_fire_touch_id = -999
	_ads_touch_id = -999
	_ads_toggled_on = false
	_mouse_down_sim = false
	for k in _button_pressed.keys():
		_button_pressed[k] = false
	if is_instance_valid(_bound_player):
		_bound_player.reset_touch_inputs()


func _is_button_visible(key: String) -> bool:
	if key == "fire_left":
		return (
			SettingsManager.touch_left_fire_enabled
			or SettingsManager.touch_layout_preset == SettingsManager.TouchLayoutPreset.FOUR_FINGER_CLAW
			or _edit_mode
		)
	return true


func _get_vp_size() -> Vector2:
	return get_viewport().get_visible_rect().size


func _get_button_screen_center(key: String) -> Vector2:
	var vp: Vector2 = _get_vp_size()
	var norm: Vector2 = _button_positions.get(key, Vector2(0.5, 0.5))
	return Vector2(norm.x * vp.x, norm.y * vp.y)


func _get_button_radius(key: String) -> float:
	return float(BASE_RADII.get(key, 30.0)) * SettingsManager.touch_scale


func _hit_test_button(pos: Vector2) -> String:
	for k in _button_positions.keys():
		if not _is_button_visible(k):
			continue
		var center: Vector2 = _get_button_screen_center(k)
		var r: float = _get_button_radius(k) * 1.12
		if pos.distance_squared_to(center) <= r * r:
			return str(k)
	return ""


# ===========================================================================
# Dibujo Vectorial Ligero (1 solo CanvasItem, 0 asignaciones en runtime)
# ===========================================================================
func _on_canvas_draw() -> void:
	if canvas == null:
		return
	var alpha: float = 0.95 if _edit_mode else SettingsManager.touch_opacity
	var vp: Vector2 = _get_vp_size()
	var font: Font = ThemeDB.fallback_font

	# 1. Joystick virtual izquierdo (base flotante + indicador superior de Sprint Lock).
	var joy_r: float = JOY_MAX_RADIUS * SettingsManager.touch_scale
	var joy_center: Vector2 = _joy_origin if _joy_touch_id != -999 else Vector2(JOY_BASE_NORM.x * vp.x, JOY_BASE_NORM.y * vp.y)
	var joy_knob_pos: Vector2 = _joy_knob if _joy_touch_id != -999 else joy_center

	canvas.draw_circle(joy_center, joy_r, Color(0.05, 0.09, 0.15, 0.34 * alpha))
	canvas.draw_arc(joy_center, joy_r, 0.0, TAU, 32, Color(0.24, 0.84, 1.0, 0.65 * alpha), 2.0, true)

	# Zona superior de Sprint Lock cuando el joystick está en uso
	if _joy_touch_id != -999 or _edit_mode:
		var sprint_pos: Vector2 = joy_center + Vector2(0.0, -joy_r - 22.0)
		var sprint_col: Color = Color(0.32, 0.96, 0.62, 0.95 * alpha) if _joy_sprint_lock else Color(0.7, 0.86, 0.96, 0.55 * alpha)
		canvas.draw_circle(sprint_pos, 15.0 * SettingsManager.touch_scale, Color(0.06, 0.12, 0.2, 0.55 * alpha))
		canvas.draw_arc(sprint_pos, 15.0 * SettingsManager.touch_scale, 0.0, TAU, 20, sprint_col, 2.0, true)
		if font:
			canvas.draw_string_outline(font, sprint_pos + Vector2(-18.0, 4.0), "SPRINT", HORIZONTAL_ALIGNMENT_CENTER, 36.0, 9, 3, Color(0.02, 0.04, 0.08, 0.9 * alpha))
			canvas.draw_string(font, sprint_pos + Vector2(-18.0, 4.0), "SPRINT", HORIZONTAL_ALIGNMENT_CENTER, 36.0, 9, sprint_col)

	var knob_col: Color = Color(0.32, 0.94, 1.0, 0.85 * alpha) if _joy_touch_id != -999 else Color(0.72, 0.88, 0.98, 0.5 * alpha)
	canvas.draw_circle(joy_knob_pos, 24.0 * SettingsManager.touch_scale, knob_col)

	# 2. Botones de acción con iconos SVG vectoriales.
	for k in _button_positions.keys():
		if not _is_button_visible(k):
			continue
		var center: Vector2 = _get_button_screen_center(k)
		var r: float = _get_button_radius(k)
		var is_down: bool = bool(_button_pressed.get(k, false)) or (k == "ads" and _ads_toggled_on) or (k == _drag_edit_key)

		var accent: Color = Color(0.24, 0.86, 1.0, alpha)
		if k == "fire_right" or k == "fire_left":
			accent = Color(1.0, 0.45, 0.22, alpha)
		elif k == "ability":
			if _core_ratio >= 0.995:
				var pulse: float = 0.5 + 0.5 * sin(_core_pulse_t)
				accent = Color(1.0, 0.84, 0.25, alpha).lerp(Color(1.0, 1.0, 1.0, alpha), pulse * 0.45)
			else:
				accent = Color(0.26, 0.86, 1.0, alpha)
		elif k == "pause":
			accent = Color(0.78, 0.88, 0.96, alpha * 0.85)

		var bg_col: Color = Color(accent.r * 0.35, accent.g * 0.35, accent.b * 0.35, (0.68 if is_down else 0.36) * alpha)
		canvas.draw_circle(center, r, bg_col)
		canvas.draw_arc(center, r, 0.0, TAU, 32, accent, 2.5 if is_down else 1.8, true)

		# Anillo de progreso radial en el botón de Habilidad de Núcleo
		if k == "ability":
			var start_a: float = -PI * 0.5
			var end_a: float = start_a + TAU * _core_ratio
			canvas.draw_arc(center, r + 4.0, start_a, end_a, 32, accent, 3.2, true)

		# Icono SVG centrado
		var tex: Texture2D = _button_icons.get(k, null) as Texture2D
		if tex:
			var ic_size: float = r * 1.05
			var rect: Rect2 = Rect2(center - Vector2(ic_size * 0.5, ic_size * 0.5), Vector2(ic_size, ic_size))
			canvas.draw_texture_rect(tex, rect, false, Color(1.0, 1.0, 1.0, alpha))

		# Etiqueta sutil debajo en modo edición (o en botones clave) con contorno oscuro legible
		var lbl: String = str(BUTTON_LABELS.get(k, ""))
		if font and not lbl.is_empty() and (_edit_mode or k == "ability"):
			var lbl_pos: Vector2 = center + Vector2(-28.0, r + 14.0)
			canvas.draw_string_outline(font, lbl_pos, lbl, HORIZONTAL_ALIGNMENT_CENTER, 56.0, 10, 3, Color(0.02, 0.04, 0.08, 0.94 * alpha))
			canvas.draw_string(font, lbl_pos, lbl, HORIZONTAL_ALIGNMENT_CENTER, 56.0, 10, Color(0.95, 0.98, 1.0, 0.95 * alpha))
