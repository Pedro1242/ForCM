extends Node
## Autoload: AudioManager (sin class_name para no colisionar con el singleton).
## Sistema de Audio completo (Milestone 5A+):
##   - Música dinámica con crossfade suave (lobby, combat, boss en loop; victory, defeat sin loop)
##     detectando automáticamente .ogg, .mp3 o .wav en res://assets/audio/music/.
##   - Pool fijo de 8 AudioStreamPlayer (2D) + 10 AudioStreamPlayer3D (espacial 3D).
##   - SFX multicapa mejorados (4 armas + impactos + explosiones de habilidades) guardados como .wav
##     en res://assets/audio/sfx/ y reemplazables al instante soltando archivos propios (.ogg/.mp3/.wav).
##   - Canal dedicado del Narrador en español latino en res://assets/audio/announcer_latam/ (.ogg/.mp3/.wav)
##     con subtítulos discretos opcionales.
##   - 0 new()/queue_free() en combate y 100 % seguro en modo --headless.

signal announcer_subtitle_triggered(text: String, duration: float)

const SAMPLE_RATE: int = 22050
const VOICE_2D_POOL_SIZE: int = 8
const VOICE_3D_POOL_SIZE: int = 10
const MUSIC_CROSSFADE_SEC: float = 1.25

const SFX_DIR: String = "res://assets/audio/sfx/"
const MUSIC_DIR: String = "res://assets/audio/music/"
const ANNOUNCER_DIR: String = "res://assets/audio/announcer_latam/"
const SUPPORTED_EXTS: Array[String] = [".ogg", ".mp3", ".wav"]

## Pistas de música soportadas (true = loop con crossfade, false = stinger único sin loop).
const MUSIC_TRACKS: Dictionary = {
	&"lobby": true,
	&"combat": true,
	&"boss": true,
	&"victory": false,
	&"defeat": false,
}

## SFX principales que se exportan como .wav multicapa si todavía no existen en assets/audio/sfx/.
const EXPORTABLE_SFX: Array[StringName] = [
	&"fire_pulse",
	&"fire_lmg",
	&"fire_shotgun",
	&"fire_smg",
	&"hitmarker",
	&"headshot",
	&"kill_confirm",
	&"barrier_shatter",
	&"shock_detonate",
]

## Líneas oficiales del Narrador LATAM (subtítulos + nombre exacto del archivo .ogg/.mp3/.wav).
const ANNOUNCER_LINES: Dictionary = {
	&"match_start_zone": { "text": "[COMANDO] Control de Zona iniciado. Capturen el nodo central.", "duration": 3.4 },
	&"match_start_horde": { "text": "[COMANDO] Protocolo Horda activo. Protejan el nodo a toda costa.", "duration": 3.4 },
	&"zone_captured_ally": { "text": "[COMANDO] ¡Nodo asegurado por Aetheris! Mantengan el perímetro.", "duration": 2.8 },
	&"zone_captured_enemy": { "text": "[COMANDO] Oxide tomó el nodo central. ¡Recupérenlo ahora!", "duration": 2.8 },
	&"zone_contested": { "text": "[COMANDO] Nodo en disputa. Refuercen el centro.", "duration": 2.4 },
	&"wave_clear": { "text": "[COMANDO] Oleada neutralizada. Doce segundos para reagruparse.", "duration": 3.2 },
	&"wave_fast_assault": { "text": "[COMANDO] ¡Alerta! Escuadrón de asalto rápido Oxide en camino.", "duration": 3.2 },
	&"wave_armored": { "text": "[COMANDO] Contacto con escuadrón blindado. Mantengan posición.", "duration": 3.2 },
	&"boss_incoming": { "text": "[COMANDO] ¡Alerta máxima! Titán Oxide entrando al sector.", "duration": 3.8 },
	&"core_ready": { "text": "[COMANDO] Energía de Núcleo al cien por ciento. Habilidad lista.", "duration": 2.6 },
	&"victory": { "text": "[COMANDO] ¡Operación cumplida! Excelente trabajo, escuadra.", "duration": 3.8 },
	&"defeat": { "text": "[COMANDO] Nodo perdido. Reagrúpense para el próximo despliegue.", "duration": 3.8 },
}

