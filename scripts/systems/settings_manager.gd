extends Node
## Autoload: SettingsManager (no usar class_name para no colisionar con el singleton).
## Gestiona presets gráficos (BAJO / MEDIO / ALTO) y ajustes individuales en tiempo real
## optimizados para iGPU (Intel UHD / 8 GB RAM) y renderizador Mobile / Android.
## Persiste la configuración en user://settings.cfg mediante ConfigFile.

signal settings_changed()
signal touch_settings_changed()
signal perf_monitor_toggled(enabled: bool)

enum TouchLayoutPreset {
	TWO_THUMBS = 0,
	FOUR_FINGER_CLAW = 1,
}

const CONFIG_PATH: String = "user://settings.cfg"

enum QualityPreset {
	LOW = 0,    ## 65% escala 3D, sin MSAA, sin sombras, sin Glow, 60 FPS (iGPU / Android gama media-baja)
	MEDIUM = 1, ## 85% escala 3D, MSAA 2x, sombras medias, sin Glow, 60 FPS (objetivo i5-12450H + Intel UHD)
	HIGH = 2,   ## 100% escala 3D, MSAA 4x, sombras altas, Glow activo, 120 FPS
	CUSTOM = 3,
}

enum ShadowQuality {
	OFF = 0,
	MEDIUM = 1,
	HIGH = 2,
}

const PRESETS: Dictionary = {
	QualityPreset.LOW: {
		"scaling_3d_scale": 0.65,
		"msaa_3d": Viewport.MSAA_DISABLED,
		"shadow_quality": ShadowQuality.OFF,
		"glow_enabled": false,
		"vsync_enabled": true,
		"max_fps": 60,
	},
	QualityPreset.MEDIUM: {
		"scaling_3d_scale": 0.85,
		"msaa_3d": Viewport.MSAA_2X,
		"shadow_quality": ShadowQuality.MEDIUM,
		"glow_enabled": false,
		"vsync_enabled": true,
		"max_fps": 60,
	},
	QualityPreset.HIGH: {
		"scaling_3d_scale": 1.0,
		"msaa_3d": Viewport.MSAA_4X,
		"shadow_quality": ShadowQuality.HIGH,
		"glow_enabled": true,
		"vsync_enabled": true,
		"max_fps": 120,
	},
}

var current_preset: int = QualityPreset.MEDIUM
var scaling_3d_scale: float = 0.85
var msaa_3d: int = Viewport.MSAA_2X
var shadow_quality: int = ShadowQuality.MEDIUM
var glow_enabled: bool = false
var vsync_enabled: bool = true
var max_fps: int = 60
var master_volume: float = 0.75
var music_volume: float = 0.60
var announcer_volume: float = 0.85
var announcer_subtitles: bool = true
var show_perf_monitor: bool = false

# Ajustes táctiles competitivos (Android + simulación en PC)
var simulate_touch_controls: bool = false
var touch_sensitivity: float = 0.0055
var touch_ads_toggle: bool = true
var touch_auto_fire: bool = false
var touch_left_fire_enabled: bool = true
var touch_layout_preset: int = TouchLayoutPreset.TWO_THUMBS
var touch_scale: float = 1.0
var touch_opacity: float = 0.82
var touch_haptics_enabled: bool = true
var touch_joystick_deadzone: float = 0.14
var touch_custom_positions: Dictionary = {}
var _last_haptic_ms: int = 0


func _ready() -> void:
	# Asegura que el Autoload siga recibiendo cambios incluso con el juego pausado.
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	get_tree().node_added.connect(_on_node_added)
	# Aplica al siguiente frame cuando el viewport y la escena principal ya están montados.
	call_deferred("apply_all_settings")


