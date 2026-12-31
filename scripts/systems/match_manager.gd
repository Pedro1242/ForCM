class_name MatchManager
extends Node3D
## Gestor autoritativo de Partida (Milestone 3).
## Regla Sección 5: Offline = Host local (127.0.0.1) ejecutando exactamente la misma
## lógica de Control de Zona 4v4 y Modo Horda PvE (oleadas 1–20, pausa 12 s, jefe cada 5)
## que usará el servidor dedicado --headless.
## Cumple presupuesto iGPU: todos los bots salen de un pool preasignado (0 queue_free en combate).

signal match_finished(won: bool, summary: Dictionary)
signal match_phase_changed(new_phase: MatchPhase)

enum MatchPhase {
	PREMATCH_INTRO, ## Recorrido aéreo de mapa + cuenta regresiva de despliegue
	LIVE,           ## Combate activo autoritativo
	FINISHED,       ## Partida concluida y resumen de recompensas
}

const MAP_SCENE_PATHS: Dictionary = {
	"arena_sector_01": "res://scenes/maps/arena_sector_01.tscn",
	"arena_sector_02": "res://scenes/maps/arena_sector_02.tscn",
	"arena_sector_03": "res://scenes/maps/arena_sector_03.tscn",
}
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const BOT_SCENE: PackedScene = preload("res://scenes/bots/bot_operator.tscn")
const BOSS_OPERATOR: OperatorData = preload("res://data/operators/boss_titan.tres")

const MVP_ROSTER: Array[OperatorData] = [
	preload("res://data/operators/vektor.tres"),
	preload("res://data/operators/bastion.tres"),
	preload("res://data/operators/wraith.tres"),
	preload("res://data/operators/volt.tres"),
]

const ZONE_WIN_SCORE: float = 100.0
const ZONE_POINTS_PER_SEC: float = 2.8
const HORDE_MAX_WAVES: int = 20
const HORDE_BREAK_SECONDS: float = 12.0

enum HordeModifier {
	STANDARD = 0,     ## Escuadrón mixto Oxide
	FAST_ASSAULT = 1, ## Flanqueadores Wraith y Volt (+1 hostil)
	ARMORED = 2,      ## Vanguardia pesada Bastion y Vektor
	BOSS_SIEGE = 3,   ## Oleada de Jefe: Titán Oxide (cada 5 rondas)
}

const HORDE_MODIFIER_CONFIG: Dictionary = {
	HordeModifier.STANDARD: {
		"hud_tag": "",
		"banner_title": "ESCUADRÓN MIXTO",
		"banner_desc": "",
		"color": Color(0.25, 0.92, 1.0),
		"bonus_credits": 0,
		"bonus_scrap": 0,
		"extra_enemies": 0,
	},
	HordeModifier.FAST_ASSAULT: {
		"hud_tag": "RÁPIDO",
		"banner_title": "ASALTO RÁPIDO",
		"banner_desc": "Flanqueadores Wraith/Volt (+1 hostil) • Bono +%d Cr / +%d Chat.",
		"color": Color(1.0, 0.78, 0.22),
		"bonus_credits": 35,
		"bonus_scrap": 8,
		"extra_enemies": 1,
	},
	HordeModifier.ARMORED: {
		"hud_tag": "BLINDADO",
		"banner_title": "ESCUADRÓN BLINDADO",
		"banner_desc": "Vanguardia pesada Bastion • Bono +%d Cr / +%d Chat.",
		"color": Color(0.55, 0.84, 1.0),
		"bonus_credits": 45,
		"bonus_scrap": 10,
		"extra_enemies": 0,
	},
	HordeModifier.BOSS_SIEGE: {
		"hud_tag": "JEFE",
		"banner_title": "JEFE: TITÁN OXIDE",
		"banner_desc": "Titán Oxide blindado + escolta • Gran bono +%d Cr / +%d Chat.",
		"color": Color(1.0, 0.35, 0.2),
		"bonus_credits": 90,
		"bonus_scrap": 20,
		"extra_enemies": 0,
	},
}

## Rotación determinista de modificadores para las oleadas 1–20 (cada 5 es Jefe).
const HORDE_WAVE_MODIFIERS: Array[int] = [
	HordeModifier.STANDARD,     # 1
	HordeModifier.STANDARD,     # 2
	HordeModifier.FAST_ASSAULT, # 3
	HordeModifier.ARMORED,      # 4
	HordeModifier.BOSS_SIEGE,   # 5
	HordeModifier.STANDARD,     # 6
	HordeModifier.FAST_ASSAULT, # 7
	HordeModifier.ARMORED,      # 8
	HordeModifier.STANDARD,     # 9
	HordeModifier.BOSS_SIEGE,   # 10
	HordeModifier.FAST_ASSAULT, # 11
	HordeModifier.ARMORED,      # 12
	HordeModifier.STANDARD,     # 13
	HordeModifier.FAST_ASSAULT, # 14
	HordeModifier.BOSS_SIEGE,   # 15
	HordeModifier.ARMORED,      # 16
	HordeModifier.FAST_ASSAULT, # 17
	HordeModifier.ARMORED,      # 18
	HordeModifier.FAST_ASSAULT, # 19
	HordeModifier.BOSS_SIEGE,   # 20
]

@export var prematch_intro_duration: float = 20.0
@export var allow_offline_intro_skip: bool = false
@export var map_display_name: String = "ARENA SECTOR 01"

@onready var map_container: Node3D = $MapContainer
@onready var actors_container: Node3D = $ActorsContainer
@onready var hud: HUDController = $HUD
@onready var touch_controls: TouchControlsLayer = get_node_or_null("TouchControlsLayer") as TouchControlsLayer
@onready var pause_menu: PauseSettingsMenu = get_node_or_null("PauseSettingsMenu") as PauseSettingsMenu
@onready var summary_layer: CanvasLayer = $SummaryLayer
@onready var summary_title: Label = $SummaryLayer/Overlay/Center/Panel/Margin/VBox/TitleLabel
@onready var summary_body: Label = $SummaryLayer/Overlay/Center/Panel/Margin/VBox/BodyLabel
@onready var btn_replay: Button = $SummaryLayer/Overlay/Center/Panel/Margin/VBox/Buttons/BtnReplay
@onready var btn_lobby: Button = $SummaryLayer/Overlay/Center/Panel/Margin/VBox/Buttons/BtnLobby

var match_mode: String = "zone_control"
var bot_difficulty: BotController.Difficulty = BotController.Difficulty.NORMAL
var match_phase: MatchPhase = MatchPhase.PREMATCH_INTRO
var is_match_over: bool = false

var _map_root: Node3D = null
var _intro_sequencer: MapIntroSequencer = null
var _player: PlayerController = null
var _remote_players: Dictionary = {} # peer_id -> PlayerController
var _objective_zone: Area3D = null
var _zone_disc_mat: StandardMaterial3D = null
var _team0_spawns: Array[Vector3] = []
var _team1_spawns: Array[Vector3] = []

# Pools fijos de bots (cero asignaciones ni destrucciones durante combate)
var _ally_pool: Array[BotController] = []
var _enemy_pool: Array[BotController] = []

# Estadísticas del jugador en la partida actual
var _player_kills: int = 0
var _player_objective_sec: float = 0.0

# Estado Control de Zona 4v4
var _score_aetheris: float = 0.0
var _score_oxide: float = 0.0
var _zone_owner: int = -1 # -1 neutral, 0 Aetheris, 1 Oxide, 2 Disputada

# Estado Modo Horda PvE
var _current_wave: int = 0
var _horde_enemies_alive: int = 0
var _horde_break_timer: float = 0.0
var _horde_in_break: bool = false
var _horde_node_hp: float = 100.0
var _horde_boss_spawned: bool = false
var _horde_wave_modifier: int = HordeModifier.STANDARD
var _horde_bonus_credits: int = 0
var _horde_bonus_scrap: int = 0

var _hud_refresh_timer: float = 0.0
var _net_state_timer: float = 0.0
var _relay_bot_timer: float = 0.0
var _relay_bot_last_vis: Dictionary = {}
var _dedicated_restart_timer: float = 0.0
var _team_callout_last_ms: Array[int] = [0, 0]


