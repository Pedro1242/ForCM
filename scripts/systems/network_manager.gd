extends Node
## Autoload: NetworkManager (sin class_name para no colisionar con el singleton).
## Implementa la Sección 5 de docs/ARCHITECTURE.md:
##   - Offline = autoridad local sin sobrecarga de red.
##   - Listen Server / LAN (ENetMultiplayerPeer) con Host autoritativo.
##   - Servidor Dedicado (--headless / --dedicated) listo para Docker / VPS / Oracle Free.

signal connection_status_changed(status_text: String, is_connected: bool)
signal roster_updated(roster: Dictionary)
signal lan_rooms_updated(rooms: Array)
signal online_rooms_updated(rooms: Array)
signal relay_game_message(sender_id: int, msg_type: String, data: Dictionary)
signal match_launch_requested()

const DEFAULT_PORT: int = 24565
const LAN_DISCOVERY_PORT: int = 24566
const MAX_CLIENTS: int = 7 # Hasta 8 jugadores (4v4)

enum NetMode {
	OFFLINE,
	HOSTING,
	JOINING,
	CONNECTED,
	DEDICATED_SERVER,
}

enum TransportMode {
	NONE,
	LAN_ENET,
	ONLINE_RELAY,
}

var net_mode: NetMode = NetMode.OFFLINE
var transport_mode: TransportMode = TransportMode.NONE
## Diccionario autoritativo sincronizado: { peer_id (int): { "callsign": String, "operator_id": String, "team_id": int } }
var players_roster: Dictionary = {}
var host_port: int = DEFAULT_PORT
var room_name: String = "Sala Vanguard"
var online_room_code: String = ""
var local_online_peer_id: int = 1
var server_mode: String = "zone_control"
var server_map_id: String = "arena_sector_01"
var server_difficulty: int = 1 # BotController.Difficulty.NORMAL

# Descubrimiento LAN por UDP (activo solo en Lobby o cuando eres Host LAN)
var _lan_broadcaster: PacketPeerUDP = null
var _lan_listener: PacketPeerUDP = null
var _lan_broadcast_timer: float = 0.0
var _lan_prune_timer: float = 0.0
var _discovered_rooms: Dictionary = {} # "ip:port" -> Dictionary

# Transporte Online Global nativo (Supabase Realtime Relay + Lista de Salas)
var _online_relay: OnlineRelayClient = null
var _online_rooms_cache: Array = []
var _online_keepalive_timer: float = 0.0
var _online_room_status: String = "lobby"


func _ready() -> void:
	set_process(false)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	if DisplayServer.get_name() != "headless":
		_online_relay = OnlineRelayClient.new()
		_online_relay.name = "OnlineRelayClient"
		add_child(_online_relay)
		_online_relay.rooms_list_updated.connect(_on_online_rooms_list_updated)
		_online_relay.room_publish_result.connect(_on_online_room_publish_result)
		_online_relay.channel_joined.connect(_on_online_channel_joined)
		_online_relay.channel_disconnected.connect(_on_online_channel_disconnected)
		_online_relay.relay_message_received.connect(_on_online_relay_message)

	# Auto-arranque en modo Servidor Dedicado al ejecutar `godot --headless -- --dedicated`.
	if _should_boot_dedicated_server():
		call_deferred("_boot_dedicated_server_from_cli")


func _should_boot_dedicated_server() -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg == "--dedicated" or arg == "--server":
			return true
		if arg == "--no-dedicated":
			return false
	if OS.get_cmdline_args().has("--quit-after"):
		return false
	if DisplayServer.get_name() == "headless":
		return true
	return false


