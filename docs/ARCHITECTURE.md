# PROJECT VANGUARD: ZERO PROTOCOL — Arquitectura Técnica (Godot 4)

## 1. Estructura de Carpetas y Escenas

```text
res://
├── project.godot                     # Configuración Godot 4 (Mobile/Forward+, InputMap, Capas 3D)
├── docs/
│   └── ARCHITECTURE.md               # Este documento
├── data/                             # Instancias .tres compartidas por Jugador y Bots (Paridad 100%)
│   ├── operators/
│   │   ├── vektor.tres               # Atacante (Aetheris)
│   │   ├── bastion.tres              # Defensor (Aetheris)
│   │   ├── wraith.tres               # Asesino (Oxide)
│   │   └── volt.tres                 # Especialista (Oxide)
│   ├── weapons/
│   │   ├── ar_pulse_mk1.tres         # Fusil de asalto (Vektor)
│   │   ├── lmg_aegis.tres            # Ametralladora ligera (Bastion)
│   │   ├── sg_phantom.tres           # Escopeta táctica (Wraith)
│   │   └── smg_arc.tres              # Subfusil (Volt)
│   ├── abilities/
│   │   ├── pulse_visor.tres          # Visor de Pulso (6s)
│   │   ├── barrier_dome.tres         # Domo de Barrera (8s)
│   │   ├── optical_camo.tres         # Camuflaje Óptico (melee con tope anti-one-shot)
│   │   └── shock_mine.tres           # Mina de Choque (3s ralentización/silencio)
│   └── modules/                      # Plantillas de Módulos de Equipo (1★ a 6★)
├── scenes/
│   ├── main/
│   │   ├── main_menu.tscn            # Lobby local: selección de modo, operador y banco de módulos
│   │   └── match_bootstrap.tscn      # Carga mapa, modo de juego, jugador y escuadras de bots
│   ├── player/
│   │   └── player.tscn               # CharacterBody3D + PlayerController + HUD enlazado por señales
│   ├── bots/
│   │   └── bot_operator.tscn         # CharacterBody3D + NavigationAgent3D + FSM por rol
│   ├── abilities/
│   │   ├── barrier_dome.tscn         # Escudo desplegable físico (Layer 6: Barrier)
│   │   └── shock_mine.tscn           # Trampa con Area3D y pulso de estado
│   ├── maps/
│   │   ├── test_arena.tscn           # Campo de pruebas greybox (Milestone 1B)
│   │   ├── training_target.tscn      # Diana con HealthComponent y head_hurtbox
│   │   └── arena_sector_01.tscn      # Mapa MVP 3 carriles + paneles WallRunSurface + NavigationRegion3D
│   └── ui/
│       ├── hud.tscn                  # Retícula, hitmarker, munición, Core Energy y monitor F3
│       ├── pause_settings_menu.tscn  # Pausa (Esc) + Presets gráficos y ajustes en tiempo real
│       ├── progression_panel.tscn    # Nivel, Maestría, desbloqueo directo de operadores
│       └── gear_forge_panel.tscn     # Mejora y fusión 3-a-1 de módulos (1–6★)
├── scripts/
│   ├── resources/
│   │   ├── operator_data.gd          # OperatorData (.tres)
│   │   ├── weapon_data.gd            # WeaponData (.tres)
│   │   ├── ability_data.gd           # AbilityData (.tres)
│   │   └── gear_module_data.gd       # GearModuleData (.tres)
│   ├── systems/
│   │   ├── save_manager.gd           # Autoload: persistencia local en JSON (user://vanguard_profile.json)
│   │   ├── settings_manager.gd       # Autoload: presets gráficos y user://settings.cfg en tiempo real
│   │   ├── tracer_pool.gd            # Object Pool sin asignaciones para trazadores de bala
│   │   ├── health_component.gd       # Vida + Escudo + Paridad de daño
│   │   └── match_manager.gd          # (Milestone 3) Control de Zona 4v4 y Modo Horda PvE
│   ├── player/
│   │   └── player_controller.gd      # (Milestone 1) Movimiento ágil, wall-run, raycast, TracerPool y Core Energy
│   ├── ai/
│   │   ├── bot_controller.gd         # (Milestone 2) Paridad de stats, tiempo de reacción y dispersión
│   │   └── bot_role_fsm.gd           # (Milestone 2) Estados tácticos por rol (Defensor/Atacante/Asesino/Esp.)
│   └── ui/
│       ├── hud_controller.gd         # Escucha señales de PlayerController + monitor de rendimiento (F3)
│       └── pause_settings_menu.gd    # Menú de pausa y gráficos al vuelo (Esc)
└── assets/
    ├── materials/                    # Materiales PBR limpios (Aetheris azul/blanco, Oxide ámbar/carmín)
    ├── models/                       # Meshes glTF 2.0 (greybox en Fase 1, low-poly estilizado luego)
    └── audio/                        # SFX: disparos, hitmarker, recarga, slide, wall-run, core ready
```

