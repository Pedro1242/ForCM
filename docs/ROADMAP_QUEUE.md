# PROJECT VANGUARD: ZERO PROTOCOL — Cola de Mejoras Autónomas

> Este archivo controla qué tarea ejecuta el agente automático (modo nocturno cada 4 h o modo activo cada 10 min).
> **Regla de oro:** en cada ejecución, el agente toma **EXACTAMENTE UNA** tarea pendiente (`- [ ]`) en orden, la implementa, la valida con Godot 4.8 `--headless` (0 errores), la marca `- [x]` aquí y en `data/roadmap_queue.txt`, registra el resumen en `docs/AUTO_DEV_LOG.md`, añade la entrada en `data/changelog.txt` y recompila automáticamente **ambas versiones a la par**: `builds/android/ProjectVanguard.apk` y `builds/windows/ProjectVanguard.exe`.

---

## Reglas Inmutables (OBLIGATORIO cumplir en cada tarea)

1. **Presupuesto de rendimiento (Intel UHD + 8 GB RAM / Android arm64):**
   - Mantener 60 FPS estables (`Forward Mobile`), `<= 120–180` draw calls, máx. 1 `DirectionalLight3D` y `<= 4` luces puntuales sin sombras.
   - Prohibido SSAO, SSR, SDFGI y texturas pesadas.
   - **0 `new()` / `instantiate()` / `queue_free()` durante combate activo** (usar Object Pooling o preasignación en `_ready()`).
2. **Reglas de diseño confirmadas por el usuario:**
   - **Una sola barra de vida** (nunca volver a separar escudo estilo Fortnite).
   - **Paridad estricta Jugador/Bot** (mismos `.tres`, sin aimbot instantáneo).
   - **Arquitectura escalable:** mantener compatibilidad con ENet (`is_multiplayer_authority()`) y servidor dedicado `--headless` (proteger nodos visuales/audio/UI cuando `DisplayServer.get_name() == "headless"`).
   - **Seguridad:** jamás escribir `service_role`, `sb_secret_*`, contraseñas ni tokens privados en el repositorio. No alterar `config/supabase_config.cfg` ni los filtros de `export_presets.cfg`.
   - **Idioma:** toda la UI, textos nuevos y registros en `docs/AUTO_DEV_LOG.md` deben ir en **español claro**.
3. **Validación obligatoria antes de marcar `- [x]`:**
   - Ejecutar `C:\Users\Pedro\Downloads\Godot_v4.8-stable_win64_console.exe --headless --path c:/ForCM --editor --quit` (exit 0, 0 errores).
   - Verificar arranque sin errores de `scenes/main/main_menu.tscn`, `scenes/main/match_bootstrap.tscn` y `scenes/maps/test_arena.tscn`.
   - Si algo falla, corregirlo antes de terminar; si una tarea queda bloqueada, NO marcarla `- [x]` y documentar el motivo en `docs/AUTO_DEV_LOG.md`.

---

## Fase 1 — Game Feel, Combate y Feedback Táctico

- [x] **P1-01 — Racha de bajas y medallas rápidas en HUD (sin asignar nodos en combate):** Añadir contador de racha de bajas (`Doble Baja`, `Triple Baja`, `Imparable`) con banner discreto y animación Tween reutilizando un único `Label`/`PanelContainer` precreado en `hud.tscn`, sin solapar el Kill Feed ni el marcador.
- [x] **P1-02 — Feedback de disparo crítico (headshot) y baja confirmada en retícula + audio:** Mejorar la respuesta visual de la retícula (`hud_controller.gd`) para distinguir claramente impacto normal, headshot (destello dorado + expansión breve) y baja confirmada (pulso rojo/dorado + tono agudo limpio en `AudioManager` sin crear reproductores nuevos).
- [x] **P1-03 — Indicador táctico de recarga baja y munición crítica:** Cuando quede `<= 25 %` del cargador, tintar en ámbar el contador de munición y mostrar un aviso sutil `[R] RECARGAR` (oculto en táctil donde ya está el botón) más un clic seco al disparar en vacío usando el pool de SFX existente.
- [x] **P1-04 — Pulido del golpe cuerpo a cuerpo (Melee) y feedback de impacto:** Añadir animación procedural de golpe/empuje en `weapon_view_model.gd`, breve sacudida direccional de cámara, sonido metálico de impacto y confirmación clara de melee potenciado en sigilo de Wraith (respetando tope anti-one-shot de 135 dmg).
- [x] **P1-05 — Mini-brújula táctica superior ligera (sin TextureRect pesados):** Añadir una barra de brújula minimalista (`N / E / S / O` + marcador de dirección a la Zona/Objetivo) dibujada en `_draw()` de un solo `Control` debajo del marcador en `hud.tscn`, con coste casi nulo en GPU.

## Fase 2 — Inteligencia Artificial, Balance y Ritmo de Partida

