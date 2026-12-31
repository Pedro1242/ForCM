# Registro de Mejoras Autónomas — PROJECT VANGUARD: ZERO PROTOCOL

Aquí se registran automáticamente todas las mejoras completadas por los agentes programados (`Vanguard Mejoras Nocturnas (4h)` y `Vanguard Mejoras Activas (10m)`), con los archivos tocados, resultado de verificación en Godot 4.8 `--headless` y pasos para probar con F5.

---

### 2026-12-30 17:05 — [P1-01] Racha de bajas y medallas rápidas en HUD

- **Resumen de cambios:**
  - Se precreó un único `PanelContainer` (`StreakPanel`) con `MarginContainer` y `Label` (`StreakLabel`) dentro de `Root/SafeRoot` en `scenes/ui/hud.tscn`, centrado debajo de `TopCenter` (`y: 114–152`) para evitar cualquier solapamiento con el marcador superior (`MatchStatusPanel`), el banner de habilidad (`BannerLabel`), el `KillFeedBox` y la retícula central.
  - En `scripts/ui/hud_controller.gd` se añadió el contador de racha en vida (`_kill_streak`), reiniciado automáticamente al enlazar al jugador, iniciar la intro cinemática o morir (`_on_respawn_state_changed`).
  - Al alcanzar `2` o más bajas seguidas (`_on_kill_confirmed`), se actualiza y reutiliza el `StreakPanel`/`StreakLabel` con medallas en español (`DOBLE BAJA • x2`, `TRIPLE BAJA • x3`, `CUÁDRUPLE BAJA • x4`, `¡IMPARABLE! • xN`) y una animación `Tween` ligera (escala + fundido, pausable con `TWEEN_PAUSE_STOP`) sin crear ni destruir nodos en combate y protegida en modo `--headless`.
- **Archivos modificados:**
  - `scenes/ui/hud.tscn`
  - `scripts/ui/hud_controller.gd`
  - `docs/ROADMAP_QUEUE.md`
  - `docs/AUTO_DEV_LOG.md`
- **Verificación headless (Godot 4.8):**
  - `--headless --path c:/ForCM --editor --quit`: **OK** (código de salida `0`, `0` errores).
  - Arranque `--headless --quit-after 5` en `scenes/main/main_menu.tscn`, `scenes/main/match_bootstrap.tscn`, `scenes/maps/test_arena.tscn` y `scenes/ui/hud.tscn`: **OK** (código de salida `0`, `0` errores).
- **Cómo probarlo con F5:**
  1. Abre el proyecto en Godot 4.8 y pulsa **F5** (o abre `scenes/maps/test_arena.tscn` con **F6** para prueba directa).
  2. Inicia una partida (4v4, Horda o Campo de Pruebas) y elimina 2, 3, 4 y 5 enemigos/dianas seguidos sin morir.
  3. Verifica que aparezca el banner animado en la parte superior central (`DOBLE BAJA`, `TRIPLE BAJA`, `CUÁDRUPLE BAJA`, `¡IMPARABLE!`) sin tapar el marcador ni el Kill Feed, y que el contador se reinicie al caer eliminado.


---

### 2026-12-30 17:20 — [P1-02] Feedback de disparo crítico (headshot) y baja confirmada en retícula + audio