func _boot_dedicated_server_from_cli() -> void:
	var port: int = DEFAULT_PORT
	var mode: String = "zone_control"
	var diff: int = 1

	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port = int(arg.trim_prefix("--port="))
		elif arg.begins_with("--mode="):
			var m: String = arg.trim_prefix("--mode=")
			if m == "zone_control" or m == "horde":
				mode = m
		elif arg.begins_with("--difficulty="):
			var d: String = arg.trim_prefix("--difficulty=")
			match d:
				"easy":
					diff = 0
				"hard":
					diff = 2
				_:
					diff = 1

	var err: Error = start_dedicated_server(port, mode, diff)
	if err == OK:
		print("[Vanguard Server] Servidor dedicado ENet activo en UDP %d | Modo: %s" % [port, mode])
		get_tree().change_scene_to_file("res://scenes/main/match_bootstrap.tscn")
	else:
		push_error("[Vanguard Server] Error al abrir puerto UDP %d (err=%d)." % [port, err])


func is_networked() -> bool:
	return net_mode != NetMode.OFFLINE


func is_lan_enet() -> bool:
	return net_mode != NetMode.OFFLINE and transport_mode == TransportMode.LAN_ENET


func is_online_relay() -> bool:
	return net_mode != NetMode.OFFLINE and transport_mode == TransportMode.ONLINE_RELAY


func get_local_peer_id() -> int:
	if is_online_relay():
		return local_online_peer_id
	return multiplayer.get_unique_id()


func is_server_authority() -> bool:
	if net_mode == NetMode.OFFLINE:
		return true
	if transport_mode == TransportMode.ONLINE_RELAY:
		return net_mode == NetMode.HOSTING
	return multiplayer.is_server()


func is_dedicated_server() -> bool:
	return net_mode == NetMode.DEDICATED_SERVER


func start_dedicated_server(port: int = DEFAULT_PORT, mode: String = "zone_control", diff: int = 1) -> Error:
	disconnect_network()
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		return err

	multiplayer.multiplayer_peer = peer
	host_port = port
	server_mode = mode
	server_difficulty = diff
	SaveManager.active_match_mode = mode
	net_mode = NetMode.DEDICATED_SERVER
	transport_mode = TransportMode.LAN_ENET
	players_roster.clear()
	connection_status_changed.emit("Servidor dedicado activo (UDP %d)" % port, true)
	return OK


func host_lan_game(port: int = DEFAULT_PORT, custom_room_name: String = "") -> Error:
	disconnect_network()
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		connection_status_changed.emit("Error al crear sala en puerto %d (código %d)" % [port, err], false)
		return err

	multiplayer.multiplayer_peer = peer
	host_port = port
	server_mode = SaveManager.active_match_mode
	server_difficulty = SaveManager.get_bot_difficulty_enum()
	server_map_id = SaveManager.active_map_id if SaveManager.MAP_REGISTRY.has(SaveManager.active_map_id) else "arena_sector_01"
	net_mode = NetMode.HOSTING
	transport_mode = TransportMode.LAN_ENET

	players_roster.clear()
	var callsign: String = str(SaveManager.profile.get("player_callsign", "Host-01"))
	var op_id: String = str(SaveManager.profile.get("selected_operator", "vektor"))
	var clean_room: String = custom_room_name.strip_edges()
	room_name = clean_room.substr(0, 28) if not clean_room.is_empty() else ("Sala de %s" % callsign)
	players_roster[1] = {
		"callsign": callsign,
		"operator_id": op_id,
		"team_id": 0,
	}

	_start_lan_broadcaster()
	connection_status_changed.emit("Sala '%s' abierta en UDP %d (%s)" % [room_name, port, get_local_ip_hint()], true)
	roster_updated.emit(players_roster)
	return OK


func join_lan_game(address: String, port: int = DEFAULT_PORT) -> Error:
	disconnect_network()
	var clean_ip: String = address.strip_edges()
	if clean_ip.is_empty():
		clean_ip = "127.0.0.1"

	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(clean_ip, port)
	if err != OK:
		connection_status_changed.emit("No se pudo conectar a %s:%d (código %d)" % [clean_ip, port, err], false)
		return err

	multiplayer.multiplayer_peer = peer
	host_port = port
	net_mode = NetMode.JOINING
	transport_mode = TransportMode.LAN_ENET
	connection_status_changed.emit("Conectando a %s:%d..." % [clean_ip, port], false)
	return OK


