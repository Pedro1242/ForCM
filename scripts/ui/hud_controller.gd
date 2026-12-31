class_name HUDController
extends CanvasLayer
## HUD Táctico Sci-Fi Competitivo (Bloque 6A):
## - Tema global Tactical Sci-Fi + iconos SVG ligeros (0 texturas pesadas, 0 new() en combate).
## - Esquina superior izquierda despejada (ayuda de controles oculta por defecto, solo con F1 en PC).
## - Marcador superior con barras enfrentadas Aetheris vs Oxide + estado de Zona/Oleada + bajas.
## - Vida segmentada + insignia de operador + iconos SVG dinámicos de estados activos.
## - Energía de Núcleo con pulso dorado al 100 %, recarga junto a la retícula y Safe Area móvil 20:9.

const ROLE_ICONS: Dictionary = {
	OperatorData.Role.ATTACKER: preload("res://assets/ui/icons/role_attacker.svg"),
	OperatorData.Role.DEFENDER: preload("res://assets/ui/icons/role_defender.svg"),
	OperatorData.Role.ASSASSIN: preload("res://assets/ui/icons/role_assassin.svg"),
	OperatorData.Role.SPECIALIST: preload("res://assets/ui/icons/role_specialist.svg"),
}

@onready var safe_root: Control = $Root/SafeRoot
@onready var damage_flash: ColorRect = get_node_or_null("Root/DamageFlash") as ColorRect
@onready var crosshair_center: Control = get_node_or_null("Root/CrosshairCenter") as Control
@onready var crosshair_dot: ColorRect = $Root/CrosshairCenter/Dot
@onready var tick_top: ColorRect = get_node_or_null("Root/CrosshairCenter/TickTop") as ColorRect
@onready var tick_bottom: ColorRect = get_node_or_null("Root/CrosshairCenter/TickBottom") as ColorRect
@onready var tick_left: ColorRect = get_node_or_null("Root/CrosshairCenter/TickLeft") as ColorRect
@onready var tick_right: ColorRect = get_node_or_null("Root/CrosshairCenter/TickRight") as ColorRect
@onready var crosshair_reload_bar: ProgressBar = get_node_or_null("Root/CrosshairCenter/CrosshairReloadBar") as ProgressBar
@onready var damage_arc_pivot: Control = get_node_or_null("Root/CrosshairCenter/DamageArcPivot") as Control
@onready var reticle_feedback: ReticleFeedback = get_node_or_null("Root/CrosshairCenter/ReticleFeedback") as ReticleFeedback
@onready var hitmarker_label: Label = $Root/CrosshairCenter/Hitmarker
@onready var kill_badge_label: Label = get_node_or_null("Root/CrosshairCenter/KillBadge") as Label
@onready var reload_hint_label: Label = get_node_or_null("Root/CrosshairCenter/ReloadHintLabel") as Label
@onready var wall_run_panel: PanelContainer = get_node_or_null("Root/CrosshairCenter/WallRunPanel") as PanelContainer
@onready var wall_run_label: Label = get_node_or_null("Root/CrosshairCenter/WallRunPanel/Margin/VBox/WallRunLabel") as Label
@onready var wall_run_bar: ProgressBar = get_node_or_null("Root/CrosshairCenter/WallRunPanel/Margin/VBox/WallRunBar") as ProgressBar

@onready var controls_panel: PanelContainer = get_node_or_null("Root/SafeRoot/ControlsPanel") as PanelContainer
@onready var controls_label: Label = get_node_or_null("Root/SafeRoot/ControlsPanel/Margin/ControlsLabel") as Label

@onready var bottom_left_card: Control = get_node_or_null("Root/SafeRoot/BottomLeftCard") as Control
@onready var operator_role_icon: TextureRect = get_node_or_null("Root/SafeRoot/BottomLeftCard/Margin/BottomLeft/OpBadgeRow/OperatorRoleIcon") as TextureRect
@onready var operator_label: Label = $Root/SafeRoot/BottomLeftCard/Margin/BottomLeft/OpBadgeRow/OperatorLabel
@onready var icon_camo: TextureRect = get_node_or_null("Root/SafeRoot/BottomLeftCard/Margin/BottomLeft/OpBadgeRow/StatusIconsRow/IconCamo") as TextureRect
@onready var icon_slow: TextureRect = get_node_or_null("Root/SafeRoot/BottomLeftCard/Margin/BottomLeft/OpBadgeRow/StatusIconsRow/IconSlow") as TextureRect
@onready var icon_silence: TextureRect = get_node_or_null("Root/SafeRoot/BottomLeftCard/Margin/BottomLeft/OpBadgeRow/StatusIconsRow/IconSilence") as TextureRect
@onready var icon_reveal: TextureRect = get_node_or_null("Root/SafeRoot/BottomLeftCard/Margin/BottomLeft/OpBadgeRow/StatusIconsRow/IconReveal") as TextureRect
@onready var heart_icon: TextureRect = get_node_or_null("Root/SafeRoot/BottomLeftCard/Margin/BottomLeft/HeaderRow/HeartIcon") as TextureRect
@onready var state_label: Label = $Root/SafeRoot/BottomLeftCard/Margin/BottomLeft/HeaderRow/StateLabel
@onready var vitals_label: Label = $Root/SafeRoot/BottomLeftCard/Margin/BottomLeft/HeaderRow/VitalsLabel
@onready var health_bar: SegmentedBar = $Root/SafeRoot/BottomLeftCard/Margin/BottomLeft/HealthBar

@onready var bottom_center_card: Control = get_node_or_null("Root/SafeRoot/BottomCenterCard") as Control
@onready var status_label: Label = $Root/SafeRoot/BottomCenterCard/Margin/BottomCenter/StatusLabel
@onready var core_icon: TextureRect = get_node_or_null("Root/SafeRoot/BottomCenterCard/Margin/BottomCenter/CoreRow/CoreIcon") as TextureRect
@onready var core_keycap_panel: PanelContainer = $Root/SafeRoot/BottomCenterCard/Margin/BottomCenter/CoreRow/KeycapPanel
@onready var core_label: Label = $Root/SafeRoot/BottomCenterCard/Margin/BottomCenter/CoreRow/CoreLabel
@onready var core_bar: SegmentedBar = $Root/SafeRoot/BottomCenterCard/Margin/BottomCenter/CoreBar

@onready var bottom_right_card: Control = get_node_or_null("Root/SafeRoot/BottomRightCard") as Control
@onready var weapon_name_label: Label = $Root/SafeRoot/BottomRightCard/Margin/BottomRight/WeaponNameLabel
@onready var ammo_icon: TextureRect = get_node_or_null("Root/SafeRoot/BottomRightCard/Margin/BottomRight/AmmoRow/AmmoIcon") as TextureRect
@onready var ammo_label: Label = $Root/SafeRoot/BottomRightCard/Margin/BottomRight/AmmoRow/AmmoLabel
@onready var reload_bar: ProgressBar = $Root/SafeRoot/BottomRightCard/Margin/BottomRight/ReloadBar