- **Resumen de cambios:**
  - Se creó el componente ligero [reticle_feedback.gd](file:///c:/ForCM/scripts/ui/reticle_feedback.gd) (`ReticleFeedback`, 1 único nodo `Control` precreado dentro de `CrosshairCenter` en `scenes/ui/hud.tscn`, con `_process` apagado en reposo y 0 asignaciones en combate) que dibuja por vectores tres respuestas diferenciadas en la retícula:
    - **Impacto normal:** aspa diagonal blanca compacta con leve expansión.
    - **Disparo crítico (headshot):** aspa dorada ampliada, aro expansivo dorado breve y destello axial central.
    - **Baja confirmada:** pulso doble rojo/dorado expansivo alrededor del centro.
  - En `scripts/ui/hud_controller.gd` se conectó `ReticleFeedback`, se añadió acumulación en ventana de `0.02 s` para disparos multi-perdigón (escopeta) sin solapar ráfagas rápidas, pop de escala y destello de color en `Dot` / `TickTop/Bottom/Left/Right` / `Hitmarker` (`✕ N` blanco vs `✕ N!` dorado con expansión breve `_hit_gap_boost`), y pulso rojo/dorado animado en `KillBadge` (`✦ BAJA CONFIRMADA`), todo sin `new()`/`instantiate()`/`queue_free()` en combate y limpiado al morir o en intro.
  - En `scripts/systems/audio_manager.gd` se reemplazó el tono de baja confirmada por `_synth_kill_confirm_chime` (`1396.91 Hz -> 2093.0 Hz`, doble tono agudo limpio con armónico suave) y se añadió `play_hit_feedback(is_headshot, was_killed)` reutilizando el pool fijo `_voices_2d` (0 reproductores nuevos) y evitando apilamiento de múltiples perdigones en el mismo frame; además se eliminó el `.wav` antiguo `assets/audio/sfx/kill_confirm.wav` para que el editor regenere el nuevo tono limpio. Se enlazó desde `scripts/player/player_controller.gd`.
- **Archivos modificados:**
  - `scripts/ui/reticle_feedback.gd` (nuevo)
  - `scenes/ui/hud.tscn`
  - `scripts/ui/hud_controller.gd`
  - `scripts/systems/audio_manager.gd`
  - `scripts/player/player_controller.gd`
  - `assets/audio/sfx/kill_confirm.wav` y `assets/audio/sfx/kill_confirm.wav.import` (eliminados para regenerar el base actualizado)
  - `docs/ROADMAP_QUEUE.md`
  - `docs/AUTO_DEV_LOG.md`
- **Verificación headless (Godot 4.8):**
  - `--headless --path c:/ForCM --editor --quit`: **OK** (código de salida `0`, `0` errores).
  - Arranque `--headless --quit-after 5` en `scenes/main/main_menu.tscn`, `scenes/main/match_bootstrap.tscn`, `scenes/maps/test_arena.tscn` y `scenes/ui/hud.tscn`: **OK** (código de salida `0`, `0` errores).
  - `--check-only` en `scripts/ui/reticle_feedback.gd` y `scripts/systems/audio_manager.gd`: **OK** (código de salida `0`).
- **Cómo probarlo con F5:**
  1. Abre el proyecto en Godot 4.8 y pulsa **F5** (o abre `scenes/maps/test_arena.tscn` con **F6** para prueba directa en el campo de tiro).
  2. Dispara al cuerpo de una diana o bot: verás el aspa blanca compacta, `✕ daño` en blanco y un hitmarker seco.
  3. Dispara a la cabeza (`head_hurtbox`): verás el destello dorado en retícula + aro expansivo + breve apertura de las líneas de la mira + `✕ daño!` dorado y el ping de headshot.
  4. Elimina una diana o enemigo: verás el pulso rojo/dorado en la retícula junto a `✦ BAJA CONFIRMADA` y escucharás el nuevo tono agudo limpio de confirmación.


---

### 2026-12-30 17:35 — [P1-03] Indicador táctico de recarga baja y munición crítica

- **Resumen de cambios:**
  - En `scenes/ui/hud.tscn` se precreó un único `Label` (`ReloadHintLabel`) dentro de `Root/SafeRoot/CrosshairCenter` (`[R] RECARGAR`, `y: 64..84`) debajo de `CrosshairReloadBar` y `KillBadge`, sin solapamiento ni creación/destrucción de nodos en combate.
  - En `scripts/ui/hud_controller.gd` se actualizó `_on_ammo_changed` para evaluar el umbral exacto `<= 25 %` del cargador, tintando en ámbar (`Color(1.0, 0.72, 0.18)`) tanto `AmmoLabel` como `AmmoIcon` (y en rojo-ámbar crítico `Color(1.0, 0.34, 0.22)` cuando llega a `0`), y mostrando el aviso pulsante `[R] RECARGAR` solo cuando no se está recargando, no hay intro/respawn y no está activo el HUD táctil (`SettingsManager.is_touch_ui_enabled()`), escuchando además `SettingsManager.touch_settings_changed` para actualizarse al vuelo.
  - En `scripts/systems/audio_manager.gd` se añadió el efecto sintetizado `&"dry_fire"` (`_synth_dry_fire_click`) dentro del diccionario `_streams` reutilizando el pool fijo `_voices_2d` (0 nodos `AudioStreamPlayer` nuevos y seguro en `--headless`).
  - En `scripts/player/player_controller.gd` se añadió `_try_trigger_dry_fire_feedback()` (con enfriamiento de `0.16 s` y protegido por `is_multiplayer_authority()`), disparado en pulsación fresca del gatillo en PC (`Input.is_action_just_pressed("fire")`) y táctil (`set_touch_firing`) cuando `weapon_component.current_ammo <= 0`.
- **Archivos modificados:**
  - `scenes/ui/hud.tscn`
  - `scripts/ui/hud_controller.gd`
  - `scripts/player/player_controller.gd`
  - `scripts/systems/audio_manager.gd`
  - `docs/ROADMAP_QUEUE.md`
  - `data/roadmap_queue.txt`
  - `data/changelog.txt`
  - `docs/AUTO_DEV_LOG.md`
- **Verificación headless (Godot 4.8):**
  - `--headless --path c:/ForCM --editor --quit`: **OK** (código de salida `0`, `0` errores).
  - Arranque `--headless --quit-after 5` en `scenes/main/main_menu.tscn`, `scenes/main/match_bootstrap.tscn`, `scenes/maps/test_arena.tscn` y `scenes/ui/hud.tscn`: **OK** (código de salida `0`, `0` errores).
  - `--check-only` en `scripts/systems/audio_manager.gd`: **OK** (código de salida `0`).
- **Cómo probarlo con F5:**
  1. Abre el proyecto en Godot 4.8 y pulsa **F5** (o abre `scenes/maps/test_arena.tscn` con **F6**).
  2. Dispara hasta quedar en `<= 25 %` del cargador (ej. `<= 7` balas en Rifle de Pulso, `<= 2` en Escopeta): verás el contador e icono de munición en ámbar y el aviso `[R] RECARGAR` debajo de la retícula.
  3. Activa la simulación táctil desde **Pausa (`Esc`)** y comprueba que `[R] RECARGAR` se oculta automáticamente en modo táctil.
  4. Vacía el cargador a `0` y pulsa clic izquierdo o el botón táctil de disparo mientras recarga: escucharás el clic seco metálico de disparo en vacío.


---

### 2026-12-30 17:45 — [P1-04] Pulido del golpe cuerpo a cuerpo (Melee) y feedback de impacto

- **Resumen de cambios:**
  - En `scripts/systems/weapon_component.gd` se amplió la señal `melee_performed(did_hit, damage, stealth_empowered, hit_surface)` para distinguir golpes efectivos, impacto sobre superficies/barreras y ataques potenciados desde Camuflaje Óptico de Wraith (respetando `AbilityData.compute_fair_melee_damage()` con tope duro anti-one-shot de `135 dmg`), además de emitir chispas mediante `VfxPool.spawn_impact(...)` sin asignaciones nuevas en combate.
  - En `scripts/player/weapon_view_model.gd` se reemplazó el desplazamiento simple por una animación procedural en 3 fases (preparación rápida, tajo/empuje diagonal hacia el centro y recuperación suave), junto a `trigger_melee_impact_rebound(empowered)` para dar peso seco al conectar un golpe y un destello breve en el material de acento al ejecutar melee potenciado en sigilo.
  - En `scripts/player/player_controller.gd` se unificó el disparo de melee (PC y táctil) en `_perform_melee_attack()` y se añadió sacudida direccional de cámara (`_trigger_directional_camera_shake`, aplicada sobre `Head` en cabeceo, guiñada y alabeo sin crear nodos nuevos y protegida en `--headless`), además de propagar la señal `melee_performed` al HUD.
  - En `scripts/ai/bot_controller.gd` se conectó `weapon_component.melee_performed` para reproducir audio espacial 3D de impacto metálico o corte al aire y animar el rig en 3.ª persona manteniendo estricta paridad Jugador/Bot.
  - En `scripts/systems/audio_manager.gd` se reemplazó `melee_hit` por `_synth_metallic_melee_hit` (pegada subgrave + armónicos metálicos inarmónicos + transitorio seco) y se añadió `&"melee_hit_empowered"` para el remate en sigilo de Wraith usando el pool fijo `_voices_2d`.
  - En `scripts/ui/reticle_feedback.gd`, `scripts/ui/hud_controller.gd` y `scenes/ui/hud.tscn` se añadió `trigger_melee_hit(empowered)` (arco de tajo en la retícula), ampliación de `Hitmarker` (`✕ <dmg> SIGILO`) y confirmación clara en `BannerLabel` (`⚡ GOLPE EN SIGILO POTENCIADO • <dmg> DMG`) sin crear ni destruir nodos en combate.
- **Archivos modificados:**
  - `scripts/systems/weapon_component.gd`
  - `scripts/player/weapon_view_model.gd`
  - `scripts/player/player_controller.gd`
  - `scripts/ai/bot_controller.gd`
  - `scripts/systems/audio_manager.gd`
  - `scripts/ui/reticle_feedback.gd`
  - `scripts/ui/hud_controller.gd`
  - `scenes/ui/hud.tscn`
  - `docs/ROADMAP_QUEUE.md`
  - `data/roadmap_queue.txt`
  - `data/changelog.txt`
  - `docs/AUTO_DEV_LOG.md`
- **Verificación headless (Godot 4.8):**
  - `--headless --path c:/ForCM --editor --quit`: **OK** (código de salida `0`, `0` errores).
  - Arranque `--headless --quit-after 5` en `scenes/main/main_menu.tscn`, `scenes/main/match_bootstrap.tscn`, `scenes/maps/test_arena.tscn` y `scenes/ui/hud.tscn`: **OK** (código de salida `0`, `0` errores).
  - `--check-only` en `scripts/systems/audio_manager.gd` y `scripts/ui/reticle_feedback.gd`: **OK** (código de salida `0`).
- **Cómo probarlo con F5:**
  1. Abre el proyecto en Godot 4.8 y pulsa **F5** (o abre `scenes/maps/test_arena.tscn` con **F6** para ir directo al campo de tiro).
  2. Pulsa `V` (o el botón táctil `MELEE`) al aire, contra un muro y contra una diana o bot: observarás la animación en 3 fases del arma, el rebote seco al conectar, la sacudida direccional de cámara y el sonido metálico de impacto.
  3. Selecciona a **Wraith** (tecla `3` en Campo de Tiro, o en Despliegue), carga/activa **Camuflaje Óptico** (`Q`, o `F4` en Sandbox) y golpea cuerpo a cuerpo (`V`) a una diana o bot: verás el tajo cian/dorado en la retícula, `✕ 124 SIGILO`, el banner `⚡ GOLPE EN SIGILO POTENCIADO • 124 DMG` (respetando el tope justo de `135 dmg`) y escucharás el impacto metálico potenciado.


---

### 2026-12-30 17:40 — [P1-05] Mini-brújula táctica superior ligera (sin TextureRect pesados)

- **Resumen de cambios:**
  - Se creó `scripts/ui/tactical_compass.gd` (`class_name TacticalCompass`, `extends Control`) dibujado íntegramente en `_draw()` de un solo nodo `Control` sin `TextureRect` ni asignaciones de memoria durante combate (`PackedFloat32Array`, `PackedInt32Array`, `PackedStringArray` y polígonos preasignados en `_ready()`, con protección `DisplayServer.get_name() == "headless"`).
  - Muestra rumbos cardinales en español (`N / E / S / O`), intercardinales (`NE / SE / SO / NO`), marcas cada `15°` con arco frontal de `160°`, indicador central superior y desvanecimiento suave en los extremos.
  - Incluye un marcador de dirección hacia `ObjectiveZone` sobre el riel inferior (diamante con contorno oscuro y flecha direccional lateral cuando el objetivo queda fuera del arco visible) para no solaparse nunca con las letras cardinales.
  - En `scenes/ui/hud.tscn` se ubicó `TacticalCompass` dentro de `Root/SafeRoot/TopCenter` justo debajo de `MatchStatusPanel` (ocultándose automáticamente durante la intro de 20 s y sin solapar `BannerLabel` ni `StreakPanel`).
  - En `scripts/ui/hud_controller.gd` se conectó `tactical_compass.set_player(player)` en `bind_to_player()` y se expuso `set_compass_objective(world_pos, color, active)`.
  - En `scripts/systems/match_manager.gd` (Control de Zona 4v4 y Modo Horda, compatible con ENet y clientes remotos vía `_refresh_match_hud()`) y `scripts/maps/test_arena_controller.gd` se enlaza la posición y color dinámico de la Zona/Objetivo.
- **Archivos modificados/creados:**
  - `scripts/ui/tactical_compass.gd` (nuevo)
  - `scenes/ui/hud.tscn`
  - `scripts/ui/hud_controller.gd`
  - `scripts/systems/match_manager.gd`
  - `scripts/maps/test_arena_controller.gd`
  - `docs/ROADMAP_QUEUE.md`
  - `data/roadmap_queue.txt`
  - `data/changelog.txt`
  - `docs/AUTO_DEV_LOG.md`
- **Verificación headless (Godot 4.8):**
  - `--headless --path c:/ForCM --editor --quit`: **OK** (código de salida `0`, `0` errores).
  - `--check-only` en `scripts/ui/tactical_compass.gd`: **OK** (código de salida `0`).
  - Arranque `--headless --quit-after 5` en `scenes/main/main_menu.tscn`, `scenes/main/match_bootstrap.tscn`, `scenes/maps/test_arena.tscn` y `scenes/ui/hud.tscn`: **OK** (código de salida `0`, `0` errores).
- **Cómo probarlo con F5:**
  1. Abre el proyecto en Godot 4.8 y pulsa **F5** (Despliegue en Control de Zona o Horda) o **F6** sobre `scenes/maps/test_arena.tscn`.
  2. Observa la mini-brújula táctica centrada justo debajo del marcador superior (`N / E / S / O`, marcas de `15°` y diamante del objetivo en el riel inferior).
  3. Gira la cámara 360°: `N` apunta hacia `-Z` (lado Oxide), `S` hacia `+Z` (lado Aetheris), `E` hacia `+X` y `O` hacia `-X`, mientras el diamante sigue la dirección de la Zona/Objetivo y cambia de color según su estado de captura/disputa.


---

### 2026-12-30 17:52 — [P2-01] Llamadas tácticas y roles diferenciados en bots (`bot_controller.gd`)

- **Resumen de cambios:**
  - En `scripts/ai/bot_role_fsm.gd` se refinó `BotRoleFSM.evaluate()` usando un diccionario `_result` preasignado (0 asignaciones por tick de IA) y ejes relativos a la arena (`map_fwd` / `map_right` desde `_spawn_position` hacia `objective_position`) para diferenciar claramente los 4 roles:
    - **Bastion (`DEFENDER`):** prioriza entrar y sostener el interior de la zona (`<= 3.8 m`), y despliega **Domo de Barrera** al bajar de `60 %` de vida bajo amenaza/combate sin abandonar el punto mientras tenga Domo disponible.
    - **Wraith (`ASSASSIN`):** mantiene compromiso persistente de carril (`flank_lane_sign`), se desvía hacia carriles laterales (`±19.5 m` proyectados al `NavigationMesh` válido) para rodear al enemigo, activa **Camuflaje Óptico** al aproximarse y remata con escopeta/melee.
    - **Volt (`SPECIALIST`):** rota por 3 accesos clave de la zona (`_get_zone_access_point`) y orienta `ability_aim_dir` hacia la entrada para plantar **Mina de Choque** en los accesos (evitando sobrescribir una mina activa gracias a `AbilityComponent.has_active_deployable()`).
    - **Vektor (`ATTACKER`):** cubre ángulos medios (`11–18 m`) y activa **Visor de Pulso** cuando pierde línea de visión (`lost_los_recently` o `has_target and not has_los`).
  - En `scripts/abilities/barrier_dome.gd`, `scripts/abilities/shock_mine.gd` y `scripts/systems/ability_component.gd` se añadió `is_active_deployable()` / `has_active_deployable()` para consultar el estado del desplegable poolado sin crear ni destruir nodos.
  - En `scripts/ai/bot_controller.gd` se mantuvo intacto el *time-slicing* (`0.20 s` escalonado en 8 slots), se añadió memoria breve de pérdida de línea de visión (`_lost_los_timer`, `_last_seen_target`), temporizador de daño reciente (`_recent_damage_timer`), ajuste de destino al `NavigationMesh` con `NavigationServer3D.map_get_closest_point()` y la señal `tactical_callout(bot, callout_id, message)` con enfriamiento por bot (`8–12 s`).
  - En `scripts/ui/hud_controller.gd`, `scripts/systems/match_manager.gd` y `scripts/maps/test_arena_controller.gd` se conectaron las llamadas tácticas de bots aliados al HUD (`show_tactical_callout`, reutilizando `AnnouncerSubtitlePanel` sin interrumpir mensajes prioritarios `[COMANDO]` ni asignar nodos nuevos), con control por equipo, enfriamiento de escuadra (`4.5 s`), sonido sutil `&"radio_cue"`, protección `--headless` y RPC autoritativo `rpc_push_tactical_callout` para ENet.
- **Archivos modificados:**
  - `scripts/ai/bot_role_fsm.gd`
  - `scripts/ai/bot_controller.gd`
  - `scripts/abilities/barrier_dome.gd`
  - `scripts/abilities/shock_mine.gd`
  - `scripts/systems/ability_component.gd`
  - `scripts/ui/hud_controller.gd`
  - `scripts/systems/match_manager.gd`
  - `scripts/maps/test_arena_controller.gd`
  - `docs/ROADMAP_QUEUE.md`
  - `data/roadmap_queue.txt`
  - `data/changelog.txt`
  - `docs/AUTO_DEV_LOG.md`
- **Verificación headless (Godot 4.8):**
  - `--headless --path c:/ForCM --editor --quit`: **OK** (código de salida `0`, `0` errores).
  - `--check-only` en `scripts/ai/bot_role_fsm.gd`: **OK** (código de salida `0`).
  - Arranque `--headless --quit-after 5` en `scenes/main/main_menu.tscn`, `scenes/main/match_bootstrap.tscn`, `scenes/maps/test_arena.tscn` y `scenes/ui/hud.tscn`: **OK** (código de salida `0`, `0` errores).
- **Cómo probarlo con F5:**
  1. Abre el proyecto en Godot 4.8 y pulsa **F5** en Control de Zona 4v4 (o **F6** en `scenes/maps/test_arena.tscn`).
  2. Observa a **Bastion** aliado sostener el interior de la zona y plantar su Domo al caer por debajo de `60 %` de vida, mostrando la llamada `[ESCUADRA] Bastion: ¡Defendiendo el nodo! Desplegando Domo de Barrera.` sobre la tarjeta inferior central.
  3. Observa a **Wraith** rodear por los carriles laterales, a **Volt** plantar Minas de Choque en las entradas del nodo central y a **Vektor** cubrir ángulos medios y activar Visor de Pulso al perder línea de visión.


---

### 2026-12-30 18:01 — [P2-02] Sistema de evasión de fuego y cobertura ligera para bots

- **Punto de control:** `CKPT-P2-02`
- **Resumen de cambios:**
  - En `scripts/ai/bot_role_fsm.gd` se añadió el estado `State.EVADE_COVER` y la bandera preasignada `wants_evade_pace` dentro de `_result` (0 asignaciones nuevas por tick), extendiendo `BotRoleFSM.evaluate()` con parámetros opcionales de evasión y cobertura (`is_evading`, `has_evade_cover`, `evade_cover_pos`, `evade_strafe_sign`, `threat_pos`):
    - **Bastion (`DEFENDER`):** si recibe fuego continuo sin activar Domo en ese tick, busca cobertura ligera dentro de `6.5 m` del objetivo o ejecuta strafe lateral dentro de la zona sin abandonar la defensa del nodo.
    - **Wraith (`ASSASSIN`):** ejecuta evasión diagonal hacia cobertura o strafe rápido, y puede activar **Camuflaje Óptico** de forma defensiva si su vida baja de `68 %` con la habilidad lista.
    - **Vektor (`ATTACKER`) y Volt (`SPECIALIST`):** se repliegan hacia cobertura ligera cercana cuando existe un obstáculo que bloquee el fuego enemigo, o ejecutan strafe lateral táctico con ligero retroceso cuando están en campo abierto.
  - En `scripts/ai/bot_controller.gd` se añadió detección de daño continuo en `_on_damaged()` (`_damage_window_timer` de `1.15 s`, `_damage_hit_streak >= 2` o daño acumulado `>= 16 %` de `max_health`, con enfriamiento `_evade_cooldown` de `1.85–2.45 s`) y el helper `_reset_evade_state()` llamado en inicialización, pool, muerte y reaparición.
  - Se implementó `_find_light_cover_position(threat_pos)` ejecutado únicamente bajo demanda dentro del *time-slicing* (`0.20 s`), usando `COVER_PROBE_OFFSETS` (`const Array[Vector2]`), `_cover_query` y `_cover_exclude` preasignados (0 asignaciones de memoria en combate) para localizar puntos válidos en `NavigationMesh` con paso directo despejado y cobertura sólida (`World`, capa 1) frente al atacante.
  - En `_process_navigation_movement()` se aplicó el ritmo táctico de evasión (`0.88 × walk_speed` en duelo activo y hasta `1.0 × walk_speed` / `sprint_speed` solo al romper línea de visión hacia cobertura) sin superar jamás las velocidades reales de `OperatorData`, manteniendo paridad Jugador/Bot, autoridad ENet (`is_multiplayer_authority()`) y compatibilidad total con `--headless`.
- **Archivos modificados:**
  - `scripts/ai/bot_role_fsm.gd`
  - `scripts/ai/bot_controller.gd`
  - `docs/ROADMAP_QUEUE.md`
  - `data/roadmap_queue.txt`
  - `data/changelog.txt`
  - `docs/AUTO_DEV_LOG.md`
- **Verificación headless (Godot 4.8):**
  - `--headless --path c:/ForCM --editor --quit`: **OK** (código de salida `0`, `0` errores).
  - `--check-only` en `scripts/ai/bot_role_fsm.gd`: **OK** (código de salida `0`).
  - Arranque `--headless --quit-after 5` en `scenes/main/main_menu.tscn`, `scenes/main/match_bootstrap.tscn` y `scenes/maps/test_arena.tscn`: **OK** (código de salida `0`, `0` errores).
  - Ejecución breve `--headless --quit-after 60` en `scenes/maps/test_arena.tscn` y `scenes/main/match_bootstrap.tscn`: **OK** (código de salida `0`, `0` errores).
- **Cómo probarlo con F5:**
  1. Abre el proyecto en Godot 4.8 y pulsa **F5** (Control de Zona 4v4) o **F6** en `scenes/maps/test_arena.tscn`.
  2. Dispara ráfagas continuas (`>= 2` impactos seguidos) contra un bot enemigo: verás cómo alterna un strafe lateral táctico o se repliega tras una cobertura cercana (`CoverMid*`, `CoverFlank*`, divisores o muros) sin velocidad irreal.
  3. Observa a **Bastion** evadir dentro del perímetro de la zona sin abandonarla y a **Wraith** combinar evasión con **Camuflaje Óptico** cuando recibe fuego sostenido por debajo de `68 %` de vida.


---

### 2026-12-30 18:10 — [P2-03] Modificadores de oleada en Modo Horda PvE

- **Punto de control:** `CKPT-P2-03`
- **Resumen de cambios:**
  - En `scripts/systems/match_manager.gd` se incorporó el sistema de modificadores de oleada (`HordeModifier`: `STANDARD`, `FAST_ASSAULT`, `ARMORED`, `BOSS_SIEGE`) mediante las tablas constantes `HORDE_MODIFIER_CONFIG` y `HORDE_WAVE_MODIFIERS` para las oleadas 1–20 (0 asignaciones nuevas en combate y reutilización intacta de `_enemy_pool`):
    - **Asalto Rápido (`FAST_ASSAULT`, oleadas 3, 7, 11, 14, 17, 19):** escuadra compuesta por **Wraith** y **Volt** con `+1` hostil adicional (hasta el tope del pool) y bono al superar de `+35 Créditos` y `+8 Chatarra`.
    - **Escuadrón Blindado (`ARMORED`, oleadas 4, 8, 12, 16, 18):** vanguardia pesada de **Bastion** (340 HP + Domo de Barrera) apoyada por **Vektor**, con bono al superar de `+45 Créditos` y `+10 Chatarra`.
    - **Oleada de Jefe (`BOSS_SIEGE`, oleadas 5, 10, 15, 20):** despliega a **Titán Oxide** (`boss_titan.tres` explícito, escala `1.35`, `is_boss = true`) más escolta, con bono al superar de `+90 Créditos` y `+20 Chatarra`.
  - Se mantuvo paridad estricta Jugador/Bot al componer los escuadrones exclusivamente con los `.tres` reales (`MVP_ROSTER` y `BOSS_OPERATOR`), sin multiplicadores ocultos.
  - Se añadieron `rpc_horde_banner` (`_emit_horde_banner`), sincronización de `_horde_wave_modifier`, `_horde_bonus_credits` y `_horde_bonus_scrap` en `rpc_sync_match_state` y `rpc_on_match_finished` (compatible con ENet autoritativo y `--headless`), indicador en la píldora central del marcador (`HORDA X/20 [RÁPIDO/BLINDADO/JEFE]` y anticipo `PAUSA Xs • SIG: ...` durante la pausa táctica) y recuperación de aliados activos entre oleadas.
  - En `scripts/systems/audio_manager.gd` se añadieron las líneas de Comando `&"wave_fast_assault"` y `&"wave_armored"` en `ANNOUNCER_LINES` reutilizando el pool existente.
  - En `scripts/systems/save_manager.gd` se amplió `record_match_result()` con los parámetros opcionales `bonus_credits` y `bonus_scrap` (acotados con `clampi`) y su desglose en el resumen final de `MatchManager`.
- **Archivos modificados:**
  - `scripts/systems/match_manager.gd`
  - `scripts/systems/save_manager.gd`
  - `scripts/systems/audio_manager.gd`
  - `docs/ROADMAP_QUEUE.md`
  - `data/roadmap_queue.txt`
  - `data/changelog.txt`
  - `docs/AUTO_DEV_LOG.md`
- **Verificación headless (Godot 4.8):**
  - `--headless --path c:/ForCM --editor --quit`: **OK** (código de salida `0`, `0` errores).
  - Arranque `--headless --quit-after 5` en `scenes/main/main_menu.tscn`, `scenes/main/match_bootstrap.tscn` y `scenes/maps/test_arena.tscn`: **OK** (código de salida `0`, `0` errores).
- **Cómo probarlo con F5:**
  1. Abre el proyecto en Godot 4.8, pulsa **F5**, selecciona el modo **Horda PvE** en **Despliegue** y entra a la partida.
  2. Supera las oleadas 1–2 para llegar a la **Oleada 3 (Asalto Rápido)**, **Oleada 4 (Escuadrón Blindado)** y **Oleada 5 (Jefe: Titán Oxide)**: verás la etiqueta del modificador en el marcador superior, el aviso anticipado `SIG:` durante la pausa de 12 s, el banner de anuncio con la composición y el desglose de Créditos/Chatarra extra tanto al superar la oleada como en la pantalla de resumen final.


---

### 2026-12-30 18:24 — [P2-04] Balance de tiempo de carga de Núcleo por rol y telemetría en resumen

- **Punto de control:** `CKPT-P2-04`
- **Resumen de cambios:**
  - En `scripts/resources/ability_data.gd` se añadió `core_energy_per_damage` y `compute_damage_core_gain(damage)` para escalar la carga de Energía de Núcleo proporcionalmente al daño real infligido (manteniendo paridad estricta Jugador/Bot y evitando que armas multi-perdigón como la escopeta de Wraith carguen desproporcionadamente por perdigón).
  - En `scripts/systems/ability_component.gd`, `scripts/player/player_controller.gd` y `scripts/ai/bot_controller.gd` se enlazó `reward_hit_energy(damage)` al daño real confirmado (excluyendo barreras, como antes).
  - Se equilibraron los 4 recursos `.tres` de habilidad según rol:
    - **Wraith (Asesino — `data/abilities/optical_camo.tres`):** más ágil (`core_energy_cost = 85`, `+3.4/s` pasiva = `25.0 s`, `+9.5` por cada `100 dmg`).
    - **Vektor (Atacante — `data/abilities/pulse_visor.tres`):** equilibrado (`core_energy_cost = 105`, `+2.8/s` pasiva = `37.5 s`, `+8.0` por cada `100 dmg`).
    - **Volt (Especialista — `data/abilities/shock_mine.tres`):** equilibrado (`core_energy_cost = 100`, `+2.9/s` pasiva = `34.5 s`, `+8.0` por cada `100 dmg`).
    - **Bastion (Defensor — `data/abilities/barrier_dome.tres`):** más costoso pero mayor impacto (`core_energy_cost = 135`, `+2.4/s` pasiva = `56.25 s`, `+6.5` por cada `100 dmg`; Domo reforzado a `550 HP`, `9.0 s` de duración y `4.8 m` de radio).
  - En `scripts/ui/main_menu_controller.gd` se amplió la etiqueta de habilidad en **Despliegue** para mostrar también el ritmo de carga por daño (`+X.X/100 dmg`).
  - Se añadió telemetría de combate sin asignaciones en `scripts/systems/weapon_component.gd` (`last_hit_was_melee`) y `scripts/player/player_controller.gd` (`_telemetry_shots_fired`, `_telemetry_shots_hit`, `_telemetry_headshots`, `_telemetry_total_damage`, `reset_combat_telemetry()`, `get_combat_telemetry()`), reiniciada en `_enter_prematch_intro_local()` de `scripts/systems/match_manager.gd` para compatibilidad con offline, ENet y reintentos.
  - Se creó `scenes/ui/match_summary_overlay.tscn` con su controlador `scripts/ui/match_summary_overlay.gd` (`MatchSummaryOverlay`, protegido en `--headless`) e integrado como `SummaryLayer` en `scenes/main/match_bootstrap.tscn`, mostrando tarjetas limpias de **Precisión %** (`impactos / disparos`), **Headshots** y **Daño Total** al concluir la partida.
- **Archivos modificados/creados:**
  - `scripts/resources/ability_data.gd`
  - `data/abilities/optical_camo.tres`
  - `data/abilities/pulse_visor.tres`
  - `data/abilities/shock_mine.tres`
  - `data/abilities/barrier_dome.tres`
  - `scripts/systems/ability_component.gd`
  - `scripts/systems/weapon_component.gd`
  - `scripts/player/player_controller.gd`
  - `scripts/ai/bot_controller.gd`
  - `scripts/ui/main_menu_controller.gd`
  - `scripts/ui/match_summary_overlay.gd` (nuevo)
  - `scenes/ui/match_summary_overlay.tscn` (nuevo)
  - `scenes/main/match_bootstrap.tscn`
  - `scripts/systems/match_manager.gd`
  - `docs/ROADMAP_QUEUE.md`
  - `data/roadmap_queue.txt`
  - `data/changelog.txt`
  - `docs/AUTO_DEV_LOG.md`
- **Verificación headless (Godot 4.8):**
  - `--headless --path c:/ForCM --editor --quit`: **OK** (código de salida `0`, `0` errores).
  - Arranque `--headless --quit-after 5` en `scenes/main/main_menu.tscn`, `scenes/main/match_bootstrap.tscn`, `scenes/maps/test_arena.tscn` y `scenes/ui/match_summary_overlay.tscn`: **OK** (código de salida `0`, `0` errores).
  - Ejecución breve `--headless --quit-after 60` en `scenes/main/match_bootstrap.tscn` y `scenes/maps/test_arena.tscn`: **OK** (código de salida `0`, `0` errores).
- **Cómo probarlo con F5:**
  1. Abre el proyecto en Godot 4.8 y pulsa **F5**; en la pestaña **Despliegue**, alterna entre Vektor, Bastion, Wraith y Volt para ver los nuevos costes de Núcleo, recarga pasiva (`/s`) y carga por daño (`/100 dmg`).
  2. Entra en una partida (Control de Zona 4v4 o Modo Horda), dispara, acierta headshots y comprueba que el Núcleo carga de forma proporcional al daño real y al rol elegido (y que el Domo de Bastion aguanta `550 HP` / `9 s`).
  3. Al finalizar la partida (victoria o derrota), verifica en el resumen final las 3 tarjetas superiores de telemetría: **PRECISIÓN %**, **HEADSHOTS** y **DAÑO TOTAL**.


---

### 2026-12-30 18:35 (revalidado 18:39) — [P3-01] Misiones Diarias Offline/Cloud (PENDIENTE DE VALIDACIÓN COMPLETA — NO MARCADA `[x]`)

- **Estado:** Implementación auditada en código y escena sin defectos; la validación completa sigue bloqueada porque el comando sin sandbox para arrancar `scenes/main/main_menu.tscn` volvió a recibir denegación de permiso del usuario/sistema (`user denied permission to run command`). Por protocolo estricto, **no** se marcó `- [x]` en `docs/ROADMAP_QUEUE.md` ni en `data/roadmap_queue.txt`, **no** se publicó entrada en `data/changelog.txt` y **no** se recompiló el APK.
- **Resumen de cambios implementados:**
  - En `scripts/systems/save_manager.gd` se añadió la sección `daily_missions` (`date`, `contracts`) al perfil por defecto (`create_default_profile()`), compatible con almacenamiento local (`user://vanguard_profile.json`) y sincronización automática con Supabase (`profile_json` vía `save_profile()` / `apply_cloud_profile_data()`).
  - Se implementó el generador determinista por fecha (`get_current_date_key()`, `_hash_date_seed()`, `_generate_daily_contracts_for_date()`, `ensure_daily_missions()`, `get_daily_missions()`) usando `_daily_rng` preasignado y 3 grupos equilibrados (`DAILY_POOL_COMBAT`, `DAILY_POOL_OBJECTIVE`, `DAILY_POOL_OPERATIONS`, incluyendo *Logra 10 bajas*, *Captura o defiende la zona* y *Completa 1 partida en Horda*), otorgando Créditos y Chatarra al completarse en `_advance_daily_missions()` dentro de `record_match_result()`.
  - En `scripts/systems/match_manager.gd` se pasó la telemetría de combate (`headshots`, `total_damage`) a `SaveManager.record_match_result()` y se añadió el desglose de misiones diarias completadas al resumen de fin de partida (`summary_body`).
  - En `scenes/main/main_menu.tscn` y `scripts/ui/main_menu_controller.gd` se integró la tarjeta `DailyMissionsPanel` en la columna izquierda de **Despliegue**, mostrando los 3 contratos del día con barra de progreso, contador y recompensa (`+Cr • +Ch` o `COMPLETADA`).
- **Verificación headless (Godot 4.8):**
  - `--headless --path c:/ForCM --editor --quit`: **OK** (código de salida `0`, `0` errores).
  - Arranque `--headless --quit-after 5` en `scenes/main/match_bootstrap.tscn`: **OK** (código de salida `0`, `0` errores).
  - Arranque `--headless --quit-after 5` en `scenes/maps/test_arena.tscn`: **OK** (código de salida `0`, `0` errores).
  - Arranque `--headless --quit-after 5` en `scenes/main/main_menu.tscn`: **BLOQUEADO** (permiso denegado por el usuario/sistema en la ejecución fuera de sandbox).
