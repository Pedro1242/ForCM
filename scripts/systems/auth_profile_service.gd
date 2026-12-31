extends Node
## Autoload: AuthService (sin class_name para no colisionar con el singleton).
## Servicio desacoplado de Identidad, Perfil en la Nube y Tabla de Clasificación.
##
## Modo Híbrido (REMOTE_HTTPS <-> LOCAL_OFFLINE):
##   - Usa ÚNICAMENTE HTTPRequest nativo de Godot 4 (sin plugins externos ni WebSockets pesados).
##   - Lee únicamente `project_url` y `publishable_key` desde `res://config/supabase_config.cfg`.
##   - JAMÁS almacena claves `service_role`, secretos de BD ni contraseñas en texto plano.
##   - Respaldo automático a LOCAL_OFFLINE si no hay internet, hay timeout o el proyecto
##     gratuito de Supabase se encuentra pausado por inactividad (HTTP 502/503/504/540).
##   - Todos los HTTPRequest se pre-instancian en _ready() (0 asignaciones durante el combate).

signal auth_state_changed(session: Dictionary)
signal auth_request_finished(ok: bool, message: String)
signal leaderboard_updated()

enum BackendMode {
	LOCAL_OFFLINE, ## Registro y ranking local en user:// con hash salado e integridad
	REMOTE_HTTPS,  ## Backend autoritativo Supabase (Auth JWT + Postgres RLS + Anti-Cheat RPC)
}

const SUPABASE_CONFIG_PATH: String = "res://config/supabase_config.cfg"
const ACCOUNTS_PATH: String = "user://vanguard_accounts.json"
const CLOUD_SESSION_PATH: String = "user://vanguard_cloud_session.json"
const LEADERBOARD_PATH: String = "user://vanguard_leaderboard.json"
const HASH_ITERATIONS: int = 2048
const MAX_FAILED_ATTEMPTS: int = 5
const LOCKOUT_SECONDS: int = 15
const INTEGRITY_PEPPER: String = "PVZP_LOCAL_INTEGRITY_V1"
const SYNTHETIC_EMAIL_DOMAIN: String = "vanguard.game"

var backend_mode: BackendMode = BackendMode.LOCAL_OFFLINE
var current_session: Dictionary = {
	"authenticated": false,
	"account_id": "guest_default",
	"callsign": "Vanguard-01",
	"profile_path": "user://vanguard_profile.json",
	"integrity_ok": true,
	"cloud_synced": false,
	"backend_label": "LOCAL_OFFLINE",
	"email": "",
	"email_verified": false,
	"email_reward_claimed": false,
	"email_reward_code": "",
}

var _supabase_configured: bool = false
var _supabase_url: String = ""
var _supabase_publishable_key: String = ""
var _http_timeout: float = 8.0
var _fallback_reason: String = ""

# Tokens de sesión Supabase (JWT solo en memoria; refresh_token en caché firmada local).
var _access_token: String = ""
var _refresh_token: String = ""
var _cloud_user_id: String = ""
var _cloud_callsign: String = ""
var _cloud_email: String = ""
var _cloud_verified_email: String = ""
var _cloud_reward_claimed: bool = false
var _cloud_reward_code: String = ""

# Pool fijo de HTTPRequest (cero new() en combate).
var _auth_http: HTTPRequest
var _profile_http: HTTPRequest
var _score_http: HTTPRequest
var _leaderboard_http: HTTPRequest

var _auth_busy: bool = false
var _auth_pending_op: Dictionary = {}
var _profile_busy: bool = false
var _profile_op_type: String = ""
var _profile_sync_dirty: bool = false
var _pending_auto_claim_reward: bool = false
var _score_busy: bool = false
var _score_pending_board: String = "zone_control"
var _leaderboard_busy: bool = false
var _leaderboard_pending_board: String = "zone_control"
var _leaderboard_next_board: String = ""

var _accounts_db: Dictionary = {}
var _leaderboard_db: Dictionary = {}
var _cloud_leaderboards: Dictionary = { "zone_control": [], "horde": [] }
var _cloud_leaderboard_loaded: Dictionary = { "zone_control": false, "horde": false }
var _failed_attempts: int = 0
var _lockout_until_unix: int = 0
var _crypto: Crypto = Crypto.new()


func _ready() -> void:
	_load_accounts_db()
	_load_leaderboard_db()
	_load_supabase_config()
	_init_http_nodes()
	_restore_last_session()


func _init_http_nodes() -> void:
	_auth_http = _create_http_worker("SupabaseAuthHTTP")
	_auth_http.request_completed.connect(_on_auth_http_completed)

	_profile_http = _create_http_worker("SupabaseProfileHTTP")
	_profile_http.request_completed.connect(_on_profile_http_completed)

	_score_http = _create_http_worker("SupabaseScoreHTTP")
	_score_http.request_completed.connect(_on_score_http_completed)

	_leaderboard_http = _create_http_worker("SupabaseLeaderboardHTTP")
	_leaderboard_http.request_completed.connect(_on_leaderboard_http_completed)


func _create_http_worker(node_name: String) -> HTTPRequest:
	var req: HTTPRequest = HTTPRequest.new()
	req.name = node_name
	req.timeout = _http_timeout
	req.accept_gzip = true
	add_child(req)
	return req


func _load_supabase_config() -> void:
	_supabase_configured = false
	_supabase_url = ""
	_supabase_publishable_key = ""
	backend_mode = BackendMode.LOCAL_OFFLINE

	# En servidor dedicado --headless no se usa autenticación de cliente.
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_args().has("--headless"):
		return

	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SUPABASE_CONFIG_PATH) != OK:
		return

	var enabled: bool = bool(cfg.get_value("supabase", "enabled", false))
	var raw_url: String = str(cfg.get_value("supabase", "project_url", "")).strip_edges().trim_suffix("/")
	var raw_key: String = str(cfg.get_value("supabase", "publishable_key", "")).strip_edges()
	_http_timeout = clampf(float(cfg.get_value("supabase", "timeout_seconds", 8.0)), 3.0, 20.0)

	# Guardia defensiva: nunca aceptar claves secretas en el cliente.
	if raw_key.begins_with("sb_secret_") or raw_key.contains("service_role"):
		push_error("AuthService: Clave privada detectada en config pública. Bloqueando modo remoto.")
		return

	if enabled and raw_url.begins_with("https://") and not raw_key.is_empty():
		_supabase_configured = true
		_supabase_url = raw_url
		_supabase_publishable_key = raw_key
		backend_mode = BackendMode.REMOTE_HTTPS


func is_remote_enabled() -> bool:
	return backend_mode == BackendMode.REMOTE_HTTPS and _supabase_configured


func get_supabase_url() -> String:
	return _supabase_url


func get_publishable_key() -> String:
	return _supabase_publishable_key


func get_access_token() -> String:
	return _access_token


func is_cloud_authenticated() -> bool:
	return is_remote_enabled() and not _access_token.is_empty() and bool(current_session.get("cloud_synced", false))


func is_auth_busy() -> bool:
	return _auth_busy


func get_backend_status_label() -> String:
	if is_remote_enabled():
		return "NUBE SUPABASE (HTTPS)"
	if _supabase_configured and not _fallback_reason.is_empty():
		return "OFFLINE LOCAL (Respaldo: %s)" % _fallback_reason
	return "OFFLINE LOCAL"


func retry_cloud_connection() -> void:
	if not _supabase_configured:
		return
	_fallback_reason = ""
	backend_mode = BackendMode.REMOTE_HTTPS
	current_session["backend_label"] = get_backend_status_label()
	auth_state_changed.emit(current_session)
	fetch_cloud_leaderboard("zone_control")


# ===========================================================================
# API Pública de Registro e Inicio de Sesión (Supabase HTTPS + Respaldo Local)
# ===========================================================================
func validate_callsign(raw_callsign: String) -> String:
	var cleaned: String = raw_callsign.strip_edges()
	if cleaned.length() < 3 or cleaned.length() > 16:
		return ""
	for i in range(cleaned.length()):
		var ch: String = cleaned[i]
		var ok: bool = (
			(ch >= "a" and ch <= "z")
			or (ch >= "A" and ch <= "Z")
			or (ch >= "0" and ch <= "9")
			or ch == "_"
			or ch == "-"
		)
		if not ok:
			return ""
	return cleaned