@onready var top_center_box: Control = get_node_or_null("Root/SafeRoot/TopCenter") as Control
@onready var match_status_panel: PanelContainer = $Root/SafeRoot/TopCenter/MatchStatusPanel
@onready var bars_row: HBoxContainer = get_node_or_null("Root/SafeRoot/TopCenter/MatchStatusPanel/Margin/VBox/BarsRow") as HBoxContainer
@onready var aetheris_score_label: Label = get_node_or_null("Root/SafeRoot/TopCenter/MatchStatusPanel/Margin/VBox/BarsRow/AetherisScoreLabel") as Label
@onready var aetheris_bar: ProgressBar = get_node_or_null("Root/SafeRoot/TopCenter/MatchStatusPanel/Margin/VBox/BarsRow/AetherisBar") as ProgressBar
@onready var center_pill_label: Label = get_node_or_null("Root/SafeRoot/TopCenter/MatchStatusPanel/Margin/VBox/BarsRow/CenterPillLabel") as Label
@onready var oxide_bar: ProgressBar = get_node_or_null("Root/SafeRoot/TopCenter/MatchStatusPanel/Margin/VBox/BarsRow/OxideBar") as ProgressBar
@onready var oxide_score_label: Label = get_node_or_null("Root/SafeRoot/TopCenter/MatchStatusPanel/Margin/VBox/BarsRow/OxideScoreLabel") as Label
@onready var kills_count_label: Label = get_node_or_null("Root/SafeRoot/TopCenter/MatchStatusPanel/Margin/VBox/BarsRow/KillsRow/KillsCountLabel") as Label
@onready var match_status_label: Label = $Root/SafeRoot/TopCenter/MatchStatusPanel/Margin/VBox/MatchStatusLabel
@onready var tactical_compass: TacticalCompass = get_node_or_null("Root/SafeRoot/TopCenter/TacticalCompass") as TacticalCompass
@onready var banner_label: Label = $Root/SafeRoot/TopCenter/BannerLabel
@onready var streak_panel: PanelContainer = get_node_or_null("Root/SafeRoot/StreakPanel") as PanelContainer
@onready var streak_label: Label = get_node_or_null("Root/SafeRoot/StreakPanel/Margin/StreakLabel") as Label

@onready var perf_panel: PanelContainer = $Root/SafeRoot/PerfPanel
@onready var perf_fps_label: Label = $Root/SafeRoot/PerfPanel/Margin/VBox/FpsLabel
@onready var perf_metrics_label: Label = $Root/SafeRoot/PerfPanel/Margin/VBox/MetricsLabel

@onready var kill_feed_box: VBoxContainer = get_node_or_null("Root/SafeRoot/KillFeedBox") as VBoxContainer
@onready var announcer_panel: PanelContainer = get_node_or_null("Root/SafeRoot/AnnouncerSubtitlePanel") as PanelContainer
@onready var announcer_label: Label = get_node_or_null("Root/SafeRoot/AnnouncerSubtitlePanel/Margin/SubtitleLabel") as Label

# Overlay de Caída / Respawn competitivo (5 s)
@onready var respawn_overlay: Control = get_node_or_null("Root/RespawnOverlay") as Control
@onready var respawn_killer_label: Label = get_node_or_null("Root/RespawnOverlay/Center/RespawnPanel/Margin/VBox/KillerLabel") as Label
@onready var respawn_countdown_label: Label = get_node_or_null("Root/RespawnOverlay/Center/RespawnPanel/Margin/VBox/RespawnCountdownLabel") as Label
@onready var respawn_progress_bar: ProgressBar = get_node_or_null("Root/RespawnOverlay/Center/RespawnPanel/Margin/VBox/RespawnProgressBar") as ProgressBar

# Overlay Pre-Partida Cinematográfico (recorrido 20 s — solo contador limpio)
@onready var intro_overlay: Control = get_node_or_null("Root/IntroOverlay") as Control
@onready var intro_map_label: Label = get_node_or_null("Root/IntroOverlay/TopHeader/IntroMapLabel") as Label
@onready var intro_mode_label: Label = get_node_or_null("Root/IntroOverlay/TopHeader/IntroModeLabel") as Label
@onready var intro_countdown_label: Label = get_node_or_null("Root/IntroOverlay/CountdownPanel/Margin/IntroCountdownLabel") as Label

const PERF_UPDATE_INTERVAL: float = 0.25
const BYTES_TO_MB: float = 1.0 / 1048576.0
const CROSSHAIR_BASE_COLOR: Color = Color(0.88, 0.97, 1.0, 0.85)
const CROSSHAIR_DOT_BASE_COLOR: Color = Color(0.88, 0.97, 1.0, 0.95)
const HIT_GOLD_COLOR: Color = Color(1.0, 0.84, 0.20, 1.0)
const KILL_RED_COLOR: Color = Color(1.0, 0.28, 0.22, 1.0)
const STEALTH_MELEE_COLOR: Color = Color(0.40, 0.94, 1.0, 1.0)
const AMMO_ICON_BASE_COLOR: Color = Color(0.32, 0.90, 1.0, 1.0)
const AMMO_LOW_AMBER_COLOR: Color = Color(1.0, 0.72, 0.18, 1.0)
const AMMO_EMPTY_CRIT_COLOR: Color = Color(1.0, 0.34, 0.22, 1.0)
const LOW_AMMO_RATIO_THRESHOLD: float = 0.25
const WALL_RUN_CYAN_COLOR: Color = Color(0.22, 0.90, 1.0, 1.0)
const WALL_RUN_AMBER_COLOR: Color = Color(1.0, 0.72, 0.18, 1.0)
const WALL_RUN_WARN_THRESHOLD: float = 0.55

const STATE_NAMES: Dictionary = {
	PlayerController.MoveState.IDLE: "QUIETO",
	PlayerController.MoveState.WALK: "CAMINANDO",
	PlayerController.MoveState.SPRINT: "SPRINT",
	PlayerController.MoveState.AIR: "AIRE",
	PlayerController.MoveState.SLIDE: "SLIDE",
	PlayerController.MoveState.WALL_RUN: "WALL-RUN",
}

const ROLE_NAMES: Dictionary = {
	OperatorData.Role.ATTACKER: "ATACANTE",
	OperatorData.Role.DEFENDER: "DEFENSOR",
	OperatorData.Role.ASSASSIN: "ASESINO",
	OperatorData.Role.SPECIALIST: "ESPECIALISTA",
}

