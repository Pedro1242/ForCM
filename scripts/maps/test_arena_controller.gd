extends Node3D
## Controlador del campo de pruebas táctico (Milestone 2).
## - Construye el NavigationMesh de la arena al iniciar (compatible con --headless).
## - Conecta Player -> HUD y recarga Energía de Núcleo dentro de la Zona de Objetivo.
## - Permite probar los 4 Operadores al vuelo (teclas 1–4), recarga instantánea de Núcleo (F4)
##   y dificultad de bots con tiempo de reacción humano (F6: 450 / 300 / 200 ms).

const OPERATORS: Array[OperatorData] = [
	preload("res://data/operators/vektor.tres"),
	preload("res://data/operators/bastion.tres"),
	preload("res://data/operators/wraith.tres"),
	preload("res://data/operators/volt.tres"),
]

const DIFF_LABELS: Dictionary = {
	BotController.Difficulty.EASY: "FÁCIL (Reacción 450 ms)",
	BotController.Difficulty.NORMAL: "NORMAL (Reacción 300 ms)",
	BotController.Difficulty.HARD: "DIFÍCIL (Reacción 200 ms)",
}

@onready var nav_region: NavigationRegion3D = $ArenaNavRegion
@onready var player: PlayerController = $Player
@onready var hud: HUDController = $HUD
@onready var touch_controls: TouchControlsLayer = get_node_or_null("TouchControlsLayer") as TouchControlsLayer
@onready var pause_menu: PauseSettingsMenu = get_node_or_null("PauseSettingsMenu") as PauseSettingsMenu
@onready var objective_zone: Area3D = $ObjectiveZone

var _player_in_zone: bool = false
var _bot_difficulty: int = BotController.Difficulty.NORMAL
var _last_callout_ms: int = 0

# P4-03: Panel táctico del Campo de Tiro (DPS en tiempo real + precisión, 0 asignaciones en combate)
const DPS_WINDOW_SEC: float = 3.0
const DPS_RING_SIZE: int = 48
var _dps_times: PackedFloat32Array = PackedFloat32Array()
var _dps_damages: PackedFloat32Array = PackedFloat32Array()
var _dps_head: int = 0
var _range_clock: float = 0.0
var _range_ui_timer: float = 0.0
var _range_layer: CanvasLayer = null
var _range_metrics_label: Label = null
var _peak_dps: float = 0.0


func _ready() -> void:
	if nav_region:
		nav_region.bake_navigation_mesh(false)

	if hud and player:
		hud.bind_to_player(player)
		hud.set_sandbox_hint_visible(true)
		if objective_zone:
			hud.set_compass_objective(objective_zone.global_position, Color(0.25, 0.90, 1.0), true)
	if player:
		player.hit_confirmed.connect(_on_player_hit_confirmed)
	_init_range_panel()
	if touch_controls and player:
		touch_controls.bind_to_player(player)
	if touch_controls and pause_menu:
		touch_controls.pause_requested.connect(pause_menu.toggle_menu)
		pause_menu.edit_touch_layout_requested.connect(touch_controls.enter_layout_edit_mode)

	if objective_zone:
		objective_zone.body_entered.connect(_on_zone_entered)
		objective_zone.body_exited.connect(_on_zone_exited)

	_apply_difficulty_to_all_bots()
	for node in get_tree().get_nodes_in_group("bots"):
		if node is BotController:
			var b: BotController = node as BotController
			b.bot_died.connect(_on_arena_bot_died)
			b.tactical_callout.connect(_on_arena_bot_callout)
	AudioManager.play_music(&"combat")


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event as InputEventKey
	if not key_ev.pressed or key_ev.echo or player == null:
		return

	match key_ev.keycode:
		KEY_1:
			_switch_player_operator(0)
		KEY_2:
			_switch_player_operator(1)
		KEY_3:
			_switch_player_operator(2)
		KEY_4:
			_switch_player_operator(3)
		KEY_F4:
			player.add_core_energy(player.get_max_core_energy())
			if hud:
				hud.show_banner("NÚCLEO AL 100% — PULSA [Q]", Color(0.25, 0.92, 1.0), 1.6)
		KEY_F6:
			_bot_difficulty = (_bot_difficulty + 1) % 3
			_apply_difficulty_to_all_bots()
			if hud:
				hud.show_banner("IA BOTS: %s" % DIFF_LABELS.get(_bot_difficulty, "NORMAL"), Color(1.0, 0.82, 0.25), 2.0)
		KEY_F7:
			_reset_range_targets_and_dps()


func _switch_player_operator(index: int) -> void:
	if index < 0 or index >= OPERATORS.size():
		return
	var op: OperatorData = OPERATORS[index]
	player.set_operator_data(op, true)
	if hud:
		var ab_name: String = op.core_ability.display_name if op.core_ability else ""
		hud.show_banner("OPERADOR: %s (%s)" % [op.display_name.to_upper(), ab_name], op.accent_color.lerp(Color.WHITE, 0.35), 2.0)


func _apply_difficulty_to_all_bots() -> void:
	for node in get_tree().get_nodes_in_group("bots"):
		if node is BotController:
			var bot: BotController = node as BotController
			bot.difficulty = _bot_difficulty as BotController.Difficulty
			if objective_zone:
				bot.objective_position = objective_zone.global_position