func _ready() -> void:
	match_mode = NetworkManager.server_mode if NetworkManager.is_networked() else SaveManager.active_match_mode
	bot_difficulty = (
		NetworkManager.server_difficulty as BotController.Difficulty
		if NetworkManager.is_networked()
		else SaveManager.get_bot_difficulty_enum() as BotController.Difficulty
	)

	if summary_layer:
		summary_layer.visible = false
	if btn_replay:
		btn_replay.pressed.connect(_on_replay_pressed)
	if btn_lobby:
		btn_lobby.pressed.connect(_on_lobby_pressed)
	if touch_controls and pause_menu:
		touch_controls.pause_requested.connect(pause_menu.toggle_menu)
		pause_menu.edit_touch_layout_requested.connect(touch_controls.enter_layout_edit_mode)

	if NetworkManager.is_networked():
		NetworkManager.roster_updated.connect(_on_network_roster_updated)
	if NetworkManager.is_online_relay():
		NetworkManager.relay_game_message.connect(_on_relay_game_message)

	_intro_sequencer = MapIntroSequencer.new()
	_intro_sequencer.name = "MapIntroSequencer"
	add_child(_intro_sequencer)
	_intro_sequencer.intro_tick.connect(_on_intro_tick)
	_intro_sequencer.intro_finished.connect(_on_intro_finished)

	_load_arena_and_bake_nav()
	_spawn_players_for_session()
	_build_bot_pools()
	if NetworkManager.is_server_authority():
		_start_match()
	else:
		# Los clientes arrancan en fase pre-partida sincronizada con el Host.
		for b in _ally_pool:
			b.is_pooled_inactive = false
			b.set_physics_process(true)
		for b in _enemy_pool:
			b.is_pooled_inactive = false
			b.set_physics_process(true)
		_enter_prematch_intro_local(prematch_intro_duration)


func _unhandled_input(event: InputEvent) -> void:
	if match_phase != MatchPhase.PREMATCH_INTRO or not allow_offline_intro_skip:
		return
	if NetworkManager.is_networked() or NetworkManager.is_dedicated_server():
		return
	if event.is_action_pressed("jump") or event.is_action_pressed("ui_accept"):
		if _intro_sequencer and _intro_sequencer.is_active():
			_intro_sequencer.stop_intro(true)
			get_viewport().set_input_as_handled()


func _load_arena_and_bake_nav() -> void:
	var selected_map_id: String = NetworkManager.server_map_id if NetworkManager.is_networked() else SaveManager.active_map_id
	if not MAP_SCENE_PATHS.has(selected_map_id):
		selected_map_id = "arena_sector_01"
	var map_info: Dictionary = SaveManager.get_map_info(selected_map_id)
	map_display_name = str(map_info.get("name", "ARENA SECTOR 01"))
	var map_path: String = str(MAP_SCENE_PATHS[selected_map_id])
	var map_scene: PackedScene = load(map_path) as PackedScene
	if map_scene == null:
		push_warning("MatchManager: No se pudo cargar %s; usando arena_sector_01." % map_path)
		selected_map_id = "arena_sector_01"
		map_info = SaveManager.get_map_info(selected_map_id)
		map_display_name = str(map_info.get("name", "ARENA SECTOR 01"))
		map_scene = load(str(MAP_SCENE_PATHS[selected_map_id])) as PackedScene
	var map_inst: Node3D = map_scene.instantiate() as Node3D
	_map_root = map_inst
	map_container.add_child(map_inst)

	var nav_reg: NavigationRegion3D = map_inst.get_node_or_null("ArenaNavRegion") as NavigationRegion3D
	if nav_reg:
		nav_reg.bake_navigation_mesh(false)

	_objective_zone = map_inst.get_node_or_null("ObjectiveZone") as Area3D
	if _objective_zone:
		var disc: MeshInstance3D = _objective_zone.get_node_or_null("ZoneDisc") as MeshInstance3D
		if disc:
			_zone_disc_mat = StandardMaterial3D.new()
			_zone_disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_zone_disc_mat.albedo_color = Color(0.22, 0.85, 1.0, 0.30)
			_zone_disc_mat.emission_enabled = true
			_zone_disc_mat.emission = Color(0.22, 0.85, 1.0, 1.0)
			_zone_disc_mat.emission_energy_multiplier = 0.85
			disc.material_override = _zone_disc_mat

	_team0_spawns.clear()
	var t0_root: Node = map_inst.get_node_or_null("Team0Spawns")
	if t0_root:
		for child in t0_root.get_children():
			if child is Node3D:
				_team0_spawns.append((child as Node3D).global_position)
	if _team0_spawns.is_empty():
		_team0_spawns.append(Vector3(0, 0.1, 28))

	_team1_spawns.clear()
	var t1_root: Node = map_inst.get_node_or_null("Team1Spawns")
	if t1_root:
		for child in t1_root.get_children():
			if child is Node3D:
				_team1_spawns.append((child as Node3D).global_position)
	if _team1_spawns.is_empty():
		_team1_spawns.append(Vector3(0, 0.1, -28))


func _spawn_players_for_session() -> void:
	if not NetworkManager.is_networked():
		_spawn_single_player(1, 0, SaveManager.get_selected_operator_resource(), true)
		return

	_sync_network_players_from_roster(NetworkManager.players_roster)


func _on_network_roster_updated(roster: Dictionary) -> void:
	if not is_inside_tree():
		return
	_sync_network_players_from_roster(roster)


func _sync_network_players_from_roster(roster: Dictionary) -> void:
	var local_id: int = NetworkManager.get_local_peer_id()
	var sorted_pids: Array[int] = []
	for pid_var in roster.keys():
		sorted_pids.append(int(pid_var))
	sorted_pids.sort()

	var t0_idx: int = 0
	var t1_idx: int = 0

	for pid in sorted_pids:
		var info: Dictionary = roster.get(pid, roster.get(str(pid), {}))
		var tid: int = int(info.get("team_id", 0))
		var spawn_pos: Vector3 = (
			_team0_spawns[t0_idx % _team0_spawns.size()] if tid == 0
			else _team1_spawns[t1_idx % _team1_spawns.size()]
		)
		if tid == 0:
			t0_idx += 1
		else:
			t1_idx += 1
		if _remote_players.has(pid):
			continue
		var op_id: String = str(info.get("operator_id", "vektor"))
		var op_res: OperatorData = SaveManager.OPERATOR_RESOURCES.get(op_id, MVP_ROSTER[0])
		var is_local: bool = (pid == local_id) and not NetworkManager.is_dedicated_server()
		var p_node: PlayerController = _spawn_single_player(pid, tid, op_res, is_local, spawn_pos)
		_remote_players[pid] = p_node


func _spawn_single_player(
	peer_id: int,
	p_team_id: int,
	op_res: OperatorData,
	is_local: bool,
	custom_spawn: Vector3 = Vector3.INF
) -> PlayerController:
	var p: PlayerController = PLAYER_SCENE.instantiate() as PlayerController
	p.name = "Player_%d" % peer_id
	p.network_peer_id = peer_id
	p.team_id = p_team_id
	p.operator_data = op_res
	if not NetworkManager.is_online_relay():
		p.set_multiplayer_authority(peer_id)
	actors_container.add_child(p)

	var spawn_pos: Vector3 = custom_spawn if custom_spawn != Vector3.INF else (_team0_spawns[0] if p_team_id == 0 else _team1_spawns[0])
	var spawn_yaw: float = PI if p_team_id == 1 else 0.0
	p.set_spawn_position(spawn_pos, spawn_yaw)

	if is_local:
		_player = p
		_player.apply_gear_modifiers(SaveManager.get_equipped_modifiers(str(op_res.id)))
		if hud:
			hud.bind_to_player(_player)
		if touch_controls:
			touch_controls.bind_to_player(_player)
	p.player_died.connect(_on_player_died.bind(p))
	return p


func _build_bot_pools() -> void:
	# 4 slots Aetheris (soporta incluso 0 humanos en Aetheris) + 8 slots Oxide (4v4 o hasta 8 simultáneos en Horda).
	for i in range(4):
		var ally: BotController = BOT_SCENE.instantiate() as BotController
		ally.name = "AllyBot_%d" % i
		ally.team_id = 0
		actors_container.add_child(ally)
		ally.deactivate_to_pool()
		ally.bot_died.connect(_on_bot_died)
		ally.tactical_callout.connect(_on_bot_tactical_callout)
		_ally_pool.append(ally)

	for j in range(8):
		var enemy: BotController = BOT_SCENE.instantiate() as BotController
		enemy.name = "EnemyBot_%d" % j
		enemy.team_id = 1
		actors_container.add_child(enemy)
		enemy.deactivate_to_pool()
		enemy.bot_died.connect(_on_bot_died)
		enemy.tactical_callout.connect(_on_bot_tactical_callout)
		_enemy_pool.append(enemy)


