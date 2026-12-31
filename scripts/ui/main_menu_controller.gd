class_name MainMenuController
extends Control
## Lobby Visual de PROJECT VANGUARD: ZERO PROTOCOL (Milestone 6).
## - Botón de pausa/reanudar música del Lobby en la barra superior.
## - Visor 3D interactivo de Agente + Arma (.glb reales con animación Idle).
## - Selección visual por tarjetas de botones y barras gráficas de estadísticas.
## - Creador de sala LAN intuitivo + navegador con autodetección UDP y botón Refrescar.
## - Forja 3-a-1, Maestría, Perfil seguro (AuthService) y Tabla de Clasificación.

const OPERATOR_ORDER: Array[String] = ["vektor", "bastion", "wraith", "volt"]
const ROLE_LABELS: Dictionary = {
	OperatorData.Role.ATTACKER: "Atacante",
	OperatorData.Role.DEFENDER: "Defensor",
	OperatorData.Role.ASSASSIN: "Asesino",
	OperatorData.Role.SPECIALIST: "Especialista",
}

const ROLE_ICONS: Dictionary = {
	OperatorData.Role.ATTACKER: preload("res://assets/ui/icons/role_attacker.svg"),
	OperatorData.Role.DEFENDER: preload("res://assets/ui/icons/role_defender.svg"),
	OperatorData.Role.ASSASSIN: preload("res://assets/ui/icons/role_assassin.svg"),
	OperatorData.Role.SPECIALIST: preload("res://assets/ui/icons/role_specialist.svg"),
}

const ICON_LOCK: Texture2D = preload("res://assets/ui/icons/lock.svg")
const ICON_TROPHY: Texture2D = preload("res://assets/ui/icons/trophy.svg")
const ICON_CLOUD_OK: Texture2D = preload("res://assets/ui/icons/cloud_ok.svg")
const ICON_CLOUD_OFF: Texture2D = preload("res://assets/ui/icons/cloud_off.svg")
const ICON_AUDIO_ON: Texture2D = preload("res://assets/ui/icons/audio_on.svg")
const ICON_AUDIO_OFF: Texture2D = preload("res://assets/ui/icons/audio_off.svg")

@onready var root_margin: MarginContainer = $Margin
@onready var profile_bar_label: Label = $Margin/RootVBox/HeaderRow/Header/PlayerXpRow/ProfileBarLabel
@onready var header_xp_bar: ProgressBar = $Margin/RootVBox/HeaderRow/Header/PlayerXpRow/HeaderXpBar
@onready var header_credits_label: Label = $Margin/RootVBox/HeaderRow/CreditsPill/Row/HeaderCreditsLabel
@onready var header_scrap_label: Label = $Margin/RootVBox/HeaderRow/ScrapPill/Row/HeaderScrapLabel
@onready var cloud_pill_icon: TextureRect = $Margin/RootVBox/HeaderRow/CloudPill/Row/CloudPillIcon
@onready var cloud_pill_label: Label = $Margin/RootVBox/HeaderRow/CloudPill/Row/CloudPillLabel
@onready var btn_lobby_music: Button = $Margin/RootVBox/HeaderRow/BtnLobbyMusic
@onready var tabs: TabContainer = $Margin/RootVBox/Tabs
@onready var feedback_label: Label = $Margin/RootVBox/FeedbackLabel

# Tab 1: Despliegue + Visor 3D + Barras visuales + Misiones Diarias
@onready var operator_list_vbox: VBoxContainer = $Margin/RootVBox/Tabs/Despliegue/Columns/LeftCol/OpScroll/OperatorList
@onready var daily_missions_progress_label: Label = get_node_or_null("Margin/RootVBox/Tabs/Despliegue/Columns/LeftCol/DailyMissionsPanel/Margin/MissionsVBox/MissionsHeader/DailyMissionsProgressLabel") as Label
@onready var daily_missions_list_vbox: VBoxContainer = get_node_or_null("Margin/RootVBox/Tabs/Despliegue/Columns/LeftCol/DailyMissionsPanel/Margin/MissionsVBox/DailyMissionsList") as VBoxContainer
@onready var preview_3d: LobbyPreview3D = $Margin/RootVBox/Tabs/Despliegue/Columns/CenterCol/PreviewPanel/ViewportContainer/LobbyPreview3D
@onready var btn_view_agent: Button = $Margin/RootVBox/Tabs/Despliegue/Columns/CenterCol/InspectButtons/BtnViewAgent
@onready var btn_view_weapon: Button = $Margin/RootVBox/Tabs/Despliegue/Columns/CenterCol/InspectButtons/BtnViewWeapon
@onready var preview_caption_label: Label = $Margin/RootVBox/Tabs/Despliegue/Columns/CenterCol/PreviewCaptionLabel

@onready var op_header_label: Label = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/StatsPanel/Margin/StatsVBox/OpHeaderLabel
@onready var op_ability_label: Label = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/StatsPanel/Margin/StatsVBox/OpAbilityLabel
@onready var stat_hp_lbl: Label = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/StatsPanel/Margin/StatsVBox/StatGrid/HpLbl
@onready var stat_hp_bar: ProgressBar = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/StatsPanel/Margin/StatsVBox/StatGrid/HpBar
@onready var stat_spd_lbl: Label = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/StatsPanel/Margin/StatsVBox/StatGrid/SpdLbl
@onready var stat_spd_bar: ProgressBar = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/StatsPanel/Margin/StatsVBox/StatGrid/SpdBar
@onready var stat_dps_lbl: Label = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/StatsPanel/Margin/StatsVBox/StatGrid/DpsLbl
@onready var stat_dps_bar: ProgressBar = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/StatsPanel/Margin/StatsVBox/StatGrid/DpsBar
@onready var stat_core_lbl: Label = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/StatsPanel/Margin/StatsVBox/StatGrid/CoreLbl
@onready var stat_core_bar: ProgressBar = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/StatsPanel/Margin/StatsVBox/StatGrid/CoreBar
@onready var modules_bonus_label: Label = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/StatsPanel/Margin/StatsVBox/ModulesBonusLabel

@onready var btn_map_sector01: Button = get_node_or_null("Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/MapButtons/BtnMapSector01") as Button
@onready var btn_map_sector02: Button = get_node_or_null("Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/MapButtons/BtnMapSector02") as Button
@onready var btn_map_sector03: Button = get_node_or_null("Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/MapButtons/BtnMapSector03") as Button
@onready var btn_mode_zone: Button = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/ModeButtons/BtnModeZone
@onready var btn_mode_horde: Button = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/ModeButtons/BtnModeHorde
@onready var btn_diff_easy: Button = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/DiffButtons/BtnDiffEasy
@onready var btn_diff_normal: Button = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/DiffButtons/BtnDiffNormal
@onready var btn_diff_hard: Button = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/DiffButtons/BtnDiffHard
@onready var preset_option: OptionButton = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/PresetOption
@onready var btn_deploy: Button = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/ActionRow/BtnDeploy
@onready var btn_test_arena: Button = $Margin/RootVBox/Tabs/Despliegue/Columns/RightCol/ActionRow/BtnTestArena

# Tab 2: Forja 3-a-1
@onready var forge_equipped_label: Label = $Margin/RootVBox/Tabs/Forja/ForgeVBox/EquippedSummaryLabel
@onready var forge_fusion_vbox: VBoxContainer = $Margin/RootVBox/Tabs/Forja/ForgeVBox/FusionBox
@onready var forge_craft_grid: GridContainer = $Margin/RootVBox/Tabs/Forja/ForgeVBox/CraftButtons
@onready var forge_inv_vbox: VBoxContainer = $Margin/RootVBox/Tabs/Forja/ForgeVBox/InvScroll/InventoryList

# Tab 3: Maestría y Skins
@onready var mastery_stats_label: Label = $Margin/RootVBox/Tabs/Maestria/MasteryVBox/AccountStatsLabel
@onready var mastery_list_vbox: VBoxContainer = $Margin/RootVBox/Tabs/Maestria/MasteryVBox/MasteryScroll/MasteryList

# Tab 4: LAN Local (ENet + Autodescubrimiento UDP)
@onready var tab_lan: Control = get_node_or_null("Margin/RootVBox/Tabs/LAN Local") as Control
@onready var net_status_label: Label = $"Margin/RootVBox/Tabs/LAN Local/NetVBox/NetStatusLabel"
@onready var room_name_input: LineEdit = $"Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/HostCard/Margin/HostBox/RoomNameInput"
@onready var btn_host_zone: Button = $"Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/HostCard/Margin/HostBox/HostModeRow/BtnHostZone"
@onready var btn_host_horde: Button = $"Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/HostCard/Margin/HostBox/HostModeRow/BtnHostHorde"
@onready var btn_host_map01: Button = get_node_or_null("Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/HostCard/Margin/HostBox/HostMapRow/BtnHostMap01") as Button
@onready var btn_host_map02: Button = get_node_or_null("Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/HostCard/Margin/HostBox/HostMapRow/BtnHostMap02") as Button
@onready var btn_host_map03: Button = get_node_or_null("Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/HostCard/Margin/HostBox/HostMapRow/BtnHostMap03") as Button
@onready var host_port_input: LineEdit = $"Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/HostCard/Margin/HostBox/HostPortRow/HostPortInput"
@onready var lan_ip_label: Label = get_node_or_null("Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/HostCard/Margin/HostBox/LanIpRow/LanIpLabel") as Label
@onready var btn_copy_lan_ip: Button = get_node_or_null("Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/HostCard/Margin/HostBox/LanIpRow/BtnCopyLanIp") as Button
@onready var btn_host_create: Button = $"Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/HostCard/Margin/HostBox/HostActions/BtnHostCreate"
@onready var btn_disconnect: Button = $"Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/HostCard/Margin/HostBox/HostActions/BtnDisconnect"
@onready var btn_host_start: Button = $"Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/HostCard/Margin/HostBox/BtnHostStart"
@onready var btn_team_aetheris: Button = get_node_or_null("Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/HostCard/Margin/HostBox/TeamSelectRow/BtnTeamAetheris") as Button
@onready var btn_team_oxide: Button = get_node_or_null("Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/HostCard/Margin/HostBox/TeamSelectRow/BtnTeamOxide") as Button
@onready var net_roster_label: Label = $"Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/HostCard/Margin/HostBox/RosterList"
@onready var btn_refresh_lan: Button = $"Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/BrowserCard/Margin/BrowserBox/BrowserHeader/BtnRefreshLan"
@onready var lan_rooms_list: VBoxContainer = $"Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/BrowserCard/Margin/BrowserBox/LanRoomsScroll/LanRoomsList"
@onready var join_ip_input: LineEdit = $"Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/BrowserCard/Margin/BrowserBox/JoinIpRow/JoinIpInput"
@onready var join_port_input: LineEdit = $"Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/BrowserCard/Margin/BrowserBox/JoinIpRow/JoinPortInput"
@onready var btn_join: Button = $"Margin/RootVBox/Tabs/LAN Local/NetVBox/NetColumns/BrowserCard/Margin/BrowserBox/JoinIpRow/BtnJoin"