func host_online_room(custom_room_name: String = "") -> Error:
	if _online_relay == null or not AuthService.is_remote_enabled():
		connection_status_changed.emit("Sin conexión con Supabase Online. Verifica tu internet.", false)
		return ERR_UNAVAILABLE
	if not AuthService.is_cloud_authenticated():
		connection_status_changed.emit("Inicia sesión en 'Perfil y Ranking' para crear una sala Online.", false)
		return ERR_UNAUTHORIZED

	disconnect_network()
	var callsign: String = str(SaveManager.profile.get("player_callsign", "Host-01"))
	var op_id: String = str(SaveManager.profile.get("selected_operator", "vektor"))
	var clean_room: String = custom_room_name.strip_edges()
	room_name = clean_room.substr(0, 28) if not clean_room.is_empty() else ("Sala de %s" % callsign)
	server_mode = SaveManager.active_match_mode
	server_difficulty = SaveManager.get_bot_difficulty_enum()
	server_map_id = SaveManager.active_map_id if SaveManager.MAP_REGISTRY.has(SaveManager.active_map_id) else "arena_sector_01"

	online_room_code = "VG-%04d" % randi_range(1000, 9999)
	local_online_peer_id = 1
	net_mode = NetMode.HOSTING
	transport_mode = TransportMode.ONLINE_RELAY
	_online_room_status = "lobby"
	_online_keepalive_timer = 0.0

	players_roster.clear()
	players_roster[1] = {
		"callsign": callsign,
		"operator_id": op_id,
		"team_id": 0,
	}

	var err: Error = _online_relay.connect_to_room(online_room_code, local_online_peer_id)
	if err != OK:
		disconnect_network()
		connection_status_changed.emit("Error al abrir canal WebSocket Online (err=%d)." % err, false)
		return err

	_publish_online_room_now("lobby")
	_update_lan_process_state()
	connection_status_changed.emit("Abriendo sala Online '%s' (Código %s)..." % [room_name, online_room_code], true)
	roster_updated.emit(players_roster)
	return OK


func join_online_room(raw_room_code: String, target_room_name: String = "") -> Error:
	if _online_relay == null or not AuthService.is_remote_enabled():
		connection_status_changed.emit("Sin conexión con Supabase Online.", false)
		return ERR_UNAVAILABLE
	var clean_code: String = raw_room_code.strip_edges().to_upper()
	if clean_code.length() < 4:
		connection_status_changed.emit("Escribe un código de sala válido (ej. VG-4829).", false)
		return ERR_INVALID_PARAMETER

	disconnect_network()
	online_room_code = clean_code
	room_name = target_room_name if not target_room_name.is_empty() else ("Sala %s" % clean_code)
	local_online_peer_id = randi_range(1000, 999999)
	net_mode = NetMode.JOINING
	transport_mode = TransportMode.ONLINE_RELAY
	players_roster.clear()

	var err: Error = _online_relay.connect_to_room(online_room_code, local_online_peer_id)
	if err != OK:
		disconnect_network()
		connection_status_changed.emit("No se pudo conectar a la sala Online %s (err=%d)." % [clean_code, err], false)
		return err

	connection_status_changed.emit("Conectando a sala Online %s..." % online_room_code, false)
	return OK


func refresh_online_rooms() -> void:
	if _online_relay != null:
		_online_relay.fetch_online_rooms()


func get_cached_online_rooms() -> Array:
	return _online_rooms_cache


func send_relay_message(msg_type: String, data: Dictionary) -> void:
	if is_online_relay() and _online_relay != null:
		_online_relay.send_broadcast(msg_type, data)


