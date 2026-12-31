class_name OnlineRelayClient
extends Node
## Cliente nativo de Salas Online + Relay WebSocket sobre Supabase Realtime (Godot 4.8).
## Permite que un PC o celular Android (ej. POCO F8 Pro) hostee la partida (estilo MC3/MC4)
## y amigos desde cualquier país se conecten en 1 clic sin instalar programas externos ni abrir puertos.
## - Usa exclusivamente WebSocketPeer y HTTPRequest nativos de Godot 4 (0 plugins externos).
## - Jamás contiene claves secretas; lee URL y clave pública desde AuthService.

signal rooms_list_updated(rooms: Array)
signal room_publish_result(ok: bool, message: String)
signal channel_joined(room_code: String)
signal channel_disconnected(reason: String)
signal relay_message_received(sender_id: int, msg_type: String, data: Dictionary)

const HEARTBEAT_INTERVAL_SEC: float = 24.0
const ROOM_KEEPALIVE_SEC: float = 18.0

var _ws: WebSocketPeer = null
var _list_http: HTTPRequest = null
var _room_http: HTTPRequest = null

var _list_busy: bool = false
var _room_busy: bool = false

var _room_code: String = ""
var _topic: String = ""
var _local_peer_id: int = 1
var _ref_counter: int = 0
var _ws_opened: bool = false
var _channel_ready: bool = false
var _phx_hb_timer: float = 0.0
var _is_connecting_ws: bool = false
var _last_ping_sent_ms: int = 0
var last_rtt_ms: int = -1


func _ready() -> void:
	set_process(false)
	if DisplayServer.get_name() == "headless":
		return
	_list_http = HTTPRequest.new()
	_list_http.name = "OnlineRoomsListHTTP"
	_list_http.timeout = 8.0
	add_child(_list_http)
	_list_http.request_completed.connect(_on_list_http_completed)

	_room_http = HTTPRequest.new()
	_room_http.name = "OnlineRoomPublishHTTP"
	_room_http.timeout = 8.0
	add_child(_room_http)
	_room_http.request_completed.connect(_on_room_http_completed)


func is_channel_ready() -> bool:
	return _channel_ready and _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN


func get_room_code() -> String:
	return _room_code