# Tab 5: Online Global (Supabase Realtime Relay + Lista Mundial de Salas)
@onready var tab_online: Control = get_node_or_null("Margin/RootVBox/Tabs/Online") as Control
@onready var online_status_label: Label = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineStatusLabel") as Label
@onready var online_room_name_input: LineEdit = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineColumns/OnlineHostCard/Margin/OnlineHostBox/OnlineRoomNameInput") as LineEdit
@onready var btn_online_zone: Button = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineColumns/OnlineHostCard/Margin/OnlineHostBox/OnlineModeRow/BtnOnlineZone") as Button
@onready var btn_online_horde: Button = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineColumns/OnlineHostCard/Margin/OnlineHostBox/OnlineModeRow/BtnOnlineHorde") as Button
@onready var btn_online_map01: Button = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineColumns/OnlineHostCard/Margin/OnlineHostBox/OnlineMapRow/BtnOnlineMap01") as Button
@onready var btn_online_map02: Button = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineColumns/OnlineHostCard/Margin/OnlineHostBox/OnlineMapRow/BtnOnlineMap02") as Button
@onready var btn_online_map03: Button = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineColumns/OnlineHostCard/Margin/OnlineHostBox/OnlineMapRow/BtnOnlineMap03") as Button
@onready var btn_online_host: Button = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineColumns/OnlineHostCard/Margin/OnlineHostBox/OnlineActions/BtnOnlineHost") as Button
@onready var btn_online_leave: Button = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineColumns/OnlineHostCard/Margin/OnlineHostBox/OnlineActions/BtnOnlineLeave") as Button
@onready var btn_online_start: Button = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineColumns/OnlineHostCard/Margin/OnlineHostBox/BtnOnlineStart") as Button
@onready var online_code_label: Label = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineColumns/OnlineHostCard/Margin/OnlineHostBox/OnlineCodeRow/OnlineCodeLabel") as Label
@onready var btn_copy_room_code: Button = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineColumns/OnlineHostCard/Margin/OnlineHostBox/OnlineCodeRow/BtnCopyRoomCode") as Button
@onready var btn_online_aetheris: Button = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineColumns/OnlineHostCard/Margin/OnlineHostBox/OnlineTeamRow/BtnOnlineAetheris") as Button
@onready var btn_online_oxide: Button = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineColumns/OnlineHostCard/Margin/OnlineHostBox/OnlineTeamRow/BtnOnlineOxide") as Button
@onready var online_roster_label: Label = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineColumns/OnlineHostCard/Margin/OnlineHostBox/OnlineRosterList") as Label
@onready var btn_refresh_online: Button = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineColumns/OnlineBrowserCard/Margin/OnlineBrowserBox/OnlineBrowserHeader/BtnRefreshOnline") as Button
@onready var online_rooms_list: VBoxContainer = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineColumns/OnlineBrowserCard/Margin/OnlineBrowserBox/OnlineRoomsScroll/OnlineRoomsList") as VBoxContainer
@onready var online_code_input: LineEdit = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineColumns/OnlineBrowserCard/Margin/OnlineBrowserBox/OnlineJoinCodeRow/OnlineCodeInput") as LineEdit
@onready var btn_join_by_code: Button = get_node_or_null("Margin/RootVBox/Tabs/Online/OnlineVBox/OnlineColumns/OnlineBrowserCard/Margin/OnlineBrowserBox/OnlineJoinCodeRow/BtnJoinByCode") as Button

# Tab 5: Perfil Seguro y Ranking
@onready var session_badge_label: Label = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/SessionBadgeLabel"
@onready var auth_form_box: VBoxContainer = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/AuthFormBox"
@onready var callsign_input: LineEdit = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/AuthFormBox/CallsignInput"
@onready var email_input: LineEdit = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/AuthFormBox/EmailInput"
@onready var password_input: LineEdit = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/AuthFormBox/PasswordInput"
@onready var btn_login: Button = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/AuthFormBox/AuthButtons/BtnLogin"
@onready var btn_register: Button = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/AuthFormBox/AuthButtons/BtnRegister"
@onready var logged_in_card: PanelContainer = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/LoggedInCard"
@onready var account_name_label: Label = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/LoggedInCard/Margin/CardVBox/AccountNameLabel"
@onready var account_level_bar: ProgressBar = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/LoggedInCard/Margin/CardVBox/AccountLevelBar"
@onready var account_stats_summary: Label = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/LoggedInCard/Margin/CardVBox/AccountStatsSummary"
@onready var migrate_cloud_box: VBoxContainer = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/LoggedInCard/Margin/CardVBox/MigrateCloudBox"
@onready var migrate_email_input: LineEdit = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/LoggedInCard/Margin/CardVBox/MigrateCloudBox/MigrateEmailInput"
@onready var migrate_password_input: LineEdit = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/LoggedInCard/Margin/CardVBox/MigrateCloudBox/MigrateRow/MigratePasswordInput"
@onready var btn_migrate_cloud: Button = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/LoggedInCard/Margin/CardVBox/MigrateCloudBox/MigrateRow/BtnMigrateCloud"
@onready var verify_email_box: VBoxContainer = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/LoggedInCard/Margin/CardVBox/VerifyEmailBox"
@onready var verify_email_input: LineEdit = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/LoggedInCard/Margin/CardVBox/VerifyEmailBox/VerifyEmailRow/VerifyEmailInput"
@onready var btn_send_otp: Button = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/LoggedInCard/Margin/CardVBox/VerifyEmailBox/VerifyEmailRow/BtnSendOtp"
@onready var verify_otp_input: LineEdit = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/LoggedInCard/Margin/CardVBox/VerifyEmailBox/VerifyOtpRow/VerifyOtpInput"
@onready var btn_claim_reward: Button = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/LoggedInCard/Margin/CardVBox/VerifyEmailBox/VerifyOtpRow/BtnClaimReward"
@onready var email_verified_badge: Label = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/LoggedInCard/Margin/CardVBox/EmailVerifiedBadge"
@onready var btn_logout: Button = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/AuthCol/LoggedInCard/Margin/CardVBox/BtnLogout"
@onready var btn_show_rank_view: Button = get_node_or_null("Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/RankCol/RankHeader/BtnShowRankView") as Button
@onready var btn_show_history_view: Button = get_node_or_null("Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/RankCol/RankHeader/BtnShowHistoryView") as Button
@onready var rank_board_option: OptionButton = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/RankCol/RankHeader/RankBoardOption"
@onready var btn_refresh_rank: Button = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/RankCol/RankHeader/BtnRefreshRank"
@onready var rank_scroll: ScrollContainer = get_node_or_null("Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/RankCol/RankScroll") as ScrollContainer
@onready var rank_list_vbox: VBoxContainer = $"Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/RankCol/RankScroll/RankList"
@onready var history_scroll: ScrollContainer = get_node_or_null("Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/RankCol/HistoryScroll") as ScrollContainer
@onready var history_list_vbox: VBoxContainer = get_node_or_null("Margin/RootVBox/Tabs/Perfil y Ranking/ProfileCols/RankCol/HistoryScroll/HistoryList") as VBoxContainer

# Tab 6: Novedades y Ruta
@onready var tab_news: Control = get_node_or_null("Margin/RootVBox/Tabs/Novedades") as Control
@onready var btn_refresh_news: Button = get_node_or_null("Margin/RootVBox/Tabs/Novedades/NewsCols/ChangelogCol/ChangelogHeader/BtnRefreshNews") as Button
@onready var changelog_rich_text: RichTextLabel = get_node_or_null("Margin/RootVBox/Tabs/Novedades/NewsCols/ChangelogCol/ChangelogPanel/Margin/ChangelogRichText") as RichTextLabel
@onready var roadmap_rich_text: RichTextLabel = get_node_or_null("Margin/RootVBox/Tabs/Novedades/NewsCols/RoadmapCol/RoadmapPanel/Margin/RoadmapRichText") as RichTextLabel

# Tab 7: Créditos (+210 líneas con Auto-Scroll)
@onready var tab_credits: Control = get_node_or_null("Margin/RootVBox/Tabs/Créditos") as Control
@onready var btn_credits_auto_scroll: Button = get_node_or_null("Margin/RootVBox/Tabs/Créditos/CreditsVBox/CreditsHeader/BtnCreditsAutoScroll") as Button
@onready var btn_credits_reset: Button = get_node_or_null("Margin/RootVBox/Tabs/Créditos/CreditsVBox/CreditsHeader/BtnCreditsReset") as Button
@onready var credits_scroll: ScrollContainer = get_node_or_null("Margin/RootVBox/Tabs/Créditos/CreditsVBox/CreditsPanel/Margin/CreditsScroll") as ScrollContainer
@onready var credits_rich_text: RichTextLabel = get_node_or_null("Margin/RootVBox/Tabs/Créditos/CreditsVBox/CreditsPanel/Margin/CreditsScroll/CreditsRichText") as RichTextLabel

var _syncing_ui: bool = false
var _preview_op_id: String = "vektor"
var _inspect_mode: String = "operator"
var _credits_auto_scroll: bool = true
var _credits_scroll_pos: float = 0.0
var _last_credits_scroll_int: int = 0
var _showing_history_view: bool = false
var _rebuilding_daily_missions: bool = false


func _ready() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_preview_op_id = str(SaveManager.profile.get("selected_operator", "vektor"))

	_populate_selectors()
	_populate_craft_buttons()
	_connect_signals()
	_apply_safe_area_margins()
	_refresh_news_and_roadmap()
	_populate_credits()
	_refresh_all()

	AudioManager.play_music(&"lobby")
	_sync_music_button()
	NetworkManager.start_lan_discovery()
	if AuthService.is_remote_enabled():
		AuthService.fetch_cloud_leaderboard("zone_control")
		NetworkManager.refresh_online_rooms()


func _exit_tree() -> void:
	NetworkManager.stop_lan_discovery()


func _populate_selectors() -> void:
	preset_option.clear()
	preset_option.add_item("Gráficos: BAJO (iGPU / Android)", SettingsManager.QualityPreset.LOW)
	preset_option.add_item("Gráficos: MEDIO (60 FPS Intel UHD)", SettingsManager.QualityPreset.MEDIUM)
	preset_option.add_item("Gráficos: ALTO (100% Escala 3D)", SettingsManager.QualityPreset.HIGH)

	if rank_board_option:
		rank_board_option.clear()
		rank_board_option.add_item("Control de Zona 4v4", 0)
		rank_board_option.add_item("Modo Horda PvE", 1)


func _populate_craft_buttons() -> void:
	for child in forge_craft_grid.get_children():
		child.queue_free()

	for mod_id in SaveManager.MODULE_TEMPLATES.keys():
		var tpl: GearModuleData = SaveManager.MODULE_TEMPLATES[mod_id]
		var btn: Button = Button.new()
		btn.text = "+ %s (150 Cr)" % tpl.display_name
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_on_craft_module.bind(str(mod_id)))
		forge_craft_grid.add_child(btn)


func _connect_signals() -> void:
	btn_lobby_music.pressed.connect(_on_toggle_lobby_music)
	btn_view_agent.pressed.connect(func() -> void: _set_inspect_mode("operator"))
	btn_view_weapon.pressed.connect(func() -> void: _set_inspect_mode("weapon"))

	if btn_map_sector01:
		btn_map_sector01.pressed.connect(func() -> void: _set_match_map("arena_sector_01"))
	if btn_map_sector02:
		btn_map_sector02.pressed.connect(func() -> void: _set_match_map("arena_sector_02"))
	if btn_map_sector03:
		btn_map_sector03.pressed.connect(func() -> void: _set_match_map("arena_sector_03"))
	if btn_host_map01:
		btn_host_map01.pressed.connect(func() -> void: _set_match_map("arena_sector_01"))
	if btn_host_map02:
		btn_host_map02.pressed.connect(func() -> void: _set_match_map("arena_sector_02"))
	if btn_host_map03:
		btn_host_map03.pressed.connect(func() -> void: _set_match_map("arena_sector_03"))
	if btn_online_map01:
		btn_online_map01.pressed.connect(func() -> void: _set_match_map("arena_sector_01"))
	if btn_online_map02:
		btn_online_map02.pressed.connect(func() -> void: _set_match_map("arena_sector_02"))
	if btn_online_map03:
		btn_online_map03.pressed.connect(func() -> void: _set_match_map("arena_sector_03"))
	btn_mode_zone.pressed.connect(func() -> void: _set_match_mode("zone_control"))
	btn_mode_horde.pressed.connect(func() -> void: _set_match_mode("horde"))
	btn_host_zone.pressed.connect(func() -> void: _set_match_mode("zone_control"))
	btn_host_horde.pressed.connect(func() -> void: _set_match_mode("horde"))
	if btn_online_zone:
		btn_online_zone.pressed.connect(func() -> void: _set_match_mode("zone_control"))
	if btn_online_horde:
		btn_online_horde.pressed.connect(func() -> void: _set_match_mode("horde"))

	btn_diff_easy.pressed.connect(func() -> void: _set_difficulty("easy"))
	btn_diff_normal.pressed.connect(func() -> void: _set_difficulty("normal"))
	btn_diff_hard.pressed.connect(func() -> void: _set_difficulty("hard"))

	preset_option.item_selected.connect(_on_preset_selected)
	btn_deploy.pressed.connect(_on_deploy_pressed)
	btn_test_arena.pressed.connect(_on_test_arena_pressed)

	btn_host_create.pressed.connect(_on_host_create_pressed)
	btn_host_start.pressed.connect(_on_host_start_pressed)
	if btn_team_aetheris:
		btn_team_aetheris.pressed.connect(func() -> void: _on_select_lan_team(0))
	if btn_team_oxide:
		btn_team_oxide.pressed.connect(func() -> void: _on_select_lan_team(1))
	btn_join.pressed.connect(_on_join_pressed)
	btn_disconnect.pressed.connect(_on_disconnect_pressed)
	btn_refresh_lan.pressed.connect(_on_refresh_lan_pressed)
	if btn_copy_lan_ip:
		btn_copy_lan_ip.pressed.connect(_on_copy_lan_ip_pressed)

	if btn_online_host:
		btn_online_host.pressed.connect(_on_online_host_pressed)
	if btn_online_leave:
		btn_online_leave.pressed.connect(_on_disconnect_pressed)
	if btn_online_start:
		btn_online_start.pressed.connect(_on_host_start_pressed)
	if btn_copy_room_code:
		btn_copy_room_code.pressed.connect(_on_copy_room_code_pressed)
	if btn_online_aetheris:
		btn_online_aetheris.pressed.connect(func() -> void: _on_select_lan_team(0))
	if btn_online_oxide:
		btn_online_oxide.pressed.connect(func() -> void: _on_select_lan_team(1))
	if btn_refresh_online:
		btn_refresh_online.pressed.connect(_on_refresh_online_pressed)
	if btn_join_by_code:
		btn_join_by_code.pressed.connect(_on_join_by_code_pressed)

	NetworkManager.connection_status_changed.connect(_on_net_status_changed)
	NetworkManager.roster_updated.connect(_on_net_roster_updated)
	NetworkManager.lan_rooms_updated.connect(_on_lan_rooms_updated)
	NetworkManager.online_rooms_updated.connect(_on_online_rooms_updated)

	if btn_login:
		btn_login.pressed.connect(_on_login_pressed)
	if btn_register:
		btn_register.pressed.connect(_on_register_pressed)
	if btn_migrate_cloud:
		btn_migrate_cloud.pressed.connect(_on_migrate_cloud_pressed)
	if btn_send_otp:
		btn_send_otp.pressed.connect(_on_send_otp_pressed)
	if btn_claim_reward:
		btn_claim_reward.pressed.connect(_on_claim_reward_pressed)
	if btn_logout:
		btn_logout.pressed.connect(_on_logout_pressed)
	if btn_show_rank_view:
		btn_show_rank_view.pressed.connect(func() -> void: _set_profile_right_view(false))
	if btn_show_history_view:
		btn_show_history_view.pressed.connect(func() -> void: _set_profile_right_view(true))
	if rank_board_option:
		rank_board_option.item_selected.connect(_on_rank_board_selected)
	if btn_refresh_rank:
		btn_refresh_rank.pressed.connect(_on_refresh_rank_pressed)
	if btn_refresh_news:
		btn_refresh_news.pressed.connect(_on_refresh_news_pressed)
	if btn_credits_auto_scroll:
		btn_credits_auto_scroll.pressed.connect(_on_toggle_credits_scroll)
	if btn_credits_reset:
		btn_credits_reset.pressed.connect(_on_reset_credits_scroll)
	if tabs:
		tabs.tab_changed.connect(_on_main_tab_changed)

	AuthService.auth_state_changed.connect(func(_s: Dictionary) -> void: _refresh_all())
	AuthService.auth_request_finished.connect(_on_auth_request_finished)
	AuthService.leaderboard_updated.connect(_rebuild_leaderboard_tab)
	SaveManager.daily_missions_updated.connect(_rebuild_daily_missions_card)


