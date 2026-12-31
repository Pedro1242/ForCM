extends Node
## Autoload: SaveManager (sin class_name para evitar colisión con el singleton en Godot 4).
## Encargado de la persistencia 100 % local en JSON (user://vanguard_profile.json).
## Maneja progresión justa de cuenta, desbloqueo directo de operadores, maestría/skins,
## inventario de módulos 1–6★ con fusión garantizada 3-a-1 y configuración de partida.

signal profile_loaded(profile_data: Dictionary)
signal profile_saved()
signal account_leveled_up(new_level: int)
signal daily_missions_updated()

const SAVE_PATH: String = "user://vanguard_profile.json"
const SCHEMA_VERSION: int = 1

const MODULE_TEMPLATES: Dictionary = {
	"mod_optics_reflex": preload("res://data/modules/mod_optics_reflex.tres"),
	"mod_chassis_aegis": preload("res://data/modules/mod_chassis_aegis.tres"),
	"mod_core_capacitor": preload("res://data/modules/mod_core_capacitor.tres"),
	"mod_grip_kinetic": preload("res://data/modules/mod_grip_kinetic.tres"),
}

const OPERATOR_RESOURCES: Dictionary = {
	"vektor": preload("res://data/operators/vektor.tres"),
	"bastion": preload("res://data/operators/bastion.tres"),
	"wraith": preload("res://data/operators/wraith.tres"),
	"volt": preload("res://data/operators/volt.tres"),
}

const MAP_REGISTRY: Dictionary = {
	"arena_sector_01": {
		"name": "ARENA SECTOR 01",
		"short_name": "Sector 01",
		"scene_path": "res://scenes/maps/arena_sector_01.tscn",
	},
	"arena_sector_02": {
		"name": "REFINERÍA OXIDE",
		"short_name": "Refinería Oxide",
		"scene_path": "res://scenes/maps/arena_sector_02.tscn",
	},
	"arena_sector_03": {
		"name": "AZOTEA ZENITH",
		"short_name": "Azotea Zenith",
		"subtitle": "Azotea competitiva 3 carriles • Wall-Run & Helipuerto",
		"scene_path": "res://scenes/maps/arena_sector_03.tscn",
	},
}

const SLOT_NAMES: Dictionary = {
	GearModuleData.SlotType.OPTICS: "OPTICS",
	GearModuleData.SlotType.CHASSIS: "CHASSIS",
	GearModuleData.SlotType.CORE: "CORE",
	GearModuleData.SlotType.GRIP: "GRIP",
}

const DAILY_POOL_COMBAT: Array[Dictionary] = [
	{ "id": "daily_kills_10", "title": "Logra 10 bajas", "description": "Elimina 10 enemigos en cualquier modo.", "metric": "kills", "target": 10, "credits": 140, "scrap": 18 },
	{ "id": "daily_kills_16", "title": "Logra 16 bajas", "description": "Elimina 16 enemigos en combate.", "metric": "kills", "target": 16, "credits": 200, "scrap": 26 },
	{ "id": "daily_headshots_4", "title": "Acierta 4 headshots", "description": "Conecta 4 disparos críticos a la cabeza.", "metric": "headshots", "target": 4, "credits": 160, "scrap": 22 },
	{ "id": "daily_damage_1800", "title": "Inflige 1 800 de daño", "description": "Causa 1 800 puntos de daño en partidas.", "metric": "damage", "target": 1800, "credits": 150, "scrap": 20 },
]

const DAILY_POOL_OBJECTIVE: Array[Dictionary] = [
	{ "id": "daily_zone_45", "title": "Captura o defiende la zona", "description": "Acumula 45 s controlando o defendiendo la zona.", "metric": "objective_seconds", "target": 45, "credits": 150, "scrap": 20 },
	{ "id": "daily_zone_75", "title": "Control táctico (75 s)", "description": "Permanece 75 s dentro de la zona objetivo.", "metric": "objective_seconds", "target": 75, "credits": 210, "scrap": 28 },
	{ "id": "daily_zone_win_1", "title": "Victoria en Zona 4v4", "description": "Gana 1 partida de Control de Zona 4v4.", "metric": "zone_wins", "target": 1, "credits": 180, "scrap": 24 },
]