func _start_match() -> void:
	is_match_over = false
	_player_kills = 0
	_player_objective_sec = 0.0
	var obj_pos: Vector3 = _objective_zone.global_position if _objective_zone else Vector3.ZERO

	# Limpiar estado de pools antes de preparar la fase pre-partida.
	for b in _ally_pool:
		b.deactivate_to_pool()
	for e in _enemy_pool:
		e.deactivate_to_pool()

	if match_mode == "horde":
		_current_wave = 0
		_horde_node_hp = 100.0
		_horde_in_break = false
		_horde_enemies_alive = 0
		_horde_boss_spawned = false
		_horde_wave_modifier = HordeModifier.STANDARD
		_horde_bonus_credits = 0
		_horde_bonus_scrap = 0
		# En Horda desplegamos 1 aliado Bastion (o Vektor si el jugador ya lleva Bastion), en espera hasta LIVE.
		var ally_op: OperatorData = MVP_ROSTER[1] if (_player == null or _player.operator_data == null or _player.operator_data.id != &"bastion") else MVP_ROSTER[0]
		_ally_pool[0].activate_for_match(
			ally_op,
			0,
			bot_difficulty,
			_team0_spawns[1 % _team0_spawns.size()],
			obj_pos,
			true,
			1.0,
			false
		)
		_ally_pool[0].set_ai_paused(true)
	else:
		# Control de Zona 4v4: completa dinámicamente con bots hasta 4v4 exactos según humanos en cada equipo.
		_score_aetheris = 0.0
		_score_oxide = 0.0
		_zone_owner = -1

		var humans_t0: int = 0
		var humans_t1: int = 0
		var taken_t0_ops: Array[StringName] = []
		var taken_t1_ops: Array[StringName] = []
		if NetworkManager.is_networked():
			for p_node_var in _remote_players.values():
				if p_node_var is PlayerController:
					var pc: PlayerController = p_node_var as PlayerController
					if pc.team_id == 0:
						humans_t0 += 1
						if pc.operator_data:
							taken_t0_ops.append(pc.operator_data.id)
					else:
						humans_t1 += 1
						if pc.operator_data:
							taken_t1_ops.append(pc.operator_data.id)
		else:
			humans_t0 = 1
			if _player and _player.operator_data:
				taken_t0_ops.append(_player.operator_data.id)

		var bots_t0_needed: int = clampi(4 - humans_t0, 0, _ally_pool.size())
		var bots_t1_needed: int = clampi(4 - humans_t1, 0, 4)

		var ally_ops: Array[OperatorData] = []
		for op in MVP_ROSTER:
			if not taken_t0_ops.has(op.id):
				ally_ops.append(op)
		if ally_ops.is_empty():
			ally_ops = MVP_ROSTER.duplicate()

		for i in range(bots_t0_needed):
			_ally_pool[i].activate_for_match(
				ally_ops[i % ally_ops.size()],
				0,
				bot_difficulty,
				_team0_spawns[(humans_t0 + i) % _team0_spawns.size()],
				obj_pos,
				true,
				1.0,
				false
			)
			_ally_pool[i].set_ai_paused(true)

		var enemy_ops: Array[OperatorData] = []
		for op in MVP_ROSTER:
			if not taken_t1_ops.has(op.id):
				enemy_ops.append(op)
		if enemy_ops.is_empty():
			enemy_ops = MVP_ROSTER.duplicate()

		for j in range(bots_t1_needed):
			_enemy_pool[j].activate_for_match(
				enemy_ops[j % enemy_ops.size()],
				1,
				bot_difficulty,
				_team1_spawns[(humans_t1 + j) % _team1_spawns.size()],
				obj_pos,
				true,
				1.0,
				false
			)
			_enemy_pool[j].set_ai_paused(true)

	# Inicia la fase cinematográfica de 20 s recorriendo el mapa antes de abrir combate.
	if NetworkManager.is_lan_enet() and NetworkManager.is_server_authority():
		rpc_begin_prematch_intro.rpc(prematch_intro_duration)
	elif NetworkManager.is_online_relay() and NetworkManager.is_server_authority():
		NetworkManager.set_online_room_status("in_match")
		NetworkManager.send_relay_message("m_intro", { "dur": prematch_intro_duration })
		rpc_begin_prematch_intro(prematch_intro_duration)
	else:
		rpc_begin_prematch_intro(prematch_intro_duration)


@rpc("authority", "call_local", "reliable")
func rpc_begin_prematch_intro(duration_sec: float) -> void:
	_enter_prematch_intro_local(duration_sec)


func _enter_prematch_intro_local(duration_sec: float) -> void:
	match_phase = MatchPhase.PREMATCH_INTRO
	match_phase_changed.emit(match_phase)
	_set_players_combat_locked(true)

	if _player:
		_player.reset_combat_telemetry()
		_player.set_camera_active(false)

	var mode_title: String = "MODO HORDA PvE — DEFENSA DEL NODO" if match_mode == "horde" else "CONTROL DE ZONA 4v4 — OPERACIÓN TÁCTICA"
	var can_skip: bool = not NetworkManager.is_networked()
	if hud:
		hud.set_intro_active(true, map_display_name, mode_title, duration_sec, duration_sec, can_skip)
	if touch_controls:
		touch_controls.set_combat_hidden(true)

	if _intro_sequencer:
		_intro_sequencer.start_intro(_map_root, duration_sec)


func _on_intro_tick(remaining_seconds: float, total_seconds: float) -> void:
	if hud:
		hud.update_intro_countdown(remaining_seconds, total_seconds)


func _on_intro_finished() -> void:
	if match_phase != MatchPhase.PREMATCH_INTRO:
		return
	if NetworkManager.is_server_authority():
		if NetworkManager.is_lan_enet():
			rpc_begin_live_match.rpc()
		elif NetworkManager.is_online_relay():
			NetworkManager.send_relay_message("m_live", {})
			rpc_begin_live_match()
		else:
			rpc_begin_live_match()


@rpc("authority", "call_local", "reliable")
func rpc_begin_live_match() -> void:
	if match_phase == MatchPhase.LIVE or is_match_over:
		return
	match_phase = MatchPhase.LIVE
	match_phase_changed.emit(match_phase)

	if _intro_sequencer:
		_intro_sequencer.stop_intro(false)
	if touch_controls:
		touch_controls.set_combat_hidden(true)

	_set_players_combat_locked(false)
	if _player:
		_player.set_camera_active(true)
	if hud:
		hud.set_intro_active(false, "", "", 0.0, prematch_intro_duration, false)
	if touch_controls:
		touch_controls.set_combat_hidden(false)

	if NetworkManager.is_server_authority():
		for b in _ally_pool:
			if not b.is_pooled_inactive:
				b.set_ai_paused(false)
		for e in _enemy_pool:
			if not e.is_pooled_inactive:
				e.set_ai_paused(false)

		if match_mode == "horde":
			_begin_next_horde_wave()
			_emit_announcer(&"match_start_horde")
			_emit_music(&"combat")
		else:
			if hud:
				hud.show_banner("CONTROL DE ZONA 4v4 — CAPTURA EL NODO CENTRAL", Color(0.25, 0.9, 1.0), 3.0)
			_emit_announcer(&"match_start_zone")
			_emit_music(&"combat")

	_refresh_match_hud()


func _set_players_combat_locked(locked: bool) -> void:
	if _player:
		_player.set_controls_locked(locked)
	for pid in _remote_players.keys():
		var rp: PlayerController = _remote_players[pid] as PlayerController
		if is_instance_valid(rp):
			rp.set_controls_locked(locked)