func set_online_room_status(new_status: String) -> void:
	if not is_online_relay() or net_mode != NetMode.HOSTING:
		return
	_online_room_status = new_status
	_publish_online_room_now(new_status)


func disconnect_network() -> void:
	if is_online_relay() and _online_relay != null:
		if net_mode == NetMode.HOSTING:
			_online_relay.send_broadcast("host_closed", {})
			_publish_online_room_now("closed")
		else:
			_online_relay.send_broadcast("peer_leave", { "id": local_online_peer_id })
		_online_relay.disconnect_channel(false)

	_stop_lan_broadcaster()
	if multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	net_mode = NetMode.OFFLINE
	transport_mode = TransportMode.NONE
	online_room_code = ""
	local_online_peer_id = 1
	_online_room_status = "lobby"
	players_roster.clear()
	_update_lan_process_state()
	connection_status_changed.emit("Modo Offline (Host local 127.0.0.1)", false)
	roster_updated.emit(players_roster)


# ===========================================================================
# Descubrimiento Automático de Salas LAN (UDP Broadcast 24566)
# ===========================================================================
func start_lan_discovery() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _lan_listener == null:
		_lan_listener = PacketPeerUDP.new()
		var err: Error = _lan_listener.bind(LAN_DISCOVERY_PORT)
		if err != OK:
			# Si otra instancia en la misma PC ya ocupa 24566, cerramos limpio sin error fatal.
			_lan_listener.close()
			_lan_listener = null
	_update_lan_process_state()


func stop_lan_discovery() -> void:
	if _lan_listener != null:
		_lan_listener.close()
		_lan_listener = null
	_update_lan_process_state()


func refresh_lan_rooms() -> void:
	_discovered_rooms.clear()
	if _lan_listener == null:
		start_lan_discovery()
	if net_mode == NetMode.HOSTING:
		_send_lan_beacon()
	lan_rooms_updated.emit(get_discovered_lan_rooms())


func get_discovered_lan_rooms() -> Array:
	var list: Array = []
	for k in _discovered_rooms.keys():
		list.append(_discovered_rooms[k])
	return list


func _start_lan_broadcaster() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _lan_broadcaster == null:
		_lan_broadcaster = PacketPeerUDP.new()
		_lan_broadcaster.set_broadcast_enabled(true)
	_lan_broadcast_timer = 0.0
	_send_lan_beacon()
	_update_lan_process_state()


func _stop_lan_broadcaster() -> void:
	if _lan_broadcaster != null:
		_lan_broadcaster.close()
		_lan_broadcaster = null
	_update_lan_process_state()


func _update_lan_process_state() -> void:
	var online_host_hb: bool = is_online_relay() and net_mode == NetMode.HOSTING
	set_process(_lan_broadcaster != null or _lan_listener != null or online_host_hb)


func _process(delta: float) -> void:
	if is_online_relay() and net_mode == NetMode.HOSTING:
		_online_keepalive_timer += delta
		if _online_keepalive_timer >= OnlineRelayClient.ROOM_KEEPALIVE_SEC:
			_online_keepalive_timer = 0.0
			_publish_online_room_now(_online_room_status)

	if _lan_broadcaster != null and net_mode == NetMode.HOSTING and transport_mode == TransportMode.LAN_ENET:
		_lan_broadcast_timer += delta
		if _lan_broadcast_timer >= 1.0:
			_lan_broadcast_timer = 0.0
			_send_lan_beacon()

	if _lan_listener != null:
		var changed: bool = false
		while _lan_listener.get_available_packet_count() > 0:
			var pkt: PackedByteArray = _lan_listener.get_packet()
			var sender_ip: String = _lan_listener.get_packet_ip()
			var parsed: Variant = JSON.parse_string(pkt.get_string_from_utf8())
			if typeof(parsed) == TYPE_DICTIONARY:
				var d: Dictionary = parsed as Dictionary
				if str(d.get("game", "")) == "PVZP":
					var p_port: int = int(d.get("port", DEFAULT_PORT))
					var r_key: String = "%s:%d" % [sender_ip, p_port]
					d["ip"] = sender_ip
					d["last_seen_ms"] = Time.get_ticks_msec()
					_discovered_rooms[r_key] = d
					changed = true

		_lan_prune_timer += delta
		if _lan_prune_timer >= 1.5:
			_lan_prune_timer = 0.0
			var now_ms: int = Time.get_ticks_msec()
			for k in _discovered_rooms.keys():
				var seen: int = int((_discovered_rooms[k] as Dictionary).get("last_seen_ms", 0))
				if now_ms - seen > 4500:
					_discovered_rooms.erase(k)
					changed = true

		if changed:
			lan_rooms_updated.emit(get_discovered_lan_rooms())