func _callsign_to_email(callsign: String) -> String:
	return "%s@%s" % [callsign.to_lower(), SYNTHETIC_EMAIL_DOMAIN]


func validate_optional_email(raw_email: String) -> Dictionary:
	var cleaned: String = raw_email.strip_edges().to_lower()
	if cleaned.is_empty():
		return { "ok": true, "email": "" }
	if cleaned.length() < 6 or cleaned.length() > 120 or cleaned.contains(" "):
		return { "ok": false, "message": "Formato de correo electrónico inválido." }
	var at_idx: int = cleaned.find("@")
	if at_idx < 1 or at_idx != cleaned.rfind("@"):
		return { "ok": false, "message": "Formato de correo electrónico inválido." }
	var domain: String = cleaned.substr(at_idx + 1)
	if domain.length() < 4 or not domain.contains(".") or domain.begins_with(".") or domain.ends_with("."):
		return { "ok": false, "message": "El dominio del correo electrónico no es válido." }
	if domain == SYNTHETIC_EMAIL_DOMAIN:
		return { "ok": false, "message": "Usa tu correo personal real (Gmail, Outlook, etc.)." }
	return { "ok": true, "email": cleaned }


func register_account(raw_callsign: String, password: String, raw_email: String = "", is_migration: bool = false) -> Dictionary:
	var lock_left: int = _get_lockout_remaining()
	if lock_left > 0:
		var msg_lock: String = "Demasiados intentos. Espera %d s." % lock_left
		auth_request_finished.emit(false, msg_lock)
		return { "ok": false, "pending": false, "message": msg_lock }

	var callsign: String = validate_callsign(raw_callsign)
	if callsign.is_empty():
		var msg_cs: String = "Callsign inválido: usa 3–16 caracteres (letras, números, _ o -)."
		auth_request_finished.emit(false, msg_cs)
		return { "ok": false, "pending": false, "message": msg_cs }

	var email_check: Dictionary = validate_optional_email(raw_email)
	if not bool(email_check.get("ok", false)):
		var msg_em: String = str(email_check.get("message", "Correo inválido."))
		auth_request_finished.emit(false, msg_em)
		return { "ok": false, "pending": false, "message": msg_em }
	var clean_email: String = str(email_check.get("email", ""))

	if is_remote_enabled():
		if _auth_busy:
			return { "ok": false, "pending": true, "message": "Esperando respuesta de Supabase..." }
		if password.length() < 6:
			var msg_pw: String = "En la nube Supabase la contraseña requiere mínimo 6 caracteres."
			auth_request_finished.emit(false, msg_pw)
			return { "ok": false, "pending": false, "message": msg_pw }
		return _start_remote_signup(callsign, password, clean_email, is_migration)

	var local_res: Dictionary = _register_account_local(callsign, password)
	auth_request_finished.emit(bool(local_res.get("ok", false)), str(local_res.get("message", "")))
	return local_res


func migrate_local_account_to_cloud(password: String, raw_email: String = "") -> Dictionary:
	if not bool(current_session.get("authenticated", false)):
		var msg_no: String = "No hay cuenta local activa para migrar."
		auth_request_finished.emit(false, msg_no)
		return { "ok": false, "pending": false, "message": msg_no }
	if bool(current_session.get("cloud_synced", false)):
		var msg_done: String = "Esta cuenta ya está sincronizada en Supabase Cloud."
		auth_request_finished.emit(true, msg_done)
		return { "ok": true, "pending": false, "message": msg_done }
	if not is_remote_enabled():
		var msg_off: String = "Sin conexión a Supabase Cloud en este momento. Intenta de nuevo con internet."
		auth_request_finished.emit(false, msg_off)
		return { "ok": false, "pending": false, "message": msg_off }

	var active_callsign: String = str(current_session.get("callsign", ""))
	return register_account(active_callsign, password, raw_email, true)


func login_account(raw_identifier: String, password: String, raw_email: String = "") -> Dictionary:
	var lock_left: int = _get_lockout_remaining()
	if lock_left > 0:
		var msg_lock: String = "Bloqueo temporal activo por seguridad (%d s)." % lock_left
		auth_request_finished.emit(false, msg_lock)
		return { "ok": false, "pending": false, "message": msg_lock }

	var cleaned_id: String = raw_identifier.strip_edges()
	var cleaned_opt_email: String = raw_email.strip_edges()
	var is_email_input: bool = cleaned_id.contains("@")
	var callsign: String = ""
	var login_email: String = ""

	if not cleaned_opt_email.is_empty():
		var opt_check: Dictionary = validate_optional_email(cleaned_opt_email)
		if not bool(opt_check.get("ok", false)) or str(opt_check.get("email", "")).is_empty():
			var msg_oem: String = str(opt_check.get("message", "Formato de correo electrónico inválido."))
			auth_request_finished.emit(false, msg_oem)
			return { "ok": false, "pending": false, "message": msg_oem }
		login_email = str(opt_check.get("email", ""))
		callsign = validate_callsign(cleaned_id)
		if callsign.is_empty():
			callsign = login_email.split("@")[0].substr(0, 16)
		is_email_input = true
	elif is_email_input:
		var email_check: Dictionary = validate_optional_email(cleaned_id)
		if not bool(email_check.get("ok", false)) or str(email_check.get("email", "")).is_empty():
			var msg_em: String = "Formato de correo electrónico inválido."
			auth_request_finished.emit(false, msg_em)
			return { "ok": false, "pending": false, "message": msg_em }
		login_email = str(email_check.get("email", ""))
		callsign = cleaned_id.split("@")[0].substr(0, 16)
	else:
		callsign = validate_callsign(cleaned_id)
		if callsign.is_empty():
			var msg_cs: String = "Introduce un Callsign (3–16 chars) o un correo electrónico válido."
			auth_request_finished.emit(false, msg_cs)
			return { "ok": false, "pending": false, "message": msg_cs }
		var key: String = callsign.to_lower()
		var users: Dictionary = _accounts_db.get("users", {})
		if users.has(key) and users[key] is Dictionary:
			var saved_em: String = str((users[key] as Dictionary).get("login_email", ""))
			if not saved_em.is_empty():
				login_email = saved_em
		if login_email.is_empty():
			login_email = _callsign_to_email(callsign)

	if is_remote_enabled():
		if _auth_busy:
			return { "ok": false, "pending": true, "message": "Esperando respuesta de Supabase..." }
		if password.length() < 6:
			var msg_pw: String = "Introduce tu contraseña (mínimo 6 caracteres)."
			auth_request_finished.emit(false, msg_pw)
			return { "ok": false, "pending": false, "message": msg_pw }
		return _start_remote_login(callsign, password, login_email)

	if is_email_input:
		var msg_off_em: String = "En modo offline inicia sesión usando tu Callsign."
		auth_request_finished.emit(false, msg_off_em)
		return { "ok": false, "pending": false, "message": msg_off_em }

	var local_res: Dictionary = _login_account_local(callsign, password)
	auth_request_finished.emit(bool(local_res.get("ok", false)), str(local_res.get("message", "")))
	return local_res


func request_email_verification_code(raw_email: String) -> Dictionary:
	if not is_remote_enabled() or _access_token.is_empty():
		var msg_req: String = "Inicia sesión en Supabase Cloud antes de verificar tu correo."
		auth_request_finished.emit(false, msg_req)
		return { "ok": false, "pending": false, "message": msg_req }
	if _auth_busy:
		return { "ok": false, "pending": true, "message": "Esperando respuesta de Supabase..." }

	var check: Dictionary = validate_optional_email(raw_email)
	var clean_email: String = str(check.get("email", ""))
	if not bool(check.get("ok", false)) or clean_email.is_empty():
		var msg_em: String = str(check.get("message", "Escribe un correo electrónico real (Gmail, Outlook, etc.)."))
		auth_request_finished.emit(false, msg_em)
		return { "ok": false, "pending": false, "message": msg_em }

	# Si la cuenta aún usa el correo sintético o uno distinto, vinculamos el correo real primero.
	if _cloud_email.to_lower() != clean_email:
		_auth_busy = true
		_auth_pending_op = {
			"type": "link_email_then_otp",
			"email": clean_email,
		}
		var err: int = _auth_http.request(
			"%s/auth/v1/user" % _supabase_url,
			_build_headers(true),
			HTTPClient.METHOD_PUT,
			JSON.stringify({ "email": clean_email })
		)
		if err != OK:
			_auth_busy = false
			_auth_pending_op = {}
			auth_request_finished.emit(false, "No se pudo conectar con Supabase para vincular el correo.")
			return { "ok": false, "pending": false, "message": "Error de red al vincular correo." }
		return { "ok": true, "pending": true, "message": "Vinculando '%s' y enviando código de verificación..." % clean_email }

	return _send_email_otp(clean_email)