func _physics_process(delta: float) -> void:
	if is_match_over:
		if NetworkManager.is_dedicated_server():
			_dedicated_restart_timer -= delta
			if _dedicated_restart_timer <= 0.0:
				_start_match()
		return

	if not NetworkManager.is_server_authority():
		return

	if match_phase == MatchPhase.PREMATCH_INTRO:
		if NetworkManager.is_networked():
			_net_state_timer += delta
			if _net_state_timer >= 0.30:
				_net_state_timer = 0.0
				var rem: float = _intro_sequencer.get_remaining_seconds() if _intro_sequencer else 0.0
				if NetworkManager.is_lan_enet():
					rpc_sync_prematch_timer.rpc(rem, prematch_intro_duration)
				elif NetworkManager.is_online_relay():
					NetworkManager.send_relay_message("m_ptimer", { "rem": snappedf(rem, 0.1), "tot": prematch_intro_duration })
			if NetworkManager.is_online_relay():
				_relay_bot_timer += delta
				if _relay_bot_timer >= 0.60:
					_relay_bot_timer = 0.0
					_broadcast_online_bot_batch()
		return

	if match_mode == "horde":
		_tick_horde(delta)
	else:
		_tick_zone_control(delta)

	_hud_refresh_timer += delta
	if _hud_refresh_timer >= 0.2:
		_hud_refresh_timer = 0.0
		_refresh_match_hud()

	if NetworkManager.is_lan_enet():
		_net_state_timer += delta
		if _net_state_timer >= 0.2:
			_net_state_timer = 0.0
			rpc_sync_match_state.rpc(
				_score_aetheris,
				_score_oxide,
				_zone_owner,
				_current_wave,
				_horde_enemies_alive,
				_horde_in_break,
				_horde_break_timer,
				_horde_node_hp,
				_horde_boss_spawned,
				_horde_wave_modifier,
				_horde_bonus_credits,
				_horde_bonus_scrap
			)
	elif NetworkManager.is_online_relay():
		_net_state_timer += delta
		if _net_state_timer >= 0.35:
			_net_state_timer = 0.0
			NetworkManager.send_relay_message("m_state", {
				"sa": snappedf(_score_aetheris, 0.1),
				"so": snappedf(_score_oxide, 0.1),
				"zo": _zone_owner,
				"w": _current_wave,
				"ha": _horde_enemies_alive,
				"hb": _horde_in_break,
				"hbt": snappedf(_horde_break_timer, 0.1),
				"hn": snappedf(_horde_node_hp, 0.1),
				"hbs": _horde_boss_spawned,
				"hm": _horde_wave_modifier,
				"hbc": _horde_bonus_credits,
				"hbr": _horde_bonus_scrap,
			})
		_relay_bot_timer += delta
		if _relay_bot_timer >= 0.16:
			_relay_bot_timer = 0.0
			_broadcast_online_bot_batch()


@rpc("authority", "call_remote", "unreliable_ordered")
func rpc_sync_prematch_timer(remaining_sec: float, total_sec: float) -> void:
	if match_phase == MatchPhase.PREMATCH_INTRO and _intro_sequencer:
		_intro_sequencer.sync_remaining_time(remaining_sec, total_sec)


@rpc("authority", "call_remote", "unreliable_ordered")
func rpc_sync_match_state(
	s_aeth: float,
	s_ox: float,
	z_owner: int,
	wave: int,
	h_alive: int,
	h_break: bool,
	h_break_t: float,
	h_node: float,
	h_boss: bool,
	h_mod: int = 0,
	h_bonus_c: int = 0,
	h_bonus_s: int = 0
) -> void:
	_score_aetheris = s_aeth
	_score_oxide = s_ox
	_zone_owner = z_owner
	_current_wave = wave
	_horde_enemies_alive = h_alive
	_horde_in_break = h_break
	_horde_break_timer = h_break_t
	_horde_node_hp = h_node
	_horde_boss_spawned = h_boss
	_horde_wave_modifier = h_mod
	_horde_bonus_credits = h_bonus_c
	_horde_bonus_scrap = h_bonus_s
	_refresh_match_hud()


func _tick_zone_control(delta: float) -> void:
	var counts: Vector2i = _count_combatants_in_zone()
	var t0_in: int = counts.x
	var t1_in: int = counts.y

	if _is_player_in_zone():
		_player_objective_sec += delta
		_player.reward_objective_tick(delta)

	var prev_owner: int = _zone_owner
	if t0_in > 0 and t1_in > 0:
		_zone_owner = 2 # Disputada
		_set_zone_color(Color(1.0, 0.82, 0.22))
		if prev_owner != 2:
			_emit_announcer(&"zone_contested")
	elif t0_in > 0:
		_zone_owner = 0
		_score_aetheris = minf(_score_aetheris + ZONE_POINTS_PER_SEC * delta, ZONE_WIN_SCORE)
		_set_zone_color(Color(0.2, 0.86, 1.0))
		if prev_owner != 0:
			_emit_announcer(&"zone_captured_ally")
	elif t1_in > 0:
		_zone_owner = 1
		_score_oxide = minf(_score_oxide + ZONE_POINTS_PER_SEC * delta, ZONE_WIN_SCORE)
		_set_zone_color(Color(1.0, 0.35, 0.18))
		if prev_owner != 1:
			_emit_announcer(&"zone_captured_enemy")
	else:
		# Si ya tiene dueño previo, sigue sumando suavemente hasta que el rival lo dispute.
		if _zone_owner == 0:
			_score_aetheris = minf(_score_aetheris + ZONE_POINTS_PER_SEC * 0.55 * delta, ZONE_WIN_SCORE)
		elif _zone_owner == 1:
			_score_oxide = minf(_score_oxide + ZONE_POINTS_PER_SEC * 0.55 * delta, ZONE_WIN_SCORE)

	if _score_aetheris >= ZONE_WIN_SCORE:
		_finish_match(true)
	elif _score_oxide >= ZONE_WIN_SCORE:
		_finish_match(false)


func _tick_horde(delta: float) -> void:
	if _is_player_in_zone():
		_player_objective_sec += delta
		_player.reward_objective_tick(delta)

	if _horde_in_break:
		_horde_break_timer -= delta
		if _horde_break_timer <= 0.0:
			_horde_in_break = false
			_begin_next_horde_wave()
		return

	# Si hay enemigos dentro del Nodo sin defensores, drenan integridad del Nodo.
	var counts: Vector2i = _count_combatants_in_zone()
	if counts.y > 0 and counts.x == 0:
		_horde_node_hp = maxf(_horde_node_hp - float(counts.y) * 2.2 * delta, 0.0)
		_set_zone_color(Color(1.0, 0.25, 0.18))
		if _horde_node_hp <= 0.0:
			_finish_match(false)
	else:
		_set_zone_color(Color(0.22, 0.88, 1.0))


func _get_horde_modifier_for_wave(wave: int) -> int:
	if wave <= 0:
		return HordeModifier.STANDARD
	if wave % 5 == 0:
		return HordeModifier.BOSS_SIEGE
	var idx: int = wave - 1
	if idx >= 0 and idx < HORDE_WAVE_MODIFIERS.size():
		return HORDE_WAVE_MODIFIERS[idx]
	return HordeModifier.STANDARD


func _pick_horde_operator(modifier: int, slot_index: int, wave: int) -> OperatorData:
	match modifier:
		HordeModifier.FAST_ASSAULT:
			# Asesino Wraith (escpet./camo/9.4 m/s) y Especialista Volt (SMG/mina/8.7 m/s).
			return MVP_ROSTER[2] if (slot_index % 2 == 0) else MVP_ROSTER[3]
		HordeModifier.ARMORED:
			# Vanguardia pesada Bastion (340 HP + Domo) con apoyo de Vektor.
			return MVP_ROSTER[0] if (slot_index % 3 == 2) else MVP_ROSTER[1]
		HordeModifier.BOSS_SIEGE:
			if wave >= 15 and slot_index % 3 == 1:
				return MVP_ROSTER[1]
			return MVP_ROSTER[(slot_index + wave) % MVP_ROSTER.size()]
		_:
			return MVP_ROSTER[(slot_index + wave) % MVP_ROSTER.size()]