## 2. Capas de Física 3D (Collision Layers)

| Capa | Nombre | Uso |
| --- | --- | --- |
| 1 | `World` | Suelo, muros sólidos, coberturas y geometría del mapa. |
| 2 | `WallRunSurface` | Paneles marcados para *wall-running* automático (también soporta grupo `"wall_run"`). |
| 3 | `Player` | Cuerpo físico del jugador. |
| 4 | `Bot` | Cuerpo físico de bots aliados y enemigos. |
| 5 | `Hurtbox` | Áreas de impacto (cuerpo y cabeza con grupo `"head_hurtbox"`). |
| 6 | `Barrier` | Domo de Barrera de Bastion (bloquea proyectiles externos). |
| 7 | `ObjectiveZone` | `Area3D` de Control de Zona / Nodo del Modo Horda. |

## 3. Reglas de Diseño Inmutables

1. **Paridad Jugador/Bot:** Tanto `player.tscn` como `bot_operator.tscn` reciben exactamente el mismo `OperatorData` (`.tres`). Ningún bot puede tener multiplicadores ocultos de daño o vida (en oleadas de Jefe del Modo Horda se usa un `OperatorData` explícito y telegrafiado, jamás trampas silenciosas).
2. **Tope Anti-One-Shot:** `AbilityData.compute_fair_melee_damage()` aplica `hard_melee_damage_cap` para impedir que un Asesino elimine de un solo golpe a un Defensor con salud y escudo completos.
3. **Desacoplamiento por Señales:** `PlayerController` nunca manipula nodos de UI directamente; emite señales (`ammo_changed`, `hit_confirmed`, `core_energy_changed`, `ability_activated`) para que el HUD, el audio y el registro de estadísticas de partida se conecten de forma limpia.

## 4. Presupuesto Técnico de Rendimiento (iGPU / 8 GB RAM / Android)

**Hardware objetivo mínimo (60 FPS estables en preset `MEDIO` o `BAJO`):**
- Portátil con **Intel Core i5-12450H**, gráfica integrada **Intel UHD Graphics** y **8 GB de RAM compartida** (RAM + VRAM comparten ancho de banda).
- Dispositivos **Android** gama media (Vulkan / renderizador `Mobile`).

### Reglas Obligatorias a partir del Milestone 2