func _apply_safe_area_margins() -> void:
	if root_margin == null:
		return
	if not OS.has_feature("mobile"):
		root_margin.add_theme_constant_override("margin_left", 18)
		root_margin.add_theme_constant_override("margin_top", 14)
		root_margin.add_theme_constant_override("margin_right", 18)
		root_margin.add_theme_constant_override("margin_bottom", 14)
		return

	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var screen_sz: Vector2i = DisplayServer.screen_get_size()
	if screen_sz.x <= 0 or screen_sz.y <= 0 or safe.size.x <= 0 or safe.size.y <= 0:
		return
	var vp_size: Vector2 = get_viewport_rect().size
	var scale_x: float = vp_size.x / float(screen_sz.x)
	var scale_y: float = vp_size.y / float(screen_sz.y)
	var pad_l: int = clampi(int(round(float(maxi(safe.position.x, 0)) * scale_x)) + 12, 18, 96)
	var pad_t: int = clampi(int(round(float(maxi(safe.position.y, 0)) * scale_y)) + 8, 14, 64)
	var pad_r: int = clampi(int(round(float(maxi(screen_sz.x - safe.end.x, 0)) * scale_x)) + 12, 18, 96)
	var pad_b: int = clampi(int(round(float(maxi(screen_sz.y - safe.end.y, 0)) * scale_y)) + 8, 14, 64)
	root_margin.add_theme_constant_override("margin_left", pad_l)
	root_margin.add_theme_constant_override("margin_top", pad_t)
	root_margin.add_theme_constant_override("margin_right", pad_r)
	root_margin.add_theme_constant_override("margin_bottom", pad_b)


func _refresh_all() -> void:
	_syncing_ui = true
	var p: Dictionary = SaveManager.profile
	var acc_lvl: int = int(p.get("account_level", 1))
	var acc_xp: int = int(p.get("account_xp", 0))
	var req_xp: int = SaveManager.get_xp_required_for_level(acc_lvl)
	var credits: int = int(p.get("credits", 0))
	var scrap: int = int(p.get("scrap_parts", 0))
	var sel_op: OperatorData = SaveManager.get_selected_operator_resource()
	var callsign_now: String = str(p.get("player_callsign", "Vanguard-01"))
	var eq_title: String = SaveManager.get_equipped_title()
	var title_suffix: String = (" «%s»" % eq_title) if not eq_title.is_empty() else ""

	profile_bar_label.text = "%s%s  •  Nv %d (%d/%d XP)  •  %s" % [
		callsign_now,
		title_suffix,
		acc_lvl,
		acc_xp,
		req_xp,
		sel_op.display_name.to_upper(),
	]
	if header_xp_bar:
		header_xp_bar.max_value = maxf(float(req_xp), 1.0)
		header_xp_bar.value = float(acc_xp)
	if header_credits_label:
		header_credits_label.text = str(credits)
	if header_scrap_label:
		header_scrap_label.text = str(scrap)

	var s: Dictionary = AuthService.current_session
	var is_cloud_ok: bool = bool(s.get("cloud_synced", false)) and AuthService.is_remote_enabled()
	var is_online_guest: bool = AuthService.is_remote_enabled() and not is_cloud_ok
	if cloud_pill_icon and cloud_pill_label:
		if is_cloud_ok:
			cloud_pill_icon.texture = ICON_CLOUD_OK
			cloud_pill_icon.modulate = Color(0.32, 0.96, 0.62)
			cloud_pill_label.text = "Sincronizado"
			cloud_pill_label.modulate = Color(0.32, 0.96, 0.62)
		elif is_online_guest:
			cloud_pill_icon.texture = ICON_CLOUD_OK
			cloud_pill_icon.modulate = Color(0.32, 0.88, 1.0)
			cloud_pill_label.text = "Nube lista"
			cloud_pill_label.modulate = Color(0.32, 0.88, 1.0)
		else:
			cloud_pill_icon.texture = ICON_CLOUD_OFF
			cloud_pill_icon.modulate = Color(1.0, 0.72, 0.28)
			cloud_pill_label.text = "Offline"
			cloud_pill_label.modulate = Color(1.0, 0.72, 0.28)

	if room_name_input and room_name_input.text.strip_edges().is_empty():
		room_name_input.text = "Sala de %s" % callsign_now
	if online_room_name_input and online_room_name_input.text.strip_edges().is_empty():
		online_room_name_input.text = "Sala Online de %s" % callsign_now

	preset_option.select(clampi(SettingsManager.current_preset, 0, 2))
	_syncing_ui = false

	_refresh_mode_and_diff_buttons()
	_rebuild_operator_cards()
	_rebuild_daily_missions_card()
	_refresh_operator_showcase()
	_rebuild_forge_tab()
	_rebuild_mastery_tab()
	_refresh_net_ui()
	_rebuild_lan_rooms_list(NetworkManager.get_discovered_lan_rooms())
	_refresh_online_ui()
	_rebuild_online_rooms_list(NetworkManager.get_cached_online_rooms())
	_refresh_profile_auth_ui()
	_rebuild_leaderboard_tab()
	_sync_music_button()


func _refresh_mode_and_diff_buttons() -> void:
	var is_horde: bool = SaveManager.active_match_mode == "horde"
	btn_mode_zone.modulate = Color(0.32, 0.9, 1.0) if not is_horde else Color(0.75, 0.8, 0.86)
	btn_mode_horde.modulate = Color(1.0, 0.65, 0.25) if is_horde else Color(0.75, 0.8, 0.86)
	btn_host_zone.modulate = btn_mode_zone.modulate
	btn_host_horde.modulate = btn_mode_horde.modulate
	if btn_online_zone:
		btn_online_zone.modulate = btn_mode_zone.modulate
	if btn_online_horde:
		btn_online_horde.modulate = btn_mode_horde.modulate

	var active_map: String = SaveManager.active_map_id
	var inactive_map_col: Color = Color(0.75, 0.8, 0.86)
	var col_s1: Color = Color(0.32, 0.92, 1.0) if active_map == "arena_sector_01" else inactive_map_col
	var col_s2: Color = Color(1.0, 0.56, 0.22) if active_map == "arena_sector_02" else inactive_map_col
	var col_s3: Color = Color(0.35, 0.96, 0.72) if active_map == "arena_sector_03" else inactive_map_col
	if btn_map_sector01:
		btn_map_sector01.modulate = col_s1
	if btn_map_sector02:
		btn_map_sector02.modulate = col_s2
	if btn_map_sector03:
		btn_map_sector03.modulate = col_s3
	if btn_host_map01:
		btn_host_map01.modulate = col_s1
	if btn_host_map02:
		btn_host_map02.modulate = col_s2
	if btn_host_map03:
		btn_host_map03.modulate = col_s3
	if btn_online_map01:
		btn_online_map01.modulate = col_s1
	if btn_online_map02:
		btn_online_map02.modulate = col_s2
	if btn_online_map03:
		btn_online_map03.modulate = col_s3

	var diff: int = SaveManager.get_bot_difficulty_enum()
	btn_diff_easy.modulate = Color(0.35, 0.95, 0.6) if diff == 0 else Color(0.72, 0.78, 0.84)
	btn_diff_normal.modulate = Color(0.32, 0.9, 1.0) if diff == 1 else Color(0.72, 0.78, 0.84)
	btn_diff_hard.modulate = Color(1.0, 0.45, 0.3) if diff == 2 else Color(0.72, 0.78, 0.84)

	btn_view_agent.modulate = Color(0.35, 0.92, 1.0) if _inspect_mode == "operator" else Color(0.75, 0.8, 0.86)
	btn_view_weapon.modulate = Color(1.0, 0.78, 0.3) if _inspect_mode == "weapon" else Color(0.75, 0.8, 0.86)


func _rebuild_operator_cards() -> void:
	for child in operator_list_vbox.get_children():
		child.queue_free()

	var selected_id: String = str(SaveManager.profile.get("selected_operator", "vektor"))
	var acc_lvl: int = int(SaveManager.profile.get("account_level", 1))

	for op_id in OPERATOR_ORDER:
		var op: OperatorData = SaveManager.OPERATOR_RESOURCES.get(op_id, null)
		if op == null:
			continue
		var unlocked: bool = SaveManager.is_operator_unlocked(op_id)
		var is_sel: bool = (op_id == selected_id)
		var is_previewed: bool = (op_id == _preview_op_id)
		var faction_txt: String = "AETHERIS" if op.faction == OperatorData.Faction.AETHERIS else "OXIDE"
		var role_txt: String = ROLE_LABELS.get(op.role, "Agente")

		var card: VBoxContainer = VBoxContainer.new()
		card.add_theme_constant_override("separation", 4)

		var panel_style: StyleBoxFlat = StyleBoxFlat.new()
		panel_style.bg_color = Color(0.08, 0.14, 0.23, 0.96) if is_previewed else Color(0.05, 0.085, 0.145, 0.88)
		panel_style.border_width_left = 4
		panel_style.border_width_top = 1
		panel_style.border_width_right = 1
		panel_style.border_width_bottom = 1
		panel_style.border_color = op.accent_color if (is_previewed or is_sel) else op.accent_color.darkened(0.45)
		panel_style.set_corner_radius_all(6)
		panel_style.content_margin_left = 10.0
		panel_style.content_margin_top = 6.0
		panel_style.content_margin_right = 10.0
		panel_style.content_margin_bottom = 6.0

		var main_btn: Button = Button.new()
		main_btn.custom_minimum_size = Vector2(0, 56)
		main_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		main_btn.expand_icon = false
		main_btn.icon = ROLE_ICONS.get(op.role, null) if unlocked else ICON_LOCK
		main_btn.add_theme_stylebox_override("normal", panel_style)
		var badge: String = "ACTIVO" if is_sel else ("LISTO" if unlocked else "BLOQUEADO")
		main_btn.text = " %s  [%s]\n %s • %s" % [op.display_name.to_upper(), badge, role_txt, faction_txt]
		main_btn.modulate = Color.WHITE if (is_previewed or unlocked) else Color(0.74, 0.78, 0.84)
		main_btn.pressed.connect(_on_operator_card_clicked.bind(op_id))
		card.add_child(main_btn)

		if not unlocked:
			var unlock_btn: Button = Button.new()
			unlock_btn.custom_minimum_size = Vector2(0, 26)
			if acc_lvl >= op.unlock_account_level:
				unlock_btn.text = "Desbloquear gratis (Nivel %d)" % op.unlock_account_level
			else:
				unlock_btn.text = "Desbloquear (%d Cr o Nivel %d)" % [op.unlock_credits_cost, op.unlock_account_level]
			unlock_btn.modulate = Color(1.0, 0.84, 0.36)
			unlock_btn.pressed.connect(_on_unlock_operator.bind(op_id))
			card.add_child(unlock_btn)

		operator_list_vbox.add_child(card)