func _begin_next_horde_wave() -> void:
	_current_wave += 1
	if _current_wave > HORDE_MAX_WAVES:
		_finish_match(true)
		return

	var obj_pos: Vector3 = _objective_zone.global_position if _objective_zone else Vector3.ZERO
	_horde_wave_modifier = _get_horde_modifier_for_wave(_current_wave)
	var mod_cfg: Dictionary = HORDE_MODIFIER_CONFIG.get(_horde_wave_modifier, HORDE_MODIFIER_CONFIG[HordeModifier.STANDARD])
	var is_boss_wave: bool = (_horde_wave_modifier == HordeModifier.BOSS_SIEGE)
	var extra_count: int = int(mod_cfg.get("extra_enemies", 0))
	var base_count: int = 2 + int(ceil(float(_current_wave) * 0.4))
	var enemy_count: int = mini(base_count + extra_count, _enemy_pool.size())
	_horde_enemies_alive = enemy_count
	_horde_boss_spawned = is_boss_wave

	for i in range(enemy_count):
		var bot: BotController = _enemy_pool[i]
		var spawn_pos: Vector3 = _team1_spawns[i % _team1_spawns.size()]
		if i >= _team1_spawns.size():
			spawn_pos += Vector3(1.8 if (i % 2 == 0) else -1.8, 0.0, 0.0)
		if is_boss_wave and i == 0:
			bot.activate_for_match(
				BOSS_OPERATOR,
				1,
				bot_difficulty,
				spawn_pos,
				obj_pos,
				false,
				1.35,
				true
			)
		else:
			var op: OperatorData = _pick_horde_operator(_horde_wave_modifier, i, _current_wave)
			bot.activate_for_match(
				op,
				1,
				bot_difficulty,
				spawn_pos,
				obj_pos,
				false,
				1.0,
				false
			)

	if is_boss_wave:
		_emit_announcer(&"boss_incoming")
		_emit_music(&"boss")
	else:
		if _horde_wave_modifier == HordeModifier.FAST_ASSAULT:
			_emit_announcer(&"wave_fast_assault")
		elif _horde_wave_modifier == HordeModifier.ARMORED:
			_emit_announcer(&"wave_armored")
		if _current_wave > 1:
			_emit_music(&"combat")

	var mod_col: Color = mod_cfg.get("color", Color(0.25, 0.92, 1.0))
	var bonus_c: int = int(mod_cfg.get("bonus_credits", 0))
	var bonus_s: int = int(mod_cfg.get("bonus_scrap", 0))
	var banner_txt: String = ""
	var banner_dur: float = 2.6
	if is_boss_wave:
		banner_txt = "⚠ OLEADA %d/%d — %s ⚠\n" % [_current_wave, HORDE_MAX_WAVES, str(mod_cfg["banner_title"])]
		banner_txt += str(mod_cfg["banner_desc"]) % [bonus_c, bonus_s]
		banner_dur = 3.8
	elif _horde_wave_modifier != HordeModifier.STANDARD:
		var prefix: String = "⚡" if _horde_wave_modifier == HordeModifier.FAST_ASSAULT else "◆"
		banner_txt = "%s OLEADA %d/%d — %s (%d HOSTILES)\n" % [prefix, _current_wave, HORDE_MAX_WAVES, str(mod_cfg["banner_title"]), enemy_count]
		banner_txt += str(mod_cfg["banner_desc"]) % [bonus_c, bonus_s]
		banner_dur = 3.4
	else:
		banner_txt = "OLEADA %d / %d — %d HOSTILES" % [_current_wave, HORDE_MAX_WAVES, enemy_count]
	_emit_horde_banner(banner_txt, mod_col, banner_dur)
	_refresh_match_hud()


func _on_bot_died(bot: BotController, killer: Node) -> void:
	if is_match_over:
		return

	if killer == _player and bot.team_id != _player.team_id:
		_player_kills += 1
	elif killer is PlayerController and NetworkManager.is_networked():
		var k_pc: PlayerController = killer as PlayerController
		if k_pc.team_id != bot.team_id:
			if NetworkManager.is_online_relay():
				NetworkManager.send_relay_message("k_conf", { "kid": k_pc.network_peer_id })
			elif NetworkManager.is_lan_enet() and k_pc.network_peer_id != NetworkManager.get_local_peer_id():
				rpc_confirm_remote_kill.rpc_id(k_pc.network_peer_id)

	var killer_name: String = _get_combatant_label(killer)
	var victim_name: String = _get_combatant_label(bot)
	var killer_team: int = int(killer.get("team_id")) if (killer and "team_id" in killer) else (1 - bot.team_id)
	_broadcast_kill_feed(killer_name, victim_name, killer_team)

	if match_mode == "horde" and bot.team_id == 1:
		# BotController devuelve automáticamente el bot al pool tras finalizar su caída al piso (1.35 s).
		_horde_enemies_alive = maxi(_horde_enemies_alive - 1, 0)
		if _horde_enemies_alive <= 0:
			if _current_wave >= HORDE_MAX_WAVES:
				_award_horde_wave_clear_bonus()
				_finish_match(true)
			else:
				_start_horde_tactical_break()


func _on_player_died(killer: Node, victim: PlayerController) -> void:
	if is_match_over:
		return
	var killer_pid: int = victim.last_attacker_peer_id
	var killer_name: String = ""
	var killer_team: int = 1 - victim.team_id
	if killer != null:
		killer_name = _get_combatant_label(killer)
		if "team_id" in killer:
			killer_team = int(killer.get("team_id"))
	elif killer_pid > 0 and NetworkManager.players_roster.has(killer_pid):
		var kinfo: Dictionary = NetworkManager.players_roster[killer_pid] as Dictionary
		killer_name = str(kinfo.get("callsign", "Operador"))
		killer_team = int(kinfo.get("team_id", 1 - victim.team_id))
	elif not victim.last_attacker_bot_name.is_empty():
		killer_name = victim.last_attacker_bot_name
	else:
		killer_name = "Sistema"

	var victim_name: String = _get_combatant_label(victim)
	if NetworkManager.is_networked() and victim == _player:
		if NetworkManager.is_online_relay():
			NetworkManager.send_relay_message("p_died", {
				"vid": victim.network_peer_id,
				"kid": killer_pid,
				"kn": killer_name,
				"vn": victim_name,
				"kt": killer_team,
			})
			rpc_push_kill_feed(killer_name, victim_name, killer_team)
		elif NetworkManager.is_lan_enet():
			rpc_report_player_death.rpc(victim.network_peer_id, killer_pid, killer_name, victim_name, killer_team)
	else:
		_broadcast_kill_feed(killer_name, victim_name, killer_team)


@rpc("any_peer", "call_local", "reliable")
func rpc_report_player_death(victim_pid: int, killer_pid: int, killer_name: String, victim_name: String, killer_team: int) -> void:
	if hud:
		hud.push_kill_feed(killer_name, victim_name, killer_team, false)
	if killer_pid > 0 and killer_pid == NetworkManager.get_local_peer_id() and killer_pid != victim_pid:
		_player_kills += 1
		if is_instance_valid(_player):
			_player.trigger_remote_kill_reward(_remote_players.get(victim_pid, null) as Node)


@rpc("authority", "call_remote", "reliable")
func rpc_confirm_remote_kill() -> void:
	_player_kills += 1
	if is_instance_valid(_player):
		_player.trigger_remote_kill_reward(null)


func _get_combatant_label(node: Node) -> String:
	if node == null:
		return "Sistema"
	if node is PlayerController:
		var pc: PlayerController = node as PlayerController
		if NetworkManager.is_networked() and NetworkManager.players_roster.has(pc.network_peer_id):
			var pinfo: Dictionary = NetworkManager.players_roster[pc.network_peer_id] as Dictionary
			return str(pinfo.get("callsign", pc.name))
		if node == _player:
			var op_n: String = _player.operator_data.display_name if _player.operator_data else "Vanguard"
			return "Tú (%s)" % op_n
		return pc.operator_data.display_name if pc.operator_data else pc.name
	if node is BotController:
		var bc: BotController = node as BotController
		var op_b: String = bc.operator_data.display_name if bc.operator_data else "Bot"
		return "JEFE %s" % op_b if bc.is_boss else "Bot %s" % op_b
	return node.name


func _broadcast_kill_feed(killer_name: String, victim_name: String, killer_team: int) -> void:
	if NetworkManager.is_lan_enet() and NetworkManager.is_server_authority():
		rpc_push_kill_feed.rpc(killer_name, victim_name, killer_team)
	elif NetworkManager.is_online_relay() and NetworkManager.is_server_authority():
		NetworkManager.send_relay_message("m_kf", { "k": killer_name, "v": victim_name, "t": killer_team })
		rpc_push_kill_feed(killer_name, victim_name, killer_team)
	else:
		rpc_push_kill_feed(killer_name, victim_name, killer_team)