var _hitmarker_timer: float = 0.0
var _hitmarker_accum_window: float = 0.0
var _hitmarker_damage: float = 0.0
var _hitmarker_is_headshot: bool = false
var _hitmarker_scale: float = 1.0
var _kill_badge_timer: float = 0.0
var _kill_badge_scale: float = 1.0
var _hit_gap_boost: float = 0.0
var _reticle_flash_timer: float = 0.0
var _reticle_flash_duration: float = 0.16
var _reticle_flash_color: Color = Color.WHITE
var _damage_flash_alpha: float = 0.0
var _damage_arc_timer: float = 0.0
var _last_attacker_pos: Vector3 = Vector3.ZERO
var _crosshair_gap: float = 10.0
var _target_crosshair_gap: float = 10.0
var _low_hp_ratio: float = 1.0
var _low_hp_pulse_phase: float = 0.0
var _core_ready_flag: bool = false
var _core_pulse_phase: float = 0.0
var _reload_elapsed: float = 0.0
var _reload_duration: float = 0.0
var _is_low_ammo: bool = false
var _is_reloading_hud: bool = false
var _low_ammo_pulse_phase: float = 0.0
var _announcer_timer: float = 0.0
var _announcer_is_priority: bool = false
var _banner_timer: float = 0.0
var _perf_timer: float = 0.0
var _status_poll_timer: float = 0.0
var _ability_name_cached: String = "NÚCLEO"
var _operator_accent: Color = Color(0.22, 0.86, 1.0)
var _kill_feed_slots: Array[Label] = []
var _kill_feed_timers: PackedFloat32Array = PackedFloat32Array()
var _bound_player: PlayerController = null
var _intro_mode_active: bool = false
var _player_dead_overlay: bool = false
var _is_sandbox_mode: bool = false
var _kill_streak: int = 0
var _streak_tween: Tween = null
var _wall_run_fill_style: StyleBoxFlat = null
var _wall_run_panel_style: StyleBoxFlat = null
var _wall_run_last_side: int = 0
var _wall_run_last_warn: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if hitmarker_label:
		hitmarker_label.visible = false
		hitmarker_label.pivot_offset = Vector2(0.0, 14.0)
	if kill_badge_label:
		kill_badge_label.visible = false
		kill_badge_label.pivot_offset = Vector2(120.0, 11.0)
	if reload_hint_label:
		reload_hint_label.visible = false
	if banner_label:
		banner_label.visible = false
	if streak_panel:
		streak_panel.visible = false
	if status_label:
		status_label.text = ""
	if match_status_panel:
		match_status_panel.visible = false
	if announcer_panel:
		announcer_panel.visible = false
	if reload_bar:
		reload_bar.visible = false
	if crosshair_reload_bar:
		crosshair_reload_bar.visible = false
	if wall_run_panel:
		wall_run_panel.visible = false
		var wr_panel_sb: StyleBox = wall_run_panel.get_theme_stylebox("panel")
		if wr_panel_sb is StyleBoxFlat:
			_wall_run_panel_style = (wr_panel_sb as StyleBoxFlat).duplicate() as StyleBoxFlat
			wall_run_panel.add_theme_stylebox_override("panel", _wall_run_panel_style)
	if wall_run_bar:
		var wr_fill_sb: StyleBox = wall_run_bar.get_theme_stylebox("fill")
		if wr_fill_sb is StyleBoxFlat:
			_wall_run_fill_style = (wr_fill_sb as StyleBoxFlat).duplicate() as StyleBoxFlat
			wall_run_bar.add_theme_stylebox_override("fill", _wall_run_fill_style)
	if controls_panel:
		controls_panel.visible = false
	if respawn_overlay:
		respawn_overlay.visible = false
	if intro_overlay:
		intro_overlay.visible = false
	_init_kill_feed_pool()
	_apply_safe_area()

	if get_viewport():
		get_viewport().size_changed.connect(_apply_safe_area)

	SettingsManager.perf_monitor_toggled.connect(_on_perf_monitor_toggled)
	SettingsManager.touch_settings_changed.connect(_on_touch_settings_changed)
	AudioManager.announcer_subtitle_triggered.connect(_on_announcer_subtitle)
	_on_perf_monitor_toggled(SettingsManager.show_perf_monitor)
	_refresh_touch_adaptive_hud()


func _apply_safe_area() -> void:
	if safe_root == null:
		return
	# En escritorio (Windows/Linux/macOS) el safe_area del monitor no corresponde a ventanas
	# redimensionables o embebidas en el editor; solo se aplica en dispositivos móviles (Android/iOS).
	if not OS.has_feature("mobile"):
		safe_root.offset_left = 0.0
		safe_root.offset_top = 0.0
		safe_root.offset_right = 0.0
		safe_root.offset_bottom = 0.0
		return

	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var screen_sz: Vector2i = DisplayServer.screen_get_size()
	if screen_sz.x <= 0 or screen_sz.y <= 0 or safe.size.x <= 0 or safe.size.y <= 0:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var sx: float = vp.x / float(screen_sz.x)
	var sy: float = vp.y / float(screen_sz.y)
	var inset_l: float = clampf(float(maxi(safe.position.x, 0)) * sx, 0.0, 96.0)
	var inset_t: float = clampf(float(maxi(safe.position.y, 0)) * sy, 0.0, 64.0)
	var inset_r: float = clampf(float(maxi(screen_sz.x - safe.end.x, 0)) * sx, 0.0, 96.0)
	var inset_b: float = clampf(float(maxi(screen_sz.y - safe.end.y, 0)) * sy, 0.0, 64.0)
	safe_root.offset_left = inset_l
	safe_root.offset_top = inset_t
	safe_root.offset_right = -inset_r
	safe_root.offset_bottom = -inset_b


func _init_kill_feed_pool() -> void:
	_kill_feed_slots.clear()
	if kill_feed_box == null:
		return
	for child in kill_feed_box.get_children():
		if child is Label:
			var lbl: Label = child as Label
			lbl.visible = false
			_kill_feed_slots.append(lbl)
	_kill_feed_timers.resize(_kill_feed_slots.size())
	for i in range(_kill_feed_timers.size()):
		_kill_feed_timers[i] = 0.0