const DAILY_POOL_OPERATIONS: Array[Dictionary] = [
	{ "id": "daily_horde_match_1", "title": "Completa 1 partida en Horda", "description": "Finaliza 1 operación completa en Modo Horda PvE.", "metric": "horde_matches", "target": 1, "credits": 160, "scrap": 22 },
	{ "id": "daily_horde_waves_5", "title": "Supera 5 oleadas en Horda", "description": "Completa 5 oleadas acumuladas en Modo Horda PvE.", "metric": "horde_waves", "target": 5, "credits": 190, "scrap": 25 },
	{ "id": "daily_matches_2", "title": "Completa 2 partidas", "description": "Termina 2 partidas en Control de Zona o Horda.", "metric": "matches", "target": 2, "credits": 150, "scrap": 20 },
]

var profile: Dictionary = {}
var active_save_path: String = SAVE_PATH
## Modo seleccionado para MatchBootstrap ("zone_control" o "horde").
var active_match_mode: String = "zone_control"
## Mapa seleccionado para MatchBootstrap ("arena_sector_01", "arena_sector_02" o "arena_sector_03").
var active_map_id: String = "arena_sector_01"
var _uid_counter: int = 0
const OPERATOR_MILESTONES: Dictionary = {
	"vektor": [
		{ "tier": 1, "badge": "★", "title": "Tirador de Pulso", "kills": 5, "wins": 1 },
		{ "tier": 2, "badge": "★★", "title": "Vanguardia Aetheris", "kills": 18, "wins": 3 },
		{ "tier": 3, "badge": "★★★", "title": "Leyenda del Pulso", "kills": 40, "wins": 8 },
	],
	"bastion": [
		{ "tier": 1, "badge": "★", "title": "Escudo Aegis", "kills": 5, "wins": 1 },
		{ "tier": 2, "badge": "★★", "title": "Muralla Viva", "kills": 18, "wins": 3 },
		{ "tier": 3, "badge": "★★★", "title": "Bastión Inmortal", "kills": 40, "wins": 8 },
	],
	"wraith": [
		{ "tier": 1, "badge": "★", "title": "Sombra Oxide", "kills": 5, "wins": 1 },
		{ "tier": 2, "badge": "★★", "title": "Filo Fantasma", "kills": 18, "wins": 3 },
		{ "tier": 3, "badge": "★★★", "title": "Espectro Cero", "kills": 40, "wins": 8 },
	],
	"volt": [
		{ "tier": 1, "badge": "★", "title": "Chispa Táctica", "kills": 5, "wins": 1 },
		{ "tier": 2, "badge": "★★", "title": "Sobrecarga Arc", "kills": 18, "wins": 3 },
		{ "tier": 3, "badge": "★★★", "title": "Tormenta Volt", "kills": 40, "wins": 8 },
	],
}
const MAX_MATCH_HISTORY: int = 10

var _daily_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	load_profile()


func switch_active_profile(new_path: String, callsign: String) -> void:
	if new_path.is_empty():
		new_path = SAVE_PATH
	var dir_path: String = new_path.get_base_dir()
	if dir_path != "user://" and dir_path != "user:":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	active_save_path = new_path
	load_profile()
	if not callsign.is_empty() and str(profile.get("player_callsign", "")) != callsign:
		profile["player_callsign"] = callsign
		save_profile(false)


func apply_cloud_profile_data(cloud_dict: Dictionary, callsign: String) -> void:
	if cloud_dict.is_empty():
		return
	profile = _merge_with_defaults(cloud_dict, create_default_profile())
	if not callsign.is_empty():
		profile["player_callsign"] = callsign
	ensure_daily_missions(false)
	_refresh_all_mastery_milestones()
	save_profile(false)
	profile_loaded.emit(profile)