func _send_lan_beacon() -> void:
	if _lan_broadcaster == null:
		return
	var host_name: String = str(SaveManager.profile.get("player_callsign", "Host"))
	var payload: PackedByteArray = JSON.stringify({
		"game": "PVZP",
		"room_name": room_name,
		"host": host_name,
		"mode": server_mode,
		"map": server_map_id,
		"players": players_roster.size(),
		"max_players": MAX_CLIENTS + 1,
		"port": host_port,
	}).to_utf8_buffer()

	_lan_broadcaster.set_dest_address("255.255.255.255", LAN_DISCOVERY_PORT)
	_lan_broadcaster.put_packet(payload)
	_lan_broadcaster.set_dest_address("127.0.0.1", LAN_DISCOVERY_PORT)
	_lan_broadcaster.put_packet(payload)


func update_local_host_settings() -> void:
	if net_mode == NetMode.CONNECTED:
		var op_c: String = str(SaveManager.profile.get("selected_operator", "vektor"))
		if is_online_relay():
			send_relay_message("op_req", { "id": local_online_peer_id, "op": op_c })
		else:
			rpc_update_player_operator.rpc_id(1, op_c)
		return
	if net_mode != NetMode.HOSTING:
		return
	server_mode = SaveManager.active_match_mode
	server_map_id = SaveManager.active_map_id if SaveManager.MAP_REGISTRY.has(SaveManager.active_map_id) else "arena_sector_01"
	server_difficulty = SaveManager.get_bot_difficulty_enum()
	if players_roster.has(1):
		(players_roster[1] as Dictionary)["operator_id"] = str(SaveManager.profile.get("selected_operator", "vektor"))
	if server_mode == "horde":
		for pid in players_roster.keys():
			(players_roster[pid] as Dictionary)["team_id"] = 0
	_broadcast_roster_state()


func request_team_change(target_team: int) -> void:
	if not is_networked():
		return
	var safe_team: int = 0 if (server_mode == "horde" or target_team != 1) else 1
	if is_server_authority():
		_apply_team_change(1, safe_team)
	elif is_online_relay():
		send_relay_message("team_req", { "id": local_online_peer_id, "team": safe_team })
	else:
		rpc_request_team_change.rpc_id(1, safe_team)


func get_local_team_id() -> int:
	if not is_networked():
		return 0
	var my_id: int = get_local_peer_id()
	if players_roster.has(my_id) and players_roster[my_id] is Dictionary:
		return int((players_roster[my_id] as Dictionary).get("team_id", 0))
	return 0


func get_team_player_count(team_id: int) -> int:
	var count: int = 0
	for pid in players_roster.keys():
		if players_roster[pid] is Dictionary and int((players_roster[pid] as Dictionary).get("team_id", 0)) == team_id:
			count += 1
	return count