var _streams: Dictionary = {}
var _music_streams: Dictionary = {}
var _announcer_clips: Dictionary = {}

var _voices_2d: Array[AudioStreamPlayer] = []
var _voices_3d: Array[AudioStreamPlayer3D] = []
var _announcer_player: AudioStreamPlayer = null
var _music_a: AudioStreamPlayer = null
var _music_b: AudioStreamPlayer = null
var _music_active_is_a: bool = true

var _current_music_id: StringName = &""
var _crossfade_active: bool = false
var _crossfade_elapsed: float = 0.0
var _crossfade_duration: float = MUSIC_CROSSFADE_SEC

var _cursor_2d: int = 0
var _cursor_3d: int = 0

var _is_headless: bool = false
var _master_volume_linear: float = 0.75
var _music_volume_linear: float = 0.60
var _announcer_volume_linear: float = 0.85
var _announcer_subtitles_enabled: bool = true
var _last_announcer_time_ms: int = 0
var _last_hit_sfx_ms: int = 0
var _last_hit_was_hs: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_is_headless = (DisplayServer.get_name() == "headless")
	set_process(false)
	if _is_headless:
		return

	_build_voice_pools()
	_generate_and_load_all_sfx()
	_preload_music_tracks()
	_preload_optional_announcer_clips()


func _process(delta: float) -> void:
	if not _crossfade_active:
		set_process(false)
		return

	_crossfade_elapsed += delta
	var t: float = clampf(_crossfade_elapsed / maxf(_crossfade_duration, 0.05), 0.0, 1.0)
	var active_p: AudioStreamPlayer = _music_a if _music_active_is_a else _music_b
	var fading_p: AudioStreamPlayer = _music_b if _music_active_is_a else _music_a

	var target_linear: float = _music_volume_linear
	if active_p and active_p.playing:
		active_p.volume_db = linear_to_db(maxf(target_linear * t, 0.0005))
	if fading_p and fading_p.playing:
		fading_p.volume_db = linear_to_db(maxf(target_linear * (1.0 - t), 0.0005))

	if t >= 1.0:
		if fading_p and fading_p.playing:
			fading_p.stop()
		_crossfade_active = false
		set_process(false)


# ===========================================================================
# Controles de Volumen (SettingsManager / Menú de Pausa Esc)
# ===========================================================================
func set_master_volume(linear: float) -> void:
	_master_volume_linear = clampf(linear, 0.0, 1.0)
	var bus_idx: int = AudioServer.get_bus_index("Master")
	if bus_idx >= 0:
		AudioServer.set_bus_mute(bus_idx, _master_volume_linear <= 0.001)
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(maxf(_master_volume_linear, 0.001)))


func set_music_volume(linear: float) -> void:
	_music_volume_linear = clampf(linear, 0.0, 1.0)
	if _is_headless or _crossfade_active:
		return
	var active_p: AudioStreamPlayer = _music_a if _music_active_is_a else _music_b
	if active_p:
		if _music_volume_linear <= 0.001:
			active_p.volume_db = -80.0
		else:
			active_p.volume_db = linear_to_db(_music_volume_linear)


func set_announcer_volume(linear: float) -> void:
	_announcer_volume_linear = clampf(linear, 0.0, 1.0)


func set_announcer_subtitles_enabled(enabled: bool) -> void:
	_announcer_subtitles_enabled = enabled