func _physics_process(delta: float) -> void:
	_range_clock += delta
	if _player_in_zone and player and player.is_alive():
		player.reward_objective_tick(delta)
	if _range_metrics_label != null:
		_range_ui_timer += delta
		if _range_ui_timer >= 0.12:
			_range_ui_timer = 0.0
			_refresh_range_panel_text()


func _init_range_panel() -> void:
	_dps_times.resize(DPS_RING_SIZE)
	_dps_damages.resize(DPS_RING_SIZE)
	for i in range(DPS_RING_SIZE):
		_dps_times[i] = -999.0
		_dps_damages[i] = 0.0
	if DisplayServer.get_name() == "headless":
		return

	_range_layer = CanvasLayer.new()
	_range_layer.name = "RangeTelemetryLayer"
	_range_layer.layer = 12
	add_child(_range_layer)

	var panel: PanelContainer = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.offset_left = 16.0
	panel.offset_top = 64.0
	panel.offset_right = 336.0
	panel.offset_bottom = 148.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.062, 0.105, 0.82)
	sb.border_color = Color(0.24, 0.82, 1.0, 0.65)
	sb.border_width_left = 3
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", sb)
	_range_layer.add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)

	var header: Label = Label.new()
	header.text = "CAMPO DE TIRO — TELEMETRÍA EN VIVO"
	header.modulate = Color(0.32, 0.92, 1.0)
	header.add_theme_font_size_override("font_size", 11)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(header)

	_range_metrics_label = Label.new()
	_range_metrics_label.add_theme_font_size_override("font_size", 12)
	_range_metrics_label.modulate = Color(0.92, 0.97, 1.0)
	_range_metrics_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_range_metrics_label)

	var hint: Label = Label.new()
	hint.text = "[1-4] Agente • [F4] Núcleo • [F6] IA • [F7] Reiniciar"
	hint.modulate = Color(0.72, 0.84, 0.94)
	hint.add_theme_font_size_override("font_size", 10)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(hint)

	_refresh_range_panel_text()


func _on_player_hit_confirmed(_target: Node, damage: float, _is_headshot: bool, _hit_pos: Vector3) -> void:
	_dps_times[_dps_head] = _range_clock
	_dps_damages[_dps_head] = damage
	_dps_head = (_dps_head + 1) % DPS_RING_SIZE


func _refresh_range_panel_text() -> void:
	if _range_metrics_label == null:
		return
	var cutoff: float = _range_clock - DPS_WINDOW_SEC
	var dmg_sum: float = 0.0
	var earliest: float = _range_clock
	var hits_in_win: int = 0
	for i in range(DPS_RING_SIZE):
		var t: float = _dps_times[i]
		if t >= cutoff and t > 0.0:
			dmg_sum += _dps_damages[i]
			if t < earliest:
				earliest = t
			hits_in_win += 1
	var elapsed: float = maxf(_range_clock - earliest, 0.5) if hits_in_win > 1 else 1.0
	var live_dps: float = dmg_sum / minf(elapsed, DPS_WINDOW_SEC) if hits_in_win > 0 else 0.0
	if live_dps > _peak_dps:
		_peak_dps = live_dps

	var tel: Dictionary = player.get_combat_telemetry() if is_instance_valid(player) else {}
	var acc: float = float(tel.get("accuracy_pct", 0.0))
	var hs: int = int(tel.get("headshots", 0))
	var tot_dmg: int = int(tel.get("total_damage", 0))
	_range_metrics_label.text = "DPS: %d (Máx %d)  •  Precisión: %.0f%%\nDaño: %d  •  Headshots: %d" % [
		int(round(live_dps)),
		int(round(_peak_dps)),
		acc,
		tot_dmg,
		hs,
	]


func _reset_range_targets_and_dps() -> void:
	_peak_dps = 0.0
	for i in range(DPS_RING_SIZE):
		_dps_times[i] = -999.0
		_dps_damages[i] = 0.0
	if is_instance_valid(player):
		player.reset_combat_telemetry()
	for node in get_tree().get_nodes_in_group("training_targets"):
		if node.has_method("reset_target_now"):
			node.call("reset_target_now")
	_refresh_range_panel_text()
	if hud:
		hud.show_banner("DIANAS Y TELEMETRÍA REINICIADAS", Color(0.35, 0.95, 0.62), 1.6)


func _on_zone_entered(body: Node3D) -> void:
	if body == player:
		_player_in_zone = true


func _on_zone_exited(body: Node3D) -> void:
	if body == player:
		_player_in_zone = false


func _on_arena_bot_died(bot: BotController, killer: Node) -> void:
	if hud == null:
		return
	var k_name: String = "Tú" if killer == player else (killer.name if killer else "Sistema")
	var v_name: String = bot.operator_data.display_name if bot.operator_data else bot.name
	var k_team: int = int(killer.get("team_id")) if (killer and "team_id" in killer) else (1 - bot.team_id)
	hud.push_kill_feed(k_name, v_name, k_team, false)


func _on_arena_bot_callout(bot: BotController, _callout_id: StringName, message: String) -> void:
	if hud == null or player == null or bot == null:
		return
	if bot.team_id != player.team_id:
		return
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_callout_ms < 4500:
		return
	_last_callout_ms = now_ms
	var accent: Color = bot.operator_data.accent_color if bot.operator_data else Color(0.28, 0.90, 1.0)
	hud.show_tactical_callout(message, accent, 2.5)
