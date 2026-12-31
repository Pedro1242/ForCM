class_name PauseSettingsMenu
extends CanvasLayer
## Menú de Pausa, Gráficos, Audio y Controles Táctiles en tiempo real (accesible con Esc).

signal edit_touch_layout_requested()

@onready var overlay: Control = $Overlay
@onready var preset_status_label: Label = $Overlay/Center/Panel/Margin/VBox/PresetStatusLabel
@onready var btn_low: Button = $Overlay/Center/Panel/Margin/VBox/PresetButtons/BtnLow
@onready var btn_med: Button = $Overlay/Center/Panel/Margin/VBox/PresetButtons/BtnMedium
@onready var btn_high: Button = $Overlay/Center/Panel/Margin/VBox/PresetButtons/BtnHigh

@onready var scale_option: OptionButton = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/ScaleOption
@onready var msaa_option: OptionButton = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/MsaaOption
@onready var shadow_option: OptionButton = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/ShadowOption
@onready var glow_toggle: CheckButton = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/GlowToggle
@onready var vsync_toggle: CheckButton = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/VsyncToggle
@onready var fps_option: OptionButton = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/FpsOption
@onready var perf_toggle: CheckButton = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/PerfToggle
@onready var volume_slider: HSlider = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/VolumeSlider
@onready var music_vol_slider: HSlider = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/MusicVolSlider
@onready var announcer_vol_slider: HSlider = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/AnnouncerVolSlider
@onready var subtitles_toggle: CheckButton = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/SubtitlesToggle

# Controles Táctiles (Bloque 6B)
@onready var touch_sim_toggle: CheckButton = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/TouchSimToggle
@onready var touch_preset_option: OptionButton = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/TouchPresetOption
@onready var touch_sens_slider: HSlider = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/TouchSensSlider
@onready var touch_ads_option: OptionButton = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/TouchAdsOption
@onready var touch_left_fire_toggle: CheckButton = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/TouchLeftFireToggle
@onready var touch_auto_fire_toggle: CheckButton = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/TouchAutoFireToggle
@onready var touch_scale_slider: HSlider = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/TouchScaleSlider
@onready var touch_opacity_slider: HSlider = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/TouchOpacitySlider
@onready var touch_haptics_toggle: CheckButton = get_node_or_null("Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/TouchHapticsToggle") as CheckButton
@onready var touch_deadzone_slider: HSlider = get_node_or_null("Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/TouchDeadzoneSlider") as HSlider
@onready var btn_edit_touch_layout: Button = $Overlay/Center/Panel/Margin/VBox/SettingsScroll/Grid/BtnEditTouchLayout

@onready var btn_resume: Button = $Overlay/Center/Panel/Margin/VBox/Actions/BtnResume
@onready var btn_lobby: Button = get_node_or_null("Overlay/Center/Panel/Margin/VBox/Actions/BtnLobby") as Button
@onready var btn_quit: Button = $Overlay/Center/Panel/Margin/VBox/Actions/BtnQuit

const SCALE_VALUES: Array = [0.65, 0.85, 1.0]
const FPS_VALUES: Array = [30, 60, 120, 0]

var _is_open: bool = false
var _syncing_ui: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	get_tree().set_quit_on_go_back(false)
	if overlay:
		overlay.visible = false

	_populate_options()
	_connect_signals()
	SettingsManager.settings_changed.connect(_sync_from_settings)
	SettingsManager.perf_monitor_toggled.connect(_on_perf_monitor_external_toggle)
	_sync_from_settings()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		toggle_menu()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		toggle_menu()
		get_viewport().set_input_as_handled()


func toggle_menu() -> void:
	set_open(not _is_open)


func set_open(open: bool) -> void:
	_is_open = open
	if overlay:
		overlay.visible = _is_open
	get_tree().paused = _is_open
	AudioManager.set_music_paused(_is_open)
	if _is_open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_sync_from_settings()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if SettingsManager.is_touch_ui_enabled() else Input.MOUSE_MODE_CAPTURED