| Área | Presupuesto estricto | Implementación / Regla práctica |
| --- | --- | --- |
| **Tiempo de fotograma** | `<= 16.6 ms` (60 FPS estables) | Medir siempre con el monitor **F3** (`Performance.get_monitor()`). Si `Frame > 16.6 ms` en `MEDIO`, optimizar antes de añadir más contenido. |
| **Renderizador y Resolución 3D** | `Mobile` + `SCALING_3D_MODE_BILINEAR` | Nunca usar FSR2 (solo Forward+). Escalar únicamente 3D (`0.65 / 0.85 / 1.0`) para mantener la UI 2D nítida. |
| **Luces en tiempo real** | Máximo **1 `DirectionalLight3D`** global + **<= 4 `OmniLight3D` / `SpotLight3D`** simultáneas sin sombras | Las luces puntuales (habilidades, acentos de mapa) **no proyectan sombras** (`shadow_enabled = false`) y tienen `omni_range <= 10 m`. Usar materiales emisivos + *LightmapGI* en mapas finales. |
| **Sombras** | Controladas por `SettingsManager` | Preset `BAJO`: sombras desactivadas + atlas `0/1024`. Preset `MEDIO`: 2 splits, distancia máx. `45 m`. Desactivar `cast_shadow` en efectos, trazadores, proyectiles y utilería menor. |
| **Draw Calls** | `<= 120` en arena 4v4 / `<= 180` en Horda | Reutilizar materiales compartidos (`StandardMaterial3D`), usar `MultiMeshInstance3D` para elementos repetitivos del mapa y evitar materiales únicos por objeto salvo destellos controlados. |
| **Object Pooling obligatorio** | **0 `new()` / `queue_free()` en combate sostenido** | Todo efecto frecuente (trazadores de bala via `TracerPool`, chispas de impacto, casquillos, proyectiles y minas reutilizables) debe salir de un pool preasignado al cargar la escena. |
| **Memoria (RAM + VRAM compartida)** | RAM estática `< 450 MB`, VRAM `< 400 MB` | Texturas de escenario `<= 1024×1024` (512 px para props), compresión VRAM (`BPTC`/`ETC2`), mallas *low-poly* limpias (`<= 4 000` triángulos por operador/bot). |
| **Postprocesado** | Sin SSAO, SSR ni SDFGI | Solo *Tonemap* ligero y `Glow` opcional (desactivado por defecto en `BAJO` y `MEDIO` para ahorrar ancho de banda de memoria en iGPU). |
| **IA de Bots (`NavigationAgent3D`)** | Recálculo escalonado (`0.15–0.25 s` por bot) | No recalcular rutas de los 7 bots ni lanzar *raycasts* de visión todos en el mismo frame; distribuir las actualizaciones de IA por turnos (*time-slicing*). |

## 5. Escalabilidad Multijugador y Hosting

Aunque el MVP es **100 % offline/PvE**, toda la arquitectura a partir del Milestone 2 se construye desacoplada para escalar a multijugador en tiempo real (**Host autoritativo con `ENetMultiplayerPeer`** + servidor dedicado `godot --headless`) sin reescribir la jugabilidad base.

### 5.1. Separación "Cerebro" vs. "Cuerpo" y Autoridad

- **Cerebro (Driver / Control):** decide *qué* acciones intentar en cada fotograma o tick. Puede ser:
  - **Input local** (`PlayerController` leyendo teclado y ratón del jugador local).
  - **IA de Bots** (`BotController` + `BotRoleFSM` ejecutándose únicamente en el Host/Servidor).
  - **Red (Futuro)** (intenciones recibidas vía RPC desde clientes remotos).
- **Cuerpo (Componentes reutilizables):** ejecuta *cómo* se resuelven las mecánicas de combate usando los mismos `.tres` (`OperatorData`, `WeaponData`, `AbilityData`):
  - `HealthComponent`: vida, escudo regenerable, daño, eliminación y reaparición.
  - `WeaponComponent`: cadencia, dispersión, recarga, *raycasts* y trazadores mediante `TracerPool`.
  - `AbilityComponent`: Energía de Núcleo, validación de coste/cooldown, ejecución y limpieza de las 4 habilidades.
- **Autoridad limpia (`is_multiplayer_authority()`):**
  - El **Cerebro** solo procesa entrada local o decisiones de IA en el nodo con autoridad correspondiente (`is_multiplayer_authority()`).
  - El **Host/Servidor** mantiene la autoridad final sobre daño aplicado, muertes, estado de habilidades, bots y puntuación de partida para evitar trampas y desincronizaciones.
  - Los efectos puramente visuales/UI (HUD, hitmarkers, sonidos, trazadores) reaccionan a señales emitidas por el Cuerpo, manteniendo la lógica 100 % ejecutable en modo `--headless` (sin gráficos).