# ===========================================================================
# Música Dinámica con Crossfade (lobby, combat, boss, victory, defeat)
# ===========================================================================
func play_music(track_id: StringName, fade_sec: float = MUSIC_CROSSFADE_SEC) -> void:
	if _is_headless:
		return
	if track_id == _current_music_id:
		var cur_p: AudioStreamPlayer = _music_a if _music_active_is_a else _music_b
		if cur_p and cur_p.playing:
			return

	_current_music_id = track_id
	var stream: AudioStream = _music_streams.get(track_id, null)
	if stream == null:
		# Si aún no hay archivo de música para esta pista, desvanece la pista previa suavemente.
		stop_music(fade_sec * 0.7)
		return

	var should_loop: bool = bool(MUSIC_TRACKS.get(track_id, true))
	_configure_stream_loop(stream, should_loop)

	var next_is_a: bool = not _music_active_is_a
	var next_p: AudioStreamPlayer = _music_a if next_is_a else _music_b
	var prev_p: AudioStreamPlayer = _music_b if next_is_a else _music_a
	_music_active_is_a = next_is_a

	if next_p == null:
		return

	next_p.stream = stream
	next_p.stream_paused = false
	var actual_fade: float = 0.35 if not should_loop else maxf(fade_sec, 0.1)
	if prev_p and prev_p.playing and actual_fade > 0.05:
		next_p.volume_db = -60.0
		next_p.play()
		_crossfade_duration = actual_fade
		_crossfade_elapsed = 0.0
		_crossfade_active = true
		set_process(true)
	else:
		if prev_p and prev_p.playing:
			prev_p.stop()
		next_p.volume_db = -80.0 if _music_volume_linear <= 0.001 else linear_to_db(_music_volume_linear)
		next_p.play()
		_crossfade_active = false


func set_music_paused(paused: bool) -> void:
	if _is_headless:
		return
	if _music_a:
		_music_a.stream_paused = paused
	if _music_b:
		_music_b.stream_paused = paused


func is_music_paused() -> bool:
	if _is_headless:
		return false
	var active_p: AudioStreamPlayer = _music_a if _music_active_is_a else _music_b
	return active_p != null and active_p.stream_paused


func stop_music(fade_sec: float = 0.6) -> void:
	if _is_headless:
		return
	_current_music_id = &""
	var active_p: AudioStreamPlayer = _music_a if _music_active_is_a else _music_b
	if active_p == null or not active_p.playing:
		return
	if fade_sec <= 0.05:
		active_p.stop()
		_crossfade_active = false
		return
	# Invierte el canal activo hacia un canal silencioso para reutilizar el mismo crossfade.
	_music_active_is_a = not _music_active_is_a
	var silent_p: AudioStreamPlayer = _music_a if _music_active_is_a else _music_b
	if silent_p:
		silent_p.stop()
	_crossfade_duration = fade_sec
	_crossfade_elapsed = 0.0
	_crossfade_active = true
	set_process(true)


func _configure_stream_loop(stream: AudioStream, should_loop: bool) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = should_loop
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = should_loop
	elif stream is AudioStreamWAV:
		var wav: AudioStreamWAV = stream as AudioStreamWAV
		if should_loop:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			var bytes_per_sample: int = (2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1) * (2 if wav.stereo else 1)
			if bytes_per_sample > 0:
				wav.loop_begin = 0
				wav.loop_end = int(wav.data.size() / bytes_per_sample)
		else:
			wav.loop_mode = AudioStreamWAV.LOOP_DISABLED


# ===========================================================================
# SFX 2D / 3D Espacial y Canal del Narrador LATAM
# ===========================================================================
func play_sfx(sfx_name: StringName, volume_db: float = -4.0, pitch_jitter: float = 0.05) -> void:
	if _is_headless or _voices_2d.is_empty() or not _streams.has(sfx_name):
		return
	var player: AudioStreamPlayer = _voices_2d[_cursor_2d]
	_cursor_2d = (_cursor_2d + 1) % _voices_2d.size()
	player.stream = _streams[sfx_name]
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	player.play()


func play_sfx_3d(
	sfx_name: StringName,
	world_pos: Vector3,
	volume_db: float = -4.0,
	max_distance: float = 38.0,
	pitch_jitter: float = 0.06
) -> void:
	if _is_headless or _voices_3d.is_empty() or not _streams.has(sfx_name):
		return
	var p3d: AudioStreamPlayer3D = _voices_3d[_cursor_3d]
	_cursor_3d = (_cursor_3d + 1) % _voices_3d.size()
	p3d.global_position = world_pos
	p3d.stream = _streams[sfx_name]
	p3d.volume_db = volume_db
	p3d.max_distance = max_distance
	p3d.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p3d.play()