func set_sandbox_hint_visible(vis: bool) -> void:
	_is_sandbox_mode = vis
	if controls_label:
		if vis:
			controls_label.text = "SANDBOX PC (F1 ocultar)\n1-4 Cambiar Agente • F4 +100% Núcleo • F6 Pausar IA\nWASD Mover • Shift Sprint • C Slide • Espacio Wall-Run\nClic Izq/Der Disparo/ADS • R Recarga • V Melee • Q Núcleo"
		else:
			controls_label.text = "CONTROLES PC (F1 ocultar)\nWASD Mover • Shift Sprint • C/Ctrl Slide • Espacio Salto/Wall-Run\nClic Izq Disparo • Clic Der ADS • R Recarga • V Melee • Q Núcleo\nF3 Monitor FPS • Esc Pausa y Gráficos"
	if controls_panel and DisplayServer.is_touchscreen_available():
		controls_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	var is_f3: bool = event.is_action_pressed("toggle_perf_monitor")
	if not is_f3 and event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo:
			if key_event.keycode == KEY_F3:
				is_f3 = true
			elif key_event.keycode == KEY_F1 and not DisplayServer.is_touchscreen_available():
				if controls_panel and not _intro_mode_active:
					controls_panel.visible = not controls_panel.visible
					get_viewport().set_input_as_handled()
					return
	if is_f3:
		SettingsManager.toggle_perf_monitor()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not get_tree().paused:
		if _hitmarker_accum_window > 0.0:
			_hitmarker_accum_window = maxf(_hitmarker_accum_window - delta, 0.0)

		if _hitmarker_timer > 0.0:
			_hitmarker_timer -= delta
			_hitmarker_scale = lerpf(_hitmarker_scale, 1.0, clampf(16.0 * delta, 0.0, 1.0))
			if hitmarker_label:
				hitmarker_label.scale = Vector2(_hitmarker_scale, _hitmarker_scale)
				if _hitmarker_timer <= 0.0:
					hitmarker_label.visible = false
					hitmarker_label.scale = Vector2.ONE
					_hitmarker_is_headshot = false
					_hitmarker_damage = 0.0

		if _banner_timer > 0.0:
			_banner_timer -= delta
			if _banner_timer <= 0.0 and banner_label:
				banner_label.visible = false

		if _kill_badge_timer > 0.0:
			_kill_badge_timer -= delta
			_kill_badge_scale = lerpf(_kill_badge_scale, 1.0, clampf(14.0 * delta, 0.0, 1.0))
			if kill_badge_label:
				kill_badge_label.scale = Vector2(_kill_badge_scale, _kill_badge_scale)
				if _kill_badge_timer <= 0.0:
					kill_badge_label.visible = false
					kill_badge_label.scale = Vector2.ONE
					kill_badge_label.modulate = Color(1.0, 0.82, 0.22, 1.0)
				else:
					var elapsed_kill: float = 1.25 - _kill_badge_timer
					var pulse_col: Color = KILL_RED_COLOR.lerp(HIT_GOLD_COLOR, 0.5 + 0.5 * sin(elapsed_kill * 20.0)) if elapsed_kill < 0.45 else HIT_GOLD_COLOR
					pulse_col.a = clampf(_kill_badge_timer / 0.25, 0.0, 1.0)
					kill_badge_label.modulate = pulse_col

		if _reticle_flash_timer > 0.0:
			_reticle_flash_timer = maxf(_reticle_flash_timer - delta, 0.0)
			var ft: float = clampf(_reticle_flash_timer / maxf(_reticle_flash_duration, 0.01), 0.0, 1.0)
			_apply_crosshair_tint(CROSSHAIR_BASE_COLOR.lerp(_reticle_flash_color, ft), CROSSHAIR_DOT_BASE_COLOR.lerp(_reticle_flash_color, ft))
		elif _hit_gap_boost > 0.01:
			_apply_crosshair_tint(CROSSHAIR_BASE_COLOR, CROSSHAIR_DOT_BASE_COLOR)

		if _reload_duration > 0.0:
			_reload_elapsed = minf(_reload_elapsed + delta, _reload_duration)
			var pct: float = (_reload_elapsed / _reload_duration) * 100.0
			if reload_bar:
				reload_bar.value = pct
			if crosshair_reload_bar:
				crosshair_reload_bar.value = pct

		if reload_hint_label and reload_hint_label.visible:
			_low_ammo_pulse_phase += delta * 4.5
			var hint_alpha: float = 0.62 + 0.32 * (0.5 + 0.5 * sin(_low_ammo_pulse_phase))
			reload_hint_label.modulate = Color(AMMO_LOW_AMBER_COLOR.r, AMMO_LOW_AMBER_COLOR.g, AMMO_LOW_AMBER_COLOR.b, hint_alpha)

		if _damage_flash_alpha > 0.0:
			_damage_flash_alpha = maxf(_damage_flash_alpha - delta * 1.4, 0.0)

		var low_hp_alpha: float = 0.0
		if _low_hp_ratio > 0.0 and _low_hp_ratio < 0.30:
			_low_hp_pulse_phase += delta * 5.2
			low_hp_alpha = 0.06 + 0.08 * (0.5 + 0.5 * sin(_low_hp_pulse_phase))
		if damage_flash:
			damage_flash.color.a = maxf(_damage_flash_alpha, low_hp_alpha)

		if _core_ready_flag and core_icon:
			_core_pulse_phase += delta * 6.0
			var glow_t: float = 0.5 + 0.5 * sin(_core_pulse_phase)
			core_icon.modulate = Color(1.0, 0.85, 0.25).lerp(Color.WHITE, glow_t * 0.45)

		if _announcer_timer > 0.0:
			_announcer_timer -= delta
			if _announcer_timer <= 0.0:
				_announcer_is_priority = false
				if announcer_panel:
					announcer_panel.visible = false

		for kf_i in range(_kill_feed_slots.size()):
			if _kill_feed_timers[kf_i] > 0.0:
				_kill_feed_timers[kf_i] -= delta
				if _kill_feed_timers[kf_i] <= 0.0:
					_kill_feed_slots[kf_i].visible = false
				elif _kill_feed_timers[kf_i] < 1.0:
					_kill_feed_slots[kf_i].modulate.a = clampf(_kill_feed_timers[kf_i], 0.0, 1.0)

		if _damage_arc_timer > 0.0:
			_damage_arc_timer -= delta
			if damage_arc_pivot:
				if _damage_arc_timer <= 0.0:
					damage_arc_pivot.visible = false
				else:
					_update_damage_arc_rotation()
					damage_arc_pivot.modulate.a = clampf(_damage_arc_timer / 0.75, 0.0, 1.0)

		_hit_gap_boost = lerpf(_hit_gap_boost, 0.0, clampf(18.0 * delta, 0.0, 1.0))
		_crosshair_gap = lerpf(_crosshair_gap, _target_crosshair_gap, clampf(16.0 * delta, 0.0, 1.0))
		_apply_crosshair_gap(_crosshair_gap + _hit_gap_boost)

		_status_poll_timer += delta
		if _status_poll_timer >= 0.12:
			_status_poll_timer = 0.0
			_refresh_status_icons()

	if perf_panel and perf_panel.visible:
		_perf_timer += delta
		if _perf_timer >= PERF_UPDATE_INTERVAL:
			_perf_timer = 0.0
			_refresh_perf_monitor()


func _refresh_status_icons() -> void:
	if not is_instance_valid(_bound_player) or _bound_player.status_effects == null:
		return
	var se: StatusEffectComponent = _bound_player.status_effects
	if icon_camo:
		icon_camo.visible = se.is_camouflaged()
	if icon_slow:
		icon_slow.visible = se.get_speed_multiplier() < 0.99
	if icon_silence:
		icon_silence.visible = se.is_silenced()
	if icon_reveal:
		icon_reveal.visible = se.is_revealed()