func _send_email_otp(clean_email: String) -> Dictionary:
	_auth_busy = true
	_auth_pending_op = {
		"type": "send_otp",
		"email": clean_email,
	}
	var err: int = _auth_http.request(
		"%s/auth/v1/otp" % _supabase_url,
		_build_headers(false),
		HTTPClient.METHOD_POST,
		JSON.stringify({ "email": clean_email, "create_user": false })
	)
	if err != OK:
		_auth_busy = false
		_auth_pending_op = {}
		auth_request_finished.emit(false, "No se pudo enviar el código de verificación.")
		return { "ok": false, "pending": false, "message": "Error de red al enviar código." }
	return { "ok": true, "pending": true, "message": "Enviando código de 6 dígitos a %s..." % clean_email }


func verify_email_otp_and_claim_reward(raw_email: String, raw_code: String) -> Dictionary:
	if not is_remote_enabled() or _access_token.is_empty():
		var msg_req: String = "Inicia sesión en Supabase Cloud para verificar el código."
		auth_request_finished.emit(false, msg_req)
		return { "ok": false, "pending": false, "message": msg_req }
	if _auth_busy:
		return { "ok": false, "pending": true, "message": "Verificando con Supabase..." }

	var check: Dictionary = validate_optional_email(raw_email)
	var clean_email: String = str(check.get("email", ""))
	if clean_email.is_empty():
		clean_email = _cloud_email.to_lower()
	if not bool(check.get("ok", false)) or clean_email.is_empty() or clean_email.ends_with("@" + SYNTHETIC_EMAIL_DOMAIN):
		var msg_em: String = "Escribe el correo real donde recibiste el código."
		auth_request_finished.emit(false, msg_em)
		return { "ok": false, "pending": false, "message": msg_em }

	var code: String = raw_code.strip_edges().replace(" ", "").replace("-", "")
	if code.is_empty():
		# Si el jugador ya hizo clic en el enlace del correo (ej. confirmación de registro),
		# reclamamos directamente con la RPC autoritativa de Postgres.
		_claim_verified_email_reward_rpc()
		return { "ok": true, "pending": true, "message": "Comprobando confirmación de correo y reclamando agente gratis..." }
	if code.length() < 6 or code.length() > 8:
		var msg_cd: String = "Introduce el código de 6 dígitos (o déjalo vacío si ya abriste el enlace del correo)."
		auth_request_finished.emit(false, msg_cd)
		return { "ok": false, "pending": false, "message": msg_cd }

	return _start_verify_otp(clean_email, code, "email")


func _start_verify_otp(clean_email: String, code: String, otp_type: String) -> Dictionary:
	_auth_busy = true
	_auth_pending_op = {
		"type": "verify_otp",
		"email": clean_email,
		"code": code,
		"otp_type": otp_type,
	}
	var err: int = _auth_http.request(
		"%s/auth/v1/verify" % _supabase_url,
		_build_headers(false),
		HTTPClient.METHOD_POST,
		JSON.stringify({ "email": clean_email, "token": code, "type": otp_type })
	)
	if err != OK:
		_auth_busy = false
		_auth_pending_op = {}
		auth_request_finished.emit(false, "No se pudo verificar el código con Supabase.")
		return { "ok": false, "pending": false, "message": "Error de red al verificar código." }
	return { "ok": true, "pending": true, "message": "Validando código OTP y reclamando tu agente gratis..." }


func _claim_verified_email_reward_rpc() -> void:
	if not is_remote_enabled() or _access_token.is_empty():
		return
	if _profile_busy:
		call_deferred("_claim_verified_email_reward_rpc")
		return
	_profile_busy = true
	_profile_op_type = "claim_email_reward"
	var err: int = _profile_http.request(
		"%s/rest/v1/rpc/claim_verified_email_reward" % _supabase_url,
		_build_headers(true),
		HTTPClient.METHOD_POST,
		"{}"
	)
	if err != OK:
		_profile_busy = false
		_profile_op_type = ""
		auth_request_finished.emit(false, "Correo verificado, pero falló el reclamo de recompensa. Intenta de nuevo.")


func logout_to_guest() -> void:
	if is_remote_enabled() and not _access_token.is_empty() and not _auth_busy:
		_auth_busy = true
		_auth_pending_op = { "type": "logout" }
		var err: int = _auth_http.request(
			"%s/auth/v1/logout" % _supabase_url,
			_build_headers(true),
			HTTPClient.METHOD_POST,
			"{}"
		)
		if err != OK:
			_auth_busy = false
			_auth_pending_op = {}

	_access_token = ""
	_refresh_token = ""
	_cloud_user_id = ""
	_cloud_callsign = ""
	_cloud_email = ""
	_cloud_verified_email = ""
	_cloud_reward_claimed = false
	_cloud_reward_code = ""
	_clear_cloud_session_cache()

	_accounts_db["last_user_key"] = ""
	_save_accounts_db()
	_activate_session(false, "guest_default", "Vanguard-01", "user://vanguard_profile.json", false)


# ===========================================================================
# Flujo Remoto Supabase Auth (HTTPRequest nativo)
# ===========================================================================
func _build_headers(with_auth: bool = false, extra: PackedStringArray = PackedStringArray()) -> PackedStringArray:
	var headers: PackedStringArray = PackedStringArray([
		"apikey: %s" % _supabase_publishable_key,
		"Content-Type: application/json",
		"Accept: application/json",
	])
	if with_auth and not _access_token.is_empty():
		headers.append("Authorization: Bearer %s" % _access_token)
	for h in extra:
		headers.append(h)
	return headers


func _start_remote_signup(callsign: String, password: String, optional_real_email: String = "", is_migration: bool = false) -> Dictionary:
	var target_email: String = optional_real_email if not optional_real_email.is_empty() else _callsign_to_email(callsign)
	_auth_busy = true
	_auth_pending_op = {
		"type": "signup",
		"callsign": callsign,
		"password": password,
		"email": target_email,
		"is_migration": is_migration,
	}
	var payload: Dictionary = {
		"email": target_email,
		"password": password,
		"data": { "callsign": callsign },
	}
	var err: int = _auth_http.request(
		"%s/auth/v1/signup" % _supabase_url,
		_build_headers(false),
		HTTPClient.METHOD_POST,
		JSON.stringify(payload)
	)
	if err != OK:
		_auth_busy = false
		_auth_pending_op = {}
		return _fallback_auth_op("signup", callsign, password, "No se pudo iniciar la petición HTTPS")
	return { "ok": true, "pending": true, "message": "Registrando '%s' en Supabase..." % callsign }


func _start_remote_login(callsign: String, password: String, target_email: String = "", is_migration: bool = false) -> Dictionary:
	var resolved_email: String = target_email if not target_email.is_empty() else _callsign_to_email(callsign)
	_auth_busy = true
	_auth_pending_op = {
		"type": "login",
		"callsign": callsign,
		"password": password,
		"email": resolved_email,
		"is_migration": is_migration,
	}
	var payload: Dictionary = {
		"email": resolved_email,
		"password": password,
	}
	var err: int = _auth_http.request(
		"%s/auth/v1/token?grant_type=password" % _supabase_url,
		_build_headers(false),
		HTTPClient.METHOD_POST,
		JSON.stringify(payload)
	)
	if err != OK:
		_auth_busy = false
		_auth_pending_op = {}
		return _fallback_auth_op("login", callsign, password, "Sin conexión de red")
	return { "ok": true, "pending": true, "message": "Verificando '%s' en Supabase..." % callsign }