func _populate_options() -> void:
	scale_option.clear()
	scale_option.add_item("65% (Rendimiento)", 0)
	scale_option.add_item("85% (Equilibrado)", 1)
	scale_option.add_item("100% (Nativo)", 2)

	msaa_option.clear()
	msaa_option.add_item("Desactivado", Viewport.MSAA_DISABLED)
	msaa_option.add_item("2x MSAA", Viewport.MSAA_2X)
	msaa_option.add_item("4x MSAA", Viewport.MSAA_4X)

	shadow_option.clear()
	shadow_option.add_item("Desactivadas (Bajo)", SettingsManager.ShadowQuality.OFF)
	shadow_option.add_item("Medias (2 Splits)", SettingsManager.ShadowQuality.MEDIUM)
	shadow_option.add_item("Altas (4 Splits)", SettingsManager.ShadowQuality.HIGH)

	fps_option.clear()
	fps_option.add_item("30 FPS", 0)
	fps_option.add_item("60 FPS", 1)
	fps_option.add_item("120 FPS", 2)
	fps_option.add_item("Sin límite", 3)

	touch_preset_option.clear()
	touch_preset_option.add_item("2 Pulgares (Clásico)", SettingsManager.TouchLayoutPreset.TWO_THUMBS)
	touch_preset_option.add_item("4 Dedos Claw", SettingsManager.TouchLayoutPreset.FOUR_FINGER_CLAW)

	touch_ads_option.clear()
	touch_ads_option.add_item("Alternar (1 toque)", 0)
	touch_ads_option.add_item("Mantener pulsado", 1)


func _connect_signals() -> void:
	btn_low.pressed.connect(func() -> void: SettingsManager.apply_preset(SettingsManager.QualityPreset.LOW))
	btn_med.pressed.connect(func() -> void: SettingsManager.apply_preset(SettingsManager.QualityPreset.MEDIUM))
	btn_high.pressed.connect(func() -> void: SettingsManager.apply_preset(SettingsManager.QualityPreset.HIGH))

	scale_option.item_selected.connect(_on_scale_selected)
	msaa_option.item_selected.connect(_on_msaa_selected)
	shadow_option.item_selected.connect(_on_shadow_selected)
	glow_toggle.toggled.connect(_on_glow_toggled)
	vsync_toggle.toggled.connect(_on_vsync_toggled)
	fps_option.item_selected.connect(_on_fps_selected)
	perf_toggle.toggled.connect(_on_perf_toggled)
	volume_slider.value_changed.connect(_on_volume_changed)
	music_vol_slider.value_changed.connect(_on_music_vol_changed)
	announcer_vol_slider.value_changed.connect(_on_announcer_vol_changed)
	subtitles_toggle.toggled.connect(_on_subtitles_toggled)

	touch_sim_toggle.toggled.connect(_on_touch_sim_toggled)
	touch_preset_option.item_selected.connect(_on_touch_preset_selected)
	touch_sens_slider.value_changed.connect(_on_touch_sens_changed)
	touch_ads_option.item_selected.connect(_on_touch_ads_selected)
	touch_left_fire_toggle.toggled.connect(_on_touch_left_fire_toggled)
	touch_auto_fire_toggle.toggled.connect(_on_touch_auto_fire_toggled)
	touch_scale_slider.value_changed.connect(_on_touch_scale_changed)
	touch_opacity_slider.value_changed.connect(_on_touch_opacity_changed)
	if touch_haptics_toggle:
		touch_haptics_toggle.toggled.connect(_on_touch_haptics_toggled)
	if touch_deadzone_slider:
		touch_deadzone_slider.value_changed.connect(_on_touch_deadzone_changed)
	btn_edit_touch_layout.pressed.connect(_on_edit_touch_layout_pressed)

	btn_resume.pressed.connect(func() -> void: set_open(false))
	if btn_lobby:
		btn_lobby.pressed.connect(_on_return_to_lobby)
	btn_quit.pressed.connect(func() -> void: get_tree().quit())


func _on_edit_touch_layout_pressed() -> void:
	_is_open = false
	if overlay:
		overlay.visible = false
	AudioManager.set_music_paused(false)
	edit_touch_layout_requested.emit()