@rpc("authority", "call_local", "reliable")
func rpc_push_kill_feed(killer_name: String, victim_name: String, killer_team: int) -> void:
	if hud:
		hud.push_kill_feed(killer_name, victim_name, killer_team, false)


func _on_bot_tactical_callout(bot: BotController, _callout_id: StringName, message: String) -> void:
	if is_match_over or match_phase != MatchPhase.LIVE or bot == null:
		return
	var tid: int = clampi(bot.team_id, 0, 1)
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _team_callout_last_ms[tid] < 4500:
		return
	_team_callout_last_ms[tid] = now_ms
	var accent: Color = bot.operator_data.accent_color if bot.operator_data else Color(0.28, 0.90, 1.0)
	if NetworkManager.is_lan_enet() and NetworkManager.is_server_authority():
		rpc_push_tactical_callout.rpc(tid, message, accent)
	elif NetworkManager.is_online_relay() and NetworkManager.is_server_authority():
		NetworkManager.send_relay_message("m_callout", { "t": tid, "m": message, "c": accent.to_html(false) })
		rpc_push_tactical_callout(tid, message, accent)
	else:
		rpc_push_tactical_callout(tid, message, accent)


@rpc("authority", "call_local", "unreliable")
func rpc_push_tactical_callout(callout_team: int, message: String, accent_color: Color) -> void:
	if NetworkManager.is_dedicated_server() or DisplayServer.get_name() == "headless" or hud == null:
		return
	var local_team: int = _player.team_id if is_instance_valid(_player) else 0
	if callout_team != local_team:
		return
	hud.show_tactical_callout(message, accent_color, 2.5)


func _emit_announcer(event_id: StringName) -> void:
	if NetworkManager.is_lan_enet() and NetworkManager.is_server_authority():
		rpc_play_announcer.rpc(event_id)
	elif NetworkManager.is_online_relay() and NetworkManager.is_server_authority():
		NetworkManager.send_relay_message("m_ann", { "e": str(event_id) })
		rpc_play_announcer(event_id)
	else:
		rpc_play_announcer(event_id)


@rpc("authority", "call_local", "reliable")
func rpc_play_announcer(event_id: StringName) -> void:
	AudioManager.play_announcer(event_id)


func _emit_music(track_id: StringName) -> void:
	if NetworkManager.is_lan_enet() and NetworkManager.is_server_authority():
		rpc_play_music.rpc(track_id)
	elif NetworkManager.is_online_relay() and NetworkManager.is_server_authority():
		NetworkManager.send_relay_message("m_mus", { "tr": str(track_id) })
		rpc_play_music(track_id)
	else:
		rpc_play_music(track_id)


@rpc("authority", "call_local", "reliable")
func rpc_play_music(track_id: StringName) -> void:
	AudioManager.play_music(track_id)


func _emit_horde_banner(text: String, color: Color, duration: float) -> void:
	if NetworkManager.is_lan_enet() and NetworkManager.is_server_authority():
		rpc_horde_banner.rpc(text, color, duration)
	elif NetworkManager.is_online_relay() and NetworkManager.is_server_authority():
		NetworkManager.send_relay_message("m_banner", { "txt": text, "c": color.to_html(false), "dur": duration })
		rpc_horde_banner(text, color, duration)
	else:
		rpc_horde_banner(text, color, duration)


@rpc("authority", "call_local", "reliable")
func rpc_horde_banner(text: String, color: Color, duration: float) -> void:
	if NetworkManager.is_dedicated_server() or DisplayServer.get_name() == "headless" or hud == null:
		return
	hud.show_banner(text, color, duration)


func _award_horde_wave_clear_bonus() -> Vector2i:
	var mod_cfg: Dictionary = HORDE_MODIFIER_CONFIG.get(_horde_wave_modifier, HORDE_MODIFIER_CONFIG[HordeModifier.STANDARD])
	var bonus_c: int = int(mod_cfg.get("bonus_credits", 0))
	var bonus_s: int = int(mod_cfg.get("bonus_scrap", 0))
	if bonus_c > 0:
		_horde_bonus_credits += bonus_c
	if bonus_s > 0:
		_horde_bonus_scrap += bonus_s
	return Vector2i(bonus_c, bonus_s)


func _start_horde_tactical_break() -> void:
	_horde_in_break = true
	_horde_break_timer = HORDE_BREAK_SECONDS
	var cleared_bonus: Vector2i = _award_horde_wave_clear_bonus()
	# Recuperación táctica entre oleadas (salud, escudo, cargador y ligera reparación del nodo).
	if _player and _player.is_alive():
		_player.health_component.reset_vitals()
		_player.weapon_component.refill_magazine()
	for ally in _ally_pool:
		if not ally.is_pooled_inactive and ally.is_alive() and ally.health_component:
			ally.health_component.reset_vitals()
			if ally.weapon_component:
				ally.weapon_component.refill_magazine()
	_horde_node_hp = minf(_horde_node_hp + 15.0, 100.0)
	var break_banner: String = (
		"OLEADA %d SUPERADA — PAUSA TÁCTICA (12 s)\n+%d Créditos  |  +%d Chatarra de bono" % [_current_wave, cleared_bonus.x, cleared_bonus.y]
		if (cleared_bonus.x > 0 or cleared_bonus.y > 0)
		else "OLEADA %d SUPERADA — PAUSA TÁCTICA (12 s)" % _current_wave
	)
	_emit_horde_banner(break_banner, Color(0.35, 0.95, 0.55), 3.2)
	_emit_announcer(&"wave_clear")
	_refresh_match_hud()


func _count_combatants_in_zone() -> Vector2i:
	if _objective_zone == null:
		return Vector2i.ZERO
	var t0: int = 0
	var t1: int = 0
	for body in _objective_zone.get_overlapping_bodies():
		if not body.is_in_group("combatants"):
			continue
		if body is BotController and (body as BotController).is_pooled_inactive:
			continue
		if body.has_method("is_alive") and not bool(body.call("is_alive")):
			continue
		var tid: int = int(body.get("team_id")) if "team_id" in body else -1
		if tid == 0:
			t0 += 1
		elif tid == 1:
			t1 += 1
	return Vector2i(t0, t1)


func _is_player_in_zone() -> bool:
	if _objective_zone == null or _player == null or not _player.is_alive():
		return false
	return _objective_zone.overlaps_body(_player)


func _set_zone_color(c: Color) -> void:
	if _zone_disc_mat == null:
		return
	_zone_disc_mat.albedo_color = Color(c.r, c.g, c.b, 0.32)
	_zone_disc_mat.emission = c


func _refresh_match_hud() -> void:
	if hud == null:
		return
	if match_mode == "horde":
		var horde_obj_col: Color = (
			Color(0.35, 0.95, 0.55) if _horde_in_break
			else (Color(1.0, 0.35, 0.22) if _horde_node_hp < 40.0 else Color(0.25, 0.90, 1.0))
		)
		if _objective_zone:
			hud.set_compass_objective(_objective_zone.global_position, horde_obj_col, true)
		if _horde_in_break:
			var next_mod: int = _get_horde_modifier_for_wave(_current_wave + 1)
			var next_cfg: Dictionary = HORDE_MODIFIER_CONFIG.get(next_mod, HORDE_MODIFIER_CONFIG[HordeModifier.STANDARD])
			var next_tag: String = str(next_cfg.get("hud_tag", ""))
			var break_center: String = (
				"PAUSA %ds • SIG: %s" % [int(ceil(_horde_break_timer)), next_tag]
				if (_current_wave < HORDE_MAX_WAVES and not next_tag.is_empty())
				else "PAUSA %ds • OL. %d/%d" % [int(ceil(_horde_break_timer)), _current_wave, HORDE_MAX_WAVES]
			)
			var break_col: Color = next_cfg.get("color", Color(0.35, 0.95, 0.55)) if not next_tag.is_empty() else Color(0.35, 0.95, 0.55)
			hud.set_match_scoreboard(
				_horde_node_hp,
				0.0,
				100.0,
				"%d%%" % int(round(_horde_node_hp)),
				"0",
				break_center,
				break_col,
				_player_kills
			)
		else:
			var mod_cfg: Dictionary = HORDE_MODIFIER_CONFIG.get(_horde_wave_modifier, HORDE_MODIFIER_CONFIG[HordeModifier.STANDARD])
			var mod_tag: String = str(mod_cfg.get("hud_tag", ""))
			var tag_suffix: String = (" [%s]" % mod_tag) if not mod_tag.is_empty() else ""
			var pill_col: Color = mod_cfg.get("color", Color(0.88, 0.96, 1.0)) if not mod_tag.is_empty() else Color(0.88, 0.96, 1.0)
			var enemy_ratio: float = clampf((float(_horde_enemies_alive) / 8.0) * 100.0, 0.0, 100.0)
			hud.set_match_scoreboard(
				_horde_node_hp,
				enemy_ratio,
				100.0,
				"%d%%" % int(round(_horde_node_hp)),
				"%d" % _horde_enemies_alive,
				"HORDA %d/%d%s" % [_current_wave, HORDE_MAX_WAVES, tag_suffix],
				pill_col,
				_player_kills
			)
	else:
		var owner_txt: String = "ZONA LIBRE"
		var status_col: Color = Color(0.88, 0.96, 1.0)
		match _zone_owner:
			0:
				owner_txt = "ZONA: AETHERIS"
				status_col = Color(0.25, 0.9, 1.0)
			1:
				owner_txt = "ZONA: OXIDE"
				status_col = Color(1.0, 0.45, 0.22)
			2:
				owner_txt = "DISPUTADA"
				status_col = Color(1.0, 0.85, 0.25)
		hud.set_match_scoreboard(
			_score_aetheris,
			_score_oxide,
			ZONE_WIN_SCORE,
			str(int(round(_score_aetheris))),
			str(int(round(_score_oxide))),
			owner_txt,
			status_col,
			_player_kills
		)
		if _objective_zone:
			hud.set_compass_objective(_objective_zone.global_position, status_col, true)