func _start_remote_refresh(refresh_tok: String, expected_callsign: String) -> void:
	if not is_remote_enabled() or refresh_tok.is_empty() or _auth_busy:
		return
	_auth_busy = true
	_auth_pending_op = {
		"type": "refresh",
		"callsign": expected_callsign,
	}
	var err: int = _auth_http.request(
		"%s/auth/v1/token?grant_type=refresh_token" % _supabase_url,
		_build_headers(false),
		HTTPClient.METHOD_POST,
		JSON.stringify({ "refresh_token": refresh_tok })
	)
	if err != OK:
		_auth_busy = false
		_auth_pending_op = {}
		_enter_offline_fallback("Sin conexión")


func _is_network_or_paused_error(result: int, response_code: int) -> bool:
	if result != HTTPRequest.RESULT_SUCCESS:
		return true
	if response_code == 0 or response_code == 502 or response_code == 503 or response_code == 504 or response_code == 540:
		return true
	return response_code >= 520 and response_code <= 530


func _enter_offline_fallback(reason: String) -> void:
	_fallback_reason = reason
	backend_mode = BackendMode.LOCAL_OFFLINE
	current_session["cloud_synced"] = false
	current_session["backend_label"] = get_backend_status_label()
	auth_state_changed.emit(current_session)


func _fallback_auth_op(op_type: String, callsign: String, password: String, reason: String) -> Dictionary:
	_enter_offline_fallback(reason)
	var res: Dictionary = (
		_register_account_local(callsign, password)
		if op_type == "signup"
		else _login_account_local(callsign, password)
	)
	var final_msg: String = "%s [Respaldo OFFLINE: %s]" % [str(res.get("message", "")), reason]
	res["message"] = final_msg
	res["pending"] = false
	auth_request_finished.emit(bool(res.get("ok", false)), final_msg)
	return res


func _on_auth_http_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var op: Dictionary = _auth_pending_op.duplicate()
	_auth_busy = false
	_auth_pending_op = {}

	var op_type: String = str(op.get("type", ""))
	if op_type == "logout":
		return

	var callsign: String = str(op.get("callsign", ""))
	var password: String = str(op.get("password", ""))
	var body_str: String = body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(body_str)
	var data: Dictionary = parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}

	if _is_network_or_paused_error(result, response_code):
		var reason: String = "Proyecto Supabase pausado" if response_code == 540 else "Sin internet o servidor no disponible"
		if op_type == "refresh":
			_enter_offline_fallback(reason)
			return
		if op_type in ["link_email_then_otp", "send_otp", "verify_otp"]:
			auth_request_finished.emit(false, "Sin conexión con Supabase (%s). Intenta más tarde." % reason)
			return
		_fallback_auth_op(op_type, callsign, password, reason)
		return

	if op_type == "link_email_then_otp":
		var target_em: String = str(op.get("email", ""))
		if response_code >= 200 and response_code < 300:
			var returned_em: String = str(data.get("email", ""))
			var pending_new_em: String = str(data.get("new_email", ""))
			if returned_em.to_lower() == target_em:
				_cloud_email = target_em
				_update_local_login_email(_cloud_callsign, target_em)
				current_session["email"] = target_em
				auth_state_changed.emit(current_session)
				# Confirm email estaba OFF -> enviamos ahora código OTP real a su correo.
				_send_email_otp(target_em)
			elif not pending_new_em.is_empty():
				# Supabase ya envió un correo de confirmación de cambio de email.
				auth_request_finished.emit(true, "Código/enlace enviado a %s. Revisa tu bandeja (y spam) e introduce el código aquí." % target_em)
			else:
				_send_email_otp(target_em)
		else:
			var e_msg: String = str(data.get("msg", data.get("message", "No se pudo vincular el correo.")))
			if e_msg.to_lower().contains("already") or response_code == 422:
				auth_request_finished.emit(false, "Ese correo ya está en uso en otra cuenta o no es aceptado por Supabase.")
			else:
				auth_request_finished.emit(false, "Error al vincular correo (%d): %s" % [response_code, e_msg])
		return

	if op_type == "send_otp":
		var otp_em: String = str(op.get("email", ""))
		if response_code >= 200 and response_code < 300:
			auth_request_finished.emit(true, "Código enviado a %s. Revisa tu correo (o spam), pégalo abajo y reclama tu Agente gratis." % otp_em)
		elif response_code == 429:
			auth_request_finished.emit(false, "Espera 60 segundos antes de pedir otro correo (límite anti-spam de Supabase).")
		else:
			var e_msg: String = str(data.get("msg", data.get("message", "No se pudo enviar el código.")))
			auth_request_finished.emit(false, "No se pudo enviar el correo (%d): %s" % [response_code, e_msg])
		return

	if op_type == "verify_otp":
		var ver_em: String = str(op.get("email", ""))
		var ver_code: String = str(op.get("code", ""))
		var ver_type: String = str(op.get("otp_type", "email"))
		if response_code >= 200 and response_code < 300 and not str(data.get("access_token", "")).is_empty():
			_access_token = str(data.get("access_token", ""))
			if not str(data.get("refresh_token", "")).is_empty():
				_refresh_token = str(data.get("refresh_token", ""))
			_cloud_email = ver_em
			_update_local_login_email(_cloud_callsign, ver_em)
			_save_cloud_session_cache(_cloud_user_id, _cloud_callsign, _refresh_token, str(current_session.get("profile_path", "")))
			current_session["email"] = ver_em
			_claim_verified_email_reward_rpc()
		elif ver_type == "email" and (response_code == 400 or response_code == 401 or response_code == 403):
			# Si el código vino de un cambio de correo (email_change), reintentamos automáticamente con ese tipo.
			_start_verify_otp(ver_em, ver_code, "email_change")
		else:
			var e_msg: String = str(data.get("msg", data.get("error_description", "Código inválido o expirado.")))
			auth_request_finished.emit(false, "Código inválido o expirado: %s" % e_msg)
		return

	if op_type == "refresh":
		if response_code >= 200 and response_code < 300 and not str(data.get("access_token", "")).is_empty():
			_apply_supabase_tokens(data, callsign, false)
			_fetch_cloud_profile()
			fetch_cloud_leaderboard("zone_control")
		else:
			_clear_cloud_session_cache()
		return

	# Manejo de respuestas Auth 2xx
	if response_code >= 200 and response_code < 300:
		var token: String = str(data.get("access_token", ""))
		var op_email: String = str(op.get("email", ""))
		if token.is_empty():
			# Con 'Confirm email' activo, Supabase devuelve 200 con identities=[] si la cuenta YA existe
			# (anti-enumeración). En ese caso iniciamos sesión automáticamente con sus credenciales.
			var identities_var: Variant = data.get("identities", null)
			if op_type == "signup" and typeof(identities_var) == TYPE_ARRAY and (identities_var as Array).is_empty():
				_start_remote_login(callsign, password, op_email, bool(op.get("is_migration", false)))
				return
			# Cuenta nueva recién creada pendiente de confirmar correo.
			if not op_email.ends_with("@" + SYNTHETIC_EMAIL_DOMAIN) and not op_email.is_empty():
				auth_request_finished.emit(true, "Cuenta creada para %s. Revisa tu correo para confirmar y luego vuelve a pulsar el botón." % op_email)
			else:
				auth_request_finished.emit(false, "Supabase tiene 'Confirm email' activo. Desactívalo en Authentication -> Providers -> Email para entrar sin correo (o escribe un correo real).")
			return

		_failed_attempts = 0
		# Guarda también respaldo local hasheado (+ login_email si puso correo real).
		_mirror_local_account_credentials(callsign, password, op_email if not op_email.ends_with("@" + SYNTHETIC_EMAIL_DOMAIN) else "")
		var is_new_signup: bool = (op_type == "signup")
		var allow_local_seed: bool = bool(op.get("is_migration", false))
		# Aislamiento estricto: solo sembramos progreso local previo si el usuario pulsó explícitamente
		# 'Migrar a la Nube'. Las cuentas nuevas siempre arrancan limpias en Nivel 1 (600 Cr, 2 agentes).
		_apply_supabase_tokens(data, callsign, allow_local_seed)

		if is_new_signup:
			queue_profile_sync()
			var bonus_hint: String = " ¡Ahora verifica tu correo abajo para reclamar 1 Agente gratis!" if not _cloud_email.ends_with("@" + SYNTHETIC_EMAIL_DOMAIN) else ""
			var verb: String = "migrada y sincronizada" if allow_local_seed else "registrada"
			auth_request_finished.emit(true, "Cuenta '%s' %s en Supabase Cloud.%s" % [_cloud_callsign, verb, bonus_hint])
		else:
			# Descarga el perfil desde la nube (si es la primera vez, subirá el local).
			_fetch_cloud_profile()
			auth_request_finished.emit(true, "Sesión iniciada en Supabase Cloud: bienvenido, %s." % _cloud_callsign)

		fetch_cloud_leaderboard("zone_control")
		return

	# Errores 4xx de Supabase Auth
	var err_text: String = str(data.get("msg", data.get("error_description", data.get("message", ""))))
	var err_lower: String = err_text.to_lower()
	if err_lower.contains("email not confirmed"):
		auth_request_finished.emit(false, "Correo sin confirmar en Supabase: desactiva 'Confirm email' en Authentication -> Providers -> Email.")
		return
	if err_lower.contains("already registered") or err_lower.contains("user already exists"):
		# Si venía de migrar una cuenta que ya había sido creada (ej. tras confirmar el correo),
		# iniciamos sesión automáticamente con esas mismas credenciales en lugar de bloquear al jugador.
		if op_type == "signup":
			var retry_email: String = str(op.get("email", ""))
			_start_remote_login(callsign, password, retry_email, bool(op.get("is_migration", false)))
			return
		auth_request_finished.emit(false, "El callsign '%s' ya existe en Supabase. Usa 'Iniciar Sesión'." % callsign)
		return
	if err_lower.contains("invalid login credentials"):
		_register_failed_attempt()
		auth_request_finished.emit(false, "Credenciales inválidas en Supabase. Si es tu primera vez en la nube, pulsa 'Registrar Cuenta'.")
		return
	if err_lower.contains("rate limit") or response_code == 429:
		auth_request_finished.emit(false, "Límite temporal de Supabase alcanzado. Espera unos segundos e intenta de nuevo.")
		return

	auth_request_finished.emit(false, "Error Supabase (%d): %s" % [response_code, err_text if not err_text.is_empty() else "Petición rechazada"])


