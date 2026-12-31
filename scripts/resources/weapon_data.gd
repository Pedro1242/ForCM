class_name WeaponData
extends Resource
## Definición de arma compartida por Jugador y Bots (paridad estricta de daño y cadencia).

enum FireMode {
	FULL_AUTO,
	SEMI_AUTO,
	BURST,
}

@export_group("Identidad")
@export var id: StringName = &"ar_pulse_mk1"
@export var display_name: String = "Pulse Rifle MK-I"
@export var fire_mode: FireMode = FireMode.FULL_AUTO

@export_group("Balística y Daño")
@export_range(5.0, 150.0, 1.0) var damage_per_pellet: float = 18.0
## 1 para rifles/SMG/LMG; 6–8 para escopeta táctica (ej. Wraith).
@export_range(1, 12, 1) var pellets_per_shot: int = 1
@export_range(1.0, 2.5, 0.05) var headshot_multiplier: float = 1.5
@export_range(60.0, 1200.0, 10.0) var rounds_per_minute: float = 620.0
@export_range(10.0, 200.0, 5.0) var max_range: float = 85.0
@export_range(5.0, 150.0, 5.0) var falloff_start_distance: float = 35.0
@export_range(0.3, 1.0, 0.05) var min_falloff_multiplier: float = 0.65

@export_group("Cargador y Recarga")
@export_range(4, 150, 1) var magazine_size: int = 30
@export_range(0.6, 5.0, 0.1) var reload_time: float = 1.8

@export_group("Precisión, ADS y Retroceso")
## Dispersión en grados (cono) disparando desde la cadera y apuntando (ADS).
@export_range(0.0, 10.0, 0.1) var hip_spread_deg: float = 2.4
@export_range(0.0, 6.0, 0.1) var ads_spread_deg: float = 0.5
@export_range(0.0, 4.0, 0.05) var recoil_pitch_deg: float = 0.85
@export_range(0.0, 2.0, 0.05) var recoil_yaw_deg: float = 0.35
@export_range(35.0, 80.0, 1.0) var ads_fov: float = 55.0
@export_range(0.4, 1.0, 0.05) var ads_move_speed_multiplier: float = 0.72
@export_range(4.0, 20.0, 0.5) var ads_transition_speed: float = 12.0


func get_fire_interval() -> float:
	return 60.0 / maxf(rounds_per_minute, 1.0)


func compute_damage_at_distance(distance: float, is_headshot: bool) -> float:
	var falloff_t: float = 0.0
	if distance > falloff_start_distance and max_range > falloff_start_distance:
		falloff_t = clampf(
			(distance - falloff_start_distance) / (max_range - falloff_start_distance),
			0.0,
			1.0
		)
	var dist_mult: float = lerpf(1.0, min_falloff_multiplier, falloff_t)
	var head_mult: float = headshot_multiplier if is_headshot else 1.0
	return damage_per_pellet * dist_mult * head_mult