func play_hit_feedback(is_headshot: bool, was_killed: bool) -> void:
	if _is_headless or _voices_2d.is_empty():
		return
	var now_ms: int = Time.get_ticks_msec()
	var within_window: bool = (now_ms - _last_hit_sfx_ms) < 25
	if not within_window or (is_headshot and not _last_hit_was_hs):
		_last_hit_sfx_ms = now_ms
		_last_hit_was_hs = is_headshot
		if is_headshot:
			play_sfx(&"headshot", -3.0, 0.03)
		elif not was_killed:
			play_sfx(&"hitmarker", -6.5, 0.06)
	if was_killed:
		play_sfx(&"kill_confirm", -2.0, 0.015)


func play_weapon_fire(weapon_id: StringName) -> void:
	play_sfx(_weapon_id_to_sfx(weapon_id), _weapon_id_to_db(weapon_id), 0.05)


func play_weapon_fire_3d(weapon_id: StringName, world_pos: Vector3) -> void:
	play_sfx_3d(_weapon_id_to_sfx(weapon_id), world_pos, _weapon_id_to_db(weapon_id) - 3.5, 42.0, 0.06)


func play_announcer(event_id: StringName, min_cooldown_ms: int = 1600) -> void:
	if _is_headless or not ANNOUNCER_LINES.has(event_id):
		return
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_announcer_time_ms < min_cooldown_ms:
		return
	_last_announcer_time_ms = now_ms

	var entry: Dictionary = ANNOUNCER_LINES[event_id]
	if _announcer_player and _announcer_volume_linear > 0.01:
		var clip: AudioStream = _announcer_clips.get(event_id, _streams.get(&"radio_cue", null))
		if clip:
			_announcer_player.stream = clip
			_announcer_player.volume_db = linear_to_db(_announcer_volume_linear) - 2.0
			_announcer_player.play()

	if _announcer_subtitles_enabled:
		announcer_subtitle_triggered.emit(str(entry["text"]), float(entry["duration"]))


func _weapon_id_to_sfx(weapon_id: StringName) -> StringName:
	match weapon_id:
		&"lmg_aegis":
			return &"fire_lmg"
		&"sg_phantom":
			return &"fire_shotgun"
		&"smg_arc":
			return &"fire_smg"
		_:
			return &"fire_pulse"


func _weapon_id_to_db(weapon_id: StringName) -> float:
	match weapon_id:
		&"lmg_aegis":
			return -3.0
		&"sg_phantom":
			return -2.0
		&"smg_arc":
			return -4.5
		_:
			return -4.0


# ===========================================================================
# Construcción de Pools y Carga Automática (.ogg / .mp3 / .wav)
# ===========================================================================
func _build_voice_pools() -> void:
	_voices_2d.clear()
	for i in range(VOICE_2D_POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "Voice2D_%d" % i
		add_child(p)
		_voices_2d.append(p)

	_voices_3d.clear()
	for j in range(VOICE_3D_POOL_SIZE):
		var p3d: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		p3d.name = "Voice3D_%d" % j
		p3d.unit_size = 7.0
		p3d.max_distance = 40.0
		p3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3d)
		_voices_3d.append(p3d)

	_announcer_player = AudioStreamPlayer.new()
	_announcer_player.name = "AnnouncerLATAM"
	add_child(_announcer_player)

	_music_a = AudioStreamPlayer.new()
	_music_a.name = "MusicPlayerA"
	add_child(_music_a)

	_music_b = AudioStreamPlayer.new()
	_music_b.name = "MusicPlayerB"
	add_child(_music_b)


func _load_first_matching_audio(dir_path: String, base_name: String) -> AudioStream:
	for ext in SUPPORTED_EXTS:
		var full_path: String = dir_path + base_name + ext
		if ResourceLoader.exists(full_path):
			var loaded: Resource = load(full_path)
			if loaded is AudioStream:
				return loaded as AudioStream
	return null


func _preload_music_tracks() -> void:
	_music_streams.clear()
	for track_id in MUSIC_TRACKS.keys():
		var stream: AudioStream = _load_first_matching_audio(MUSIC_DIR, String(track_id))
		if stream != null:
			_music_streams[track_id] = stream


