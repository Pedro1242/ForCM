# PROJECT VANGUARD: ZERO PROTOCOL — Guía de Servidor Dedicado y Pruebas LAN

## 1. Probar Multijugador ENet en 1 sola PC (sin exportar ni Docker)

1. Abre el proyecto en **Godot 4.8**.
2. En el menú superior ve a **Depurar → Personalizar instancias de ejecución...**
3. Activa **Habilitar múltiples instancias** y pon **Número de instancias: `2`**.
4. Pulsa **F5**: se abrirán **2 ventanas** del juego.
5. En la **Ventana 1**:
   - Ve a la pestaña **Multijugador** y pulsa **Abrir Sala Host (ENet)** (puerto `24565`).
6. En la **Ventana 2**:
   - Ve a la pestaña **Multijugador**, deja la IP en `127.0.0.1` y puerto `24565`, y pulsa **Conectar por ENet**.
7. En la **Ventana 1** verás aparecer al segundo jugador en la lista; pulsa **Iniciar Partida para Todos**.

## 2. Jugar en LAN con amigos ($0)

- El Host abre sala en la pestaña **Multijugador** y comparte su IP local (aparece automáticamente, por ej. `192.168.1.25`).
- Los demás escriben esa IP en **IP / Host** y pulsan **Conectar por ENet** (asegúrate de permitir UDP `24565` en el Firewall de Windows).

## 3. Desplegar Servidor Dedicado Comunitario en Docker (`--headless`)

1. En Godot, ve a **Proyecto → Exportar... → Añadir → Linux**.
2. Exporta el paquete `.pck` como `server/vanguard_server.pck` (botón **Exportar PCK/ZIP**).
3. En tu PC, VPS o instancia **Oracle Cloud Always Free**, abre una terminal dentro de `server/` y ejecuta:

```bash
docker compose up -d --build
```

4. Abre el puerto **UDP `24565`** en el firewall del VPS y cualquier jugador podrá unirse escribiendo la IP pública del servidor en la pestaña **Multijugador**.
5. Si usas un servidor ARM64 (como los Ampere gratuitos de Oracle Cloud), cambia `linux.x86_64` por `linux.arm64` en `server/Dockerfile`.