func _apply_supabase_tokens(data: Dictionary, fallback_callsign: String, seed_from_existing_local: bool) -> void:
	_access_token = str(data.get("access_token", ""))
	_refresh_token = str(data.get("refresh_token", ""))

	var user_dict: Dictionary = data.get("user", {}) if data.get("user", null) is Dictionary else {}
	_cloud_user_id = str(user_dict.get("id", _cloud_user_id))
	_cloud_email = str(user_dict.get("email", _cloud_email)).strip_edges().to_lower()
	var meta: Dictionary = user_dict.get("user_metadata", {}) if user_dict.get("user_metadata", null) is Dictionary else {}
	var resolved_callsign: String = validate_callsign(str(meta.get("callsign", "")))
	if resolved_callsign.is_empty():
		resolved_callsign = validate_callsign(fallback_callsign)
	if resolved_callsign.is_empty():
		resolved_callsign = "Vanguard-01"
	_cloud_callsign = resolved_callsign

	var cloud_profile_path: String = "user://profiles/cloud_%s.json" % _cloud_user_id
	_seed_cloud_cache_from_local_if_missing(cloud_profile_path, _cloud_callsign, seed_from_existing_local)
	_save_cloud_session_cache(_cloud_user_id, _cloud_callsign, _refresh_token, cloud_profile_path)
	_activate_session(true, _cloud_user_id, _cloud_callsign, cloud_profile_path, true)


func _seed_cloud_cache_from_local_if_missing(cloud_profile_path: String, callsign: String, allow_seed: bool) -> void:
	if FileAccess.file_exists(cloud_profile_path) or not allow_seed:
		return
	# Aislamiento estricto por callsign: solo migramos el archivo local registrado bajo ESE mismo callsign,
	# jamás copiamos el perfil invitado ni la caché cloud_*.json de otro usuario.
	var key: String = callsign.to_lower()
	var users: Dictionary = _accounts_db.get("users", {})
	if not users.has(key) or not (users[key] is Dictionary):
		return
	var source_path: String = str((users[key] as Dictionary).get("profile_path", ""))
	if source_path.is_empty() or source_path.contains("cloud_") or source_path == "user://vanguard_profile.json":
		return
	if not FileAccess.file_exists(source_path):
		return

	var dir_path: String = cloud_profile_path.get_base_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var src: FileAccess = FileAccess.open(source_path, FileAccess.READ)
	if src == null:
		return
	var raw_json: String = src.get_as_text()
	src.close()
	var dst: FileAccess = FileAccess.open(cloud_profile_path, FileAccess.WRITE)
	if dst:
		dst.store_string(raw_json)
		dst.close()


# ===========================================================================
# Sincronización de Perfil (public.profiles vía RLS + upsert_player_profile)
# ===========================================================================
func _fetch_cloud_profile() -> void:
	if not is_remote_enabled() or _access_token.is_empty() or _cloud_user_id.is_empty():
		return
	if _profile_busy:
		return
	_profile_busy = true
	_profile_op_type = "fetch"
	var url: String = "%s/rest/v1/profiles?user_id=eq.%s&select=callsign,profile_json,schema_version,verified_email,email_reward_claimed,email_reward_code" % [
		_supabase_url,
		_cloud_user_id.uri_encode(),
	]
	var err: int = _profile_http.request(url, _build_headers(true), HTTPClient.METHOD_GET)
	if err != OK:
		_profile_busy = false
		_profile_op_type = ""


func queue_profile_sync() -> void:
	if not is_remote_enabled() or _access_token.is_empty() or _cloud_callsign.is_empty():
		return
	if not has_node("/root/SaveManager"):
		return
	if _profile_busy:
		_profile_sync_dirty = true
		return

	var sm: Node = get_node("/root/SaveManager")
	var prof: Dictionary = sm.get("profile") as Dictionary
	var schema_ver: int = int(prof.get("schema_version", 1))
	var body_dict: Dictionary = {
		"p_callsign": _cloud_callsign,
		"p_profile_json": prof,
		"p_schema_version": schema_ver,
	}

	_profile_busy = true
	_profile_op_type = "upsert"
	_profile_sync_dirty = false
	var err: int = _profile_http.request(
		"%s/rest/v1/rpc/upsert_player_profile" % _supabase_url,
		_build_headers(true),
		HTTPClient.METHOD_POST,
		JSON.stringify(body_dict)
	)
	if err != OK:
		_profile_busy = false
		_profile_op_type = ""