func _preload_optional_announcer_clips() -> void:
	_announcer_clips.clear()
	for event_id in ANNOUNCER_LINES.keys():
		var stream: AudioStream = _load_first_matching_audio(ANNOUNCER_DIR, String(event_id))
		if stream != null:
			_announcer_clips[event_id] = stream


func _generate_and_load_all_sfx() -> void:
	# 1. Síntesis multicapa mejorada (4 armas, impactos, habilidades y movimiento)
	_streams[&"fire_pulse"] = _synth_multilayer_gun(0.15, 210.0, 52.0, 1450.0, 0.45, 0.92)
	_streams[&"fire_lmg"] = _synth_multilayer_gun(0.19, 138.0, 38.0, 920.0, 0.56, 1.0)
	_streams[&"fire_shotgun"] = _synth_multilayer_gun(0.28, 115.0, 28.0, 1180.0, 0.78, 1.0)
	_streams[&"fire_smg"] = _synth_multilayer_gun(0.11, 295.0, 82.0, 1850.0, 0.38, 0.85)

	_streams[&"hitmarker"] = _synth_crisp_impact(0.055, 1950.0, 1320.0, 0.65)
	_streams[&"headshot"] = _synth_headshot_ping(0.16, 1920.0, 2740.0, 0.78)
	_streams[&"kill_confirm"] = _synth_kill_confirm_chime(0.19, 1396.91, 2093.0, 0.72)
	_streams[&"damage_taken"] = _synth_multilayer_gun(0.12, 105.0, 38.0, 420.0, 0.30, 0.70)

	_streams[&"reload_start"] = _synth_tone_burst(0.08, 440.0, 220.0, 0.48)
	_streams[&"reload_done"] = _synth_double_chime(0.12, 540.0, 940.0, 0.56)
	_streams[&"dry_fire"] = _synth_dry_fire_click(0.045, 0.64)
	_streams[&"melee_swing"] = _synth_whoosh(0.14, 0.54)
	_streams[&"melee_hit"] = _synth_metallic_melee_hit(0.18, 0.88, false)
	_streams[&"melee_hit_empowered"] = _synth_metallic_melee_hit(0.24, 0.96, true)

	_streams[&"step_ground"] = _synth_multilayer_gun(0.06, 108.0, 40.0, 520.0, 0.65, 0.38)
	_streams[&"step_wall"] = _synth_tone_burst(0.055, 390.0, 220.0, 0.34)
	_streams[&"slide"] = _synth_whoosh(0.24, 0.44)
	_streams[&"wall_run"] = _synth_tone_burst(0.085, 290.0, 490.0, 0.42)

	_streams[&"core_ready"] = _synth_triad(0.34, 523.25, 659.25, 1046.5, 0.58)
	_streams[&"ability_activate"] = _synth_tone_burst(0.28, 300.0, 1020.0, 0.65)
	_streams[&"barrier_shatter"] = _synth_shatter(0.32, 0.88)
	_streams[&"shock_detonate"] = _synth_shock_burst(0.28, 0.86)
	_streams[&"radio_cue"] = _synth_double_chime(0.15, 740.0, 1110.0, 0.42)

	# 2. En el editor, guarda los .wav multicapa base en assets/audio/sfx/ si todavía no existen.
	if OS.has_feature("editor"):
		_export_missing_base_wavs()

	# 3. Reemplazo automático: cualquier archivo propio (.ogg/.mp3/.wav) en assets/audio/sfx/ sobrescribe el base.
	for sfx_key in _streams.keys():
		var custom_stream: AudioStream = _load_first_matching_audio(SFX_DIR, String(sfx_key))
		if custom_stream != null:
			_streams[sfx_key] = custom_stream