func load_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	var err: Error = cfg.load(CONFIG_PATH)
	if err != OK:
		apply_preset(QualityPreset.MEDIUM, true)
		return

	current_preset = int(cfg.get_value("graphics", "preset", QualityPreset.MEDIUM))
	scaling_3d_scale = float(cfg.get_value("graphics", "scaling_3d_scale", 0.85))
	msaa_3d = int(cfg.get_value("graphics", "msaa_3d", Viewport.MSAA_2X))
	shadow_quality = int(cfg.get_value("graphics", "shadow_quality", ShadowQuality.MEDIUM))
	glow_enabled = bool(cfg.get_value("graphics", "glow_enabled", false))
	vsync_enabled = bool(cfg.get_value("graphics", "vsync_enabled", true))
	max_fps = int(cfg.get_value("graphics", "max_fps", 60))
	master_volume = clampf(float(cfg.get_value("audio", "master_volume", 0.75)), 0.0, 1.0)
	music_volume = clampf(float(cfg.get_value("audio", "music_volume", 0.60)), 0.0, 1.0)
	announcer_volume = clampf(float(cfg.get_value("audio", "announcer_volume", 0.85)), 0.0, 1.0)
	announcer_subtitles = bool(cfg.get_value("audio", "announcer_subtitles", true))
	show_perf_monitor = bool(cfg.get_value("debug", "show_perf_monitor", false))

	simulate_touch_controls = bool(cfg.get_value("touch", "simulate_touch_controls", false))
	touch_sensitivity = clampf(float(cfg.get_value("touch", "touch_sensitivity", 0.0055)), 0.0015, 0.015)
	touch_ads_toggle = bool(cfg.get_value("touch", "touch_ads_toggle", true))
	touch_auto_fire = bool(cfg.get_value("touch", "touch_auto_fire", false))
	touch_left_fire_enabled = bool(cfg.get_value("touch", "touch_left_fire_enabled", true))
	touch_layout_preset = clampi(int(cfg.get_value("touch", "touch_layout_preset", TouchLayoutPreset.TWO_THUMBS)), 0, 1)
	touch_scale = clampf(float(cfg.get_value("touch", "touch_scale", 1.0)), 0.70, 1.35)
	touch_opacity = clampf(float(cfg.get_value("touch", "touch_opacity", 0.82)), 0.35, 1.0)
	touch_haptics_enabled = bool(cfg.get_value("touch", "touch_haptics_enabled", true))
	touch_joystick_deadzone = clampf(float(cfg.get_value("touch", "touch_joystick_deadzone", 0.14)), 0.04, 0.30)
	var saved_pos: Variant = cfg.get_value("touch", "touch_custom_positions", {})
	touch_custom_positions = saved_pos.duplicate(true) if typeof(saved_pos) == TYPE_DICTIONARY else {}


func save_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("graphics", "preset", current_preset)
	cfg.set_value("graphics", "scaling_3d_scale", scaling_3d_scale)
	cfg.set_value("graphics", "msaa_3d", msaa_3d)
	cfg.set_value("graphics", "shadow_quality", shadow_quality)
	cfg.set_value("graphics", "glow_enabled", glow_enabled)
	cfg.set_value("graphics", "vsync_enabled", vsync_enabled)
	cfg.set_value("graphics", "max_fps", max_fps)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "announcer_volume", announcer_volume)
	cfg.set_value("audio", "announcer_subtitles", announcer_subtitles)
	cfg.set_value("debug", "show_perf_monitor", show_perf_monitor)
	cfg.set_value("touch", "simulate_touch_controls", simulate_touch_controls)
	cfg.set_value("touch", "touch_sensitivity", touch_sensitivity)
	cfg.set_value("touch", "touch_ads_toggle", touch_ads_toggle)
	cfg.set_value("touch", "touch_auto_fire", touch_auto_fire)
	cfg.set_value("touch", "touch_left_fire_enabled", touch_left_fire_enabled)
	cfg.set_value("touch", "touch_layout_preset", touch_layout_preset)
	cfg.set_value("touch", "touch_scale", touch_scale)
	cfg.set_value("touch", "touch_opacity", touch_opacity)
	cfg.set_value("touch", "touch_haptics_enabled", touch_haptics_enabled)
	cfg.set_value("touch", "touch_joystick_deadzone", touch_joystick_deadzone)
	cfg.set_value("touch", "touch_custom_positions", touch_custom_positions)

	var err: Error = cfg.save(CONFIG_PATH)
	if err != OK:
		push_warning("SettingsManager: No se pudo guardar %s (err=%d)." % [CONFIG_PATH, err])