func _on_profile_http_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var op_type: String = _profile_op_type
	_profile_busy = false
	_profile_op_type = ""

	if _is_network_or_paused_error(result, response_code):
		_enter_offline_fallback("Proyecto Supabase pausado" if response_code == 540 else "Sin conexión")
		return

	if op_type == "fetch":
		if response_code >= 200 and response_code < 300:
			var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
			if typeof(parsed) == TYPE_ARRAY:
				var rows: Array = parsed as Array
				if not rows.is_empty() and rows[0] is Dictionary:
					var row: Dictionary = rows[0] as Dictionary
					var cloud_callsign: String = validate_callsign(str(row.get("callsign", _cloud_callsign)))
					if not cloud_callsign.is_empty():
						_cloud_callsign = cloud_callsign
						current_session["callsign"] = cloud_callsign
					var pjson: Variant = row.get("profile_json", {})
					if typeof(pjson) == TYPE_DICTIONARY and has_node("/root/SaveManager"):
						var sm: Node = get_node("/root/SaveManager")
						if sm.has_method("apply_cloud_profile_data"):
							sm.call("apply_cloud_profile_data", pjson as Dictionary, _cloud_callsign)
					_cloud_verified_email = str(row.get("verified_email", "")) if row.get("verified_email", null) != null else ""
					_cloud_reward_claimed = bool(row.get("email_reward_claimed", false))
					_cloud_reward_code = str(row.get("email_reward_code", "")) if row.get("email_reward_code", null) != null else ""
					current_session["email"] = _get_display_real_email()
					current_session["email_verified"] = not _cloud_verified_email.is_empty()
					current_session["email_reward_claimed"] = _cloud_reward_claimed
					current_session["email_reward_code"] = _cloud_reward_code
					current_session["cloud_synced"] = true
					auth_state_changed.emit(current_session)
				else:
					# Cuenta nueva en Auth sin fila aún en public.profiles (ej. primer login tras confirmar email)
					# -> subir perfil local migrado y luego comprobar automáticamente si ya puede reclamar el agente gratis.
					if not _cloud_email.is_empty() and not _cloud_email.ends_with("@" + SYNTHETIC_EMAIL_DOMAIN):
						_pending_auto_claim_reward = true
					queue_profile_sync()
	elif op_type == "claim_email_reward":
		var parsed_rew: Variant = JSON.parse_string(body.get_string_from_utf8())
		var rew: Dictionary = parsed_rew as Dictionary if typeof(parsed_rew) == TYPE_DICTIONARY else {}
		if response_code >= 200 and response_code < 300 and bool(rew.get("ok", false)):
			_cloud_verified_email = str(rew.get("verified_email", _cloud_email))
			_cloud_reward_claimed = true
			_cloud_reward_code = str(rew.get("reward_code", ""))
			var updated_prof: Variant = rew.get("profile_json", {})
			if typeof(updated_prof) == TYPE_DICTIONARY and has_node("/root/SaveManager"):
				var sm_r: Node = get_node("/root/SaveManager")
				if sm_r.has_method("apply_cloud_profile_data"):
					sm_r.call("apply_cloud_profile_data", updated_prof as Dictionary, _cloud_callsign)
			current_session["email"] = _get_display_real_email()
			current_session["email_verified"] = true
			current_session["email_reward_claimed"] = true
			current_session["email_reward_code"] = _cloud_reward_code
			auth_state_changed.emit(current_session)
			if bool(rew.get("already_claimed", false)):
				auth_request_finished.emit(true, "✓ Correo verificado (%s). Tu recompensa ya había sido reclamada." % _cloud_verified_email)
			elif _cloud_reward_code == "credits_1200":
				auth_request_finished.emit(true, "🎉 ¡Correo verificado! Como ya tienes los 4 agentes, recibiste +1200 Créditos gratis.")
			else:
				auth_request_finished.emit(true, "🎉 ¡Correo verificado! Has desbloqueado GRATIS al agente %s." % _cloud_reward_code.to_upper())
		else:
			var err_r: String = str(rew.get("message", "No se pudo reclamar la recompensa."))
			auth_request_finished.emit(false, "Verificación incompleta: %s" % err_r)
	elif op_type == "upsert":
		if response_code >= 200 and response_code < 300:
			current_session["cloud_synced"] = true
			if _pending_auto_claim_reward:
				_pending_auto_claim_reward = false
				_claim_verified_email_reward_rpc()
				return
		elif response_code == 401:
			current_session["cloud_synced"] = false
			_pending_auto_claim_reward = false

	if _profile_sync_dirty and is_remote_enabled() and not _access_token.is_empty():
		queue_profile_sync()


# ===========================================================================
# Tabla de Clasificación (Global Supabase + Caché/Respaldo Local)
# ===========================================================================
func fetch_cloud_leaderboard(board_key: String = "zone_control") -> void:
	var key: String = "horde" if board_key == "horde" else "zone_control"
	if not is_remote_enabled():
		return
	if _leaderboard_busy:
		_leaderboard_next_board = key
		return

	_leaderboard_busy = true
	_leaderboard_pending_board = key
	var url: String = "%s/rest/v1/leaderboard_entries?board_key=eq.%s&select=user_id,callsign,operator_id,score,wins,best_wave,kills&order=score.desc,updated_at.asc&limit=25" % [
		_supabase_url,
		key,
	]
	var err: int = _leaderboard_http.request(url, _build_headers(not _access_token.is_empty()), HTTPClient.METHOD_GET)
	if err != OK:
		_leaderboard_busy = false


func _on_leaderboard_http_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var board_key: String = _leaderboard_pending_board
	_leaderboard_busy = false

	if _is_network_or_paused_error(result, response_code):
		_enter_offline_fallback("Proyecto Supabase pausado" if response_code == 540 else "Sin conexión")
		return

	if response_code >= 200 and response_code < 300:
		var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) == TYPE_ARRAY:
			var rows: Array = parsed as Array
			var normalized: Array = []
			for item in rows:
				if not (item is Dictionary):
					continue
				var d: Dictionary = item as Dictionary
				normalized.append({
					"account_id": str(d.get("user_id", "")),
					"callsign": str(d.get("callsign", "Operador")),
					"operator_id": str(d.get("operator_id", "vektor")),
					"score": int(d.get("score", 0)),
					"wins": int(d.get("wins", 0)),
					"best_wave": int(d.get("best_wave", 0)),
					"kills": int(d.get("kills", 0)),
					"is_npc_benchmark": false,
					"is_cloud": true,
				})
			_cloud_leaderboards[board_key] = normalized
			_cloud_leaderboard_loaded[board_key] = true
			leaderboard_updated.emit()

	if not _leaderboard_next_board.is_empty():
		var nxt: String = _leaderboard_next_board
		_leaderboard_next_board = ""
		fetch_cloud_leaderboard(nxt)


func submit_match_score(
	mode: String,
	op_id: String,
	won: bool,
	kills: int,
	objective_seconds: int,
	horde_wave: int
) -> void:
	# Validación anti-trampas local idéntica a la RPC de Postgres (topes duros).
	var safe_kills: int = clampi(kills, 0, 80)
	var safe_obj: int = clampi(objective_seconds, 0, 900)
	var safe_wave: int = clampi(horde_wave, 0, 20)
	var safe_op: String = op_id if SaveManager.OPERATOR_RESOURCES.has(op_id) else "vektor"
	var board_key: String = "horde" if mode == "horde" else "zone_control"

	# 1. Siempre actualiza respaldo local de inmediato (0 pérdida offline).
	_submit_local_match_score(board_key, safe_op, won, safe_kills, safe_obj, safe_wave)

	# 2. Si está autenticado en Supabase Cloud, envía a la RPC anti-trampa server-side.
	if is_remote_enabled() and not _access_token.is_empty() and not _score_busy:
		_score_busy = true
		_score_pending_board = board_key
		var payload: Dictionary = {
			"p_board_key": board_key,
			"p_operator_id": safe_op,
			"p_won": won,
			"p_kills": safe_kills,
			"p_objective_seconds": safe_obj,
			"p_horde_wave": safe_wave,
		}
		var err: int = _score_http.request(
			"%s/rest/v1/rpc/submit_match_score" % _supabase_url,
			_build_headers(true),
			HTTPClient.METHOD_POST,
			JSON.stringify(payload)
		)
		if err != OK:
			_score_busy = false


func _on_score_http_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	var board_key: String = _score_pending_board
	_score_busy = false

	if _is_network_or_paused_error(result, response_code):
		_enter_offline_fallback("Proyecto Supabase pausado" if response_code == 540 else "Sin conexión")
		return

	if response_code >= 200 and response_code < 300:
		fetch_cloud_leaderboard(board_key)


func _submit_local_match_score(
	board_key: String,
	safe_op: String,
	won: bool,
	safe_kills: int,
	safe_obj: int,
	safe_wave: int
) -> void:
	var entries: Array = _leaderboard_db.get(board_key, [])
	var acc_id: String = str(current_session.get("account_id", "guest_default"))
	var callsign: String = str(current_session.get("callsign", "Vanguard-01"))
	var score: int = (
		safe_wave * 500 + safe_kills * 35
		if board_key == "horde"
		else (600 if won else 180) + safe_kills * 40 + safe_obj * 5
	)

	var found_idx: int = -1
	for i in range(entries.size()):
		if entries[i] is Dictionary and str((entries[i] as Dictionary).get("account_id", "")) == acc_id:
			found_idx = i
			break

	if found_idx >= 0:
		var prev: Dictionary = entries[found_idx]
		prev["callsign"] = callsign
		prev["operator_id"] = safe_op
		prev["kills"] = int(prev.get("kills", 0)) + safe_kills
		if board_key == "horde":
			prev["best_wave"] = maxi(int(prev.get("best_wave", 0)), safe_wave)
			prev["score"] = maxi(int(prev.get("score", 0)), score)
		else:
			prev["wins"] = int(prev.get("wins", 0)) + (1 if won else 0)
			prev["score"] = int(prev.get("score", 0)) + score
		entries[found_idx] = prev
	else:
		entries.append({
			"account_id": acc_id,
			"callsign": callsign,
			"operator_id": safe_op,
			"score": score,
			"wins": 1 if (board_key == "zone_control" and won) else 0,
			"best_wave": safe_wave if board_key == "horde" else 0,
			"kills": safe_kills,
			"is_npc_benchmark": false,
		})

	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("score", 0)) > int(b.get("score", 0))
	)
	if entries.size() > 25:
		entries.resize(25)

	_leaderboard_db[board_key] = entries
	_save_leaderboard_db()
	leaderboard_updated.emit()