func create_default_profile() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"player_callsign": "Vanguard-01",
		"account_level": 1,
		"account_xp": 0,
		"credits": 600,
		"scrap_parts": 40,
		"unlocked_operators": ["vektor", "bastion"],
		"selected_operator": "vektor",
		"equipped_title": "",
		"operator_mastery": {
			"vektor": { "xp": 0, "level": 1, "kills": 0, "wins": 0, "assists": 0, "matches": 0, "objective_seconds": 0, "horde_waves": 0, "unlocked_skins": ["default"], "equipped_skin": "default", "unlocked_titles": [] },
			"bastion": { "xp": 0, "level": 1, "kills": 0, "wins": 0, "assists": 0, "matches": 0, "objective_seconds": 0, "horde_waves": 0, "unlocked_skins": ["default"], "equipped_skin": "default", "unlocked_titles": [] },
			"wraith": { "xp": 0, "level": 1, "kills": 0, "wins": 0, "assists": 0, "matches": 0, "objective_seconds": 0, "horde_waves": 0, "unlocked_skins": ["default"], "equipped_skin": "default", "unlocked_titles": [] },
			"volt": { "xp": 0, "level": 1, "kills": 0, "wins": 0, "assists": 0, "matches": 0, "objective_seconds": 0, "horde_waves": 0, "unlocked_skins": ["default"], "equipped_skin": "default", "unlocked_titles": [] },
		},
		# Arranque justo con 3 módulos iguales 1★ para probar el equipamiento y la fusión 3-a-1.
		"gear_inventory": [
			{ "uid": "starter_core_1", "module_id": "mod_core_capacitor", "star_tier": 1, "level": 1 },
			{ "uid": "starter_core_2", "module_id": "mod_core_capacitor", "star_tier": 1, "level": 1 },
			{ "uid": "starter_core_3", "module_id": "mod_core_capacitor", "star_tier": 1, "level": 1 },
			{ "uid": "starter_chassis_1", "module_id": "mod_chassis_aegis", "star_tier": 1, "level": 1 },
		],
		"equipped_loadouts": {
			"vektor": { "OPTICS": "", "CHASSIS": "starter_chassis_1", "CORE": "starter_core_1", "GRIP": "" },
			"bastion": { "OPTICS": "", "CHASSIS": "", "CORE": "", "GRIP": "" },
			"wraith": { "OPTICS": "", "CHASSIS": "", "CORE": "", "GRIP": "" },
			"volt": { "OPTICS": "", "CHASSIS": "", "CORE": "", "GRIP": "" },
		},
		"stats": {
			"highest_horde_wave": 0,
			"zone_control_wins": 0,
			"total_matches": 0,
		},
		"daily_missions": {
			"date": "",
			"contracts": [],
		},
		"match_history": [],
		"settings": {
			"mouse_sensitivity": 0.0022,
			"ads_sensitivity_scale": 0.65,
			"fov": 80.0,
			"bot_difficulty": "normal",
		},
	}


func load_profile() -> void:
	if not FileAccess.file_exists(active_save_path):
		profile = create_default_profile()
		save_profile(false)
		profile_loaded.emit(profile)
		return

	var file: FileAccess = FileAccess.open(active_save_path, FileAccess.READ)
	if file == null:
		push_warning("SaveManager: No se pudo abrir %s; usando perfil por defecto." % active_save_path)
		profile = create_default_profile()
		profile_loaded.emit(profile)
		return

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()

	if typeof(parsed) == TYPE_DICTIONARY:
		profile = _merge_with_defaults(parsed, create_default_profile())
		# Si el perfil provenía del Milestone 1/2 sin módulos iniciales ni partidas, dar el kit base 1★.
		var stats_dict: Dictionary = profile.get("stats", {})
		var inv_arr: Array = profile.get("gear_inventory", [])
		if int(stats_dict.get("total_matches", 0)) == 0 and inv_arr.is_empty():
			var defs: Dictionary = create_default_profile()
			profile["gear_inventory"] = defs["gear_inventory"]
			profile["equipped_loadouts"] = defs["equipped_loadouts"]
			save_profile(false)
	else:
		push_warning("SaveManager: JSON inválido; restaurando perfil limpio.")
		profile = create_default_profile()
		save_profile(false)

	if ensure_daily_missions(false):
		save_profile(false)
	profile_loaded.emit(profile)