func bind_to_player(player: PlayerController) -> void:
	if player == null:
		return
	_bound_player = player
	if tactical_compass:
		tactical_compass.set_player(player)
	_kill_streak = 0
	_is_reloading_hud = false
	_is_low_ammo = false
	_reload_duration = 0.0
	_hide_streak_banner()
	_reset_reticle_feedback()

	player.move_state_changed.connect(_on_move_state_changed)
	player.wall_run_state_changed.connect(_on_wall_run_state_changed)
	player.ammo_changed.connect(_on_ammo_changed)
	player.reload_state_changed.connect(_on_reload_state_changed)
	player.hit_confirmed.connect(_on_hit_confirmed)
	player.kill_confirmed.connect(_on_kill_confirmed)
	player.melee_performed.connect(_on_melee_performed)
	player.damage_taken_from.connect(_on_damage_taken_from)
	player.spread_changed.connect(_on_spread_changed)
	player.core_energy_changed.connect(_on_core_energy_changed)
	player.ability_activated.connect(_on_ability_activated)
	player.health_changed.connect(_on_health_changed)
	player.status_text_changed.connect(_on_status_text_changed)
	player.operator_changed.connect(_on_operator_changed)
	player.respawn_state_changed.connect(_on_respawn_state_changed)

	_on_operator_changed(player.operator_data)
	_on_move_state_changed(player.move_state)
	_on_wall_run_state_changed(false, 0.0, 1.0, 0)
	_on_ammo_changed(player.get_current_ammo(), player.get_max_ammo())
	_on_core_energy_changed(player.get_core_energy(), player.get_max_core_energy())
	if player.health_component:
		_on_health_changed(player.health_component.current_health, player.health_component.max_health)


func show_banner(text: String, color: Color = Color(0.25, 0.9, 1.0), duration: float = 2.2) -> void:
	if banner_label == null:
		return
	banner_label.text = text
	banner_label.modulate = color
	banner_label.visible = true
	_banner_timer = duration


## Marcador táctico con barras enfrentadas Aetheris vs Oxide (o progreso Horda).
func set_match_scoreboard(
	left_val: float,
	right_val: float,
	max_val: float,
	left_text: String,
	right_text: String,
	center_text: String,
	center_color: Color,
	kills: int
) -> void:
	if match_status_panel:
		match_status_panel.visible = true
	if bars_row:
		bars_row.visible = true
	if match_status_label:
		match_status_label.visible = false

	var safe_max: float = maxf(max_val, 1.0)
	if aetheris_bar:
		aetheris_bar.max_value = safe_max
		aetheris_bar.value = clampf(left_val, 0.0, safe_max)
	if oxide_bar:
		oxide_bar.max_value = safe_max
		oxide_bar.value = clampf(right_val, 0.0, safe_max)
	if aetheris_score_label:
		aetheris_score_label.text = left_text
	if oxide_score_label:
		oxide_score_label.text = right_text
	if center_pill_label:
		center_pill_label.text = center_text
		center_pill_label.modulate = center_color
	if kills_count_label:
		kills_count_label.text = str(kills)


## Actualiza la posición y color del marcador de Zona/Objetivo en la mini-brújula superior.
func set_compass_objective(world_pos: Vector3, color: Color = Color(0.25, 0.90, 1.0), active: bool = true) -> void:
	if tactical_compass:
		tactical_compass.set_objective(world_pos, color, active)


## Retrocompatibilidad de texto simple (usado en arena de pruebas sandbox).
func set_match_status(text: String, color: Color = Color(0.88, 0.95, 1.0)) -> void:
	if match_status_panel:
		match_status_panel.visible = not text.is_empty()
	if bars_row:
		bars_row.visible = false
	if match_status_label == null:
		return
	match_status_label.visible = not text.is_empty()
	match_status_label.text = text
	match_status_label.modulate = color


func set_intro_active(
	active: bool,
	map_name: String,
	mode_name: String,
	remaining: float,
	total: float,
	_can_skip: bool = false
) -> void:
	_intro_mode_active = active
	if intro_overlay:
		intro_overlay.visible = active
	if intro_map_label and not map_name.is_empty():
		intro_map_label.text = map_name
	if intro_mode_label and not mode_name.is_empty():
		intro_mode_label.text = mode_name

	var show_combat_hud: bool = not active
	if controls_panel and active:
		controls_panel.visible = false
	if bottom_left_card:
		bottom_left_card.visible = show_combat_hud
	if bottom_center_card:
		bottom_center_card.visible = show_combat_hud
	if bottom_right_card:
		bottom_right_card.visible = show_combat_hud
	if top_center_box:
		top_center_box.visible = show_combat_hud
	if crosshair_center:
		crosshair_center.visible = show_combat_hud and not _player_dead_overlay

	if active:
		_kill_streak = 0
		_hide_streak_banner()
		_reset_reticle_feedback()
		_on_wall_run_state_changed(false, 0.0, 1.0, 0)
		update_intro_countdown(remaining, total)
	_refresh_reload_hint_visibility()


func update_intro_countdown(remaining: float, total: float) -> void:
	var safe_total: float = maxf(total, 1.0)
	var rem_clamped: float = clampf(remaining, 0.0, safe_total)
	var sec_int: int = int(ceil(rem_clamped))
	if intro_countdown_label:
		if sec_int <= 3 and sec_int > 0:
			intro_countdown_label.text = "¡PREPÁRATE! %d..." % sec_int
			intro_countdown_label.modulate = Color(1.0, 0.82, 0.25)
		else:
			intro_countdown_label.text = "DESPLIEGUE EN %02d s" % sec_int
			intro_countdown_label.modulate = Color(0.92, 0.97, 1.0)


func _on_respawn_state_changed(is_dead: bool, remaining: float, total: float, killer_name: String) -> void:
	_player_dead_overlay = is_dead
	if respawn_overlay:
		respawn_overlay.visible = is_dead
	if crosshair_center:
		crosshair_center.visible = (not is_dead) and (not _intro_mode_active)
	if not is_dead:
		_refresh_reload_hint_visibility()
		return
	_kill_streak = 0
	_is_reloading_hud = false
	_reload_duration = 0.0
	if reload_bar:
		reload_bar.visible = false
	if crosshair_reload_bar:
		crosshair_reload_bar.visible = false
	_on_wall_run_state_changed(false, 0.0, 1.0, 0)
	_hide_streak_banner()
	_reset_reticle_feedback()
	_refresh_reload_hint_visibility()

	var safe_total: float = maxf(total, 0.1)
	var rem_clamped: float = clampf(remaining, 0.0, safe_total)
	if respawn_killer_label:
		respawn_killer_label.text = "Eliminado por: %s" % (killer_name if not killer_name.is_empty() else "Fuego hostil")
	if respawn_countdown_label:
		respawn_countdown_label.text = "REAPARECIENDO EN %.1f s" % rem_clamped
	if respawn_progress_bar:
		respawn_progress_bar.value = clampf(((safe_total - rem_clamped) / safe_total) * 100.0, 0.0, 100.0)