func _finish_match(won: bool) -> void:
	if is_match_over:
		return
	if NetworkManager.is_lan_enet() and NetworkManager.is_server_authority():
		rpc_on_match_finished.rpc(won, _score_aetheris, _score_oxide, _current_wave, _horde_bonus_credits, _horde_bonus_scrap)
	elif NetworkManager.is_online_relay() and NetworkManager.is_server_authority():
		NetworkManager.send_relay_message("m_end", {
			"w": won,
			"sa": _score_aetheris,
			"so": _score_oxide,
			"cw": _current_wave,
			"bc": _horde_bonus_credits,
			"bs": _horde_bonus_scrap,
		})
		rpc_on_match_finished(won, _score_aetheris, _score_oxide, _current_wave, _horde_bonus_credits, _horde_bonus_scrap)
	else:
		rpc_on_match_finished(won, _score_aetheris, _score_oxide, _current_wave, _horde_bonus_credits, _horde_bonus_scrap)


@rpc("authority", "call_local", "reliable")
func rpc_on_match_finished(
	won: bool,
	final_aetheris: float,
	final_oxide: float,
	final_wave: int,
	bonus_credits: int = 0,
	bonus_scrap: int = 0
) -> void:
	if is_match_over:
		return
	is_match_over = true
	match_phase = MatchPhase.FINISHED
	match_phase_changed.emit(match_phase)
	if _intro_sequencer:
		_intro_sequencer.stop_intro(false)
	if touch_controls:
		touch_controls.set_combat_hidden(true)
	_score_aetheris = final_aetheris
	_score_oxide = final_oxide
	_current_wave = final_wave
	_horde_bonus_credits = bonus_credits
	_horde_bonus_scrap = bonus_scrap

	if NetworkManager.is_dedicated_server():
		print("[Vanguard Server] Partida finalizada (won=%s). Reiniciando en 8 s..." % str(won))
		_dedicated_restart_timer = 8.0
		return

	var local_won: bool = (not won) if (match_mode == "zone_control" and is_instance_valid(_player) and _player.team_id == 1) else won
	var op_id: String = str(_player.operator_data.id) if (_player and _player.operator_data) else "vektor"
	var cleared_wave: int = _current_wave if local_won else maxi(_current_wave - 1, 0)
	var telemetry: Dictionary = _player.get_combat_telemetry() if is_instance_valid(_player) else {
		"shots_fired": 0,
		"shots_hit": 0,
		"accuracy_pct": 0.0,
		"headshots": 0,
		"total_damage": 0,
	}
	telemetry["map_name"] = map_display_name.capitalize()
	var rewards: Dictionary = SaveManager.record_match_result(
		match_mode,
		op_id,
		local_won,
		_player_kills,
		int(round(_player_objective_sec)),
		cleared_wave if match_mode == "horde" else 0,
		_horde_bonus_credits if match_mode == "horde" else 0,
		_horde_bonus_scrap if match_mode == "horde" else 0,
		telemetry
	)

	rewards["shots_fired"] = int(telemetry.get("shots_fired", 0))
	rewards["shots_hit"] = int(telemetry.get("shots_hit", 0))
	rewards["accuracy_pct"] = float(telemetry.get("accuracy_pct", 0.0))
	rewards["headshots"] = int(telemetry.get("headshots", 0))
	rewards["total_damage"] = int(telemetry.get("total_damage", 0))

	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if summary_layer:
		summary_layer.visible = true
		if summary_layer.has_method("set_combat_telemetry"):
			summary_layer.call("set_combat_telemetry", telemetry)
	if summary_title:
		summary_title.text = "VICTORIA DE OPERACIÓN" if local_won else "DERROTA TÁCTICA"
		summary_title.modulate = Color(0.3, 0.95, 0.6) if local_won else Color(1.0, 0.4, 0.3)
	AudioManager.play_announcer(&"victory" if local_won else &"defeat", 0)
	AudioManager.play_music(&"victory" if local_won else &"defeat", 0.35)

	var dropped: Dictionary = rewards.get("dropped_module", {})
	var drop_name: String = "Ninguno"
	if not dropped.is_empty():
		var mid: String = str(dropped.get("module_id", ""))
		var tpl: GearModuleData = SaveManager.MODULE_TEMPLATES.get(mid, null)
		var label_name: String = tpl.display_name if tpl else mid
		drop_name = "%s (%d★)" % [label_name, int(dropped.get("star_tier", 1))]

	var mode_line: String = (
		"Oleada alcanzada: %d / %d" % [_current_wave, HORDE_MAX_WAVES]
		if match_mode == "horde"
		else "Marcador final: Aetheris %d — %d Oxide" % [int(round(_score_aetheris)), int(round(_score_oxide))]
	)
	var bonus_c: int = int(rewards.get("bonus_credits", 0))
	var bonus_s: int = int(rewards.get("bonus_scrap", 0))
	var economy_line: String = (
		"• +%d Créditos (+%d bono oleadas)  |  +%d Chatarra (+%d bono oleadas)" % [
			int(rewards.get("credits", 0)),
			bonus_c,
			int(rewards.get("scrap", 0)),
			bonus_s,
		]
		if (bonus_c > 0 or bonus_s > 0)
		else "• +%d Créditos  |  +%d Chatarra" % [
			int(rewards.get("credits", 0)),
			int(rewards.get("scrap", 0)),
		]
	)

	var completed_missions: Array = rewards.get("completed_missions", [])
	var mission_block: String = ""
	if not completed_missions.is_empty():
		var m_lines: PackedStringArray = PackedStringArray()
		for m_var in completed_missions:
			if m_var is Dictionary:
				var m_d: Dictionary = m_var as Dictionary
				m_lines.append("• %s (+%d Cr, +%d Ch)" % [
					str(m_d.get("title", "Contrato")),
					int(m_d.get("credits", 0)),
					int(m_d.get("scrap", 0)),
				])
		if not m_lines.is_empty():
			mission_block = "\n\nMISIONES DIARIAS COMPLETADAS:\n%s" % "\n".join(m_lines)

	if summary_body:
		summary_body.text = "%s\nBajas confirmadas: %d | Tiempo en objetivo: %ds\n\nRECOMPENSAS (PROGRESIÓN LOCAL JUSTA):\n• +%d XP de Cuenta y Maestría\n%s\n• Módulo obtenido: %s%s" % [
			mode_line,
			_player_kills,
			int(round(_player_objective_sec)),
			int(rewards.get("xp", 0)),
			economy_line,
			drop_name,
			mission_block,
		]

	match_finished.emit(won, rewards)


func _on_replay_pressed() -> void:
	get_tree().paused = false
	if NetworkManager.is_networked() and NetworkManager.is_server_authority():
		NetworkManager.host_launch_match()
	else:
		get_tree().reload_current_scene()