func host_launch_match() -> void:
	if not is_server_authority() or not is_networked():
		return
	server_mode = SaveManager.active_match_mode
	server_map_id = SaveManager.active_map_id if SaveManager.MAP_REGISTRY.has(SaveManager.active_map_id) else "arena_sector_01"
	server_difficulty = SaveManager.get_bot_difficulty_enum()
	_broadcast_roster_state()
	if is_online_relay():
		set_online_room_status("in_match")
		send_relay_message("start_match", {
			"mode": server_mode,
			"map": server_map_id,
			"diff": server_difficulty,
		})
		_execute_local_match_launch()
	else:
		rpc_start_match.rpc()


func _broadcast_roster_state() -> void:
	if is_online_relay():
		var wire_roster: Dictionary = {}
		for k in players_roster.keys():
			wire_roster[str(k)] = players_roster[k]
		send_relay_message("roster", {
			"r": wire_roster,
			"mode": server_mode,
			"map": server_map_id,
			"diff": server_difficulty,
			"name": room_name,
		})
		_publish_online_room_now(_online_room_status)
		roster_updated.emit(players_roster)
	elif is_lan_enet():
		rpc_sync_roster.rpc(players_roster, server_mode, server_difficulty, server_map_id)


func _publish_online_room_now(status_str: String) -> void:
	if _online_relay == null or online_room_code.is_empty():
		return
	var host_cs: String = str(SaveManager.profile.get("player_callsign", "Host-01"))
	_online_relay.publish_room_state(
		online_room_code,
		host_cs,
		room_name,
		server_mode,
		server_map_id,
		server_difficulty,
		maxi(players_roster.size(), 1),
		status_str
	)


func get_local_ip_hint() -> String:
	for ip in IP.get_local_addresses():
		if ip.begins_with("192.168.") or ip.begins_with("10.") or ip.begins_with("172."):
			return ip
	return "127.0.0.1"