func _rebuild_daily_missions_card() -> void:
	if daily_missions_list_vbox == null or _rebuilding_daily_missions:
		return
	_rebuilding_daily_missions = true
	for child in daily_missions_list_vbox.get_children():
		child.queue_free()

	var dm: Dictionary = SaveManager.get_daily_missions()
	var date_str: String = str(dm.get("date", ""))
	var contracts: Array = dm.get("contracts", []) as Array
	var done_count: int = 0
	for c_var in contracts:
		if c_var is Dictionary and bool((c_var as Dictionary).get("completed", false)):
			done_count += 1

	if daily_missions_progress_label:
		daily_missions_progress_label.text = "%d/3 • Hoy" % done_count
		daily_missions_progress_label.modulate = Color(0.35, 0.96, 0.62) if done_count >= 3 else Color(0.65, 0.88, 0.98)
		daily_missions_progress_label.tooltip_text = "Contratos rotativos del %s (se reinician cada día)" % date_str

	for c_var in contracts:
		if not (c_var is Dictionary):
			continue
		var c: Dictionary = c_var as Dictionary
		var title: String = str(c.get("title", "Contrato"))
		var desc: String = str(c.get("description", ""))
		var prog: int = int(c.get("progress", 0))
		var target: int = maxi(int(c.get("target", 1)), 1)
		var completed: bool = bool(c.get("completed", false))
		var rew_c: int = int(c.get("reward_credits", 0))
		var rew_s: int = int(c.get("reward_scrap", 0))

		var row: VBoxContainer = VBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		row.tooltip_text = "%s\nRecompensa: +%d Créditos, +%d Chatarra" % [desc, rew_c, rew_s]

		var top: HBoxContainer = HBoxContainer.new()
		top.add_theme_constant_override("separation", 6)

		var title_lbl: Label = Label.new()
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title_lbl.add_theme_font_size_override("font_size", 11)
		title_lbl.text = ("✓ " if completed else "• ") + title
		title_lbl.modulate = Color(0.42, 0.96, 0.66) if completed else Color(0.90, 0.95, 1.0)
		title_lbl.tooltip_text = row.tooltip_text
		top.add_child(title_lbl)

		var count_lbl: Label = Label.new()
		count_lbl.add_theme_font_size_override("font_size", 11)
		count_lbl.text = "%d/%d" % [mini(prog, target), target]
		count_lbl.modulate = Color(0.42, 0.96, 0.66) if completed else Color(0.62, 0.88, 1.0)
		top.add_child(count_lbl)
		row.add_child(top)

		var bottom: HBoxContainer = HBoxContainer.new()
		bottom.add_theme_constant_override("separation", 6)

		var bar: ProgressBar = ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 6)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.show_percentage = false
		bar.max_value = float(target)
		bar.value = float(mini(prog, target))
		var fill_style: StyleBoxFlat = StyleBoxFlat.new()
		fill_style.bg_color = Color(0.28, 0.92, 0.56) if completed else Color(0.24, 0.80, 1.0)
		fill_style.set_corner_radius_all(3)
		bar.add_theme_stylebox_override("fill", fill_style)
		bottom.add_child(bar)

		var rew_lbl: Label = Label.new()
		rew_lbl.add_theme_font_size_override("font_size", 10)
		rew_lbl.text = "COMPLETADA" if completed else "+%d Cr • +%d Ch" % [rew_c, rew_s]
		rew_lbl.modulate = Color(0.42, 0.96, 0.66) if completed else Color(1.0, 0.84, 0.36)
		bottom.add_child(rew_lbl)
		row.add_child(bottom)

		daily_missions_list_vbox.add_child(row)
	_rebuilding_daily_missions = false


func _refresh_operator_showcase() -> void:
	var op: OperatorData = SaveManager.OPERATOR_RESOURCES.get(_preview_op_id, SaveManager.get_selected_operator_resource())
	if op == null:
		return

	if preview_3d:
		preview_3d.show_operator(op)
		preview_3d.set_inspect_mode(_inspect_mode)

	var weapon: WeaponData = op.primary_weapon
	var ability: AbilityData = op.core_ability
	var faction_txt: String = "AETHERIS" if op.faction == OperatorData.Faction.AETHERIS else "OXIDE"
	var role_txt: String = ROLE_LABELS.get(op.role, "Agente").to_upper()

	op_header_label.text = "%s — %s (%s)" % [op.display_name.to_upper(), role_txt, faction_txt]
	op_header_label.modulate = op.accent_color.lerp(Color.WHITE, 0.4)

	if ability:
		op_ability_label.text = "[Q] %s (Coste %d • +%.1f/s • +%.1f/100 dmg): %s" % [
			ability.display_name,
			int(ability.core_energy_cost),
			ability.passive_core_per_sec,
			ability.core_energy_per_damage * 100.0,
			ability.description,
		]

	if preview_caption_label:
		var w_name: String = weapon.display_name if weapon else "-"
		var a_name: String = ability.display_name if ability else "-"
		preview_caption_label.text = "%s  •  %s  •  %s" % [op.display_name.to_upper(), w_name, a_name]

	# Barras gráficas de estadísticas
	var dps: float = 120.0
	if weapon:
		dps = weapon.damage_per_pellet * float(weapon.pellets_per_shot) * (weapon.rounds_per_minute / 60.0)
	var core_cost: float = ability.core_energy_cost if ability else 100.0

	stat_hp_lbl.text = "Vida: %d HP" % int(op.max_health)
	stat_hp_bar.value = op.max_health
	stat_spd_lbl.text = "Movilidad: %.1f" % op.sprint_speed
	stat_spd_bar.value = op.sprint_speed
	stat_dps_lbl.text = "Potencia: %d DPS" % int(round(dps))
	stat_dps_bar.value = minf(dps, stat_dps_bar.max_value)
	stat_core_lbl.text = "Coste Núcleo: %d" % int(core_cost)
	stat_core_bar.value = core_cost

	var mods: Dictionary = SaveManager.get_equipped_modifiers(str(op.id))
	modules_bonus_label.text = "Módulos: +%d%% Vida | +%d%% Reg. | +%d%% Recarga | +%d%% Núcleo | -%d%% Disp." % [
		int(round(float(mods.get("max_health_bonus_pct", 0.0)) * 100.0)),
		int(round(float(mods.get("health_regen_bonus_pct", 0.0)) * 100.0)),
		int(round(float(mods.get("reload_speed_bonus_pct", 0.0)) * 100.0)),
		int(round(float(mods.get("core_gain_bonus_pct", 0.0)) * 100.0)),
		int(round(float(mods.get("spread_reduction_pct", 0.0)) * 100.0)),
	]


func _on_operator_card_clicked(op_id: String) -> void:
	_preview_op_id = op_id
	if SaveManager.is_operator_unlocked(op_id):
		SaveManager.select_operator(op_id)
		NetworkManager.update_local_host_settings()
		_set_feedback("Agente activo: %s" % op_id.to_upper(), Color(0.32, 0.92, 1.0))
	else:
		_set_feedback("Vista previa 3D de %s (desbloquéalo por Nivel o Créditos)." % op_id.to_upper(), Color(1.0, 0.82, 0.32))
	_refresh_all()


func _set_inspect_mode(mode: String) -> void:
	_inspect_mode = mode
	_refresh_mode_and_diff_buttons()
	if preview_3d:
		preview_3d.set_inspect_mode(mode)


func _on_toggle_lobby_music() -> void:
	AudioManager.set_music_paused(not AudioManager.is_music_paused())
	_sync_music_button()


func _sync_music_button() -> void:
	if btn_lobby_music == null:
		return
	var paused: bool = AudioManager.is_music_paused()
	btn_lobby_music.icon = ICON_AUDIO_OFF if paused else ICON_AUDIO_ON
	btn_lobby_music.text = "Pausa" if paused else "Música"
	btn_lobby_music.modulate = Color(1.0, 0.68, 0.35) if paused else Color(0.35, 0.92, 1.0)


func _set_match_map(map_id: String) -> void:
	SaveManager.active_map_id = map_id if SaveManager.MAP_REGISTRY.has(map_id) else "arena_sector_01"
	NetworkManager.update_local_host_settings()
	_refresh_mode_and_diff_buttons()
	var minfo: Dictionary = SaveManager.get_map_info(SaveManager.active_map_id)
	var map_col: Color = Color(0.32, 0.92, 1.0)
	if SaveManager.active_map_id == "arena_sector_02":
		map_col = Color(1.0, 0.65, 0.25)
	elif SaveManager.active_map_id == "arena_sector_03":
		map_col = Color(0.35, 0.96, 0.72)
	_set_feedback("Mapa seleccionado: %s" % str(minfo.get("name", "ARENA SECTOR 01")), map_col)


func _set_match_mode(mode_str: String) -> void:
	SaveManager.active_match_mode = mode_str
	NetworkManager.update_local_host_settings()
	_refresh_mode_and_diff_buttons()


func _set_difficulty(diff_str: String) -> void:
	SaveManager.set_bot_difficulty(diff_str)
	NetworkManager.update_local_host_settings()
	_refresh_mode_and_diff_buttons()


func _on_preset_selected(index: int) -> void:
	if _syncing_ui:
		return
	SettingsManager.apply_preset(preset_option.get_item_id(index))


func _on_deploy_pressed() -> void:
	if NetworkManager.is_networked():
		NetworkManager.disconnect_network()
	get_tree().change_scene_to_file("res://scenes/main/match_bootstrap.tscn")


func _on_test_arena_pressed() -> void:
	if NetworkManager.is_networked():
		NetworkManager.disconnect_network()
	get_tree().change_scene_to_file("res://scenes/maps/test_arena.tscn")