func _on_lobby_pressed() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if NetworkManager.is_networked():
		NetworkManager.disconnect_network()
	get_tree().change_scene_to_file("res://scenes/main/main_menu.tscn")


# ===========================================================================
# TRANSPORTE ONLINE RELAY (Supabase Realtime WebSocket Broadcast)
# ===========================================================================
func _broadcast_online_bot_batch() -> void:
	var batch: Array = []
	_append_bot_pool_to_batch(_ally_pool, batch)
	_append_bot_pool_to_batch(_enemy_pool, batch)
	if not batch.is_empty():
		NetworkManager.send_relay_message("b_batch", { "b": batch })


func _append_bot_pool_to_batch(pool: Array[BotController], out_batch: Array) -> void:
	for b in pool:
		var is_vis: bool = (not b.is_pooled_inactive) and b.visible
		var prev_vis: bool = bool(_relay_bot_last_vis.get(b.name, false))
		if not is_vis and not prev_vis:
			continue
		_relay_bot_last_vis[b.name] = is_vis
		var hp_cur: float = b.health_component.current_health if b.health_component else 0.0
		var hp_max: float = b.health_component.max_health if b.health_component else 200.0
		var op_id: String = str(b.operator_data.id) if b.operator_data else "vektor"
		out_batch.append([
			b.name,
			snappedf(b.global_position.x, 0.05),
			snappedf(b.global_position.y, 0.05),
			snappedf(b.global_position.z, 0.05),
			snappedf(b.rotation.y, 0.02),
			int(round(hp_cur)),
			int(round(hp_max)),
			1 if is_vis else 0,
			b.team_id,
			op_id,
		])


func _find_bot_by_name(bot_name: String) -> BotController:
	for b in _ally_pool:
		if b.name == bot_name:
			return b
	for e in _enemy_pool:
		if e.name == bot_name:
			return e
	return null


func _on_relay_game_message(sender_id: int, msg_type: String, data: Dictionary) -> void:
	if not is_inside_tree():
		return
	match msg_type:
		"p_pose":
			var pid: int = int(data.get("id", sender_id))
			if pid == NetworkManager.get_local_peer_id():
				return
			var rp: PlayerController = _remote_players.get(pid, null) as PlayerController
			if is_instance_valid(rp):
				var arr: Variant = data.get("p", null)
				if typeof(arr) == TYPE_ARRAY and (arr as Array).size() >= 3:
					var pa: Array = arr as Array
					var pos: Vector3 = Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
					rp.apply_remote_relay_pose(
						pos,
						float(data.get("y", 0.0)),
						float(data.get("pt", 0.0)),
						int(data.get("st", 0)),
						bool(data.get("al", true))
					)
		"p_fire":
			var fpid: int = int(data.get("id", sender_id))
			if fpid == NetworkManager.get_local_peer_id():
				return
			var frp: PlayerController = _remote_players.get(fpid, null) as PlayerController
			var o_arr: Variant = data.get("o", null)
			var h_arr: Variant = data.get("h", null)
			if typeof(o_arr) == TYPE_ARRAY and typeof(h_arr) == TYPE_ARRAY and (o_arr as Array).size() >= 3 and (h_arr as Array).size() >= 3:
				var oa: Array = o_arr as Array
				var ha: Array = h_arr as Array
				var from_v: Vector3 = Vector3(float(oa[0]), float(oa[1]), float(oa[2]))
				var to_v: Vector3 = Vector3(float(ha[0]), float(ha[1]), float(ha[2]))
				var wid: StringName = StringName(str(data.get("wid", "ar_pulse_mk1")))
				AudioManager.play_weapon_fire_3d(wid, from_v)
				if is_instance_valid(frp) and frp.weapon_component:
					frp.weapon_component.spawn_remote_tracer(from_v, to_v)
		"p_dmg":
			var target_pid: int = int(data.get("tid", 0))
			if target_pid == NetworkManager.get_local_peer_id() and is_instance_valid(_player):
				var pos_v: Vector3 = _player.global_position
				var p_arr: Variant = data.get("pos", null)
				if typeof(p_arr) == TYPE_ARRAY and (p_arr as Array).size() >= 3:
					var pa2: Array = p_arr as Array
					pos_v = Vector3(float(pa2[0]), float(pa2[1]), float(pa2[2]))
				_player.apply_remote_relay_damage(
					float(data.get("dmg", 0.0)),
					bool(data.get("hs", false)),
					pos_v,
					int(data.get("aid", sender_id)),
					str(data.get("an", ""))
				)
		"p_died":
			var v_pid: int = int(data.get("vid", 0))
			var k_pid: int = int(data.get("kid", 0))
			rpc_report_player_death(v_pid, k_pid, str(data.get("kn", "Operador")), str(data.get("vn", "Operador")), int(data.get("kt", 0)))
		"k_conf":
			if int(data.get("kid", 0)) == NetworkManager.get_local_peer_id():
				rpc_confirm_remote_kill()
		"b_dmg":
			if not NetworkManager.is_server_authority():
				return
			var bot_node: BotController = _find_bot_by_name(str(data.get("bn", "")))
			if is_instance_valid(bot_node):
				var atk_pid: int = int(data.get("aid", sender_id))
				var atk_node: Node = _remote_players.get(atk_pid, null) as Node
				bot_node.apply_damage(float(data.get("dmg", 0.0)), atk_node, bool(data.get("hs", false)))
		"b_batch":
			if NetworkManager.is_server_authority():
				return
			var list_v: Variant = data.get("b", null)
			if typeof(list_v) != TYPE_ARRAY:
				return
			for row_v in (list_v as Array):
				if typeof(row_v) != TYPE_ARRAY or (row_v as Array).size() < 10:
					continue
				var r: Array = row_v as Array
				var bn_node: BotController = _find_bot_by_name(str(r[0]))
				if is_instance_valid(bn_node):
					bn_node.apply_remote_relay_state(
						Vector3(float(r[1]), float(r[2]), float(r[3])),
						float(r[4]),
						float(r[5]),
						float(r[6]),
						int(r[7]) == 1,
						int(r[8]),
						str(r[9])
					)
		"m_intro":
			if not NetworkManager.is_server_authority():
				rpc_begin_prematch_intro(float(data.get("dur", prematch_intro_duration)))
		"m_ptimer":
			if not NetworkManager.is_server_authority():
				rpc_sync_prematch_timer(float(data.get("rem", 0.0)), float(data.get("tot", prematch_intro_duration)))
		"m_live":
			if not NetworkManager.is_server_authority():
				rpc_begin_live_match()
		"m_state":
			if not NetworkManager.is_server_authority():
				rpc_sync_match_state(
					float(data.get("sa", 0.0)),
					float(data.get("so", 0.0)),
					int(data.get("zo", -1)),
					int(data.get("w", 0)),
					int(data.get("ha", 0)),
					bool(data.get("hb", false)),
					float(data.get("hbt", 0.0)),
					float(data.get("hn", 100.0)),
					bool(data.get("hbs", false)),
					int(data.get("hm", 0)),
					int(data.get("hbc", 0)),
					int(data.get("hbr", 0))
				)
		"m_kf":
			if not NetworkManager.is_server_authority():
				rpc_push_kill_feed(str(data.get("k", "")), str(data.get("v", "")), int(data.get("t", 0)))
		"m_callout":
			if not NetworkManager.is_server_authority():
				rpc_push_tactical_callout(int(data.get("t", 0)), str(data.get("m", "")), Color.html(str(data.get("c", "47e6ff"))))
		"m_banner":
			if not NetworkManager.is_server_authority():
				rpc_horde_banner(str(data.get("txt", "")), Color.html(str(data.get("c", "47e6ff"))), float(data.get("dur", 3.0)))
		"m_ann":
			if not NetworkManager.is_server_authority():
				rpc_play_announcer(StringName(str(data.get("e", ""))))
		"m_mus":
			if not NetworkManager.is_server_authority():
				rpc_play_music(StringName(str(data.get("tr", "combat"))))
		"m_end":
			if not NetworkManager.is_server_authority():
				rpc_on_match_finished(
					bool(data.get("w", false)),
					float(data.get("sa", 0.0)),
					float(data.get("so", 0.0)),
					int(data.get("cw", 0)),
					int(data.get("bc", 0)),
					int(data.get("bs", 0))
				)