func save_profile(sync_cloud: bool = true) -> void:
	var file: FileAccess = FileAccess.open(active_save_path, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: Error al escribir en %s." % active_save_path)
		return
	file.store_string(JSON.stringify(profile, "\t"))
	file.close()
	profile_saved.emit()
	if sync_cloud and has_node("/root/AuthService"):
		var auth: Node = get_node("/root/AuthService")
		if auth.has_method("queue_profile_sync"):
			auth.call("queue_profile_sync")


func get_xp_required_for_level(level: int) -> int:
	return 800 + (level - 1) * 350


func add_account_xp(amount: int) -> void:
	if amount <= 0:
		return
	profile["account_xp"] = int(profile["account_xp"]) + amount
	var current_level: int = int(profile["account_level"])
	while int(profile["account_xp"]) >= get_xp_required_for_level(current_level):
		profile["account_xp"] = int(profile["account_xp"]) - get_xp_required_for_level(current_level)
		current_level += 1
		profile["account_level"] = current_level
		account_leveled_up.emit(current_level)
	save_profile()


func get_map_info(map_id: String) -> Dictionary:
	if MAP_REGISTRY.has(map_id):
		return MAP_REGISTRY[map_id] as Dictionary
	return MAP_REGISTRY["arena_sector_01"] as Dictionary


func get_selected_operator_resource() -> OperatorData:
	var op_id: String = str(profile.get("selected_operator", "vektor"))
	if OPERATOR_RESOURCES.has(op_id):
		return OPERATOR_RESOURCES[op_id]
	return OPERATOR_RESOURCES["vektor"]


func is_operator_unlocked(op_id: String) -> bool:
	var unlocked: Array = profile.get("unlocked_operators", [])
	return unlocked.has(op_id)


func select_operator(op_id: String) -> bool:
	if not is_operator_unlocked(op_id) or not OPERATOR_RESOURCES.has(op_id):
		return false
	profile["selected_operator"] = op_id
	save_profile()
	return true


## Desbloqueo directo y justo: gratis al alcanzar el nivel de cuenta requerido O con Créditos ganados jugando.
func try_unlock_operator(op_id: String) -> bool:
	if is_operator_unlocked(op_id) or not OPERATOR_RESOURCES.has(op_id):
		return false
	var op: OperatorData = OPERATOR_RESOURCES[op_id]
	var acc_lvl: int = int(profile.get("account_level", 1))
	var credits: int = int(profile.get("credits", 0))

	if acc_lvl >= op.unlock_account_level:
		(profile["unlocked_operators"] as Array).append(op_id)
		save_profile()
		return true

	if credits >= op.unlock_credits_cost:
		profile["credits"] = credits - op.unlock_credits_cost
		(profile["unlocked_operators"] as Array).append(op_id)
		save_profile()
		return true

	return false


func get_bot_difficulty_enum() -> int:
	var diff_str: String = str((profile.get("settings", {}) as Dictionary).get("bot_difficulty", "normal"))
	match diff_str:
		"easy":
			return BotController.Difficulty.EASY
		"hard":
			return BotController.Difficulty.HARD
		_:
			return BotController.Difficulty.NORMAL


func set_bot_difficulty(diff_str: String) -> void:
	if not (diff_str in ["easy", "normal", "hard"]):
		return
	(profile["settings"] as Dictionary)["bot_difficulty"] = diff_str
	save_profile()


func add_gear_module(module_id: String, star_tier: int = 1) -> Dictionary:
	if not MODULE_TEMPLATES.has(module_id):
		return {}
	_uid_counter += 1
	var item: Dictionary = {
		"uid": "%s_%d_%d_%d" % [module_id, star_tier, int(Time.get_unix_time_from_system()), _uid_counter],
		"module_id": module_id,
		"star_tier": clampi(star_tier, 1, 6),
		"level": 1,
	}
	(profile["gear_inventory"] as Array).append(item)
	save_profile()
	return item


func craft_starter_module(module_id: String, credits_cost: int = 150) -> Dictionary:
	var credits: int = int(profile.get("credits", 0))
	if credits < credits_cost or not MODULE_TEMPLATES.has(module_id):
		return {}
	profile["credits"] = credits - credits_cost
	return add_gear_module(module_id, 1)


func equip_module_for_operator(op_id: String, uid: String) -> bool:
	var item: Dictionary = find_module_by_uid(uid)
	if item.is_empty():
		return false
	var tpl: GearModuleData = MODULE_TEMPLATES.get(str(item.get("module_id", "")), null)
	if tpl == null:
		return false
	var slot_key: String = SLOT_NAMES.get(tpl.slot, "CORE")
	var loadouts: Dictionary = profile["equipped_loadouts"]
	if not loadouts.has(op_id):
		loadouts[op_id] = { "OPTICS": "", "CHASSIS": "", "CORE": "", "GRIP": "" }
	(loadouts[op_id] as Dictionary)[slot_key] = uid
	save_profile()
	return true


func find_module_by_uid(uid: String) -> Dictionary:
	for item in (profile.get("gear_inventory", []) as Array):
		if item is Dictionary and str((item as Dictionary).get("uid", "")) == uid:
			return item as Dictionary
	return {}


## Suma los bonos acotados de los módulos equipados para un operador.
func get_equipped_modifiers(op_id: String) -> Dictionary:
	var total: Dictionary = {
		"max_health_bonus_pct": 0.0,
		"health_regen_bonus_pct": 0.0,
		"reload_speed_bonus_pct": 0.0,
		"core_gain_bonus_pct": 0.0,
		"spread_reduction_pct": 0.0,
	}
	var loadouts: Dictionary = profile.get("equipped_loadouts", {})
	if not loadouts.has(op_id):
		return total
	var slots: Dictionary = loadouts[op_id]
	for slot_key in slots.keys():
		var uid: String = str(slots[slot_key])
		if uid.is_empty():
			continue
		var item: Dictionary = find_module_by_uid(uid)
		if item.is_empty():
			continue
		var tpl: GearModuleData = MODULE_TEMPLATES.get(str(item.get("module_id", "")), null)
		if tpl == null:
			continue
		var inst: GearModuleData = tpl.duplicate() as GearModuleData
		inst.star_tier = int(item.get("star_tier", 1))
		inst.upgrade_level = int(item.get("level", 1))
		var eff: Dictionary = inst.get_effective_modifiers()
		for k in total.keys():
			total[k] = minf(float(total[k]) + float(eff.get(k, 0.0)), 0.30)
	return total


## Fusión garantizada 3-a-1 (100 % éxito, cero RNG).
func fuse_gear_modules(uids: Array[String]) -> Dictionary:
	if uids.size() != 3:
		return {}

	var inv: Array = profile["gear_inventory"]
	var matched: Array[Dictionary] = []
	for item in inv:
		if item is Dictionary and uids.has(str((item as Dictionary).get("uid", ""))):
			matched.append(item as Dictionary)

	if matched.size() != 3:
		return {}

	var base_id: String = str(matched[0].get("module_id", ""))
	var base_tier: int = int(matched[0].get("star_tier", 1))
	if base_tier >= 6:
		return {}

	for item in matched:
		if str(item.get("module_id", "")) != base_id or int(item.get("star_tier", 1)) != base_tier:
			return {}

	# Limpiar referencias equipadas si alguna de las 3 piezas consumidas estaba equipada.
	var loadouts: Dictionary = profile["equipped_loadouts"]
	for op_k in loadouts.keys():
		var op_slots: Dictionary = loadouts[op_k]
		for slot_k in op_slots.keys():
			if uids.has(str(op_slots[slot_k])):
				op_slots[slot_k] = ""

	for uid in uids:
		for i in range(inv.size() - 1, -1, -1):
			if inv[i] is Dictionary and str((inv[i] as Dictionary).get("uid", "")) == uid:
				inv.remove_at(i)
				break

	_uid_counter += 1
	var fused_item: Dictionary = {
		"uid": "%s_%d_%d_%d" % [base_id, base_tier + 1, int(Time.get_unix_time_from_system()), _uid_counter],
		"module_id": base_id,
		"star_tier": base_tier + 1,
		"level": 1,
	}
	inv.append(fused_item)
	save_profile()
	return fused_item


## Registra recompensas justas al finalizar Control de Zona 4v4 o Modo Horda PvE.
func record_match_result(
	mode: String,
	op_id: String,
	won: bool,
	kills: int,
	objective_seconds: int,
	horde_wave: int,
	bonus_credits: int = 0,
	bonus_scrap: int = 0,
	extra_telemetry: Dictionary = {}
) -> Dictionary:
	var safe_bonus_credits: int = clampi(bonus_credits, 0, 1000) if mode == "horde" else 0
	var safe_bonus_scrap: int = clampi(bonus_scrap, 0, 250) if mode == "horde" else 0
	var xp_gain: int = 260 + kills * 28 + objective_seconds * 4 + horde_wave * 45 + (180 if won else 60)
	var credits_gain: int = 120 + kills * 12 + horde_wave * 25 + (100 if won else 40) + safe_bonus_credits
	var scrap_gain: int = 15 + kills * 2 + horde_wave * 5 + safe_bonus_scrap

	profile["credits"] = int(profile.get("credits", 0)) + credits_gain
	profile["scrap_parts"] = int(profile.get("scrap_parts", 0)) + scrap_gain

	var stats: Dictionary = profile["stats"]
	stats["total_matches"] = int(stats.get("total_matches", 0)) + 1
	if mode == "zone_control" and won:
		stats["zone_control_wins"] = int(stats.get("zone_control_wins", 0)) + 1
	if mode == "horde" and horde_wave > int(stats.get("highest_horde_wave", 0)):
		stats["highest_horde_wave"] = horde_wave

	# Maestría del operador + desbloqueo automático de skins, insignias y títulos por hitos.
	var mastery_map: Dictionary = profile["operator_mastery"]
	if mastery_map.has(op_id):
		var m: Dictionary = mastery_map[op_id]
		m["xp"] = int(m.get("xp", 0)) + xp_gain
		m["level"] = 1 + int(int(m["xp"]) / 600)
		m["kills"] = int(m.get("kills", 0)) + kills
		if won:
			m["wins"] = int(m.get("wins", 0)) + 1
		m["matches"] = int(m.get("matches", 0)) + 1
		m["objective_seconds"] = int(m.get("objective_seconds", 0)) + objective_seconds
		m["horde_waves"] = int(m.get("horde_waves", 0)) + horde_wave
		_check_mastery_skins(op_id, m)
		_check_mastery_milestones(op_id, m)

	# Historial local/nube de las últimas 10 partidas.
	var match_score: int = (
		horde_wave * 240 + kills * 35 + (400 if won else 0)
		if mode == "horde"
		else (600 if won else 180) + kills * 45 + objective_seconds * 12
	)
	_append_match_history(
		mode,
		op_id,
		str(extra_telemetry.get("map_name", "Arena Sector 01")),
		won,
		kills,
		match_score,
		horde_wave,
		float(extra_telemetry.get("accuracy_pct", 0.0)),
		int(extra_telemetry.get("headshots", 0))
	)

	# Progreso de contratos diarios (deterministas por fecha, 0 RNG).
	var mission_summary: Dictionary = _advance_daily_missions(mode, won, kills, objective_seconds, horde_wave, extra_telemetry)

	# Recompensa garantizada de módulo (1★ o 2★ si victoria/oleada >= 5).
	var mod_keys: Array = MODULE_TEMPLATES.keys()
	var dropped_mod_id: String = str(mod_keys[int(stats["total_matches"]) % mod_keys.size()])
	var drop_star: int = 2 if (won or horde_wave >= 5) else 1
	var dropped_item: Dictionary = add_gear_module(dropped_mod_id, drop_star)

	add_account_xp(xp_gain)
	if has_node("/root/AuthService"):
		get_node("/root/AuthService").call("submit_match_score", mode, op_id, won, kills, objective_seconds, horde_wave)

	return {
		"xp": xp_gain,
		"credits": credits_gain,
		"scrap": scrap_gain,
		"bonus_credits": safe_bonus_credits,
		"bonus_scrap": safe_bonus_scrap,
		"mission_credits": int(mission_summary.get("credits", 0)),
		"mission_scrap": int(mission_summary.get("scrap", 0)),
		"completed_missions": mission_summary.get("completed", []),
		"dropped_module": dropped_item,
	}


func get_current_date_key() -> String:
	return Time.get_date_string_from_system(false)


func get_daily_missions() -> Dictionary:
	ensure_daily_missions(true)
	var dm: Variant = profile.get("daily_missions", {})
	return dm as Dictionary if typeof(dm) == TYPE_DICTIONARY else { "date": get_current_date_key(), "contracts": [] }


func ensure_daily_missions(persist_if_changed: bool = true) -> bool:
	var today: String = get_current_date_key()
	var dm: Variant = profile.get("daily_missions", {})
	var dm_dict: Dictionary = dm as Dictionary if typeof(dm) == TYPE_DICTIONARY else {}
	var existing_date: String = str(dm_dict.get("date", ""))
	var existing_contracts: Variant = dm_dict.get("contracts", [])
	var valid_list: bool = typeof(existing_contracts) == TYPE_ARRAY and (existing_contracts as Array).size() == 3
	if existing_date == today and valid_list:
		return false

	profile["daily_missions"] = {
		"date": today,
		"contracts": _generate_daily_contracts_for_date(today),
	}
	if persist_if_changed:
		save_profile()
	daily_missions_updated.emit()
	return true


func _generate_daily_contracts_for_date(date_str: String) -> Array[Dictionary]:
	_daily_rng.seed = _hash_date_seed(date_str)
	var picks: Array[Dictionary] = [
		DAILY_POOL_COMBAT[_daily_rng.randi_range(0, DAILY_POOL_COMBAT.size() - 1)],
		DAILY_POOL_OBJECTIVE[_daily_rng.randi_range(0, DAILY_POOL_OBJECTIVE.size() - 1)],
		DAILY_POOL_OPERATIONS[_daily_rng.randi_range(0, DAILY_POOL_OPERATIONS.size() - 1)],
	]
	var out: Array[Dictionary] = []
	for tpl in picks:
		out.append({
			"id": str(tpl.get("id", "")),
			"title": str(tpl.get("title", "")),
			"description": str(tpl.get("description", "")),
			"metric": str(tpl.get("metric", "kills")),
			"progress": 0,
			"target": int(tpl.get("target", 1)),
			"reward_credits": int(tpl.get("credits", 100)),
			"reward_scrap": int(tpl.get("scrap", 15)),
			"completed": false,
			"reward_claimed": false,
		})
	return out


func _hash_date_seed(date_str: String) -> int:
	var h: int = 2166136261
	for i in range(date_str.length()):
		h = int((h ^ date_str.unicode_at(i)) * 16777619) & 0x7FFFFFFF
	return maxi(h, 1)


func _advance_daily_missions(
	mode: String,
	won: bool,
	kills: int,
	objective_seconds: int,
	horde_wave: int,
	extra_telemetry: Dictionary
) -> Dictionary:
	ensure_daily_missions(false)
	var dm: Dictionary = profile.get("daily_missions", {}) as Dictionary
	var contracts: Array = dm.get("contracts", []) as Array
	var headshots: int = maxi(int(extra_telemetry.get("headshots", 0)), 0)
	var total_dmg: int = maxi(int(extra_telemetry.get("total_damage", 0)), 0)

	var total_mission_credits: int = 0
	var total_mission_scrap: int = 0
	var newly_completed: Array[Dictionary] = []
	var any_progress: bool = false

	for item_var in contracts:
		if not (item_var is Dictionary):
			continue
		var c: Dictionary = item_var as Dictionary
		if bool(c.get("completed", false)):
			continue
		var metric: String = str(c.get("metric", ""))
		var delta: int = 0
		match metric:
			"kills":
				delta = maxi(kills, 0)
			"headshots":
				delta = headshots
			"damage":
				delta = total_dmg
			"objective_seconds":
				delta = maxi(objective_seconds, 0)
			"zone_wins":
				delta = 1 if (mode == "zone_control" and won) else 0
			"horde_matches":
				delta = 1 if mode == "horde" else 0
			"horde_waves":
				delta = maxi(horde_wave, 0) if mode == "horde" else 0
			"matches":
				delta = 1
		if delta <= 0:
			continue

		any_progress = true
		var target: int = maxi(int(c.get("target", 1)), 1)
		var next_prog: int = mini(int(c.get("progress", 0)) + delta, target)
		c["progress"] = next_prog
		if next_prog >= target:
			c["completed"] = true
			if not bool(c.get("reward_claimed", false)):
				c["reward_claimed"] = true
				var rc: int = clampi(int(c.get("reward_credits", 0)), 0, 500)
				var rs: int = clampi(int(c.get("reward_scrap", 0)), 0, 100)
				profile["credits"] = int(profile.get("credits", 0)) + rc
				profile["scrap_parts"] = int(profile.get("scrap_parts", 0)) + rs
				total_mission_credits += rc
				total_mission_scrap += rs
				newly_completed.append({
					"id": str(c.get("id", "")),
					"title": str(c.get("title", "")),
					"credits": rc,
					"scrap": rs,
				})

	if any_progress:
		daily_missions_updated.emit()

	return {
		"credits": total_mission_credits,
		"scrap": total_mission_scrap,
		"completed": newly_completed,
	}


func _check_mastery_skins(op_id: String, m: Dictionary) -> void:
	var op: OperatorData = OPERATOR_RESOURCES.get(op_id, null)
	if op == null:
		return
	var unlocked: Array = m.get("unlocked_skins", ["default"])
	for skin_id in op.mastery_skin_milestones.keys():
		if unlocked.has(skin_id):
			continue
		var reqs: Dictionary = op.mastery_skin_milestones[skin_id]
		var met: bool = true
		for rk in reqs.keys():
			if int(m.get(rk, 0)) < int(reqs[rk]):
				met = false
				break
		if met:
			unlocked.append(skin_id)
	m["unlocked_skins"] = unlocked


func _refresh_all_mastery_milestones() -> void:
	var mastery_map: Dictionary = profile.get("operator_mastery", {})
	for op_id in mastery_map.keys():
		if mastery_map[op_id] is Dictionary:
			_check_mastery_skins(str(op_id), mastery_map[op_id] as Dictionary)
			_check_mastery_milestones(str(op_id), mastery_map[op_id] as Dictionary)


func _check_mastery_milestones(op_id: String, m: Dictionary) -> void:
	var milestones: Array = OPERATOR_MILESTONES.get(op_id, [])
	var unlocked_titles: Array = m.get("unlocked_titles", [])
	var kills: int = int(m.get("kills", 0))
	var wins: int = int(m.get("wins", 0))
	for step_var in milestones:
		if not (step_var is Dictionary):
			continue
		var step: Dictionary = step_var as Dictionary
		var title_name: String = str(step.get("title", ""))
		if title_name.is_empty() or unlocked_titles.has(title_name):
			continue
		if kills >= int(step.get("kills", 999)) or wins >= int(step.get("wins", 999)):
			unlocked_titles.append(title_name)
	m["unlocked_titles"] = unlocked_titles


func get_operator_mastery_progress(op_id: String) -> Dictionary:
	var mastery_map: Dictionary = profile.get("operator_mastery", {})
	var m: Dictionary = mastery_map.get(op_id, {}) as Dictionary
	_check_mastery_milestones(op_id, m)
	var milestones: Array = OPERATOR_MILESTONES.get(op_id, [])
	var kills: int = int(m.get("kills", 0))
	var wins: int = int(m.get("wins", 0))
	var unlocked_titles: Array = m.get("unlocked_titles", [])
	var highest_badge: String = "—"
	var next_step: Dictionary = {}
	for step_var in milestones:
		var step: Dictionary = step_var as Dictionary
		var t_name: String = str(step.get("title", ""))
		if unlocked_titles.has(t_name):
			highest_badge = str(step.get("badge", "★"))
		elif next_step.is_empty():
			next_step = step
	var next_kills_req: int = int(next_step.get("kills", 40)) if not next_step.is_empty() else 40
	var next_wins_req: int = int(next_step.get("wins", 8)) if not next_step.is_empty() else 8
	var ratio: float = 1.0 if next_step.is_empty() else clampf(
		maxf(float(kills) / float(maxi(next_kills_req, 1)), float(wins) / float(maxi(next_wins_req, 1))),
		0.0,
		1.0
	)
	return {
		"badge": highest_badge,
		"unlocked_titles": unlocked_titles,
		"next_step": next_step,
		"ratio": ratio,
		"all_completed": next_step.is_empty(),
	}


func equip_mastery_title(title_text: String) -> bool:
	var cleaned: String = title_text.strip_edges()
	if cleaned.is_empty():
		profile["equipped_title"] = ""
		save_profile()
		return true
	var mastery_map: Dictionary = profile.get("operator_mastery", {})
	for op_id in mastery_map.keys():
		if mastery_map[op_id] is Dictionary:
			var titles: Array = (mastery_map[op_id] as Dictionary).get("unlocked_titles", [])
			if titles.has(cleaned):
				profile["equipped_title"] = cleaned
				save_profile()
				return true
	return false


func get_equipped_title() -> String:
	return str(profile.get("equipped_title", "")).strip_edges()


func _append_match_history(
	mode: String,
	op_id: String,
	map_name: String,
	won: bool,
	kills: int,
	score: int,
	wave: int,
	accuracy_pct: float,
	headshots: int
) -> void:
	var hist: Array = profile.get("match_history", []) as Array
	var dt: String = Time.get_datetime_string_from_system(false, true)
	var short_dt: String = dt.substr(5, 11) if dt.length() >= 16 else get_current_date_key()
	hist.push_front({
		"mode": mode,
		"operator_id": op_id,
		"map": map_name,
		"won": won,
		"kills": maxi(kills, 0),
		"score": maxi(score, 0),
		"wave": maxi(wave, 0),
		"accuracy_pct": snappedf(clampf(accuracy_pct, 0.0, 100.0), 0.1),
		"headshots": maxi(headshots, 0),
		"date": short_dt,
	})
	while hist.size() > MAX_MATCH_HISTORY:
		hist.pop_back()
	profile["match_history"] = hist


func get_match_history() -> Array:
	var hist: Variant = profile.get("match_history", [])
	return hist as Array if typeof(hist) == TYPE_ARRAY else []


func _merge_with_defaults(loaded: Dictionary, defaults: Dictionary) -> Dictionary:
	var result: Dictionary = defaults.duplicate(true)
	for key in loaded.keys():
		if result.has(key) and typeof(result[key]) == TYPE_DICTIONARY and typeof(loaded[key]) == TYPE_DICTIONARY:
			result[key] = _merge_with_defaults(loaded[key], result[key])
		else:
			result[key] = loaded[key]
	return result