func fetch_online_rooms() -> void:
	if _list_http == null or _list_busy or not AuthService.is_remote_enabled():
		return
	var base_url: String = AuthService.get_supabase_url()
	var pub_key: String = AuthService.get_publishable_key()
	if base_url.is_empty() or pub_key.is_empty():
		return
	_list_busy = true
	var url: String = "%s/rest/v1/online_rooms?select=room_code,host_callsign,room_name,mode,map_id,difficulty,player_count,max_players,status,last_heartbeat&order=last_heartbeat.desc&limit=20" % base_url
	var headers: PackedStringArray = PackedStringArray([
		"apikey: %s" % pub_key,
		"Accept: application/json",
	])
	var tok: String = AuthService.get_access_token()
	if not tok.is_empty():
		headers.append("Authorization: Bearer %s" % tok)
	var err: int = _list_http.request(url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		_list_busy = false


func publish_room_state(
	code: String,
	host_callsign: String,
	r_name: String,
	mode: String,
	map_id: String,
	diff: int,
	player_cnt: int,
	status_str: String = "lobby"
) -> void:
	if _room_http == null or _room_busy:
		return
	var base_url: String = AuthService.get_supabase_url()
	var pub_key: String = AuthService.get_publishable_key()
	var tok: String = AuthService.get_access_token()
	if base_url.is_empty() or pub_key.is_empty() or tok.is_empty():
		if status_str != "closed":
			room_publish_result.emit(false, "Inicia sesión en tu cuenta Supabase (Perfil y Ranking) para abrir una sala Online.")
		return
	_room_busy = true
	var payload: Dictionary = {
		"p_room_code": code,
		"p_host_callsign": host_callsign,
		"p_room_name": r_name,
		"p_mode": mode,
		"p_map_id": map_id,
		"p_difficulty": diff,
		"p_player_count": player_cnt,
		"p_status": status_str,
	}
	var headers: PackedStringArray = PackedStringArray([
		"apikey: %s" % pub_key,
		"Authorization: Bearer %s" % tok,
		"Content-Type: application/json",
		"Accept: application/json",
	])
	var err: int = _room_http.request(
		"%s/rest/v1/rpc/upsert_online_room" % base_url,
		headers,
		HTTPClient.METHOD_POST,
		JSON.stringify(payload)
	)
	if err != OK:
		_room_busy = false
		if status_str != "closed":
			room_publish_result.emit(false, "Error al publicar la sala Online (HTTP err=%d)." % err)


func connect_to_room(code: String, local_peer_id: int) -> Error:
	disconnect_channel(false)
	var base_url: String = AuthService.get_supabase_url()
	var pub_key: String = AuthService.get_publishable_key()
	if base_url.is_empty() or pub_key.is_empty():
		return ERR_UNCONFIGURED

	var ws_base: String = base_url.replace("https://", "wss://").replace("http://", "ws://")
	var ws_url: String = "%s/realtime/v1/websocket?apikey=%s&vsn=1.0.0" % [ws_base, pub_key.uri_encode()]

	_room_code = code.strip_edges().to_upper()
	_topic = "realtime:pvzp_room_%s" % _room_code
	_local_peer_id = local_peer_id
	_ref_counter = 0
	_ws_opened = false
	_channel_ready = false
	_phx_hb_timer = 0.0
	_is_connecting_ws = true

	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 262144
	_ws.outbound_buffer_size = 262144
	var err: Error = _ws.connect_to_url(ws_url, TLSOptions.client())
	if err != OK:
		_ws = null
		_is_connecting_ws = false
		return err

	set_process(true)
	return OK


func disconnect_channel(emit_signal: bool = true) -> void:
	if _ws != null:
		if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_ws.close(1000, "Client leave")
		_ws = null
	var was_active: bool = _ws_opened or _channel_ready or _is_connecting_ws
	_ws_opened = false
	_channel_ready = false
	_is_connecting_ws = false
	_room_code = ""
	_topic = ""
	set_process(false)
	if emit_signal and was_active:
		channel_disconnected.emit("Desconectado de la sala Online.")


func send_broadcast(msg_type: String, data: Dictionary) -> void:
	if not is_channel_ready():
		return
	_ref_counter += 1
	var frame: Dictionary = {
		"topic": _topic,
		"event": "broadcast",
		"payload": {
			"type": "broadcast",
			"event": "pvzp",
			"payload": {
				"s": _local_peer_id,
				"t": msg_type,
				"d": data,
			},
		},
		"ref": str(_ref_counter),
	}
	_ws.send_text(JSON.stringify(frame))


func _process(delta: float) -> void:
	if _ws == null:
		set_process(false)
		return
	_ws.poll()
	var st: WebSocketPeer.State = _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if not _ws_opened:
			_ws_opened = true
			_send_phx_join()
		_phx_hb_timer += delta
		if _phx_hb_timer >= HEARTBEAT_INTERVAL_SEC:
			_phx_hb_timer = 0.0
			_send_phx_heartbeat()
		while _ws != null and _ws.get_available_packet_count() > 0:
			var raw: String = _ws.get_packet().get_string_from_utf8()
			_handle_ws_text(raw)
	elif st == WebSocketPeer.STATE_CLOSED:
		var code: int = _ws.get_close_code()
		var reason: String = _ws.get_close_reason()
		_ws = null
		_ws_opened = false
		_channel_ready = false
		_is_connecting_ws = false
		set_process(false)
		channel_disconnected.emit("Conexión Online cerrada (%d %s)." % [code, reason])


func _send_phx_join() -> void:
	if _ws == null:
		return
	_ref_counter += 1
	_last_ping_sent_ms = Time.get_ticks_msec()
	var join_payload: Dictionary = {
		"config": {
			"broadcast": { "self": false, "ack": false },
			"presence": { "key": str(_local_peer_id) },
		},
	}
	var tok: String = AuthService.get_access_token()
	if not tok.is_empty():
		join_payload["access_token"] = tok
	var frame: Dictionary = {
		"topic": _topic,
		"event": "phx_join",
		"payload": join_payload,
		"ref": str(_ref_counter),
	}
	_ws.send_text(JSON.stringify(frame))


func _send_phx_heartbeat() -> void:
	if _ws == null:
		return
	_ref_counter += 1
	_last_ping_sent_ms = Time.get_ticks_msec()
	var frame: Dictionary = {
		"topic": "phoenix",
		"event": "heartbeat",
		"payload": {},
		"ref": str(_ref_counter),
	}
	_ws.send_text(JSON.stringify(frame))


func _handle_ws_text(raw: String) -> void:
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var msg: Dictionary = parsed as Dictionary
	var ev: String = str(msg.get("event", ""))
	var topic: String = str(msg.get("topic", ""))
	var payload_var: Variant = msg.get("payload", {})
	var payload: Dictionary = payload_var as Dictionary if typeof(payload_var) == TYPE_DICTIONARY else {}

	if ev == "phx_reply" and topic == "phoenix":
		if _last_ping_sent_ms > 0:
			last_rtt_ms = maxi(Time.get_ticks_msec() - _last_ping_sent_ms, 1)
	elif ev == "phx_reply" and topic == _topic:
		var status: String = str(payload.get("status", ""))
		if status == "ok" and not _channel_ready:
			if _last_ping_sent_ms > 0:
				last_rtt_ms = maxi(Time.get_ticks_msec() - _last_ping_sent_ms, 1)
			_channel_ready = true
			channel_joined.emit(_room_code)
		elif status == "error":
			disconnect_channel(false)
			channel_disconnected.emit("Supabase rechazó la unión a la sala %s." % _room_code)
	elif ev == "broadcast" and topic == _topic:
		if str(payload.get("event", "")) != "pvzp":
			return
		var inner_var: Variant = payload.get("payload", {})
		if typeof(inner_var) != TYPE_DICTIONARY:
			return
		var inner: Dictionary = inner_var as Dictionary
		var sender_id: int = int(inner.get("s", 0))
		if sender_id == _local_peer_id or sender_id <= 0:
			return
		var msg_type: String = str(inner.get("t", ""))
		var d_var: Variant = inner.get("d", {})
		var data_dict: Dictionary = d_var as Dictionary if typeof(d_var) == TYPE_DICTIONARY else {}
		if not msg_type.is_empty():
			relay_message_received.emit(sender_id, msg_type, data_dict)


func _on_list_http_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_list_busy = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		rooms_list_updated.emit([])
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) == TYPE_ARRAY:
		rooms_list_updated.emit(parsed as Array)
	else:
		rooms_list_updated.emit([])


func _on_room_http_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_room_busy = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		room_publish_result.emit(false, "No se pudo publicar la sala Online (HTTP %d)." % response_code)
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) == TYPE_DICTIONARY:
		var d: Dictionary = parsed as Dictionary
		room_publish_result.emit(bool(d.get("ok", true)), str(d.get("message", "Sala Online publicada.")))
	else:
		room_publish_result.emit(true, "Sala Online publicada.")