func apply_preset(preset_id: int, should_save: bool = true) -> void:
	if not PRESETS.has(preset_id):
		return
	var p: Dictionary = PRESETS[preset_id]
	current_preset = preset_id
	scaling_3d_scale = float(p["scaling_3d_scale"])
	msaa_3d = int(p["msaa_3d"])
	shadow_quality = int(p["shadow_quality"])
	glow_enabled = bool(p["glow_enabled"])
	vsync_enabled = bool(p["vsync_enabled"])
	max_fps = int(p["max_fps"])

	apply_all_settings()
	if should_save:
		save_settings()


func set_scaling_3d_scale(value: float) -> void:
	scaling_3d_scale = clampf(value, 0.5, 1.0)
	current_preset = QualityPreset.CUSTOM
	apply_all_settings()
	save_settings()


func set_msaa_3d(mode: int) -> void:
	msaa_3d = clampi(mode, Viewport.MSAA_DISABLED, Viewport.MSAA_4X)
	current_preset = QualityPreset.CUSTOM
	apply_all_settings()
	save_settings()


func set_shadow_quality(quality: int) -> void:
	shadow_quality = clampi(quality, ShadowQuality.OFF, ShadowQuality.HIGH)
	current_preset = QualityPreset.CUSTOM
	apply_all_settings()
	save_settings()


func set_glow_enabled(enabled: bool) -> void:
	glow_enabled = enabled
	current_preset = QualityPreset.CUSTOM
	apply_all_settings()
	save_settings()


func set_vsync_enabled(enabled: bool) -> void:
	vsync_enabled = enabled
	apply_all_settings()
	save_settings()


func set_max_fps(fps_limit: int) -> void:
	max_fps = maxi(fps_limit, 0)
	apply_all_settings()
	save_settings()


func set_master_volume(linear: float) -> void:
	master_volume = clampf(linear, 0.0, 1.0)
	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").call("set_master_volume", master_volume)
	save_settings()
	settings_changed.emit()


func set_music_volume(linear: float) -> void:
	music_volume = clampf(linear, 0.0, 1.0)
	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").call("set_music_volume", music_volume)
	save_settings()
	settings_changed.emit()


func set_announcer_volume(linear: float) -> void:
	announcer_volume = clampf(linear, 0.0, 1.0)
	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").call("set_announcer_volume", announcer_volume)
	save_settings()
	settings_changed.emit()


func set_announcer_subtitles(enabled: bool) -> void:
	announcer_subtitles = enabled
	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").call("set_announcer_subtitles_enabled", announcer_subtitles)
	save_settings()
	settings_changed.emit()


func set_perf_monitor_enabled(enabled: bool) -> void:
	if show_perf_monitor == enabled:
		return
	show_perf_monitor = enabled
	save_settings()
	perf_monitor_toggled.emit(show_perf_monitor)


func toggle_perf_monitor() -> void:
	set_perf_monitor_enabled(not show_perf_monitor)


func is_touch_ui_enabled() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	return DisplayServer.is_touchscreen_available() or simulate_touch_controls


func set_simulate_touch_controls(enabled: bool) -> void:
	simulate_touch_controls = enabled
	save_settings()
	touch_settings_changed.emit()
	settings_changed.emit()


func set_touch_sensitivity(val: float) -> void:
	touch_sensitivity = clampf(val, 0.0015, 0.015)
	save_settings()
	touch_settings_changed.emit()
	settings_changed.emit()


func set_touch_ads_toggle(enabled: bool) -> void:
	touch_ads_toggle = enabled
	save_settings()
	touch_settings_changed.emit()
	settings_changed.emit()


func set_touch_auto_fire(enabled: bool) -> void:
	touch_auto_fire = enabled
	save_settings()
	touch_settings_changed.emit()
	settings_changed.emit()


func set_touch_left_fire_enabled(enabled: bool) -> void:
	touch_left_fire_enabled = enabled
	save_settings()
	touch_settings_changed.emit()
	settings_changed.emit()


func set_touch_layout_preset(preset_id: int) -> void:
	touch_layout_preset = clampi(preset_id, 0, 1)
	touch_custom_positions.clear()
	save_settings()
	touch_settings_changed.emit()
	settings_changed.emit()