# ===========================================================================
# Forja 3-a-1 y Maestría
# ===========================================================================
func _rebuild_forge_tab() -> void:
	var sel_id: String = str(SaveManager.profile.get("selected_operator", "vektor"))
	var loadouts: Dictionary = SaveManager.profile.get("equipped_loadouts", {})
	var op_slots: Dictionary = loadouts.get(sel_id, {})
	var mods: Dictionary = SaveManager.get_equipped_modifiers(sel_id)

	forge_equipped_label.text = "Módulos equipados en %s — +%d%% Vida | +%d%% Reg. Vida | +%d%% Recarga | +%d%% Núcleo | -%d%% Dispersión" % [
		sel_id.to_upper(),
		int(round(float(mods.get("max_health_bonus_pct", 0.0)) * 100.0)),
		int(round(float(mods.get("health_regen_bonus_pct", 0.0)) * 100.0)),
		int(round(float(mods.get("reload_speed_bonus_pct", 0.0)) * 100.0)),
		int(round(float(mods.get("core_gain_bonus_pct", 0.0)) * 100.0)),
		int(round(float(mods.get("spread_reduction_pct", 0.0)) * 100.0)),
	]

	for child in forge_fusion_vbox.get_children():
		child.queue_free()

	var inv: Array = SaveManager.profile.get("gear_inventory", [])
	var groups: Dictionary = {}
	for item in inv:
		if not (item is Dictionary):
			continue
		var d: Dictionary = item as Dictionary
		var tier: int = int(d.get("star_tier", 1))
		if tier >= 6:
			continue
		var key: String = "%s|%d" % [str(d.get("module_id", "")), tier]
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(str(d.get("uid", "")))

	var any_fusion: bool = false
	for k in groups.keys():
		var uids_arr: Array = groups[k]
		if uids_arr.size() >= 3:
			any_fusion = true
			var parts: PackedStringArray = str(k).split("|")
			var mid: String = parts[0]
			var tier: int = int(parts[1])
			var tpl: GearModuleData = SaveManager.MODULE_TEMPLATES.get(mid, null)
			var mname: String = tpl.display_name if tpl else mid
			var three_uids: Array[String] = [str(uids_arr[0]), str(uids_arr[1]), str(uids_arr[2])]

			var fbtn: Button = Button.new()
			fbtn.text = "FUSIONAR 3-a-1 (100%%): 3× %s (%d★) → %d★" % [mname, tier, tier + 1]
			fbtn.modulate = Color(0.35, 0.95, 0.65)
			fbtn.pressed.connect(_on_fuse_modules.bind(three_uids))
			forge_fusion_vbox.add_child(fbtn)

	if not any_fusion:
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "Reúne 3 módulos idénticos del mismo nivel de ★ para fusionarlos con 100 % de éxito."
		empty_lbl.modulate = Color(0.75, 0.82, 0.88)
		forge_fusion_vbox.add_child(empty_lbl)

	for child in forge_inv_vbox.get_children():
		child.queue_free()

	for item in inv:
		if not (item is Dictionary):
			continue
		var d: Dictionary = item as Dictionary
		var uid: String = str(d.get("uid", ""))
		var mid: String = str(d.get("module_id", ""))
		var tier: int = int(d.get("star_tier", 1))
		var tpl: GearModuleData = SaveManager.MODULE_TEMPLATES.get(mid, null)
		if tpl == null:
			continue
		var slot_name: String = SaveManager.SLOT_NAMES.get(tpl.slot, "CORE")
		var is_eq: bool = str(op_slots.get(slot_name, "")) == uid

		var row: HBoxContainer = HBoxContainer.new()
		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "[%s] %s — %d★" % [slot_name, tpl.display_name, tier]
		row.add_child(lbl)

		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(140, 28)
		btn.text = "Equipado" if is_eq else "Equipar"
		btn.disabled = is_eq
		btn.pressed.connect(_on_equip_module.bind(uid))
		row.add_child(btn)
		forge_inv_vbox.add_child(row)


func _rebuild_mastery_tab() -> void:
	var stats: Dictionary = SaveManager.profile.get("stats", {})
	var eq_title: String = SaveManager.get_equipped_title()
	var title_info: String = ("  |  Título activo: «%s»" % eq_title) if not eq_title.is_empty() else ""
	mastery_stats_label.text = "Partidas: %d  |  Victorias Zona: %d  |  Mejor Horda: %d / 20%s" % [
		int(stats.get("total_matches", 0)),
		int(stats.get("zone_control_wins", 0)),
		int(stats.get("highest_horde_wave", 0)),
		title_info,
	]

	for child in mastery_list_vbox.get_children():
		child.queue_free()

	var mastery_map: Dictionary = SaveManager.profile.get("operator_mastery", {})
	for op_id in OPERATOR_ORDER:
		var op: OperatorData = SaveManager.OPERATOR_RESOURCES.get(op_id, null)
		var m: Dictionary = mastery_map.get(op_id, {})
		if op == null:
			continue
		var prog: Dictionary = SaveManager.get_operator_mastery_progress(op_id)
		var skins: Array = m.get("unlocked_skins", ["default"])
		var unlocked_titles: Array = prog.get("unlocked_titles", [])
		var badge: String = str(prog.get("badge", "—"))
		var next_step: Dictionary = prog.get("next_step", {})
		var ratio: float = float(prog.get("ratio", 0.0))

		var card: PanelContainer = PanelContainer.new()
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = Color(0.065, 0.10, 0.16, 0.94)
		sb.border_color = op.accent_color.lerp(Color.WHITE, 0.15)
		sb.border_width_left = 4
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		card.add_theme_stylebox_override("panel", sb)

		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 5)
		card.add_child(vbox)

		var top_row: HBoxContainer = HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 8)
		vbox.add_child(top_row)

		var ic: TextureRect = TextureRect.new()
		ic.custom_minimum_size = Vector2(20, 20)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture = ROLE_ICONS.get(op.role, null)
		ic.modulate = op.accent_color.lerp(Color.WHITE, 0.25)
		top_row.add_child(ic)

		var name_lbl: Label = Label.new()
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 14)
		name_lbl.modulate = op.accent_color.lerp(Color.WHITE, 0.4)
		name_lbl.text = "%s  •  Maestría Nv %d  •  Insignia %s" % [op.display_name.to_upper(), int(m.get("level", 1)), badge]
		top_row.add_child(name_lbl)

		var stats_lbl: Label = Label.new()
		stats_lbl.add_theme_font_size_override("font_size", 12)
		stats_lbl.modulate = Color(0.82, 0.9, 0.98)
		stats_lbl.text = "Bajas: %d  •  Victorias: %d  •  Partidas: %d  •  Skins: %d/4" % [
			int(m.get("kills", 0)),
			int(m.get("wins", 0)),
			int(m.get("matches", 0)),
			skins.size(),
		]
		top_row.add_child(stats_lbl)

		var prog_row: HBoxContainer = HBoxContainer.new()
		prog_row.add_theme_constant_override("separation", 10)
		vbox.add_child(prog_row)

		var pbar: ProgressBar = ProgressBar.new()
		pbar.custom_minimum_size = Vector2(180, 10)
		pbar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pbar.max_value = 100.0
		pbar.value = ratio * 100.0
		pbar.show_percentage = false
		prog_row.add_child(pbar)

		var goal_lbl: Label = Label.new()
		goal_lbl.add_theme_font_size_override("font_size", 11)
		if bool(prog.get("all_completed", false)):
			goal_lbl.text = "✓ Todos los hitos completados (★★★)"
			goal_lbl.modulate = Color(0.35, 0.96, 0.6)
		else:
			goal_lbl.text = "Siguiente (%s «%s»): %d/%d bajas o %d/%d V" % [
				str(next_step.get("badge", "★")),
				str(next_step.get("title", "")),
				int(m.get("kills", 0)),
				int(next_step.get("kills", 5)),
				int(m.get("wins", 0)),
				int(next_step.get("wins", 1)),
			]
			goal_lbl.modulate = Color(0.76, 0.86, 0.95)
		prog_row.add_child(goal_lbl)

		var titles_row: HBoxContainer = HBoxContainer.new()
		titles_row.add_theme_constant_override("separation", 6)
		vbox.add_child(titles_row)

		var t_prefix: Label = Label.new()
		t_prefix.add_theme_font_size_override("font_size", 11)
		t_prefix.modulate = Color(0.72, 0.82, 0.9)
		t_prefix.text = "Títulos:"
		titles_row.add_child(t_prefix)

		var all_steps: Array = SaveManager.OPERATOR_MILESTONES.get(op_id, [])
		for step_var in all_steps:
			var step: Dictionary = step_var as Dictionary
			var t_name: String = str(step.get("title", ""))
			var is_unl: bool = unlocked_titles.has(t_name)
			var is_eq_t: bool = (eq_title == t_name)
			var tbtn: Button = Button.new()
			tbtn.custom_minimum_size = Vector2(0, 24)
			tbtn.add_theme_font_size_override("font_size", 11)
			tbtn.disabled = (not is_unl) or is_eq_t
			tbtn.text = ("✓ %s" % t_name) if is_eq_t else (("%s %s" % [str(step.get("badge", "★")), t_name]) if is_unl else ("🔒 %s" % t_name))
			tbtn.modulate = Color(1.0, 0.86, 0.34) if is_eq_t else (Color(0.88, 0.96, 1.0) if is_unl else Color(0.55, 0.62, 0.7))
			if is_unl and not is_eq_t:
				tbtn.pressed.connect(_on_equip_title_pressed.bind(t_name))
			titles_row.add_child(tbtn)

		mastery_list_vbox.add_child(card)


func _on_equip_title_pressed(title_text: String) -> void:
	if SaveManager.equip_mastery_title(title_text):
		_set_feedback("Título equipado: «%s»." % title_text, Color(1.0, 0.86, 0.34))
		_refresh_all()


func _on_unlock_operator(op_id: String) -> void:
	if SaveManager.try_unlock_operator(op_id):
		SaveManager.select_operator(op_id)
		_preview_op_id = op_id
		_set_feedback("¡%s desbloqueado de forma directa y permanente!" % op_id.to_upper(), Color(0.35, 0.95, 0.55))
		_refresh_all()
	else:
		_set_feedback("Juega partidas para subir de nivel o reunir los Créditos necesarios.", Color(1.0, 0.72, 0.25))


func _on_craft_module(module_id: String) -> void:
	var crafted: Dictionary = SaveManager.craft_starter_module(module_id, 150)
	if crafted.is_empty():
		_set_feedback("Necesitas 150 Créditos para fabricar este módulo.", Color(1.0, 0.55, 0.25))
	else:
		_set_feedback("Módulo 1★ fabricado sin RNG.", Color(0.35, 0.95, 0.55))
		_refresh_all()


func _on_equip_module(uid: String) -> void:
	var sel_id: String = str(SaveManager.profile.get("selected_operator", "vektor"))
	if SaveManager.equip_module_for_operator(sel_id, uid):
		_set_feedback("Módulo equipado en %s." % sel_id.to_upper(), Color(0.3, 0.9, 1.0))
		_refresh_all()


func _on_fuse_modules(uids: Array[String]) -> void:
	var fused: Dictionary = SaveManager.fuse_gear_modules(uids)
	if fused.is_empty():
		_set_feedback("No se pudo completar la fusión 3-a-1.", Color(1.0, 0.4, 0.3))
	else:
		_set_feedback("¡Fusión 3-a-1 exitosa! Nuevo módulo de %d★." % int(fused.get("star_tier", 2)), Color(0.35, 0.98, 0.6))
		_refresh_all()


# ===========================================================================
# Multijugador ENet + Navegador Automático de Salas LAN
# ===========================================================================
func _on_host_create_pressed() -> void:
	var port: int = int(host_port_input.text) if host_port_input.text.is_valid_int() else NetworkManager.DEFAULT_PORT
	NetworkManager.host_lan_game(clampi(port, 1024, 65535), room_name_input.text)
	_refresh_net_ui()


func _on_host_start_pressed() -> void:
	NetworkManager.host_launch_match()


func _on_join_pressed() -> void:
	var port: int = int(join_port_input.text) if join_port_input.text.is_valid_int() else NetworkManager.DEFAULT_PORT
	NetworkManager.join_lan_game(join_ip_input.text, clampi(port, 1024, 65535))
	_refresh_net_ui()


func _on_disconnect_pressed() -> void:
	NetworkManager.disconnect_network()
	_refresh_net_ui()
	_refresh_online_ui()


func _on_refresh_lan_pressed() -> void:
	NetworkManager.refresh_lan_rooms()
	_set_feedback("Buscando salas activas en tu red local (UDP 24566)...", Color(0.35, 0.9, 1.0))


func _on_copy_lan_ip_pressed() -> void:
	var ip_str: String = NetworkManager.get_local_ip_hint()
	var port: int = int(host_port_input.text) if (host_port_input and host_port_input.text.is_valid_int()) else NetworkManager.DEFAULT_PORT
	var full_addr: String = "%s:%d" % [ip_str, clampi(port, 1024, 65535)]
	DisplayServer.clipboard_set(ip_str)
	_set_feedback("IP local copiada: %s (puerto UDP %d) — pégala en el otro dispositivo de tu Wi-Fi." % [ip_str, port], Color(0.35, 0.95, 1.0))
	if lan_ip_label:
		lan_ip_label.text = "Tu IP local: %s (copiada)" % full_addr


func _on_lan_rooms_updated(rooms: Array) -> void:
	_rebuild_lan_rooms_list(rooms)


func _rebuild_lan_rooms_list(rooms: Array) -> void:
	if lan_rooms_list == null:
		return
	for c in lan_rooms_list.get_children():
		c.queue_free()

	if rooms.is_empty():
		var empty: Label = Label.new()
		empty.text = "No se detectaron salas LAN todavía.\nCrea una sala a la izquierda o pulsa '↻ Refrescar'."
		empty.modulate = Color(0.72, 0.8, 0.88)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lan_rooms_list.add_child(empty)
		return

	var can_join: bool = not NetworkManager.is_networked()
	for r_var in rooms:
		if not (r_var is Dictionary):
			continue
		var r: Dictionary = r_var as Dictionary
		var r_name: String = str(r.get("room_name", "Sala LAN"))
		var r_ip: String = str(r.get("ip", "127.0.0.1"))
		var r_port: int = int(r.get("port", NetworkManager.DEFAULT_PORT))
		var r_mode: String = "Horda PvE" if str(r.get("mode", "")) == "horde" else "Zona 4v4"
		var r_map: String = str(SaveManager.get_map_info(str(r.get("map", "arena_sector_01"))).get("short_name", "Sector 01"))
		var r_pl: int = int(r.get("players", 1))
		var r_max: int = int(r.get("max_players", 8))

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)

		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s\n%s • %s • %d/%d jugadores • %s:%d" % [r_name, r_mode, r_map, r_pl, r_max, r_ip, r_port]
		row.add_child(lbl)

		var jbtn: Button = Button.new()
		jbtn.custom_minimum_size = Vector2(92, 34)
		jbtn.text = "Unirse"
		jbtn.disabled = not can_join
		jbtn.pressed.connect(func() -> void: NetworkManager.join_lan_game(r_ip, r_port))
		row.add_child(jbtn)

		lan_rooms_list.add_child(row)