func get_network_ping_ms() -> int:
	if is_online_relay() and _online_relay != null:
		return _online_relay.last_rtt_ms
	if is_lan_enet():
		if net_mode == NetMode.HOSTING:
			return 0
		var peer: MultiplayerPeer = multiplayer.multiplayer_peer
		if peer is ENetMultiplayerPeer:
			var host_peer: ENetPacketPeer = (peer as ENetMultiplayerPeer).get_peer(1)
			if host_peer != null:
				return int(host_peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
	return -1


# ===========================================================================
# Callbacks de ENet y RPCs de Lobby
# ===========================================================================
func _on_peer_connected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	print("[NetworkManager] Jugador conectado: peer %d" % peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	if players_roster.has(peer_id):
		players_roster.erase(peer_id)
		rpc_sync_roster.rpc(players_roster, server_mode, server_difficulty, server_map_id)
	print("[NetworkManager] Jugador desconectado: peer %d" % peer_id)


func _on_connected_to_server() -> void:
	net_mode = NetMode.CONNECTED
	var callsign: String = str(SaveManager.profile.get("player_callsign", "Vanguard"))
	var op_id: String = str(SaveManager.profile.get("selected_operator", "vektor"))
	connection_status_changed.emit("Conectado al servidor (ID #%d)" % multiplayer.get_unique_id(), true)
	rpc_register_player.rpc_id(1, callsign, op_id)


func _on_connection_failed() -> void:
	disconnect_network()
	connection_status_changed.emit("Conexión fallida: verifica IP, puerto UDP %d y firewall." % host_port, false)


func _on_server_disconnected() -> void:
	disconnect_network()
	connection_status_changed.emit("El Host/Servidor cerró la sala.", false)
	if get_tree().current_scene and get_tree().current_scene.scene_file_path != "res://scenes/main/main_menu.tscn":
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file("res://scenes/main/main_menu.tscn")


@rpc("any_peer", "reliable")
func rpc_register_player(callsign: String, operator_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		sender_id = 1

	var safe_op: String = operator_id if SaveManager.OPERATOR_RESOURCES.has(operator_id) else "vektor"
	var assigned_team: int = _pick_balanced_team()
	players_roster[sender_id] = {
		"callsign": callsign.substr(0, 18),
		"operator_id": safe_op,
		"team_id": assigned_team,
	}
	rpc_sync_roster.rpc(players_roster, server_mode, server_difficulty, server_map_id)

	# Si es servidor dedicado ya corriendo una partida, envía al cliente directo a la arena.
	if net_mode == NetMode.DEDICATED_SERVER:
		rpc_start_match.rpc_id(sender_id)


func _pick_balanced_team() -> int:
	if server_mode == "horde":
		return 0 # Todos cooperan en equipo Aetheris contra oleadas Oxide
	# Por defecto agrupamos a los amigos juntos en Aetheris (hasta 4) para que empiecen como compañeros;
	# cualquiera puede cambiar libremente a Oxide con el selector de equipos de la sala.
	return 0 if get_team_player_count(0) < 4 else 1


func _apply_team_change(peer_id: int, target_team: int) -> void:
	if not players_roster.has(peer_id):
		return
	var safe_team: int = 0 if server_mode == "horde" else (1 if target_team == 1 else 0)
	var current_team: int = int((players_roster[peer_id] as Dictionary).get("team_id", 0))
	if current_team == safe_team:
		return
	if server_mode != "horde" and get_team_player_count(safe_team) >= 4:
		return
	(players_roster[peer_id] as Dictionary)["team_id"] = safe_team
	_broadcast_roster_state()


@rpc("any_peer", "reliable")
func rpc_request_team_change(target_team: int) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		sender_id = 1
	_apply_team_change(sender_id, target_team)


@rpc("any_peer", "reliable")
func rpc_update_player_operator(operator_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0 or not players_roster.has(sender_id):
		return
	var safe_op: String = operator_id if SaveManager.OPERATOR_RESOURCES.has(operator_id) else "vektor"
	(players_roster[sender_id] as Dictionary)["operator_id"] = safe_op
	rpc_sync_roster.rpc(players_roster, server_mode, server_difficulty, server_map_id)


@rpc("authority", "call_local", "reliable")
func rpc_sync_roster(roster: Dictionary, mode: String, diff: int, map_id: String = "arena_sector_01") -> void:
	players_roster = roster.duplicate(true)
	server_mode = mode
	server_difficulty = diff
	server_map_id = map_id if SaveManager.MAP_REGISTRY.has(map_id) else "arena_sector_01"
	SaveManager.active_match_mode = mode
	SaveManager.active_map_id = server_map_id
	roster_updated.emit(players_roster)


@rpc("authority", "call_local", "reliable")
func rpc_start_match() -> void:
	_execute_local_match_launch()


func _execute_local_match_launch() -> void:
	SaveManager.active_match_mode = server_mode
	SaveManager.active_map_id = server_map_id
	match_launch_requested.emit()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/main/match_bootstrap.tscn")


# ===========================================================================
# Callbacks de OnlineRelayClient (Salas Online Globales vía Supabase Realtime)
# ===========================================================================
func _on_online_rooms_list_updated(rooms: Array) -> void:
	_online_rooms_cache = rooms
	online_rooms_updated.emit(rooms)


func _on_online_room_publish_result(ok: bool, message: String) -> void:
	if not ok and is_online_relay() and net_mode == NetMode.HOSTING:
		connection_status_changed.emit(message, false)


func _on_online_channel_joined(code: String) -> void:
	if not is_online_relay():
		return
	if net_mode == NetMode.HOSTING:
		connection_status_changed.emit("Sala Online '%s' ACTIVA (Código %s) — Visible en Global" % [room_name, code], true)
		_publish_online_room_now(_online_room_status)
		refresh_online_rooms()
	else:
		net_mode = NetMode.CONNECTED
		var callsign: String = str(SaveManager.profile.get("player_callsign", "Vanguard"))
		var op_id: String = str(SaveManager.profile.get("selected_operator", "vektor"))
		connection_status_changed.emit("Conectado a sala Online %s — Sincronizando..." % code, true)
		send_relay_message("join_req", {
			"id": local_online_peer_id,
			"cs": callsign,
			"op": op_id,
		})


func _on_online_channel_disconnected(reason: String) -> void:
	if not is_online_relay():
		return
	net_mode = NetMode.OFFLINE
	transport_mode = TransportMode.NONE
	online_room_code = ""
	players_roster.clear()
	_update_lan_process_state()
	connection_status_changed.emit(reason, false)
	roster_updated.emit(players_roster)
	if get_tree().current_scene and get_tree().current_scene.scene_file_path != "res://scenes/main/main_menu.tscn":
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file("res://scenes/main/main_menu.tscn")


func _on_online_relay_message(sender_id: int, msg_type: String, data: Dictionary) -> void:
	if not is_online_relay():
		return
	match msg_type:
		"join_req":
			if net_mode != NetMode.HOSTING:
				return
			var pid: int = int(data.get("id", sender_id))
			if pid <= 1 or players_roster.size() >= MAX_CLIENTS + 1:
				return
			var cs: String = str(data.get("cs", "Vanguard")).substr(0, 18)
			var raw_op: String = str(data.get("op", "vektor"))
			var safe_op: String = raw_op if SaveManager.OPERATOR_RESOURCES.has(raw_op) else "vektor"
			var assigned_team: int = _pick_balanced_team()
			players_roster[pid] = {
				"callsign": cs,
				"operator_id": safe_op,
				"team_id": assigned_team,
			}
			_broadcast_roster_state()
		"team_req":
			if net_mode != NetMode.HOSTING:
				return
			_apply_team_change(int(data.get("id", sender_id)), int(data.get("team", 0)))
		"op_req":
			if net_mode != NetMode.HOSTING:
				return
			var pid_o: int = int(data.get("id", sender_id))
			if players_roster.has(pid_o):
				var raw_o: String = str(data.get("op", "vektor"))
				(players_roster[pid_o] as Dictionary)["operator_id"] = raw_o if SaveManager.OPERATOR_RESOURCES.has(raw_o) else "vektor"
				_broadcast_roster_state()
		"peer_leave":
			if net_mode != NetMode.HOSTING:
				return
			var pid_l: int = int(data.get("id", sender_id))
			if players_roster.has(pid_l):
				players_roster.erase(pid_l)
				_broadcast_roster_state()
		"roster":
			if net_mode == NetMode.HOSTING:
				return
			var wire_r: Variant = data.get("r", {})
			if typeof(wire_r) == TYPE_DICTIONARY:
				players_roster.clear()
				for k in (wire_r as Dictionary).keys():
					players_roster[int(str(k))] = (wire_r as Dictionary)[k]
			server_mode = str(data.get("mode", "zone_control"))
			server_map_id = str(data.get("map", "arena_sector_01"))
			server_difficulty = int(data.get("diff", 1))
			room_name = str(data.get("name", room_name))
			SaveManager.active_match_mode = server_mode
			SaveManager.active_map_id = server_map_id
			roster_updated.emit(players_roster)
		"start_match":
			if net_mode == NetMode.HOSTING:
				return
			server_mode = str(data.get("mode", server_mode))
			server_map_id = str(data.get("map", server_map_id))
			server_difficulty = int(data.get("diff", server_difficulty))
			_execute_local_match_launch()
		"host_closed":
			if net_mode == NetMode.HOSTING:
				return
			disconnect_network()
			connection_status_changed.emit("El Host cerró la sala Online.", false)
			if get_tree().current_scene and get_tree().current_scene.scene_file_path != "res://scenes/main/main_menu.tscn":
				get_tree().paused = false
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				get_tree().change_scene_to_file("res://scenes/main/main_menu.tscn")
		_:
			relay_game_message.emit(sender_id, msg_type, data)