func _export_missing_base_wavs() -> void:
	var abs_dir: String = ProjectSettings.globalize_path(SFX_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	for sfx_key in EXPORTABLE_SFX:
		var base_name: String = String(sfx_key)
		# No sobrescribir si el usuario ya colocó .ogg, .mp3 o .wav propio.
		var already_exists: bool = false
		for ext in SUPPORTED_EXTS:
			if FileAccess.file_exists(SFX_DIR + base_name + ext):
				already_exists = true
				break
		if already_exists:
			continue
		var wav: AudioStreamWAV = _streams.get(sfx_key, null) as AudioStreamWAV
		if wav:
			wav.save_to_wav(abs_dir.path_join(base_name + ".wav"))


# ===========================================================================
# Sintetizadores Multicapa (Pegada + Cerrojo + Cola Metálica + Saturación Suave)
# ===========================================================================
func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var byte_data: PackedByteArray = PackedByteArray()
	byte_data.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v: int = clampi(int(round(samples[i] * 32767.0)), -32768, 32767)
		byte_data[i * 2] = v & 0xFF
		byte_data[i * 2 + 1] = (v >> 8) & 0xFF

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = byte_data
	return wav


## Disparo multicapa:
##   Capa 1: Golpe sub-grave con caída rápida de pitch (pegada en el pecho)
##   Capa 2: Transitorio supersónico / crack de pólvora-pulso en los primeros 18 ms
##   Capa 3: Clic mecánico de cerrojo metálico al 22% del disparo
##   Capa 4: Cola acústica corta con saturación suave (tanh)
func _synth_multilayer_gun(
	duration: float,
	f_start: float,
	f_end: float,
	bolt_freq: float,
	noise_mix: float,
	gain: float
) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)

	var sub_phase: float = 0.0
	var bolt_phase: float = 0.0
	var lp_noise: float = 0.0
	var hp_prev: float = 0.0

	for i in range(count):
		var sec: float = float(i) / float(SAMPLE_RATE)
		var t: float = float(i) / maxf(float(count), 1.0)

		# Capa 1: Sub-punch
		var sub_env: float = pow(1.0 - t, 2.6)
		var sub_freq: float = lerpf(f_start, f_end, pow(t, 0.45))
		sub_phase += TAU * sub_freq / float(SAMPLE_RATE)
		var sub_layer: float = sin(sub_phase) * sub_env * 0.85

		# Capa 2: Crack inicial + ruido de disparo filtrado
		var raw_n: float = randf_range(-1.0, 1.0)
		lp_noise = lerpf(lp_noise, raw_n, 0.42)
		var hp_crack: float = raw_n - hp_prev
		hp_prev = raw_n
		var crack_env: float = exp(-sec * 110.0)
		var tail_env: float = pow(1.0 - t, 2.1)
		var noise_layer: float = (hp_crack * crack_env * 0.75 + lp_noise * tail_env * noise_mix)

		# Capa 3: Clic mecánico del cerrojo
		var bolt_layer: float = 0.0
		if sec > 0.018 and sec < 0.055:
			var bt: float = (sec - 0.018) / 0.037
			bolt_phase += TAU * lerpf(bolt_freq, bolt_freq * 0.65, bt) / float(SAMPLE_RATE)
			bolt_layer = sin(bolt_phase) * sin(bt * PI) * 0.24

		var mixed: float = (sub_layer + noise_layer + bolt_layer) * gain * 1.35
		buf[i] = clampf(tanh(mixed), -1.0, 1.0)

	return _make_wav(buf)