### 5.2. Paridad Offline = Host Local (`127.0.0.1`)

- El modo offline/PvE **no usa una lógica paralela ni atajos exclusivos**: ejecuta exactamente el mismo `MatchManager`, las mismas reglas de combate y la misma IA de bots que correrán en un servidor dedicado online, operando como un **Host local en `127.0.0.1`** (autoridad local sin latencia).
- De este modo, cualquier corrección de balance, habilidad o comportamiento de bot funciona de forma idéntica en solitario, en LAN y en servidores dedicados.

### 5.3. Plan de Hosting Escalable por Etapas

| Etapa | Arquitectura de Red / Hosting | Coste estimado | Cuándo usarla |
| --- | --- | --- | --- |
| **1. Listen Server / LAN** | Un jugador actúa como Host (`ENetMultiplayerPeer`) y los demás se conectan directamente en LAN o por IP/túnel. | **$0 / mes** | Pruebas iniciales con amigos, cooperativo en Horda y partidas privadas 4v4. |
| **2. Servidores Comunitarios** | Binario oficial de servidor dedicado (`godot --headless`) empaquetado en **Docker** + lista maestra ligera (*server browser*) para que la comunidad hospede sus propias salas. | **$0 / mes** (auto-hosteado) | Lanzamiento open-source comunitario sin dependencia de infraestructura centralizada. |
| **3. VPS Económico / Cloud Gratis** | Instancias dedicadas con `godot --headless` en **Oracle Cloud Always Free** (ARM/AMD) o un VPS básico de bajo coste con contenedores Docker. | **$0 – $6 / mes** | Mantener servidores oficiales estables 24/7 para una comunidad pequeña/mediana. |
| **4. Orquestación Elástica** | Despliegue automático de contenedores `--headless` bajo demanda por región con **Hathora** o **Agones** (Kubernetes). | **Escalable según uso** | Crecimiento masivo con picos de jugadores simultáneos y *matchmaking* multi-región. |

## 6. Seguridad, Identidad y Escalabilidad de Backend

Para que futuras actualizaciones (autenticación online, tablas de clasificación globales y servidores dedicados) nunca requieran reescribir la UI ni comprometan datos de usuarios, el proyecto aplica una capa aislada en `AuthService` (`scripts/systems/auth_profile_service.gd`):

### 6.1. Reglas de Seguridad Inmutables
1. **Cero contraseñas en texto plano:** en modo local se usa sal criptográfica aleatoria por usuario (`Crypto.generate_random_bytes(16)`) + 2048 iteraciones SHA-256 + comparación en tiempo constante. Al activar backend remoto (`REMOTE_HTTPS`), el servidor debe usar **Argon2id** sobre **TLS 1.3 (HTTPS)** y tokens de sesión **JWT de vida corta** (jamás almacenar contraseñas ni secretos de servidor en el cliente Godot).
2. **Sanitización estricta de entradas:** los `callsign` se validan con lista blanca (`[A-Za-z0-9_-]`, 3–16 caracteres) para prevenir inyecciones de texto, BBCode o *path traversal* al crear archivos de perfil (`user://profiles/<account_id>.json`).
3. **Protección contra fuerza bruta:** `AuthService` limita intentos fallidos consecutivos (5 intentos → bloqueo temporal de 15 s en cliente y *rate-limiting* obligatorio por IP/cuenta en backend remoto).
4. **Integridad y Autoridad en Rankings:** los registros locales llevan *checksum* SHA-256 y validación de rangos imposibles (ej. `horde_wave <= 20`, bajas no negativas). En modo online, **solo el servidor dedicado (`--headless`)** puede firmar y enviar resultados al ranking global; el cliente jamás envía puntuaciones arbitrarias.
5. **Compatibilidad entre versiones (`schema_version`):** tanto `SaveManager` como `AuthService` versionan su esquema JSON y fusionan campos nuevos con valores por defecto sin borrar el progreso previo del jugador.