func _on_operator_changed(op: OperatorData) -> void:
	if op == null:
		return
	_operator_accent = op.accent_color
	_ability_name_cached = op.core_ability.display_name.to_upper() if op.core_ability else "NÚCLEO"
	if operator_role_icon:
		operator_role_icon.texture = ROLE_ICONS.get(op.role, operator_role_icon.texture)
		operator_role_icon.modulate = op.accent_color.lerp(Color.WHITE, 0.25)
	if operator_label:
		operator_label.text = "%s • %s" % [op.display_name.to_upper(), ROLE_NAMES.get(op.role, "OPERADOR")]
		operator_label.modulate = op.accent_color.lerp(Color.WHITE, 0.42)
	if weapon_name_label and op.primary_weapon:
		weapon_name_label.text = op.primary_weapon.display_name.to_upper()
	if core_bar and op.core_ability:
		core_bar.segment_value = op.core_ability.core_energy_cost / 5.0
		core_bar.set_fill_color(_operator_accent.lerp(Color.WHITE, 0.15))


func _on_health_changed(cur_hp: float, max_hp: float) -> void:
	var safe_max: float = maxf(max_hp, 1.0)
	var ratio: float = cur_hp / safe_max
	_low_hp_ratio = ratio
	var hp_col: Color = (
		Color(0.22, 0.88, 0.54, 1.0) if ratio > 0.5
		else (Color(1.0, 0.76, 0.22, 1.0) if ratio > 0.25 else Color(1.0, 0.30, 0.26, 1.0))
	)
	if health_bar:
		health_bar.segment_value = 20.0
		health_bar.set_values(cur_hp, safe_max)
		health_bar.set_fill_color(hp_col)
	if heart_icon:
		heart_icon.modulate = hp_col
	if vitals_label:
		vitals_label.text = "%d / %d" % [int(ceil(cur_hp)), int(round(safe_max))]


func _on_status_text_changed(status_text: String) -> void:
	if status_label:
		status_label.text = status_text


func _on_perf_monitor_toggled(enabled: bool) -> void:
	if perf_panel:
		perf_panel.visible = enabled
		if enabled:
			_perf_timer = PERF_UPDATE_INTERVAL
			_refresh_perf_monitor()
	if kill_feed_box:
		kill_feed_box.offset_top = 132.0 if enabled else 14.0
		kill_feed_box.offset_bottom = kill_feed_box.offset_top + 110.0


func push_kill_feed(killer_name: String, victim_name: String, killer_team: int, is_headshot: bool = false) -> void:
	if _kill_feed_slots.is_empty():
		return
	var count: int = _kill_feed_slots.size()
	for i in range(count - 1, 0, -1):
		_kill_feed_slots[i].text = _kill_feed_slots[i - 1].text
		_kill_feed_slots[i].modulate = _kill_feed_slots[i - 1].modulate
		_kill_feed_slots[i].visible = _kill_feed_slots[i - 1].visible
		_kill_feed_timers[i] = _kill_feed_timers[i - 1]

	var hs_tag: String = " [HS]" if is_headshot else ""
	_kill_feed_slots[0].text = "%s  ✕  %s%s" % [killer_name, victim_name, hs_tag]
	_kill_feed_slots[0].modulate = Color(0.32, 0.92, 1.0, 1.0) if killer_team == 0 else Color(1.0, 0.48, 0.24, 1.0)
	_kill_feed_slots[0].visible = true
	_kill_feed_timers[0] = 4.8


func _on_announcer_subtitle(text: String, duration: float) -> void:
	if announcer_panel == null or announcer_label == null:
		return
	_announcer_is_priority = true
	announcer_label.modulate = Color(0.90, 0.97, 1.0, 1.0)
	announcer_label.text = text
	announcer_panel.visible = true
	_announcer_timer = maxf(duration, 1.5)


## Muestra una llamada táctica de radio de un bot aliado sin interrumpir avisos oficiales del Narrador.
func show_tactical_callout(text: String, color: Color = Color(0.28, 0.90, 1.0), duration: float = 2.5) -> void:
	if DisplayServer.get_name() == "headless" or _intro_mode_active or _player_dead_overlay:
		return
	if announcer_panel == null or announcer_label == null:
		return
	if _announcer_is_priority and _announcer_timer > 0.0:
		return
	_announcer_is_priority = false
	announcer_label.text = "[ESCUADRA] %s" % text
	announcer_label.modulate = color.lerp(Color.WHITE, 0.42)
	announcer_panel.visible = true
	_announcer_timer = clampf(duration, 1.6, 3.2)
	AudioManager.play_sfx(&"radio_cue", -14.0, 0.03)


func _refresh_perf_monitor() -> void:
	var fps: float = Performance.get_monitor(Performance.TIME_FPS)
	var frame_ms: float = 1000.0 / maxf(fps, 1.0)
	var cpu_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var draw_calls: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var static_mem_mb: float = Performance.get_monitor(Performance.MEMORY_STATIC) * BYTES_TO_MB
	var vram_mb: float = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) * BYTES_TO_MB
	var scale_pct: int = int(round(SettingsManager.scaling_3d_scale * 100.0))

	if perf_fps_label:
		perf_fps_label.text = "FPS: %d  (%.1f ms)" % [int(round(fps)), frame_ms]
		if fps >= 55.0:
			perf_fps_label.modulate = Color(0.35, 0.95, 0.55)
		elif fps >= 35.0:
			perf_fps_label.modulate = Color(1.0, 0.8, 0.25)
		else:
			perf_fps_label.modulate = Color(1.0, 0.35, 0.35)

	if perf_metrics_label:
		perf_metrics_label.text = "CPU: %.2f ms | Escala 3D: %d%%\nDraw Calls: %d\nRAM estática: %.1f MB\nVRAM: %.1f MB" % [
			cpu_ms,
			scale_pct,
			draw_calls,
			static_mem_mb,
			vram_mb,
		]


func _on_move_state_changed(new_state: PlayerController.MoveState) -> void:
	if state_label:
		var help_hint: String = "" if SettingsManager.is_touch_ui_enabled() else " • F1 Ayuda"
		state_label.text = "%s%s" % [STATE_NAMES.get(new_state, "ACTIVO"), help_hint]


func _on_wall_run_state_changed(active: bool, time_left: float, max_time: float, side: int) -> void:
	if wall_run_panel == null:
		return
	if not active or _intro_mode_active or _player_dead_overlay:
		if wall_run_panel.visible:
			wall_run_panel.visible = false
		_wall_run_last_side = 0
		_wall_run_last_warn = false
		return

	var is_warning: bool = time_left <= WALL_RUN_WARN_THRESHOLD
	if not wall_run_panel.visible:
		wall_run_panel.visible = true
		_wall_run_last_side = 0
		_wall_run_last_warn = not is_warning

	var safe_max: float = maxf(max_time, 0.01)
	if wall_run_bar:
		wall_run_bar.value = clampf((time_left / safe_max) * 100.0, 0.0, 100.0)

	if side != _wall_run_last_side and wall_run_label:
		_wall_run_last_side = side
		if side < 0:
			wall_run_label.text = "WALL-RUN ◄"
		elif side > 0:
			wall_run_label.text = "► WALL-RUN"
		else:
			wall_run_label.text = "WALL-RUN"

	if is_warning != _wall_run_last_warn:
		_wall_run_last_warn = is_warning
		var col: Color = WALL_RUN_AMBER_COLOR if is_warning else WALL_RUN_CYAN_COLOR
		if wall_run_label:
			wall_run_label.modulate = col
		if _wall_run_fill_style:
			_wall_run_fill_style.bg_color = col
		if _wall_run_panel_style:
			_wall_run_panel_style.border_color = Color(col.r, col.g, col.b, 0.72)