func _on_return_to_lobby() -> void:
	set_open(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if NetworkManager.is_networked():
		NetworkManager.disconnect_network()
	get_tree().change_scene_to_file("res://scenes/main/main_menu.tscn")


func _sync_from_settings() -> void:
	_syncing_ui = true

	var preset_names: Dictionary = {
		SettingsManager.QualityPreset.LOW: "BAJO (iGPU / Android)",
		SettingsManager.QualityPreset.MEDIUM: "MEDIO (60 FPS Intel UHD)",
		SettingsManager.QualityPreset.HIGH: "ALTO",
		SettingsManager.QualityPreset.CUSTOM: "PERSONALIZADO",
	}
	preset_status_label.text = "Perfil activo: %s" % preset_names.get(SettingsManager.current_preset, "PERSONALIZADO")

	var best_scale_idx: int = 1
	var best_diff: float = 999.0
	for i in range(SCALE_VALUES.size()):
		var diff: float = absf(float(SCALE_VALUES[i]) - SettingsManager.scaling_3d_scale)
		if diff < best_diff:
			best_diff = diff
			best_scale_idx = i
	scale_option.select(best_scale_idx)

	msaa_option.select(clampi(SettingsManager.msaa_3d, 0, 2))
	shadow_option.select(clampi(SettingsManager.shadow_quality, 0, 2))
	glow_toggle.button_pressed = SettingsManager.glow_enabled
	vsync_toggle.button_pressed = SettingsManager.vsync_enabled

	var fps_idx: int = FPS_VALUES.find(SettingsManager.max_fps)
	fps_option.select(fps_idx if fps_idx >= 0 else 1)

	perf_toggle.button_pressed = SettingsManager.show_perf_monitor
	volume_slider.value = SettingsManager.master_volume
	music_vol_slider.value = SettingsManager.music_volume
	announcer_vol_slider.value = SettingsManager.announcer_volume
	subtitles_toggle.button_pressed = SettingsManager.announcer_subtitles

	touch_sim_toggle.button_pressed = SettingsManager.simulate_touch_controls
	touch_preset_option.select(clampi(SettingsManager.touch_layout_preset, 0, 1))
	touch_sens_slider.value = SettingsManager.touch_sensitivity
	touch_ads_option.select(0 if SettingsManager.touch_ads_toggle else 1)
	touch_left_fire_toggle.button_pressed = SettingsManager.touch_left_fire_enabled
	touch_auto_fire_toggle.button_pressed = SettingsManager.touch_auto_fire
	touch_auto_fire_toggle.text = "Activo" if SettingsManager.touch_auto_fire else "Desactivado"
	touch_scale_slider.value = SettingsManager.touch_scale
	touch_opacity_slider.value = SettingsManager.touch_opacity
	if touch_haptics_toggle:
		touch_haptics_toggle.button_pressed = SettingsManager.touch_haptics_enabled
		touch_haptics_toggle.text = "Activa" if SettingsManager.touch_haptics_enabled else "Desactivada"
	if touch_deadzone_slider:
		touch_deadzone_slider.value = SettingsManager.touch_joystick_deadzone
	_syncing_ui = false


func _on_scale_selected(index: int) -> void:
	if _syncing_ui or index < 0 or index >= SCALE_VALUES.size():
		return
	SettingsManager.set_scaling_3d_scale(float(SCALE_VALUES[index]))


func _on_msaa_selected(index: int) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_msaa_3d(msaa_option.get_item_id(index))


func _on_shadow_selected(index: int) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_shadow_quality(shadow_option.get_item_id(index))


func _on_glow_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_glow_enabled(pressed)


func _on_vsync_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_vsync_enabled(pressed)


func _on_fps_selected(index: int) -> void:
	if _syncing_ui or index < 0 or index >= FPS_VALUES.size():
		return
	SettingsManager.set_max_fps(int(FPS_VALUES[index]))


func _on_perf_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_perf_monitor_enabled(pressed)


func _on_volume_changed(val: float) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_master_volume(val)


func _on_music_vol_changed(val: float) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_music_volume(val)


func _on_announcer_vol_changed(val: float) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_announcer_volume(val)


func _on_subtitles_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_announcer_subtitles(pressed)


func _on_touch_sim_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_simulate_touch_controls(pressed)


func _on_touch_preset_selected(index: int) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_touch_layout_preset(touch_preset_option.get_item_id(index))


func _on_touch_sens_changed(val: float) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_touch_sensitivity(val)


func _on_touch_ads_selected(index: int) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_touch_ads_toggle(index == 0)


func _on_touch_left_fire_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_touch_left_fire_enabled(pressed)


func _on_touch_auto_fire_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_touch_auto_fire(pressed)


func _on_touch_scale_changed(val: float) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_touch_scale(val)


func _on_touch_opacity_changed(val: float) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_touch_opacity(val)


func _on_touch_haptics_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_touch_haptics_enabled(pressed)
	if pressed:
		SettingsManager.trigger_haptic(20, 0.4)


func _on_touch_deadzone_changed(val: float) -> void:
	if _syncing_ui:
		return
	SettingsManager.set_touch_joystick_deadzone(val)


func _on_perf_monitor_external_toggle(enabled: bool) -> void:
	_syncing_ui = true
	if perf_toggle:
		perf_toggle.button_pressed = enabled
	_syncing_ui = false
