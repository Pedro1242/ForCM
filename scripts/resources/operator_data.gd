class_name OperatorData
extends Resource
## Definición de datos de un Operador de Ruptura.
## Principio de Paridad Estricta: tanto el Jugador como los Bots leen exactamente
## el mismo archivo .tres para vida, escudo, movilidad, arma y habilidad.

enum Role {
	ATTACKER,   ## Presión en línea media y control de ángulos (ej. Vektor)
	DEFENDER,   ## Sostener zona y absorber daño (ej. Bastion)
	ASSASSIN,   ## Flanqueo rápido y remate (ej. Wraith)
	SPECIALIST, ## Control de área y utilidad táctica (ej. Volt)
}

enum Faction {
	AETHERIS, ## Estética limpia, energía azul/blanca
	OXIDE,    ## Estética industrial, acentos ámbar/carmín
}

@export_group("Identidad")
@export var id: StringName = &"vektor"
@export var display_name: String = "Vektor"
@export var role: Role = Role.ATTACKER
@export var faction: Faction = Faction.AETHERIS
@export_multiline var lore_bio: String = ""
@export var accent_color: Color = Color(0.18, 0.72, 1.0)

@export_group("Estadísticas Base (Paridad Jugador/Bot)")
@export_range(80.0, 1000.0, 5.0) var max_health: float = 220.0
@export_range(0.0, 40.0, 1.0) var health_regen_per_sec: float = 16.0
@export_range(1.0, 10.0, 0.5) var health_regen_delay: float = 4.5

@export_group("Movilidad")
@export_range(3.0, 10.0, 0.1) var walk_speed: float = 5.5
@export_range(5.0, 14.0, 0.1) var sprint_speed: float = 8.4
@export_range(3.0, 8.0, 0.1) var jump_velocity: float = 5.2
@export_range(6.0, 16.0, 0.1) var slide_speed: float = 11.5
@export_range(6.0, 14.0, 0.1) var wall_run_speed: float = 9.2

@export_group("Combate y Equipamiento")
@export var primary_weapon: WeaponData
@export var core_ability: AbilityData
@export_range(20.0, 90.0, 5.0) var base_melee_damage: float = 45.0
@export_range(0.4, 2.0, 0.05) var melee_cooldown: float = 0.85

@export_group("Arte 3D (Modelos .glb / Mixamo opcionales)")
## Escena .glb / .tscn del personaje en tercera persona (si es null usa el placeholder greybox).
@export var character_model_scene: PackedScene
## Escena .glb / .tscn del arma 3D (usada en WeaponSocket de primera y tercera persona).
@export var weapon_model_scene: PackedScene
## Offset de rotación en Y (180° por defecto para modelos de Mixamo que miran hacia +Z).
@export_range(-180.0, 180.0, 15.0) var model_yaw_offset_deg: float = 180.0
@export_range(0.5, 2.0, 0.05) var model_scale: float = 1.0

@export_group("Progresión Justa (Cero Azar)")
@export var unlocked_by_default: bool = false
@export_range(1, 50, 1) var unlock_account_level: int = 1
@export_range(0, 50000, 100) var unlock_credits_cost: int = 0
## Hitos de maestría que desbloquean skins/paletas sin pago ni RNG.
@export var mastery_skin_milestones: Dictionary = {
	"skin_aetheris_carbon": { "kills": 50, "matches": 5 },
	"skin_oxide_hazard": { "kills": 150, "objective_seconds": 300 },
	"skin_vanguard_prime": { "kills": 300, "horde_waves": 30 },
}


func get_total_effective_hp() -> float:
	return max_health