func set_touch_scale(val: float) -> void:
	touch_scale = clampf(val, 0.70, 1.35)
	save_settings()
	touch_settings_changed.emit()
	settings_changed.emit()


func set_touch_opacity(val: float) -> void:
	touch_opacity = clampf(val, 0.35, 1.0)
	save_settings()
	touch_settings_changed.emit()
	settings_changed.emit()


func set_touch_haptics_enabled(enabled: bool) -> void:
	touch_haptics_enabled = enabled
	save_settings()
	touch_settings_changed.emit()
	settings_changed.emit()


func set_touch_joystick_deadzone(val: float) -> void:
	touch_joystick_deadzone = clampf(val, 0.04, 0.30)
	save_settings()
	touch_settings_changed.emit()
	settings_changed.emit()


func trigger_haptic(duration_ms: int = 16, amplitude: float = 0.35) -> void:
	if not touch_haptics_enabled or DisplayServer.get_name() == "headless":
		return
	if not OS.has_feature("mobile"):
		return
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_haptic_ms < 45:
		return
	_last_haptic_ms = now_ms
	Input.vibrate_handheld(clampi(duration_ms, 8, 80), clampf(amplitude, 0.1, 1.0))


func save_touch_custom_positions(pos_map: Dictionary) -> void:
	touch_custom_positions = pos_map.duplicate(true)
	save_settings()
	touch_settings_changed.emit()
	settings_changed.emit()


func reset_touch_custom_positions() -> void:
	touch_custom_positions.clear()
	save_settings()
	touch_settings_changed.emit()
	settings_changed.emit()


func apply_all_settings() -> void:
	var vp: Viewport = get_viewport()
	if vp:
		# Escalado bilineal seguro para el renderizador Mobile: solo escala el 3D y deja el HUD 2D nítido.
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = clampf(scaling_3d_scale, 0.5, 1.0)
		vp.msaa_3d = msaa_3d as Viewport.MSAA

		match shadow_quality:
			ShadowQuality.OFF:
				vp.positional_shadow_atlas_size = 0
				RenderingServer.directional_shadow_atlas_set_size(1024, false)
			ShadowQuality.MEDIUM:
				vp.positional_shadow_atlas_size = 1024
				RenderingServer.directional_shadow_atlas_set_size(2048, true)
			ShadowQuality.HIGH:
				vp.positional_shadow_atlas_size = 2048
				RenderingServer.directional_shadow_atlas_set_size(4096, true)

	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED
	)
	Engine.max_fps = max_fps
	if has_node("/root/AudioManager"):
		var am: Node = get_node("/root/AudioManager")
		am.call("set_master_volume", master_volume)
		am.call("set_music_volume", music_volume)
		am.call("set_announcer_volume", announcer_volume)
		am.call("set_announcer_subtitles_enabled", announcer_subtitles)

	if get_tree() and get_tree().current_scene:
		_apply_to_subtree(get_tree().current_scene)

	settings_changed.emit()


func _on_node_added(node: Node) -> void:
	if node is DirectionalLight3D:
		_apply_shadow_to_light(node as DirectionalLight3D)
	elif node is WorldEnvironment:
		_apply_glow_to_world_env(node as WorldEnvironment)


func _apply_to_subtree(root: Node) -> void:
	if root is DirectionalLight3D:
		_apply_shadow_to_light(root as DirectionalLight3D)
	elif root is WorldEnvironment:
		_apply_glow_to_world_env(root as WorldEnvironment)

	for child in root.get_children():
		_apply_to_subtree(child)


func _apply_shadow_to_light(light: DirectionalLight3D) -> void:
	match shadow_quality:
		ShadowQuality.OFF:
			light.shadow_enabled = false
		ShadowQuality.MEDIUM:
			light.shadow_enabled = true
			light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			light.directional_shadow_max_distance = 45.0
		ShadowQuality.HIGH:
			light.shadow_enabled = true
			light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			light.directional_shadow_max_distance = 80.0


func _apply_glow_to_world_env(world_env: WorldEnvironment) -> void:
	if world_env.environment == null:
		return
	world_env.environment.glow_enabled = glow_enabled
	if glow_enabled:
		world_env.environment.glow_intensity = 0.45
		world_env.environment.glow_bloom = 0.12