func _synth_crisp_impact(duration: float, f1: float, f2: float, gain: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var phase: float = 0.0
	for i in range(count):
		var t: float = float(i) / maxf(float(count), 1.0)
		var env: float = minf(t * 40.0, 1.0) * pow(1.0 - t, 2.4)
		phase += TAU * lerpf(f1, f2, t) / float(SAMPLE_RATE)
		var tick: float = sin(phase) * 0.75 + randf_range(-1.0, 1.0) * exp(-t * 10.0) * 0.35
		buf[i] = clampf(tick * env * gain, -1.0, 1.0)
	return _make_wav(buf)


func _synth_headshot_ping(duration: float, f1: float, f2: float, gain: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var p1: float = 0.0
	var p2: float = 0.0
	for i in range(count):
		var t: float = float(i) / maxf(float(count), 1.0)
		var env1: float = pow(1.0 - t, 2.0)
		p1 += TAU * f1 / float(SAMPLE_RATE)
		p2 += TAU * f2 / float(SAMPLE_RATE)
		var sig: float = sin(p1) * 0.55 * env1
		if t > 0.22:
			var t2: float = (t - 0.22) / 0.78
			sig += sin(p2) * 0.65 * pow(1.0 - t2, 1.8)
		sig += randf_range(-1.0, 1.0) * exp(-t * 18.0) * 0.35
		buf[i] = clampf(tanh(sig * gain * 1.2), -1.0, 1.0)
	return _make_wav(buf)


func _synth_kill_confirm_chime(duration: float, f1: float, f2: float, gain: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var p1: float = 0.0
	var p2: float = 0.0
	for i in range(count):
		var t: float = float(i) / maxf(float(count), 1.0)
		var is_second: bool = t >= 0.36
		var freq: float = f2 if is_second else f1
		var local_t: float = ((t - 0.36) / 0.64) if is_second else (t / 0.36)
		var attack: float = minf(local_t * 28.0, 1.0)
		var env: float = attack * pow(1.0 - local_t, 2.0)
		p1 += TAU * freq / float(SAMPLE_RATE)
		p2 += TAU * (freq * 2.0) / float(SAMPLE_RATE)
		var tone: float = sin(p1) * 0.78 + sin(p2) * 0.18
		buf[i] = clampf(tone * env * gain, -1.0, 1.0)
	return _make_wav(buf)


func _synth_shatter(duration: float, gain: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var p1: float = 0.0
	var p2: float = 0.0
	var p3: float = 0.0
	for i in range(count):
		var t: float = float(i) / maxf(float(count), 1.0)
		var env: float = pow(1.0 - t, 1.8)
		p1 += TAU * lerpf(880.0, 220.0, t) / float(SAMPLE_RATE)
		p2 += TAU * lerpf(1540.0, 620.0, t) / float(SAMPLE_RATE)
		p3 += TAU * lerpf(210.0, 55.0, t) / float(SAMPLE_RATE)
		var glass: float = (sin(p1) * 0.32 + sin(p2) * 0.28 + sin(p3) * 0.45 + randf_range(-1.0, 1.0) * 0.42)
		buf[i] = clampf(tanh(glass * env * gain * 1.25), -1.0, 1.0)
	return _make_wav(buf)


func _synth_shock_burst(duration: float, gain: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var p1: float = 0.0
	var p_mod: float = 0.0
	for i in range(count):
		var t: float = float(i) / maxf(float(count), 1.0)
		var env: float = pow(1.0 - t, 1.6)
		p1 += TAU * lerpf(980.0, 160.0, pow(t, 0.7)) / float(SAMPLE_RATE)
		p_mod += TAU * 48.0 / float(SAMPLE_RATE)
		var zap: float = sin(p1) * (0.65 + 0.35 * sin(p_mod)) + randf_range(-1.0, 1.0) * 0.28
		buf[i] = clampf(tanh(zap * env * gain * 1.3), -1.0, 1.0)
	return _make_wav(buf)


func _synth_tone_burst(duration: float, f_start: float, f_end: float, gain: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var phase: float = 0.0
	for i in range(count):
		var t: float = float(i) / maxf(float(count), 1.0)
		var attack: float = minf(t * 25.0, 1.0)
		var env: float = attack * pow(1.0 - t, 1.9)
		var freq: float = lerpf(f_start, f_end, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		buf[i] = clampf(sin(phase) * env * gain, -1.0, 1.0)
	return _make_wav(buf)


func _synth_double_chime(duration: float, f1: float, f2: float, gain: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var phase: float = 0.0
	for i in range(count):
		var t: float = float(i) / maxf(float(count), 1.0)
		var freq: float = f1 if t < 0.42 else f2
		var local_t: float = (t / 0.42) if t < 0.42 else ((t - 0.42) / 0.58)
		var env: float = pow(1.0 - local_t, 1.7)
		phase += TAU * freq / float(SAMPLE_RATE)
		buf[i] = clampf(sin(phase) * env * gain, -1.0, 1.0)
	return _make_wav(buf)


func _synth_triad(duration: float, f1: float, f2: float, f3: float, gain: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var p1: float = 0.0
	var p2: float = 0.0
	var p3: float = 0.0
	for i in range(count):
		var t: float = float(i) / maxf(float(count), 1.0)
		var env: float = minf(t * 14.0, 1.0) * pow(1.0 - t, 1.4)
		p1 += TAU * f1 / float(SAMPLE_RATE)
		p2 += TAU * f2 / float(SAMPLE_RATE)
		p3 += TAU * f3 / float(SAMPLE_RATE)
		var sig: float = sin(p1) * 0.45
		if t > 0.22:
			sig += sin(p2) * 0.35
		if t > 0.44:
			sig += sin(p3) * 0.35
		buf[i] = clampf(sig * env * gain, -1.0, 1.0)
	return _make_wav(buf)


func _synth_whoosh(duration: float, gain: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var smooth: float = 0.0
	for i in range(count):
		var t: float = float(i) / maxf(float(count), 1.0)
		var env: float = sin(t * PI)
		smooth = lerpf(smooth, randf_range(-1.0, 1.0), 0.18 + 0.22 * (1.0 - t))
		buf[i] = clampf(smooth * env * gain, -1.0, 1.0)
	return _make_wav(buf)


func _synth_dry_fire_click(duration: float, gain: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var p_click: float = 0.0
	var p_body: float = 0.0
	for i in range(count):
		var t: float = float(i) / maxf(float(count), 1.0)
		var env_a: float = minf(t * 90.0, 1.0) * exp(-t * 14.0)
		var env_b: float = 0.0
		if t > 0.26:
			var t2: float = (t - 0.26) / 0.74
			env_b = minf(t2 * 70.0, 1.0) * exp(-t2 * 12.0)
		p_click += TAU * lerpf(2600.0, 1350.0, t) / float(SAMPLE_RATE)
		p_body += TAU * lerpf(540.0, 260.0, t) / float(SAMPLE_RATE)
		var noise_snap: float = randf_range(-1.0, 1.0) * exp(-t * 28.0) * 0.40
		var sig: float = (sin(p_click) * 0.60 + sin(p_body) * 0.35) * (env_a + env_b * 0.75) + noise_snap * env_a
		buf[i] = clampf(tanh(sig * gain * 1.4), -1.0, 1.0)
	return _make_wav(buf)


func _synth_metallic_melee_hit(duration: float, gain: float, empowered: bool = false) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)

	var p_thud: float = 0.0
	var p_m1: float = 0.0
	var p_m2: float = 0.0
	var p_m3: float = 0.0
	var f_m1: float = 1040.0 if empowered else 780.0
	var f_m2: float = 1690.0 if empowered else 1245.0
	var f_m3: float = 2740.0 if empowered else 1980.0

	for i in range(count):
		var t: float = float(i) / maxf(float(count), 1.0)
		var sec: float = float(i) / float(SAMPLE_RATE)
		var env_thud: float = minf(sec * 240.0, 1.0) * exp(-sec * 34.0)
		var env_metal: float = minf(sec * 360.0, 1.0) * exp(-sec * (13.5 if empowered else 18.0))
		var env_crunch: float = exp(-sec * 95.0)

		var f_thud: float = lerpf(185.0 if empowered else 155.0, 44.0, pow(t, 0.5))
		p_thud += TAU * f_thud / float(SAMPLE_RATE)
		p_m1 += TAU * f_m1 / float(SAMPLE_RATE)
		p_m2 += TAU * f_m2 / float(SAMPLE_RATE)
		p_m3 += TAU * f_m3 / float(SAMPLE_RATE)

		var thud: float = sin(p_thud) * 0.58 * env_thud
		var metal_ring: float = (sin(p_m1) * 0.45 + sin(p_m2) * 0.35 + sin(p_m3) * 0.25) * env_metal
		var crunch: float = randf_range(-1.0, 1.0) * 0.42 * env_crunch
		buf[i] = clampf(tanh((thud + metal_ring + crunch) * gain * 1.45), -1.0, 1.0)

	return _make_wav(buf)