func _on_net_status_changed(status_text: String, _is_conn: bool) -> void:
	if net_status_label and not NetworkManager.is_online_relay():
		net_status_label.text = "Estado LAN: %s" % status_text
	if online_status_label and (NetworkManager.is_online_relay() or not NetworkManager.is_lan_enet()):
		online_status_label.text = "Estado Online: %s" % status_text
	_set_feedback(status_text, Color(0.35, 0.9, 1.0))
	_refresh_net_ui()
	_refresh_online_ui()


func _on_net_roster_updated(_roster: Dictionary) -> void:
	_refresh_net_ui()
	_refresh_online_ui()


func _on_select_lan_team(target_team: int) -> void:
	if not NetworkManager.is_networked():
		return
	if NetworkManager.server_mode == "horde" and target_team == 1:
		_set_feedback("En Modo Horda PvE todos los jugadores cooperan juntos en el equipo Aetheris.", Color(0.35, 0.9, 1.0))
		return
	NetworkManager.request_team_change(target_team)
	var team_name: String = "AETHERIS (Azul)" if target_team == 0 else "OXIDE (Ámbar)"
	_set_feedback("Cambiando al equipo %s..." % team_name, Color(0.28, 0.9, 1.0) if target_team == 0 else Color(1.0, 0.65, 0.25))


func _refresh_net_ui() -> void:
	var is_lan: bool = NetworkManager.is_lan_enet()
	var is_online: bool = NetworkManager.is_online_relay()
	var is_net: bool = NetworkManager.is_networked()
	var is_lan_host: bool = is_lan and NetworkManager.net_mode == NetworkManager.NetMode.HOSTING
	var is_horde: bool = NetworkManager.server_mode == "horde"
	btn_host_start.disabled = not is_lan_host
	btn_disconnect.disabled = not is_lan
	btn_host_create.disabled = is_net
	btn_join.disabled = is_net

	if lan_ip_label:
		var port_val: int = int(host_port_input.text) if (host_port_input and host_port_input.text.is_valid_int()) else NetworkManager.DEFAULT_PORT
		lan_ip_label.text = "Tu IP local: %s:%d" % [NetworkManager.get_local_ip_hint(), clampi(port_val, 1024, 65535)]

	var cnt_aeth: int = NetworkManager.get_team_player_count(0)
	var cnt_ox: int = NetworkManager.get_team_player_count(1)
	var my_team: int = NetworkManager.get_local_team_id()

	if btn_team_aetheris:
		btn_team_aetheris.disabled = not is_lan
		btn_team_aetheris.text = ("✓ AETHERIS (%d/4)" if (is_lan and my_team == 0) else "● AETHERIS (%d/4)") % (cnt_aeth if is_lan else 0)
		btn_team_aetheris.modulate = Color(0.35, 0.95, 1.0) if (is_lan and my_team == 0) else Color(0.75, 0.85, 0.92)
	if btn_team_oxide:
		btn_team_oxide.disabled = (not is_lan) or is_horde
		if is_lan and is_horde:
			btn_team_oxide.text = "OXIDE (Bots Horda)"
			btn_team_oxide.modulate = Color(0.55, 0.6, 0.66)
		else:
			btn_team_oxide.text = ("✓ OXIDE (%d/4)" if (is_lan and my_team == 1) else "● OXIDE (%d/4)") % (cnt_ox if is_lan else 0)
			btn_team_oxide.modulate = Color(1.0, 0.62, 0.24) if (is_lan and my_team == 1) else Color(0.75, 0.85, 0.92)

	if is_online:
		net_roster_label.text = "Tienes una sala Online Global activa en la pestaña 'Online'. Ciérrala si deseas crear una sala LAN local."
		return
	if not is_lan or NetworkManager.players_roster.is_empty():
		net_roster_label.text = "Sin sala LAN activa. Pulsa '✚ Abrir Sala LAN' para crear tu partida en tu Wi-Fi local."
		return

	net_roster_label.text = _format_room_roster_text(NetworkManager.get_local_peer_id())


func _format_room_roster_text(my_pid: int) -> String:
	var is_horde: bool = NetworkManager.server_mode == "horde"
	if lan_ip_label:
		var port_val: int = int(host_port_input.text) if (host_port_input and host_port_input.text.is_valid_int()) else NetworkManager.DEFAULT_PORT
		lan_ip_label.text = "Tu IP local: %s:%d" % [NetworkManager.get_local_ip_hint(), clampi(port_val, 1024, 65535)]

	var cnt_aeth: int = NetworkManager.get_team_player_count(0)
	var cnt_ox: int = NetworkManager.get_team_player_count(1)
	var mode_txt: String = "Modo Horda PvE (Co-op)" if is_horde else "Control de Zona 4v4"
	var map_short: String = str(SaveManager.get_map_info(NetworkManager.server_map_id).get("short_name", "Sector 01"))
	var aeth_lines: PackedStringArray = PackedStringArray()
	var ox_lines: PackedStringArray = PackedStringArray()
	for pid_var in NetworkManager.players_roster.keys():
		var pid: int = int(pid_var)
		var info: Dictionary = NetworkManager.players_roster[pid_var]
		var tags: String = ""
		if pid == 1:
			tags += " [HOST]"
		if pid == my_pid:
			tags += " [TÚ]"
		var entry: String = "  • %s%s — %s" % [
			str(info.get("callsign", "Vanguard")),
			tags,
			str(info.get("operator_id", "vektor")).to_upper(),
		]
		if int(info.get("team_id", 0)) == 0:
			aeth_lines.append(entry)
		else:
			ox_lines.append(entry)

	var lines: PackedStringArray = PackedStringArray()
	var ping_ms: int = NetworkManager.get_network_ping_ms()
	var ping_tag: String = (" • %d ms" % ping_ms) if ping_ms >= 0 else ""
	lines.append("Sala: %s (%s • %s) • %d / 8%s" % [NetworkManager.room_name, mode_txt, map_short, NetworkManager.players_roster.size(), ping_tag])
	lines.append("── EQUIPO AETHERIS (%d/4) ──" % cnt_aeth)
	if aeth_lines.is_empty():
		lines.append("  (Sin jugadores — completado con bots)")
	else:
		for l in aeth_lines:
			lines.append(l)
	if not is_horde:
		lines.append("── EQUIPO OXIDE (%d/4) ──" % cnt_ox)
		if ox_lines.is_empty():
			lines.append("  (Sin jugadores — completado con bots)")
		else:
			for l in ox_lines:
				lines.append(l)
	return "\n".join(lines)


# ===========================================================================
# Multijugador Online Global (Supabase Realtime Relay — $0, Celular o PC Host)
# ===========================================================================
func _on_online_host_pressed() -> void:
	var rname: String = online_room_name_input.text if online_room_name_input else ""
	NetworkManager.host_online_room(rname)
	_refresh_online_ui()
	_refresh_net_ui()


func _on_refresh_online_pressed() -> void:
	NetworkManager.refresh_online_rooms()
	_set_feedback("Actualizando lista global de salas Online desde Supabase...", Color(0.32, 0.96, 0.68))


func _on_join_by_code_pressed() -> void:
	if online_code_input == null:
		return
	NetworkManager.join_online_room(online_code_input.text)
	_refresh_online_ui()
	_refresh_net_ui()


func _on_copy_room_code_pressed() -> void:
	if NetworkManager.online_room_code.is_empty():
		return
	DisplayServer.clipboard_set(NetworkManager.online_room_code)
	_set_feedback("Código copiado: %s — envíaselo a tus amigos o que se unan desde la lista global." % NetworkManager.online_room_code, Color(1.0, 0.86, 0.34))


func _on_online_rooms_updated(rooms: Array) -> void:
	_rebuild_online_rooms_list(rooms)


func _rebuild_online_rooms_list(rooms: Array) -> void:
	if online_rooms_list == null:
		return
	for c in online_rooms_list.get_children():
		c.queue_free()

	if not AuthService.is_remote_enabled():
		var off_lbl: Label = Label.new()
		off_lbl.text = "Sin conexión con Supabase. Conéctate a internet para ver salas Online globales."
		off_lbl.modulate = Color(1.0, 0.72, 0.34)
		off_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		online_rooms_list.add_child(off_lbl)
		return

	if rooms.is_empty():
		var empty: Label = Label.new()
		empty.text = "No hay salas Online activas en este momento.\nCrea una sala a la izquierda (PC o celular) o pulsa '↻ Refrescar'."
		empty.modulate = Color(0.72, 0.82, 0.90)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		online_rooms_list.add_child(empty)
		return

	var can_join: bool = not NetworkManager.is_networked()
	for r_var in rooms:
		if not (r_var is Dictionary):
			continue
		var r: Dictionary = r_var as Dictionary
		var r_code: String = str(r.get("room_code", ""))
		var r_name: String = str(r.get("room_name", "Sala Online"))
		var r_host: String = str(r.get("host_callsign", "Operador"))
		var r_mode: String = "Horda PvE" if str(r.get("mode", "")) == "horde" else "Zona 4v4"
		var r_map: String = str(SaveManager.get_map_info(str(r.get("map_id", "arena_sector_01"))).get("short_name", "Sector 01"))
		var r_pl: int = int(r.get("player_count", 1))
		var r_max: int = int(r.get("max_players", 8))
		var r_stat: String = str(r.get("status", "lobby"))
		var is_mine: bool = (NetworkManager.is_online_relay() and NetworkManager.online_room_code == r_code)

		var card: PanelContainer = PanelContainer.new()
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = Color(0.06, 0.13, 0.19, 0.92) if is_mine else Color(0.05, 0.085, 0.145, 0.88)
		sb.border_color = Color(0.32, 0.96, 0.65, 0.85) if is_mine else Color(0.24, 0.72, 0.95, 0.45)
		sb.border_width_left = 3
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
		sb.set_corner_radius_all(5)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		card.add_theme_stylebox_override("panel", sb)

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 12)
		var state_txt: String = "En partida" if r_stat == "in_match" else "En espera"
		lbl.text = "%s  [%s]\nHost: %s • %s • %s • %d/%d • %s" % [r_name, r_code, r_host, r_mode, r_map, r_pl, r_max, state_txt]
		row.add_child(lbl)

		var jbtn: Button = Button.new()
		jbtn.custom_minimum_size = Vector2(96, 34)
		jbtn.text = "Tu sala" if is_mine else ("En curso" if r_stat == "in_match" else "Unirse")
		jbtn.disabled = (not can_join) or is_mine or (r_stat == "in_match")
		jbtn.pressed.connect(func() -> void:
			NetworkManager.join_online_room(r_code, r_name)
			_refresh_online_ui()
			_refresh_net_ui()
		)
		row.add_child(jbtn)

		online_rooms_list.add_child(card)


