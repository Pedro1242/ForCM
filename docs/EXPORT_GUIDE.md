# Guía de Exportación — PROJECT VANGUARD: ZERO PROTOCOL (Godot 4.8)

Este proyecto ya incluye los 3 perfiles oficiales configurados en `export_presets.cfg`:
1. **Windows Desktop (`builds/windows/ProjectVanguard.exe`)** — ejecutable único con `.pck` embebido.
2. **Android (`builds/android/ProjectVanguard.apk`)** — 64-bit (`arm64-v8a`), pantalla horizontal inmersiva, controles táctiles automáticos y permisos mínimos (`INTERNET`, `ACCESS_WIFI_STATE`, `ACCESS_NETWORK_STATE`).
3. **Linux Dedicated Server (`builds/linux_server/vanguard_server.x86_64`)** — binario `--headless` listo para `server/Dockerfile`.

> **Seguridad verificada:** todos los presets excluyen `server/*`, `tools/*` y `docs/*`, e incluyen únicamente `config/supabase_config.cfg` (URL + clave pública `sb_publishable_*`). Nunca hay claves `service_role` ni contraseñas en el paquete exportado.

---

## Paso 1 — Descargar las Plantillas de Exportación de Godot 4.8 (requerido una sola vez)
1. En Godot 4.8, abre **`Editor` → `Administrar plantillas de exportación...`** (*Manage Export Templates*).
2. Pulsa **`Descargar e instalar`** (espera a que termine la descarga oficial de Godot 4.8).
3. Al finalizar, cierra esa ventana.

---

## Paso 2 — Exportar para Windows (`.exe`) en 10 segundos
1. En Godot 4.8, ve a **`Proyecto` → `Exportar...`**.
2. Selecciona **`Windows Desktop (Ejecutable)`**.
3. Pulsa **`Exportar proyecto...`** → confirma la ruta `builds/windows/ProjectVanguard.exe` → **Guardar**.
4. ¡Listo! Ya puedes abrir `c:\ForCM\builds\windows\ProjectVanguard.exe` en cualquier PC con Windows sin necesitar Godot instalado.

---

## Paso 3 — Exportar para Android (`.apk`) para instalar en tu celular
Para compilar `.apk` en Windows, Godot necesita dos herramientas gratuitas de una sola instalación:

### 3.1 Instalar OpenJDK 17
- Descarga e instala **Eclipse Temurin OpenJDK 17 (Windows x64 MSI)** desde: https://adoptium.net/temurin/releases/?version=17
- Durante la instalación marca **`Set JAVA_HOME variable`** y **`Add to PATH`**.

### 3.2 Instalar Android SDK (vía Android Studio)
1. Descarga e instala **Android Studio** (https://developer.android.com/studio) o las *Command Line Tools*.
2. Abre Android Studio → **`More Actions` → `SDK Manager`**:
   - En **SDK Platforms**: marca **Android 14.0 (API 34)**.
   - En **SDK Tools**: marca **Android SDK Build-Tools**, **Android SDK Platform-Tools** y **Android SDK Command-line Tools**.
   - Pulsa **Apply** para descargar.

### 3.3 Crear tu Keystore de Debug y conectar rutas en Godot 4.8
1. Abre **PowerShell** y ejecuta (crea la firma de prueba para tu APK):
   ```powershell
   keytool -keyalg RSA -genkeypair -alias androiddebugkey -keypass android -keystore "$env:USERPROFILE\debug.keystore" -storepass android -dname "CN=Android Debug,O=Android,C=US" -validity 9999 -deststoretype pkcs12
   ```
2. En Godot 4.8 ve a **`Editor` → `Ajustes del editor...` → `Exportar` → `Android`**:
   - **Java SDK Path:** `C:\Program Files\Eclipse Adoptium\jdk-17...`
   - **Android SDK Path:** `C:\Users\Pedro\AppData\Local\Android\Sdk`
   - **Debug Keystore:** `C:\Users\Pedro\debug.keystore` (Usuario: `androiddebugkey`, Contraseña: `android`)
3. Ve a **`Proyecto` → `Exportar...`** → selecciona **`Android`** → **`Exportar proyecto...`** → guarda `builds/android/ProjectVanguard.apk`.
4. Copia `ProjectVanguard.apk` a tu celular (por cable USB o Google Drive), actívale *"Instalar apps desconocidas"* y pruébalo con tu misma cuenta **`pedro1242_5@hotmail.com`** sincronizada en Supabase!
