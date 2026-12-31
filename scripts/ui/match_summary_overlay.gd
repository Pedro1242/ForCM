class_name MatchSummaryOverlay
extends CanvasLayer
## Overlay de resumen de fin de partida (Control de Zona 4v4 y Modo Horda PvE).
## Muestra resultado, telemetría de combate (precisión %, headshots, daño total) y recompensas.

@onready var title_label: Label = $Overlay/Center/Panel/Margin/VBox/TitleLabel
@onready var body_label: Label = $Overlay/Center/Panel/Margin/VBox/BodyLabel
@onready var accuracy_value_label: Label = $Overlay/Center/Panel/Margin/VBox/TelemetryPanel/TelemetryMargin/TelemetryGrid/AccuracyBox/AccuracyValue
@onready var accuracy_sub_label: Label = $Overlay/Center/Panel/Margin/VBox/TelemetryPanel/TelemetryMargin/TelemetryGrid/AccuracyBox/AccuracySub
@onready var headshots_value_label: Label = $Overlay/Center/Panel/Margin/VBox/TelemetryPanel/TelemetryMargin/TelemetryGrid/HeadshotsBox/HeadshotsValue
@onready var headshots_sub_label: Label = $Overlay/Center/Panel/Margin/VBox/TelemetryPanel/TelemetryMargin/TelemetryGrid/HeadshotsBox/HeadshotsSub
@onready var damage_value_label: Label = $Overlay/Center/Panel/Margin/VBox/TelemetryPanel/TelemetryMargin/TelemetryGrid/DamageBox/DamageValue
@onready var damage_sub_label: Label = $Overlay/Center/Panel/Margin/VBox/TelemetryPanel/TelemetryMargin/TelemetryGrid/DamageBox/DamageSub


func set_combat_telemetry(telemetry: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var shots_fired: int = int(telemetry.get("shots_fired", 0))
	var shots_hit: int = int(telemetry.get("shots_hit", 0))
	var acc_pct: float = float(telemetry.get("accuracy_pct", 0.0))
	var headshots: int = int(telemetry.get("headshots", 0))
	var total_dmg: int = int(telemetry.get("total_damage", 0))

	if accuracy_value_label:
		accuracy_value_label.text = "%.1f%%" % acc_pct if shots_fired > 0 else "0.0%"
	if accuracy_sub_label:
		accuracy_sub_label.text = "%d / %d impact." % [shots_hit, shots_fired]
	if headshots_value_label:
		headshots_value_label.text = str(headshots)
	if headshots_sub_label:
		var hs_ratio: float = (float(headshots) / float(shots_hit)) * 100.0 if shots_hit > 0 else 0.0
		headshots_sub_label.text = "%.0f%% de impactos" % hs_ratio if shots_hit > 0 else "Sin disparos"
	if damage_value_label:
		damage_value_label.text = str(total_dmg)
	if damage_sub_label:
		damage_sub_label.text = "Daño infligido"