func _refresh_online_ui() -> void:
	if btn_online_host == null:
		return
	var is_online: bool = NetworkManager.is_online_relay()
	var is_lan: bool = NetworkManager.is_lan_enet()
	var is_net: bool = NetworkManager.is_networked()
	var is_online_host: bool = is_online and NetworkManager.net_mode == NetworkManager.NetMode.HOSTING
	var is_horde: bool = NetworkManager.server_mode == "horde"
	var cloud_ready: bool = AuthService.is_cloud_authenticated()

	btn_online_host.disabled = is_net
	btn_online_leave.disabled = not is_online
	btn_online_start.disabled = not is_online_host
	if btn_join_by_code:
		btn_join_by_code.disabled = is_net
	if online_code_label:
		online_code_label.text = ("Código de sala: %s" % NetworkManager.online_room_code) if (is_online and not NetworkManager.online_room_code.is_empty()) else "Código de sala: —"
	if btn_copy_room_code:
		btn_copy_room_code.disabled = not (is_online and not NetworkManager.online_room_code.is_empty())

	if lan_ip_label:
		var port_val: int = int(host_port_input.text) if (host_port_input and host_port_input.text.is_valid_int()) else NetworkManager.DEFAULT_PORT
		lan_ip_label.text = "Tu IP local: %s:%d" % [NetworkManager.get_local_ip_hint(), clampi(port_val, 1024, 65535)]

	var cnt_aeth: int = NetworkManager.get_team_player_count(0)
	var cnt_ox: int = NetworkManager.get_team_player_count(1)
	var my_team: int = NetworkManager.get_local_team_id()
	if btn_online_aetheris:
		btn_online_aetheris.disabled = not is_online
		btn_online_aetheris.text = ("✓ AETHERIS (%d/4)" if (is_online and my_team == 0) else "● AETHERIS (%d/4)") % (cnt_aeth if is_online else 0)
		btn_online_aetheris.modulate = Color(0.35, 0.95, 1.0) if (is_online and my_team == 0) else Color(0.75, 0.85, 0.92)
	if btn_online_oxide:
		btn_online_oxide.disabled = (not is_online) or is_horde
		if is_online and is_horde:
			btn_online_oxide.text = "OXIDE (Bots Horda)"
			btn_online_oxide.modulate = Color(0.55, 0.6, 0.66)
		else:
			btn_online_oxide.text = ("✓ OXIDE (%d/4)" if (is_online and my_team == 1) else "● OXIDE (%d/4)") % (cnt_ox if is_online else 0)
			btn_online_oxide.modulate = Color(1.0, 0.62, 0.24) if (is_online and my_team == 1) else Color(0.75, 0.85, 0.92)

	if online_roster_label == null:
		return
	if is_lan:
		online_roster_label.text = "Tienes una sala LAN local activa en la pestaña 'LAN Local'. Ciérrala para abrir o unirte a una sala Online."
		return
	if not is_online or NetworkManager.players_roster.is_empty():
		if not cloud_ready:
			online_roster_label.text = "Tip: Inicia sesión en 'Perfil y Ranking' para crear salas Online (unirse a salas activas funciona incluso como invitado)."
		else:
			online_roster_label.text = "Sin sala Online activa. Pulsa '🌐 Abrir Sala Online' desde tu celular o PC y tus amigos podrán unirse desde cualquier país."
		return

	online_roster_label.text = _format_room_roster_text(NetworkManager.get_local_peer_id())


# ===========================================================================
# Perfil Seguro y Tabla de Clasificación
# ===========================================================================
func _refresh_profile_auth_ui() -> void:
	if session_badge_label == null:
		return
	var s: Dictionary = AuthService.current_session
	var is_auth: bool = bool(s.get("authenticated", false))
	var cloud_synced: bool = bool(s.get("cloud_synced", false))
	var backend_lbl: String = AuthService.get_backend_status_label()
	var integrity_txt: String = "Integridad OK" if bool(s.get("integrity_ok", true)) else "Integridad restaurada"

	# Oculta el formulario automáticamente cuando hay sesión iniciada y muestra la tarjeta de perfil.
	if auth_form_box:
		auth_form_box.visible = not is_auth
	if logged_in_card:
		logged_in_card.visible = is_auth

	var is_busy: bool = AuthService.is_auth_busy()
	if btn_login:
		btn_login.disabled = is_busy
	if btn_register:
		btn_register.disabled = is_busy
	if btn_migrate_cloud:
		btn_migrate_cloud.disabled = is_busy
	if btn_send_otp:
		btn_send_otp.disabled = is_busy
	if btn_claim_reward:
		btn_claim_reward.disabled = is_busy

	if is_auth:
		var cname: String = str(s.get("callsign", "Operador"))
		var real_email: String = str(s.get("email", ""))
		var reward_claimed: bool = bool(s.get("email_reward_claimed", false))
		var reward_code: String = str(s.get("email_reward_code", ""))
		var sync_tag: String = "NUBE SINCRONIZADA" if cloud_synced else "PERFIL LOCAL"
		session_badge_label.text = "✓ Sesión verificada [%s] — %s" % [sync_tag, backend_lbl]
		session_badge_label.modulate = Color(0.35, 0.95, 0.6) if cloud_synced else Color(1.0, 0.82, 0.35)

		var p: Dictionary = SaveManager.profile
		var lvl: int = int(p.get("account_level", 1))
		var xp: int = int(p.get("account_xp", 0))
		var req_xp: int = SaveManager.get_xp_required_for_level(lvl)
		var stats: Dictionary = p.get("stats", {})
		var sel_op: OperatorData = SaveManager.get_selected_operator_resource()
		var unlocked_cnt: int = (p.get("unlocked_operators", []) as Array).size()

		if account_name_label:
			var eq_t: String = SaveManager.get_equipped_title()
			var eq_t_str: String = ("  «%s»" % eq_t) if not eq_t.is_empty() else ""
			account_name_label.text = "%s%s  —  Nivel %d" % [cname.to_upper(), eq_t_str, lvl]
		if account_level_bar:
			account_level_bar.max_value = maxf(float(req_xp), 1.0)
			account_level_bar.value = float(xp)
		if account_stats_summary:
			var sync_hint: String = (
				"Guardado automático en Supabase Cloud (multiplataforma)."
				if cloud_synced
				else "Cuenta local (%s). Migra abajo en 1 clic sin perder tu progreso." % integrity_txt
			)
			account_stats_summary.text = "XP: %d / %d  |  Créditos: %d  |  Chatarra: %d\nAgente activo: %s  |  Desbloqueados: %d / 4  |  Partidas: %d (Victorias: %d, Horda: %d/20)\n%s" % [
				xp,
				req_xp,
				int(p.get("credits", 0)),
				int(p.get("scrap_parts", 0)),
				sel_op.display_name.to_upper() if sel_op else "VEKTOR",
				unlocked_cnt,
				int(stats.get("total_matches", 0)),
				int(stats.get("zone_control_wins", 0)),
				int(stats.get("highest_horde_wave", 0)),
				sync_hint,
			]

		if migrate_cloud_box:
			migrate_cloud_box.visible = (not cloud_synced) and AuthService.is_remote_enabled()
		if verify_email_box:
			verify_email_box.visible = cloud_synced and (not reward_claimed) and AuthService.is_remote_enabled()
			if verify_email_box.visible and verify_email_input and verify_email_input.text.strip_edges().is_empty() and not real_email.is_empty():
				verify_email_input.text = real_email
		if email_verified_badge:
			email_verified_badge.visible = cloud_synced and reward_claimed
			if email_verified_badge.visible:
				var rew_txt: String = "+1200 Créditos" if reward_code == "credits_1200" else ("Agente %s" % reward_code.to_upper())
				email_verified_badge.text = "✓ Correo verificado: %s  •  Recompensa reclamada: %s" % [real_email, rew_txt]
	else:
		session_badge_label.text = "Modo Invitado: %s (%s) — Inicia sesión o registra tu cuenta:" % [str(s.get("callsign", "Vanguard-01")), backend_lbl]
		session_badge_label.modulate = Color(0.35, 0.88, 1.0)


func _set_profile_right_view(show_history: bool) -> void:
	_showing_history_view = show_history
	if rank_scroll:
		rank_scroll.visible = not show_history
	if history_scroll:
		history_scroll.visible = show_history
	if rank_board_option:
		rank_board_option.visible = not show_history
	if btn_refresh_rank:
		btn_refresh_rank.visible = not show_history
	if btn_show_rank_view:
		btn_show_rank_view.modulate = Color(0.32, 0.94, 1.0) if not show_history else Color(0.72, 0.8, 0.88)
	if btn_show_history_view:
		btn_show_history_view.modulate = Color(1.0, 0.82, 0.34) if show_history else Color(0.72, 0.8, 0.88)
	if show_history:
		_rebuild_match_history_list()


func _rebuild_match_history_list() -> void:
	if history_list_vbox == null:
		return
	for child in history_list_vbox.get_children():
		child.queue_free()

	var hist: Array = SaveManager.get_match_history()
	if hist.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "Aún no hay partidas registradas en el historial.\nCompleta una partida en Control de Zona o Horda PvE para ver tu registro aquí."
		empty_lbl.modulate = Color(0.74, 0.82, 0.9)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		history_list_vbox.add_child(empty_lbl)
		return

	for item_var in hist:
		if not (item_var is Dictionary):
			continue
		var h: Dictionary = item_var as Dictionary
		var won: bool = bool(h.get("won", false))
		var is_horde: bool = str(h.get("mode", "")) == "horde"
		var op_id: String = str(h.get("operator_id", "vektor")).to_upper()
		var map_lbl: String = str(h.get("map", "Arena Sector 01"))
		var dt: String = str(h.get("date", ""))

		var card: PanelContainer = PanelContainer.new()
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = Color(0.06, 0.12, 0.14, 0.92) if won else Color(0.12, 0.065, 0.08, 0.92)
		sb.border_color = Color(0.28, 0.92, 0.56, 0.85) if won else Color(1.0, 0.36, 0.28, 0.82)
		sb.border_width_left = 3
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
		sb.set_corner_radius_all(5)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		card.add_theme_stylebox_override("panel", sb)

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var res_lbl: Label = Label.new()
		res_lbl.custom_minimum_size = Vector2(72, 0)
		res_lbl.add_theme_font_size_override("font_size", 12)
		res_lbl.text = "VICTORIA" if won else "DERROTA"
		res_lbl.modulate = Color(0.32, 0.96, 0.6) if won else Color(1.0, 0.44, 0.34)
		row.add_child(res_lbl)

		var info_lbl: Label = Label.new()
		info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_lbl.add_theme_font_size_override("font_size", 12)
		var mode_short: String = ("Horda Ol.%d" % int(h.get("wave", 0))) if is_horde else "Zona 4v4"
		info_lbl.text = "%s • %s • %s" % [mode_short, op_id, map_lbl]
		row.add_child(info_lbl)

		var stat_lbl: Label = Label.new()
		stat_lbl.add_theme_font_size_override("font_size", 11)
		stat_lbl.modulate = Color(0.84, 0.92, 0.98)
		stat_lbl.text = "%d bajas • %d pts • %s" % [int(h.get("kills", 0)), int(h.get("score", 0)), dt]
		row.add_child(stat_lbl)

		history_list_vbox.add_child(card)


func _rebuild_leaderboard_tab() -> void:
	_set_profile_right_view(_showing_history_view)
	if _showing_history_view:
		_rebuild_match_history_list()
	if rank_list_vbox == null:
		return
	for child in rank_list_vbox.get_children():
		child.queue_free()

	var is_horde: bool = rank_board_option != null and rank_board_option.selected == 1
	var board_key: String = "horde" if is_horde else "zone_control"
	var entries: Array = AuthService.get_leaderboard(board_key)
	var my_acc: String = str(AuthService.current_session.get("account_id", ""))
	var has_cloud_rows: bool = not entries.is_empty() and entries[0] is Dictionary and bool((entries[0] as Dictionary).get("is_cloud", false))

	var src_lbl: Label = Label.new()
	src_lbl.add_theme_font_size_override("font_size", 11)
	if has_cloud_rows:
		src_lbl.text = "Fuente: Ranking Global en Vivo (Supabase)"
		src_lbl.modulate = Color(0.35, 0.95, 0.65)
	elif AuthService.is_showing_cloud_leaderboard(board_key):
		src_lbl.text = "Fuente: Supabase conectado (0 registros aún — mostrando referencias locales)"
		src_lbl.modulate = Color(0.45, 0.86, 1.0)
	else:
		src_lbl.text = "Fuente: Ranking Local (%s)" % AuthService.get_backend_status_label()
		src_lbl.modulate = Color(0.75, 0.82, 0.88)
	rank_list_vbox.add_child(src_lbl)

	for i in range(entries.size()):
		if not (entries[i] is Dictionary):
			continue
		var e: Dictionary = entries[i] as Dictionary
		var is_me: bool = str(e.get("account_id", "")) == my_acc
		var op_tag: String = str(e.get("operator_id", "vektor")).to_upper()

		var row_card: PanelContainer = PanelContainer.new()
		var r_style: StyleBoxFlat = StyleBoxFlat.new()
		r_style.bg_color = Color(0.08, 0.16, 0.25, 0.92) if is_me else Color(0.05, 0.085, 0.14, 0.84)
		r_style.border_width_left = 3
		r_style.border_width_top = 1
		r_style.border_width_right = 1
		r_style.border_width_bottom = 1
		var podium_col: Color = (
			Color(1.0, 0.84, 0.24) if i == 0
			else (Color(0.82, 0.88, 0.94) if i == 1
			else (Color(0.88, 0.56, 0.30) if i == 2
			else (Color(0.28, 0.92, 1.0) if is_me else Color(0.2, 0.34, 0.48, 0.5))))
		)
		r_style.border_color = podium_col
		r_style.set_corner_radius_all(5)
		r_style.content_margin_left = 8.0
		r_style.content_margin_top = 4.0
		r_style.content_margin_right = 10.0
		r_style.content_margin_bottom = 4.0
		row_card.add_theme_stylebox_override("panel", r_style)

		var hbox: HBoxContainer = HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 8)
		row_card.add_child(hbox)

		if i < 3:
			var ic: TextureRect = TextureRect.new()
			ic.texture = ICON_TROPHY
			ic.custom_minimum_size = Vector2(16, 16)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.modulate = podium_col
			hbox.add_child(ic)

		var rank_badge: Label = Label.new()
		rank_badge.custom_minimum_size = Vector2(30, 0)
		rank_badge.text = "#%d" % (i + 1)
		rank_badge.modulate = podium_col
		rank_badge.add_theme_font_size_override("font_size", 13)
		hbox.add_child(rank_badge)

		var name_lbl: Label = Label.new()
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.text = "%s  [%s]" % [str(e.get("callsign", "Operador")), op_tag]
		name_lbl.modulate = Color(0.32, 0.96, 1.0) if is_me else Color(0.94, 0.97, 1.0)
		name_lbl.add_theme_font_size_override("font_size", 13)
		hbox.add_child(name_lbl)

		var score_lbl: Label = Label.new()
		score_lbl.add_theme_font_size_override("font_size", 12)
		score_lbl.modulate = Color(0.84, 0.92, 0.98)
		if is_horde:
			score_lbl.text = "%d pts  •  Ol. %d/20  •  %d bajas" % [int(e.get("score", 0)), int(e.get("best_wave", 0)), int(e.get("kills", 0))]
		else:
			score_lbl.text = "%d pts  •  %d V  •  %d bajas" % [int(e.get("score", 0)), int(e.get("wins", 0)), int(e.get("kills", 0))]
		hbox.add_child(score_lbl)

		rank_list_vbox.add_child(row_card)