func is_showing_cloud_leaderboard(board_key: String) -> bool:
	var key: String = "horde" if board_key == "horde" else "zone_control"
	return is_remote_enabled() and bool(_cloud_leaderboard_loaded.get(key, false))


func get_leaderboard(board_key: String) -> Array:
	var key: String = "horde" if board_key == "horde" else "zone_control"
	if is_remote_enabled() and bool(_cloud_leaderboard_loaded.get(key, false)):
		var cloud_rows: Array = _cloud_leaderboards.get(key, [])
		if not cloud_rows.is_empty():
			return cloud_rows.duplicate(true)
	var entries: Array = _leaderboard_db.get(key, [])
	return entries.duplicate(true)


# ===========================================================================
# Respaldo Local (LOCAL_OFFLINE — Hash SHA-256 Salado + Integridad)
# ===========================================================================
func _register_account_local(callsign: String, password: String) -> Dictionary:
	if password.length() < 4:
		return { "ok": false, "pending": false, "message": "La contraseña debe tener al menos 4 caracteres." }

	var key: String = callsign.to_lower()
	var users: Dictionary = _accounts_db.get("users", {})
	if users.has(key):
		return { "ok": false, "pending": false, "message": "Ese callsign ya está registrado localmente." }

	var salt_hex: String = _crypto.generate_random_bytes(16).hex_encode()
	var pwd_hash: String = _hash_password(password, salt_hex)
	var account_id: String = "usr_%s_%d" % [key, int(Time.get_unix_time_from_system())]
	var profile_path: String = "user://profiles/%s.json" % account_id

	users[key] = {
		"account_id": account_id,
		"callsign": callsign,
		"salt": salt_hex,
		"password_hash": pwd_hash,
		"hash_iters": HASH_ITERATIONS,
		"profile_path": profile_path,
		"created_at": int(Time.get_unix_time_from_system()),
	}
	_accounts_db["users"] = users
	_accounts_db["last_user_key"] = key
	_save_accounts_db()

	_activate_session(true, account_id, callsign, profile_path, false)
	return { "ok": true, "pending": false, "message": "Cuenta local '%s' registrada con hash seguro e iniciada." % callsign }


func _login_account_local(callsign: String, password: String) -> Dictionary:
	var key: String = callsign.to_lower()
	var users: Dictionary = _accounts_db.get("users", {})
	if not users.has(key):
		_register_failed_attempt()
		return { "ok": false, "pending": false, "message": "Credenciales locales inválidas." }

	var rec: Dictionary = users[key]
	var salt_hex: String = str(rec.get("salt", ""))
	var expected_hash: String = str(rec.get("password_hash", ""))
	var iters: int = int(rec.get("hash_iters", HASH_ITERATIONS))
	var candidate_hash: String = _hash_password(password, salt_hex, iters)

	if not _constant_time_equals(candidate_hash, expected_hash):
		_register_failed_attempt()
		return { "ok": false, "pending": false, "message": "Credenciales locales inválidas." }

	_failed_attempts = 0
	_accounts_db["last_user_key"] = key
	_save_accounts_db()

	_activate_session(
		true,
		str(rec.get("account_id", "usr_" + key)),
		str(rec.get("callsign", callsign)),
		str(rec.get("profile_path", "user://vanguard_profile.json")),
		false
	)
	return { "ok": true, "pending": false, "message": "Sesión local verificada: bienvenido, %s." % str(rec.get("callsign", callsign)) }


func _mirror_local_account_credentials(callsign: String, password: String, real_login_email: String = "") -> void:
	if callsign.is_empty() or password.is_empty():
		return
	var key: String = callsign.to_lower()
	var users: Dictionary = _accounts_db.get("users", {})
	var salt_hex: String = _crypto.generate_random_bytes(16).hex_encode()
	var pwd_hash: String = _hash_password(password, salt_hex)
	var existing: Dictionary = users.get(key, {}) if users.get(key, null) is Dictionary else {}
	var account_id: String = str(existing.get("account_id", "usr_%s_%d" % [key, int(Time.get_unix_time_from_system())]))
	var profile_path: String = str(existing.get("profile_path", "user://profiles/%s.json" % account_id))
	var final_email: String = real_login_email if not real_login_email.is_empty() else str(existing.get("login_email", ""))
	users[key] = {
		"account_id": account_id,
		"callsign": callsign,
		"salt": salt_hex,
		"password_hash": pwd_hash,
		"hash_iters": HASH_ITERATIONS,
		"profile_path": profile_path,
		"login_email": final_email,
		"created_at": int(existing.get("created_at", int(Time.get_unix_time_from_system()))),
	}
	_accounts_db["users"] = users
	_accounts_db["last_user_key"] = key
	_save_accounts_db()


func _update_local_login_email(callsign: String, real_email: String) -> void:
	if callsign.is_empty() or real_email.is_empty():
		return
	var key: String = callsign.to_lower()
	var users: Dictionary = _accounts_db.get("users", {})
	if users.has(key) and users[key] is Dictionary:
		(users[key] as Dictionary)["login_email"] = real_email
		_accounts_db["users"] = users
		_save_accounts_db()


func _get_display_real_email() -> String:
	if not _cloud_verified_email.is_empty():
		return _cloud_verified_email
	if not _cloud_email.is_empty() and not _cloud_email.ends_with("@" + SYNTHETIC_EMAIL_DOMAIN):
		return _cloud_email
	return ""


func _activate_session(is_auth: bool, account_id: String, callsign: String, profile_path: String, cloud_synced: bool) -> void:
	current_session = {
		"authenticated": is_auth,
		"account_id": account_id,
		"callsign": callsign,
		"profile_path": profile_path,
		"integrity_ok": bool(_accounts_db.get("_integrity_ok", true)),
		"cloud_synced": cloud_synced,
		"backend_label": get_backend_status_label(),
		"email": _get_display_real_email() if cloud_synced else "",
		"email_verified": cloud_synced and not _cloud_verified_email.is_empty(),
		"email_reward_claimed": cloud_synced and _cloud_reward_claimed,
		"email_reward_code": _cloud_reward_code if cloud_synced else "",
	}
	if has_node("/root/SaveManager"):
		var sm: Node = get_node("/root/SaveManager")
		if sm.has_method("switch_active_profile"):
			sm.call("switch_active_profile", profile_path, callsign)
	auth_state_changed.emit(current_session)


func _restore_last_session() -> void:
	# 1. Si hay sesión de nube guardada con refresh_token y Supabase está habilitado,
	#    carga su caché local inmediatamente y renueva JWT en segundo plano.
	var cloud_cache: Dictionary = _load_cloud_session_cache()
	if not cloud_cache.is_empty():
		var uid: String = str(cloud_cache.get("user_id", ""))
		var cs: String = str(cloud_cache.get("callsign", ""))
		var rtok: String = str(cloud_cache.get("refresh_token", ""))
		var ppath: String = str(cloud_cache.get("profile_path", ""))
		if not uid.is_empty() and not cs.is_empty() and not ppath.is_empty():
			_cloud_user_id = uid
			_cloud_callsign = cs
			_refresh_token = rtok
			_activate_session(true, uid, cs, ppath, false)
			if is_remote_enabled() and not rtok.is_empty():
				_start_remote_refresh(rtok, cs)
			return

	# 2. Si no hay sesión nube previa, restaura la última sesión local (ej. Pedro1242).
	var last_key: String = str(_accounts_db.get("last_user_key", ""))
	var users: Dictionary = _accounts_db.get("users", {})
	if not last_key.is_empty() and users.has(last_key):
		var rec: Dictionary = users[last_key]
		_activate_session(
			true,
			str(rec.get("account_id", "usr_" + last_key)),
			str(rec.get("callsign", "Vanguard-01")),
			str(rec.get("profile_path", "user://vanguard_profile.json")),
			false
		)
	else:
		current_session["backend_label"] = get_backend_status_label()
		auth_state_changed.emit(current_session)

	if is_remote_enabled():
		fetch_cloud_leaderboard("zone_control")


