class_name AbilityData
extends Resource
## Definición de Habilidad de Núcleo (Core Ability) activada al llegar a 100 % de Energía de Núcleo.

enum AbilityType {
	PULSE_VISOR,  ## Vektor: revela siluetas enemigas a través de muros (6 s)
	BARRIER_DOME, ## Bastion: despliega domo que bloquea proyectiles externos (8 s)
	OPTICAL_CAMO, ## Wraith: invisibilidad parcial + velocidad + melee potenciado con tope justo
	SHOCK_MINE,   ## Volt: mina desplegable que ralentiza y silencia habilidades (3 s)
}

@export_group("Identidad")
@export var id: StringName = &"pulse_visor"
@export var display_name: String = "Visor de Pulso"
@export var ability_type: AbilityType = AbilityType.PULSE_VISOR
@export_multiline var description: String = ""

@export_group("Activación y Duración")
@export_range(50.0, 150.0, 5.0) var core_energy_cost: float = 100.0
## Recarga pasiva por segundo (se pausa mientras la habilidad está activa para evitar spam).
@export_range(0.0, 8.0, 0.1) var passive_core_per_sec: float = 2.6
## Energía de Núcleo ganada por cada punto de daño infligido (escala de forma justa entre escopetas, subfusiles y LMG).
@export_range(0.0, 0.25, 0.005) var core_energy_per_damage: float = 0.08
@export_range(1.0, 20.0, 0.5) var duration_seconds: float = 6.0
@export_range(0.0, 40.0, 0.5) var effect_radius: float = 25.0

@export_group("Balanceo Específico (Reglas Anti-One-Shot)")
@export_range(1.0, 1.6, 0.05) var speed_multiplier: float = 1.0
## Multiplicador de daño cuerpo a cuerpo (ej. Wraith en camuflaje).
@export_range(1.0, 2.5, 0.05) var melee_damage_multiplier: float = 1.0
## Tope duro de daño melee para garantizar que un Asesino NUNCA elimine de un golpe
## a un Defensor con salud/escudo completos (paridad justa para jugador y bots).
@export_range(50.0, 160.0, 5.0) var hard_melee_damage_cap: float = 135.0
## Vida del escudo desplegable (solo aplica a BARRIER_DOME).
@export_range(0.0, 1000.0, 25.0) var deployable_health: float = 450.0
## Porcentaje de ralentización en área (solo aplica a SHOCK_MINE).
@export_range(0.0, 0.7, 0.05) var slow_factor: float = 0.45
@export_range(0.0, 6.0, 0.5) var silence_duration: float = 3.0


func compute_fair_melee_damage(base_melee: float) -> float:
	return minf(base_melee * melee_damage_multiplier, hard_melee_damage_cap)


func compute_damage_core_gain(damage: float) -> float:
	return maxf(damage, 0.0) * core_energy_per_damage