func _on_rank_board_selected(_idx: int) -> void:
	var board_key: String = "horde" if (rank_board_option != null and rank_board_option.selected == 1) else "zone_control"
	if AuthService.is_remote_enabled():
		AuthService.fetch_cloud_leaderboard(board_key)
	_rebuild_leaderboard_tab()


func _on_refresh_rank_pressed() -> void:
	var board_key: String = "horde" if (rank_board_option != null and rank_board_option.selected == 1) else "zone_control"
	if not AuthService.is_remote_enabled():
		AuthService.retry_cloud_connection()
	AuthService.fetch_cloud_leaderboard(board_key)
	_set_feedback("Actualizando tabla global desde Supabase...", Color(0.35, 0.9, 1.0))


func _on_register_pressed() -> void:
	var opt_email: String = email_input.text if email_input else ""
	var res: Dictionary = AuthService.register_account(callsign_input.text, password_input.text, opt_email)
	if bool(res.get("pending", false)):
		_set_feedback(str(res.get("message", "Conectando con Supabase...")), Color(0.35, 0.88, 1.0))
		_refresh_profile_auth_ui()
	else:
		if bool(res.get("ok", false)):
			password_input.text = ""
		_set_feedback(str(res.get("message", "")), Color(0.35, 0.95, 0.6) if bool(res.get("ok", false)) else Color(1.0, 0.5, 0.28))


func _on_migrate_cloud_pressed() -> void:
	var opt_email: String = migrate_email_input.text if migrate_email_input else ""
	var pwd: String = migrate_password_input.text if migrate_password_input else ""
	var res: Dictionary = AuthService.migrate_local_account_to_cloud(pwd, opt_email)
	if bool(res.get("pending", false)):
		_set_feedback(str(res.get("message", "Migrando cuenta local a Supabase...")), Color(0.35, 0.88, 1.0))
		_refresh_profile_auth_ui()
	else:
		if bool(res.get("ok", false)) and migrate_password_input:
			migrate_password_input.text = ""
		_set_feedback(str(res.get("message", "")), Color(0.35, 0.95, 0.6) if bool(res.get("ok", false)) else Color(1.0, 0.5, 0.28))


func _on_send_otp_pressed() -> void:
	var target_email: String = verify_email_input.text if verify_email_input else ""
	var res: Dictionary = AuthService.request_email_verification_code(target_email)
	if bool(res.get("pending", false)):
		_set_feedback(str(res.get("message", "Enviando código de verificación...")), Color(0.35, 0.88, 1.0))
		_refresh_profile_auth_ui()
	else:
		_set_feedback(str(res.get("message", "")), Color(0.35, 0.95, 0.6) if bool(res.get("ok", false)) else Color(1.0, 0.5, 0.28))


func _on_claim_reward_pressed() -> void:
	var target_email: String = verify_email_input.text if verify_email_input else ""
	var otp_code: String = verify_otp_input.text if verify_otp_input else ""
	var res: Dictionary = AuthService.verify_email_otp_and_claim_reward(target_email, otp_code)
	if bool(res.get("pending", false)):
		_set_feedback(str(res.get("message", "Verificando código OTP...")), Color(0.35, 0.88, 1.0))
		_refresh_profile_auth_ui()
	else:
		_set_feedback(str(res.get("message", "")), Color(0.35, 0.95, 0.6) if bool(res.get("ok", false)) else Color(1.0, 0.5, 0.28))


func _on_login_pressed() -> void:
	var opt_email: String = email_input.text if email_input else ""
	var res: Dictionary = AuthService.login_account(callsign_input.text, password_input.text, opt_email)
	if bool(res.get("pending", false)):
		_set_feedback(str(res.get("message", "Verificando en Supabase...")), Color(0.35, 0.88, 1.0))
		_refresh_profile_auth_ui()
	else:
		if bool(res.get("ok", false)):
			password_input.text = ""
		_set_feedback(str(res.get("message", "")), Color(0.35, 0.95, 0.6) if bool(res.get("ok", false)) else Color(1.0, 0.5, 0.28))


func _on_auth_request_finished(ok: bool, message: String) -> void:
	if ok:
		if password_input:
			password_input.text = ""
		if migrate_password_input:
			migrate_password_input.text = ""
		if verify_otp_input:
			verify_otp_input.text = ""
	_set_feedback(message, Color(0.35, 0.95, 0.6) if ok else Color(1.0, 0.5, 0.28))
	_refresh_all()


func _on_logout_pressed() -> void:
	AuthService.logout_to_guest()
	_set_feedback("Sesión cerrada. Volviste al perfil local invitado.", Color(0.35, 0.88, 1.0))


func _set_feedback(msg: String, color: Color) -> void:
	if feedback_label:
		feedback_label.text = msg
		feedback_label.modulate = color


# ===========================================================================
# PESTAÑA NOVEDADES / RUTA Y CRÉDITOS CON AUTO-SCROLL
# ===========================================================================
func _process(delta: float) -> void:
	if tabs == null or tabs.get_current_tab_control() != tab_credits or credits_scroll == null or not _credits_auto_scroll:
		return
	var vbar: VScrollBar = credits_scroll.get_v_scroll_bar()
	if vbar == null:
		return
	var max_scroll: float = maxf(vbar.max_value - vbar.page, 0.0)
	if max_scroll <= 1.0:
		return
	# Si el jugador movió el scroll manualmente (rueda o dedo), respetamos su nueva posición.
	if credits_scroll.scroll_vertical != _last_credits_scroll_int:
		_credits_scroll_pos = float(credits_scroll.scroll_vertical)
	_credits_scroll_pos += 36.0 * delta
	if _credits_scroll_pos >= max_scroll:
		_credits_scroll_pos = max_scroll
	var next_i: int = int(floor(_credits_scroll_pos))
	credits_scroll.scroll_vertical = next_i
	_last_credits_scroll_int = next_i


func _on_main_tab_changed(_tab_idx: int) -> void:
	var cur: Control = tabs.get_current_tab_control() if tabs else null
	if cur == tab_online:
		NetworkManager.refresh_online_rooms()
		_refresh_online_ui()
	elif cur == tab_news:
		_refresh_news_and_roadmap()
	elif cur == tab_credits and credits_scroll:
		_credits_scroll_pos = float(credits_scroll.scroll_vertical)
		_last_credits_scroll_int = credits_scroll.scroll_vertical


func _on_refresh_news_pressed() -> void:
	_refresh_news_and_roadmap()
	_set_feedback("Novedades y hoja de ruta actualizadas.", Color(0.35, 0.92, 1.0))


func _on_toggle_credits_scroll() -> void:
	_credits_auto_scroll = not _credits_auto_scroll
	if btn_credits_auto_scroll:
		btn_credits_auto_scroll.text = "⏸ Pausar Scroll" if _credits_auto_scroll else "▶ Reanudar Scroll"


func _on_reset_credits_scroll() -> void:
	_credits_scroll_pos = 0.0
	_last_credits_scroll_int = 0
	if credits_scroll:
		credits_scroll.scroll_vertical = 0
	_credits_auto_scroll = true
	if btn_credits_auto_scroll:
		btn_credits_auto_scroll.text = "⏸ Pausar Scroll"


func _populate_credits() -> void:
	if credits_rich_text == null:
		return
	credits_rich_text.text = GameCreditsData.build_credits_bbcode()


func _refresh_news_and_roadmap() -> void:
	if changelog_rich_text:
		var changelog_raw: String = _read_first_existing_text(["res://data/changelog.txt", "res://docs/AUTO_DEV_LOG.md"])
		var bot_log_raw: String = _read_first_existing_text(["res://docs/AUTO_DEV_LOG.md"])
		var combined: String = changelog_raw
		if not bot_log_raw.is_empty() and not bot_log_raw.contains("Pendiente de la primera ejecución") and not changelog_raw.contains(bot_log_raw.left(60)):
			combined += "\n\n[color=#38e0ff][b]=== LOG RECIENTE DEL BOT ===[/b][/color]\n" + bot_log_raw
		changelog_rich_text.text = _format_news_bbcode(combined)

	if roadmap_rich_text:
		var roadmap_raw: String = _read_first_existing_text(["res://docs/ROADMAP_QUEUE.md", "res://data/roadmap_queue.txt"])
		roadmap_rich_text.text = _format_roadmap_bbcode(roadmap_raw)


func _read_first_existing_text(paths: Array[String]) -> String:
	for p in paths:
		if FileAccess.file_exists(p):
			var f: FileAccess = FileAccess.open(p, FileAccess.READ)
			if f:
				var txt: String = f.get_as_text()
				f.close()
				if not txt.strip_edges().is_empty():
					return txt
	return ""


func _format_news_bbcode(raw: String) -> String:
	if raw.is_empty():
		return "[color=#9ab4cc]Sin novedades registradas todavía.[/color]"
	var out: PackedStringArray = PackedStringArray()
	for line in raw.split("\n"):
		var s: String = line.strip_edges()
		if s.begins_with("[v") or s.begins_with("## "):
			out.append("\n[color=#38e0ff][b]%s[/b][/color]" % s.trim_prefix("## "))
		elif s.begins_with("==="):
			out.append("\n[color=#ffad3b][b]%s[/b][/color]" % s)
		elif s.begins_with("• Punto de control:"):
			out.append("[color=#52f29a][b]%s[/b][/color]" % s)
		elif s.begins_with("• ") or s.begins_with("- "):
			out.append("[color=#dcebf8]%s[/color]" % s)
		else:
			out.append("[color=#9ab4cc]%s[/color]" % s)
	return "\n".join(out)


func _format_roadmap_bbcode(raw: String) -> String:
	if raw.is_empty():
		return "[color=#9ab4cc]Hoja de ruta disponible en docs/ROADMAP_QUEUE.md.[/color]"
	var out: PackedStringArray = PackedStringArray()
	for line in raw.split("\n"):
		var s: String = line.strip_edges()
		if s.begins_with("## Fase"):
			out.append("\n[color=#ffad3b][b]%s[/b][/color]" % s.trim_prefix("## ").to_upper())
		elif s.begins_with("- [x]") or s.begins_with("- [X]"):
			var body: String = s.substr(5).strip_edges().replace("**", "")
			out.append("[color=#52f29a]✓ %s[/color]" % body)
		elif s.begins_with("- [ ]"):
			var body: String = s.substr(5).strip_edges().replace("**", "")
			out.append("[color=#d8e8f8]○ %s[/color]" % body)
	if out.is_empty():
		return "[color=#9ab4cc]%s[/color]" % raw
	return "\n".join(out)