# ===========================================================================
# Criptografía Local (Sal + SHA-256 Iterado + Integridad)
# ===========================================================================
func _hash_password(password: String, salt_hex: String, iters: int = HASH_ITERATIONS) -> String:
	var data: PackedByteArray = (salt_hex + ":" + password).to_utf8_buffer()
	var ctx: HashingContext = HashingContext.new()
	for _i in range(maxi(iters, 1)):
		ctx.start(HashingContext.HASH_SHA256)
		ctx.update(data)
		data = ctx.finish()
	return data.hex_encode()


func _constant_time_equals(a: String, b: String) -> bool:
	if a.length() != b.length():
		return false
	var diff: int = 0
	for i in range(a.length()):
		diff |= (a.unicode_at(i) ^ b.unicode_at(i))
	return diff == 0


func _compute_integrity_digest(payload_json: String) -> String:
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update((INTEGRITY_PEPPER + "|" + payload_json).to_utf8_buffer())
	return ctx.finish().hex_encode()


func _register_failed_attempt() -> void:
	_failed_attempts += 1
	if _failed_attempts >= MAX_FAILED_ATTEMPTS:
		_failed_attempts = 0
		_lockout_until_unix = int(Time.get_unix_time_from_system()) + LOCKOUT_SECONDS


func _get_lockout_remaining() -> int:
	return maxi(_lockout_until_unix - int(Time.get_unix_time_from_system()), 0)


# ===========================================================================
# Persistencia Firmada (cuentas locales, sesión nube sin password y ranking)
# ===========================================================================
func _save_cloud_session_cache(user_id: String, callsign: String, refresh_tok: String, profile_path: String) -> void:
	var payload_dict: Dictionary = {
		"user_id": user_id,
		"callsign": callsign,
		"refresh_token": refresh_tok,
		"profile_path": profile_path,
	}
	var payload_str: String = JSON.stringify(payload_dict)
	var envelope: Dictionary = {
		"schema": 1,
		"payload": payload_str,
		"checksum": _compute_integrity_digest(payload_str),
	}
	var f: FileAccess = FileAccess.open(CLOUD_SESSION_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(envelope, "\t"))
		f.close()


func _load_cloud_session_cache() -> Dictionary:
	if not FileAccess.file_exists(CLOUD_SESSION_PATH):
		return {}
	var f: FileAccess = FileAccess.open(CLOUD_SESSION_PATH, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var env: Dictionary = parsed as Dictionary
	var payload_str: String = str(env.get("payload", ""))
	var sig: String = str(env.get("checksum", ""))
	if not _constant_time_equals(sig, _compute_integrity_digest(payload_str)):
		return {}
	var inner: Variant = JSON.parse_string(payload_str)
	return inner as Dictionary if typeof(inner) == TYPE_DICTIONARY else {}


func _clear_cloud_session_cache() -> void:
	if FileAccess.file_exists(CLOUD_SESSION_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CLOUD_SESSION_PATH))


func _load_accounts_db() -> void:
	if not FileAccess.file_exists(ACCOUNTS_PATH):
		_accounts_db = { "users": {}, "last_user_key": "", "_integrity_ok": true }
		_save_accounts_db()
		return

	var f: FileAccess = FileAccess.open(ACCOUNTS_PATH, FileAccess.READ)
	if f == null:
		_accounts_db = { "users": {}, "last_user_key": "", "_integrity_ok": false }
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()

	if typeof(parsed) == TYPE_DICTIONARY:
		var env: Dictionary = parsed as Dictionary
		var payload_str: String = str(env.get("payload", ""))
		var sig: String = str(env.get("checksum", ""))
		var inner: Variant = JSON.parse_string(payload_str)
		if typeof(inner) == TYPE_DICTIONARY:
			_accounts_db = inner as Dictionary
			_accounts_db["_integrity_ok"] = _constant_time_equals(sig, _compute_integrity_digest(payload_str))
			return

	_accounts_db = { "users": {}, "last_user_key": "", "_integrity_ok": false }


func _save_accounts_db() -> void:
	var clean_copy: Dictionary = {
		"users": _accounts_db.get("users", {}),
		"last_user_key": _accounts_db.get("last_user_key", ""),
	}
	var payload_str: String = JSON.stringify(clean_copy)
	var envelope: Dictionary = {
		"schema": 1,
		"payload": payload_str,
		"checksum": _compute_integrity_digest(payload_str),
	}
	var f: FileAccess = FileAccess.open(ACCOUNTS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(envelope, "\t"))
		f.close()


func _load_leaderboard_db() -> void:
	if not FileAccess.file_exists(LEADERBOARD_PATH):
		_leaderboard_db = _create_default_leaderboards()
		_save_leaderboard_db()
		return

	var f: FileAccess = FileAccess.open(LEADERBOARD_PATH, FileAccess.READ)
	if f == null:
		_leaderboard_db = _create_default_leaderboards()
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()

	if typeof(parsed) == TYPE_DICTIONARY:
		var env: Dictionary = parsed as Dictionary
		var payload_str: String = str(env.get("payload", ""))
		var sig: String = str(env.get("checksum", ""))
		var inner: Variant = JSON.parse_string(payload_str)
		if typeof(inner) == TYPE_DICTIONARY and _constant_time_equals(sig, _compute_integrity_digest(payload_str)):
			_leaderboard_db = inner as Dictionary
			return

	push_warning("AuthService: Integridad del ranking alterada o formato antiguo; restaurando tabla base.")
	_leaderboard_db = _create_default_leaderboards()
	_save_leaderboard_db()


func _save_leaderboard_db() -> void:
	var payload_str: String = JSON.stringify(_leaderboard_db)
	var envelope: Dictionary = {
		"schema": 1,
		"payload": payload_str,
		"checksum": _compute_integrity_digest(payload_str),
	}
	var f: FileAccess = FileAccess.open(LEADERBOARD_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(envelope, "\t"))
		f.close()


func _create_default_leaderboards() -> Dictionary:
	return {
		"zone_control": [
			{ "account_id": "npc_1", "callsign": "Aetheris-Prime", "operator_id": "vektor", "score": 3250, "wins": 5, "best_wave": 0, "kills": 42, "is_npc_benchmark": true },
			{ "account_id": "npc_2", "callsign": "Oxide-Valkyrie", "operator_id": "wraith", "score": 2640, "wins": 4, "best_wave": 0, "kills": 36, "is_npc_benchmark": true },
			{ "account_id": "npc_3", "callsign": "Cmdr-Kael", "operator_id": "bastion", "score": 1980, "wins": 3, "best_wave": 0, "kills": 24, "is_npc_benchmark": true },
			{ "account_id": "npc_4", "callsign": "Sentinel-09", "operator_id": "volt", "score": 1420, "wins": 2, "best_wave": 0, "kills": 19, "is_npc_benchmark": true },
		],
		"horde": [
			{ "account_id": "npc_1", "callsign": "Aetheris-Prime", "operator_id": "bastion", "score": 8450, "wins": 0, "best_wave": 15, "kills": 92, "is_npc_benchmark": true },
			{ "account_id": "npc_2", "callsign": "Oxide-Valkyrie", "operator_id": "vektor", "score": 5620, "wins": 0, "best_wave": 10, "kills": 64, "is_npc_benchmark": true },
			{ "account_id": "npc_3", "callsign": "Cmdr-Kael", "operator_id": "volt", "score": 3180, "wins": 0, "best_wave": 5, "kills": 38, "is_npc_benchmark": true },
			{ "account_id": "npc_4", "callsign": "Sentinel-09", "operator_id": "wraith", "score": 1740, "wins": 0, "best_wave": 3, "kills": 21, "is_npc_benchmark": true },
		],
	}