func _on_ammo_changed(current_ammo: int, max_ammo: int) -> void:
	var safe_max: int = maxi(max_ammo, 1)
	var ratio: float = float(current_ammo) / float(safe_max)
	_is_low_ammo = ratio <= LOW_AMMO_RATIO_THRESHOLD
	var ammo_col: Color = Color.WHITE
	var icon_col: Color = AMMO_ICON_BASE_COLOR
	if current_ammo <= 0:
		ammo_col = AMMO_EMPTY_CRIT_COLOR
		icon_col = AMMO_EMPTY_CRIT_COLOR
	elif _is_low_ammo:
		ammo_col = AMMO_LOW_AMBER_COLOR
		icon_col = AMMO_LOW_AMBER_COLOR
	if ammo_label:
		ammo_label.text = "%02d / %02d" % [current_ammo, max_ammo]
		ammo_label.modulate = ammo_col
	if ammo_icon:
		ammo_icon.modulate = icon_col
	_refresh_reload_hint_visibility()


func _on_reload_state_changed(is_reloading: bool, duration: float) -> void:
	_is_reloading_hud = is_reloading
	if is_reloading:
		_reload_duration = maxf(duration, 0.2)
		_reload_elapsed = 0.0
		if ammo_label:
			ammo_label.text = "RECARGA"
			ammo_label.modulate = AMMO_LOW_AMBER_COLOR
		if ammo_icon:
			ammo_icon.modulate = AMMO_LOW_AMBER_COLOR
		if reload_bar:
			reload_bar.value = 0.0
			reload_bar.visible = true
		if crosshair_reload_bar:
			crosshair_reload_bar.value = 0.0
			crosshair_reload_bar.visible = true
	else:
		_reload_duration = 0.0
		if reload_bar:
			reload_bar.visible = false
		if crosshair_reload_bar:
			crosshair_reload_bar.visible = false
	_refresh_reload_hint_visibility()


func _refresh_reload_hint_visibility() -> void:
	if reload_hint_label == null:
		return
	var show_hint: bool = (
		_is_low_ammo
		and not _is_reloading_hud
		and not _intro_mode_active
		and not _player_dead_overlay
		and not SettingsManager.is_touch_ui_enabled()
	)
	reload_hint_label.visible = show_hint
	if not show_hint:
		_low_ammo_pulse_phase = 0.0
		reload_hint_label.modulate = AMMO_LOW_AMBER_COLOR


func _refresh_touch_adaptive_hud() -> void:
	var touch_on: bool = SettingsManager.is_touch_ui_enabled()
	if core_keycap_panel:
		core_keycap_panel.visible = not touch_on
	_refresh_reload_hint_visibility()


func _on_touch_settings_changed() -> void:
	_refresh_touch_adaptive_hud()
	if is_instance_valid(_bound_player):
		_on_move_state_changed(_bound_player.move_state)


func _on_hit_confirmed(_target: Node, damage: float, is_headshot: bool, _hit_pos: Vector3) -> void:
	if _hitmarker_accum_window > 0.0:
		_hitmarker_damage += damage
		_hitmarker_is_headshot = _hitmarker_is_headshot or is_headshot
	else:
		_hitmarker_damage = damage
		_hitmarker_is_headshot = is_headshot
	_hitmarker_accum_window = 0.02

	var crit_active: bool = _hitmarker_is_headshot
	_hitmarker_timer = 0.24 if crit_active else 0.16
	_hitmarker_scale = 1.40 if crit_active else 1.15

	if hitmarker_label:
		hitmarker_label.visible = true
		hitmarker_label.text = "✕ %d!" % int(round(_hitmarker_damage)) if crit_active else "✕ %d" % int(round(_hitmarker_damage))
		hitmarker_label.modulate = HIT_GOLD_COLOR if crit_active else Color(1.0, 1.0, 1.0, 1.0)
		hitmarker_label.scale = Vector2(_hitmarker_scale, _hitmarker_scale)

	if reticle_feedback:
		reticle_feedback.trigger_hit(is_headshot)

	if crit_active:
		_hit_gap_boost = maxf(_hit_gap_boost, 9.0)
		_trigger_reticle_flash(HIT_GOLD_COLOR, 0.22)
	else:
		_hit_gap_boost = maxf(_hit_gap_boost, 2.5)
		if _reticle_flash_timer <= 0.02:
			_trigger_reticle_flash(Color(1.0, 1.0, 1.0, 0.96), 0.10)


func _on_melee_performed(did_hit: bool, damage: float, stealth_empowered: bool, _hit_surface: bool) -> void:
	if not did_hit:
		return
	if reticle_feedback:
		reticle_feedback.trigger_melee_hit(stealth_empowered)
	if stealth_empowered:
		_hit_gap_boost = maxf(_hit_gap_boost, 11.0)
		_trigger_reticle_flash(STEALTH_MELEE_COLOR, 0.28)
		_hitmarker_timer = 0.34
		_hitmarker_scale = 1.48
		if hitmarker_label:
			hitmarker_label.visible = true
			hitmarker_label.text = "✕ %d SIGILO" % int(round(damage))
			hitmarker_label.modulate = STEALTH_MELEE_COLOR
			hitmarker_label.scale = Vector2(_hitmarker_scale, _hitmarker_scale)
		if not _intro_mode_active and not _player_dead_overlay:
			show_banner("⚡ GOLPE EN SIGILO POTENCIADO • %d DMG" % int(round(damage)), STEALTH_MELEE_COLOR, 1.6)
	else:
		_hit_gap_boost = maxf(_hit_gap_boost, 5.5)
		if _reticle_flash_color != KILL_RED_COLOR or _reticle_flash_timer <= 0.05:
			_trigger_reticle_flash(Color(0.95, 0.98, 1.0, 0.98), 0.14)


func _on_core_energy_changed(current_energy: float, max_energy: float) -> void:
	var safe_max: float = maxf(max_energy, 1.0)
	var is_ready: bool = current_energy >= safe_max - 0.05
	_core_ready_flag = is_ready
	if core_bar:
		core_bar.segment_value = safe_max / 5.0
		core_bar.set_values(current_energy, safe_max)
		core_bar.set_fill_color(Color(1.0, 0.84, 0.25, 1.0) if is_ready else _operator_accent.lerp(Color.WHITE, 0.15))

	if core_icon and not is_ready:
		core_icon.modulate = _operator_accent.lerp(Color.WHITE, 0.25)

	if core_keycap_panel:
		core_keycap_panel.modulate = Color(1.0, 0.88, 0.35) if is_ready else Color(0.75, 0.88, 0.96)

	if core_label:
		var pct: int = int(round((current_energy / safe_max) * 100.0))
		if is_ready:
			core_label.text = "%s — ¡LISTO!" % _ability_name_cached
			core_label.modulate = Color(1.0, 0.88, 0.35)
		else:
			core_label.text = "%s • %d%%" % [_ability_name_cached, pct]
			core_label.modulate = Color(0.88, 0.94, 1.0)