- [x] **P2-01 — Llamadas tácticas y roles diferenciados en bots (`bot_controller.gd`):** Refinar la toma de decisiones por rol respetando el *time-slicing*: Bastion prioriza defender el interior de la zona y plantar Domo cuando baja de 60 % de vida; Wraith flanquea por carriles laterales; Volt coloca Minas en accesos de la zona; Vektor cubre ángulos medios y usa Visor al perder línea de visión.
- [x] **P2-02 — Sistema de evasión de fuego y cobertura ligera para bots:** Cuando un bot recibe daño continuo, ejecutar un desplazamiento lateral táctico (strafe o retroceso hacia cobertura cercana) sin velocidad irreal, mejorando el dinamismo del combate 4v4 sin aumentar asignaciones de memoria.
- [x] **P2-03 — Modificadores de oleada en Modo Horda PvE:** Añadir variedad a las oleadas 1–20 en `match_manager.gd` (p. ej. oleadas de asalto rápido, escuadrón blindado y oleadas de jefe cada 5 rondas con anuncio claro en el HUD y recompensa extra de chatarra/créditos al superarlas).
- [x] **P2-04 — Balance de tiempo de carga de Núcleo por rol y telemetría en resumen:** Revisar y equilibrar la ganancia pasiva + por daño de Energía de Núcleo para los 4 operadores según rol (Asesino más ágil, Atacante/Especialista equilibrado, Defensor más costoso pero mayor impacto) y mostrar precisión %, headshots y daño total en `match_summary_overlay.tscn`.

## Fase 3 — Progresión, Misiones y Retención (100 % Justo, 0 Pay-to-Win)

- [x] **P3-01 — Misiones Diarias Offline/Cloud (3 contratos rotativos por fecha):** Añadir en `save_manager.gd` un generador determinista por fecha de 3 contratos diarios justos (ej. *Logra 10 bajas*, *Captura o defiende la zona*, *Completa 1 partida en Horda*) que otorguen Créditos/Chatarra al completarse y se muestren en una tarjeta limpia del Lobby.
- [x] **P3-02 — Hitos de Maestría por Operador con recompensas cosméticas:** Ampliar la pestaña **Maestría** en `main_menu.tscn` para mostrar barras de progreso hacia insignias/títulos desbloqueables por bajas y victorias con cada agente, guardados de forma segura en `SaveManager` y sincronizados con Supabase si hay sesión nube.
- [x] **P3-03 — Historial local de últimas 10 partidas en Perfil:** Guardar las últimas 10 partidas (modo, operador, mapa, resultado, bajas, puntuación, fecha) en `user://vanguard_profile.json` y mostrarlas en un bloque compacto dentro de **Perfil y Ranking**.

## Fase 4 — Mapas, Entorno y Pulido Visual (Presupuesto iGPU)

- [x] **P4-01 — Mejora ambiental y legibilidad táctica de Arena Sector 01:** Añadir señalización geométrica ligera de carriles (`AETHERIS` azul/blanco vs `OXIDE` ámbar), líneas guía de suelo hacia el nodo central y mejoras en paneles de wall-running manteniendo los draw calls por debajo de 150 y validando con `tools/map_sightline_auditor.gd`.
- [x] **P4-02 — Segundo mapa jugable: `arena_sector_02.tscn` ("Refinería Oxide"):** Crear un segundo mapa compacto con identidad industrial ámbar/oscuro, 2 rutas elevadas de wall-run, coberturas asimétricas balanceadas, `NavigationRegion3D`, `IntroFocusPoint` + 6 `IntroWaypoints` para la cámara intro de 20 s, y selector de mapa en la pestaña **Despliegue** del Lobby.
- [x] **P4-03 — Campo de Tiro interactivo mejorado (`test_arena.tscn`):** Añadir un panel táctico ligero en `test_arena.tscn` que muestre DPS en tiempo real, contador de precisión y botón rápido para reiniciar dianas o probar los 4 operadores al instante (teclas `1–4`).

## Fase 5 — Pulido Android, Multijugador LAN y Calidad de Vida

- [x] **P5-01 — Pulido de controles táctiles y feedback háptico opcional (`touch_controls.gd`):** Añadir opción de vibración háptica suave (`Input.vibrate_handheld` en móvil, desactivable en `Esc`) al disparar, lograr baja o activar Núcleo, más ajuste fino de zona muerta del joystick flotante.
- [x] **P5-02 — Sala LAN mejorada y lista de jugadores conectados:** Mostrar en la pestaña **Multijugador** la lista clara de jugadores conectados en la sala, su operador elegido, botón de copiar IP local en 1 clic y estado de ping/conexión listo para jugar en red local PC + Android.
- [x] **P5-03 — Auditoría integral de rendimiento, memoria y seguridad pre-release:** Ejecutar una revisión completa de scripts buscando asignaciones innecesarias en `_process`/`_physics_process`, verificar 0 secretos en el repositorio, validar todas las escenas en `--headless` y generar un reporte técnico en `docs/PERF_AUDIT.md`.
