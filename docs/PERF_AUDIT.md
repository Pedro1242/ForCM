# PROJECT VANGUARD: ZERO PROTOCOL — Auditoría Pre-Release (P5-03)

> Generado automáticamente por `tools/run_perf_security_audit.py` para la versión **v1.0.0**.

## 1. Presupuesto Gráfico y Renderizador (Intel UHD / Android arm64)
- Renderizador `Forward Mobile` activo en `project.godot`: **PASS**
- Escalado 3D bilineal manteniendo HUD 2D nítido (`SettingsManager`): **PASS**
- Sin SSAO / SSR / SDFGI en mapas jugables: **PASS**

| Escena de Mapa | `DirectionalLight3D` (máx. 1) | Luces puntuales/spot (máx. 4) | SSAO/SSR/SDFGI | Estado |
|---|---:|---:|---|---|
| `arena_sector_01.tscn` | 1 | 0 | No | PASS |
| `arena_sector_02.tscn` | 1 | 0 | No | PASS |
| `arena_sector_03.tscn` | 1 | 0 | No | PASS |
| `test_arena.tscn` | 1 | 0 | No | PASS |
| `training_target.tscn` | 0 | 0 | No | PASS |

## 2. Auditoría de Asignaciones en Bucle de Combate (`_process` / `_physics_process`)
- Hallazgos de `.new()` / `.instantiate()` / `queue_free()` en hot-paths de combate: **0**
- **PASS:** 0 instanciaciones ni destrucciones dinámicas en los bucles de combate (bots, trazadores, VFX y audio 3D operan sobre pools fijos).

## 3. Auditoría de Seguridad y Secretos
- Claves privadas/secretas o URIs de Postgres en el repositorio: **0**
- `config/supabase_config.cfg` contiene únicamente URL pública + `publishable_key`: **PASS**
- RLS estricto activo en `profiles`, `leaderboard_entries` y `online_rooms` con RPCs `SECURITY DEFINER` y `search_path = ''`: **PASS**
- `export_presets.cfg` excluye `server/*,tools/*,docs/*,builds/*` de los paquetes compilados: **PASS**

## 4. Verificación Multijugador (LAN ENet + Online Relay)
- Separación estricta de transportes (`LAN_ENET` vs `ONLINE_RELAY`) en `NetworkManager` y pestañas independientes (`LAN Local` vs `Online`): **PASS**
- Corrección de daño PvP y daño de clientes a bots aliados/enemigos (el cliente reenvía impactos al propietario autoritativo antes de evaluar temporizadores locales de protección de spawn): **PASS**
- Sincronización de muertes, colisiones de cadáveres, Kill Feed con callsigns reales y recompensa de baja remota: **PASS**
- Handshake TLS WebSocket en vivo contra Supabase Realtime (`HTTP 101` + `phx_join: ok`): **PASS**

## 5. Validación Headless Godot 4.8
- Verificado mediante `tools/build_and_verify.py` (Editor + `main_menu.tscn`, `match_bootstrap.tscn`, `arena_sector_02.tscn`, `test_arena.tscn` + exportación sincronizada `ProjectVanguard.apk` y `ProjectVanguard.exe`): **0 errores**.