func _on_ability_activated(ability: AbilityData) -> void:
	var ability_name: String = ability.display_name.to_upper() if ability else "HABILIDAD DE NÚCLEO"
	show_banner("» %s ACTIVADO «" % ability_name, Color(0.25, 0.9, 1.0), 2.2)


func _on_kill_confirmed(_victim: Node) -> void:
	if reticle_feedback:
		reticle_feedback.trigger_kill(_hitmarker_is_headshot)
	_hit_gap_boost = maxf(_hit_gap_boost, 6.5)
	_trigger_reticle_flash(KILL_RED_COLOR, 0.28)
	if kill_badge_label:
		kill_badge_label.visible = true
		kill_badge_label.modulate = KILL_RED_COLOR
		_kill_badge_timer = 1.25
		_kill_badge_scale = 1.26
		kill_badge_label.scale = Vector2(_kill_badge_scale, _kill_badge_scale)
	if _intro_mode_active or _player_dead_overlay:
		return
	_kill_streak += 1
	if _kill_streak >= 2:
		_show_streak_medal(_kill_streak)


func _show_streak_medal(streak: int) -> void:
	if streak_panel == null or streak_label == null:
		return
	var medal_text: String
	var medal_color: Color
	if streak == 2:
		medal_text = "✦ DOBLE BAJA  •  x2"
		medal_color = Color(0.32, 0.92, 1.0)
	elif streak == 3:
		medal_text = "✦ TRIPLE BAJA  •  x3"
		medal_color = Color(1.0, 0.84, 0.24)
	elif streak == 4:
		medal_text = "✦ CUÁDRUPLE BAJA  •  x4"
		medal_color = Color(1.0, 0.62, 0.20)
	else:
		medal_text = "★ ¡IMPARABLE!  •  x%d" % streak
		medal_color = Color(1.0, 0.36, 0.22)

	streak_label.text = medal_text
	streak_label.modulate = medal_color
	streak_panel.self_modulate = medal_color.lerp(Color.WHITE, 0.25)

	if _streak_tween != null and _streak_tween.is_valid():
		_streak_tween.kill()
		_streak_tween = null

	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return

	var half_size: Vector2 = streak_panel.size * 0.5
	if half_size.x <= 0.0 or half_size.y <= 0.0:
		half_size = Vector2(165.0, 19.0)
	streak_panel.pivot_offset = half_size
	streak_panel.scale = Vector2(0.84, 0.84)
	streak_panel.modulate = Color(1.0, 1.0, 1.0, 0.0)
	streak_panel.visible = true

	_streak_tween = create_tween()
	_streak_tween.set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	_streak_tween.tween_property(streak_panel, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_streak_tween.parallel().tween_property(streak_panel, "modulate:a", 1.0, 0.12).set_ease(Tween.EASE_OUT)
	_streak_tween.tween_interval(1.65)
	_streak_tween.tween_property(streak_panel, "modulate:a", 0.0, 0.32).set_ease(Tween.EASE_IN)
	_streak_tween.tween_callback(streak_panel.hide)


func _hide_streak_banner() -> void:
	if _streak_tween != null and _streak_tween.is_valid():
		_streak_tween.kill()
		_streak_tween = null
	if streak_panel:
		streak_panel.visible = false
		streak_panel.scale = Vector2.ONE
		streak_panel.modulate = Color.WHITE


func _on_damage_taken_from(attacker_pos: Vector3, amount: float) -> void:
	_last_attacker_pos = attacker_pos
	_damage_flash_alpha = clampf(0.14 + amount * 0.004, 0.14, 0.34)
	if damage_flash:
		damage_flash.color.a = _damage_flash_alpha
	_damage_arc_timer = 0.85
	if damage_arc_pivot:
		damage_arc_pivot.visible = true
		_update_damage_arc_rotation()


func _update_damage_arc_rotation() -> void:
	if damage_arc_pivot == null or not is_instance_valid(_bound_player):
		return
	var to_atk: Vector3 = _last_attacker_pos - _bound_player.global_position
	to_atk.y = 0.0
	if to_atk.length_squared() < 0.01:
		return
	var local_dir: Vector3 = _bound_player.global_transform.basis.inverse() * to_atk.normalized()
	damage_arc_pivot.rotation = atan2(local_dir.x, -local_dir.z)


func _on_spread_changed(normalized_spread: float) -> void:
	_target_crosshair_gap = lerpf(5.0, 26.0, clampf(normalized_spread, 0.0, 1.0))


func _trigger_reticle_flash(col: Color, duration: float) -> void:
	_reticle_flash_color = col
	_reticle_flash_duration = maxf(duration, 0.05)
	_reticle_flash_timer = _reticle_flash_duration
	_apply_crosshair_tint(col, col)


func _apply_crosshair_tint(tick_col: Color, dot_col: Color) -> void:
	if crosshair_dot:
		crosshair_dot.color = dot_col
	if tick_top:
		tick_top.color = tick_col
	if tick_bottom:
		tick_bottom.color = tick_col
	if tick_left:
		tick_left.color = tick_col
	if tick_right:
		tick_right.color = tick_col


func _reset_reticle_feedback() -> void:
	_hitmarker_timer = 0.0
	_hitmarker_accum_window = 0.0
	_hitmarker_damage = 0.0
	_hitmarker_is_headshot = false
	_hitmarker_scale = 1.0
	_kill_badge_timer = 0.0
	_kill_badge_scale = 1.0
	_hit_gap_boost = 0.0
	_reticle_flash_timer = 0.0
	if hitmarker_label:
		hitmarker_label.visible = false
		hitmarker_label.scale = Vector2.ONE
	if kill_badge_label:
		kill_badge_label.visible = false
		kill_badge_label.scale = Vector2.ONE
	if reticle_feedback:
		reticle_feedback.reset_feedback()
	_apply_crosshair_tint(CROSSHAIR_BASE_COLOR, CROSSHAIR_DOT_BASE_COLOR)


func _apply_crosshair_gap(gap: float) -> void:
	const TICK_LEN: float = 8.0
	if tick_top:
		tick_top.offset_top = -(gap + TICK_LEN)
		tick_top.offset_bottom = -gap
	if tick_bottom:
		tick_bottom.offset_top = gap
		tick_bottom.offset_bottom = gap + TICK_LEN
	if tick_left:
		tick_left.offset_left = -(gap + TICK_LEN)
		tick_left.offset_right = -gap
	if tick_right:
		tick_right.offset_left = gap
		tick_right.offset_right = gap + TICK_LEN
