class_name GearModuleData
extends Resource
## Módulo de Equipo (1 a 6 estrellas) obtenido por mérito en partidas y Modo Horda.
## Los bonos están acotados para dar progresión tangible sin romper el equilibrio ni crear pay-to-win.

enum SlotType {
	OPTICS,  ## Manejo de mira, estabilidad y dispersión
	CHASSIS, ## Salud/escudo ligero y regeneración
	CORE,    ## Velocidad de recarga de Energía de Núcleo
	GRIP,    ## Velocidad de recarga y cambio de postura
}

@export_group("Identidad y Rareza")
@export var id: StringName = &"mod_core_capacitor"
@export var display_name: String = "Condensador de Núcleo"
@export var slot: SlotType = SlotType.CORE
@export_range(1, 6, 1) var star_tier: int = 1
@export_range(1, 10, 1) var upgrade_level: int = 1

@export_group("Modificadores Acotados (Fracciones: 0.05 = +5%)")
@export_range(0.0, 0.20, 0.005) var max_health_bonus_pct: float = 0.0
@export_range(0.0, 0.20, 0.005) var health_regen_bonus_pct: float = 0.0
@export_range(0.0, 0.20, 0.005) var reload_speed_bonus_pct: float = 0.0
@export_range(0.0, 0.25, 0.005) var core_gain_bonus_pct: float = 0.04
@export_range(0.0, 0.20, 0.005) var spread_reduction_pct: float = 0.0

@export_group("Economía de Fusión (Sin Desperdicio)")
## Cantidad de módulos repetidos del mismo tier necesarios para fusionar al siguiente nivel de estrellas.
@export_range(2, 5, 1) var duplicates_to_fuse: int = 3
@export_range(50, 5000, 50) var upgrade_credits_base: int = 150


## Factor de escalado determinista según estrellas (1★ = 1.0x hasta 6★ = 1.75x) y nivel.
func get_power_scale() -> float:
	var star_mult: float = 1.0 + float(star_tier - 1) * 0.15
	var level_mult: float = 1.0 + float(upgrade_level - 1) * 0.04
	return star_mult * level_mult


func get_effective_modifiers() -> Dictionary:
	var s: float = get_power_scale()
	return {
		"max_health_bonus_pct": minf(max_health_bonus_pct * s, 0.25),
		"health_regen_bonus_pct": minf(health_regen_bonus_pct * s, 0.25),
		"reload_speed_bonus_pct": minf(reload_speed_bonus_pct * s, 0.25),
		"core_gain_bonus_pct": minf(core_gain_bonus_pct * s, 0.30),
		"spread_reduction_pct": minf(spread_reduction_pct * s, 0.25),
	}


func get_next_upgrade_cost() -> int:
	return int(round(upgrade_credits_base * pow(1.35, float(upgrade_level - 1)) * float(star_tier)))
