PROJECT VANGUARD: ZERO PROTOCOL — Guía de Modelos 3D (.glb / Mixamo / Blender)
==============================================================================

Esta carpeta (res://assets/models/) está conectada con `CharacterVisualRig` y `OperatorData`
para sustituir las cápsulas greybox por personajes y armas 3D reales SIN romper colisiones,
hurtboxes (headshots), IA de bots ni multijugador ENet.

1. PRESUPUESTO ESTRICTO PARA INTEL UHD / 8 GB RAM / ANDROID (60 FPS)
--------------------------------------------------------------------
- Triángulos por Operador/Bot:  <= 4 000 triángulos (ideal: 2 000 – 3 500 low-poly estilizado).
- Triángulos por Arma 3D:       <= 1 500 triángulos.
- Texturas por modelo:          <= 512×512 px (máx. 1024×1024 px para protagonista),
                                con compresión VRAM (VRAM Compressed en la pestaña Importar).
- Materiales:                   1 o máximo 2 materiales compartidos por personaje (evitar 8+
                                superficies separadas para mantener <= 120 Draw Calls en 4v4).
- Huesos (Skeleton3D):          <= 55 huesos (el rig estándar de Mixamo sin dedos detallados es ideal).

2. CÓMO DESCARGAR PERSONAJES Y ANIMACIONES DESDE MIXAMO
-------------------------------------------------------
Paso A — Descargar el personaje base (en T-Pose):
  1. Entra en https://www.mixamo.com y elige tu personaje (o sube tu propio mesh low-poly).
  2. Selecciona "T-Pose" y haz clic en Download con esta configuración:
     - Format: FBX Binary (.fbx)
     - Pose:   T-Pose

Paso B — Descargar animaciones compatibles (sin malla repetida):
  Descarga las animaciones que quieras usar con:
     - Format:             FBX Binary (.fbx)
     - Skin:               Without Skin (para no duplicar geometría)
     - Frames per Second:  30
     - Keyframe Reduction: Uniform
  Activa "In Place" en las animaciones de movimiento (Run, Sprint, Slide) para que Godot controle
  el desplazamiento desde CharacterBody3D sin desfasar la cápsula de colisión.

Paso C — Empaquetar en un solo `.glb` con Blender (recomendado):
  1. Importa el T-Pose `.fbx` en Blender.
  2. Importa cada animación `.fbx` y renombra cada Action en el Action Editor con estos nombres
     estándar (que `character_visual_rig.gd` detecta automáticamente):
       - Idle
       - Run
       - Sprint
       - Jump
       - Slide
       - Fire
       - Death
  3. Verifica que el personaje mide ~1.80 m de altura y tiene los pies apoyados en Z = 0 (Blender)
     -> Y = 0 en Godot.
  4. Exporta como: File -> Export -> glTF 2.0 (.glb):
     - Include: Selected Objects / Visible Objects
     - Mesh: Apply Modifiers (opcional: Decimate en Blender si supera 4 000 triángulos)
     - Animation: Export Animations = ON (NLA / Actions)
  5. Guarda el archivo en:
     - Personajes: res://assets/models/characters/vektor.glb (bastion.glb, wraith.glb, volt.glb)
     - Armas:      res://assets/models/weapons/ar_pulse_mk1.glb (lmg_aegis.glb, sg_phantom.glb, smg_arc.glb)

3. CÓMO CONECTAR TU `.glb` EN GODOT 4.8 (SIN TOCAR CÓDIGO)
----------------------------------------------------------
1. En el Sistema de archivos de Godot, abre el recurso del operador:
   por ejemplo `res://data/operators/vektor.tres`.
2. En el Inspector, despliega la sección **Arte 3D (Modelos .glb / Mixamo opcionales)**:
   - Arrastra tu `.glb` de personaje al campo **Character Model Scene**.
   - Arrastra tu `.glb` de arma al campo **Weapon Model Scene**.
   - Deja **Model Yaw Offset Deg = 180.0** (Mixamo exporta mirando hacia +Z; si tu modelo de
     Blender ya mira hacia -Z, cámbialo a `0.0`).
   - Ajusta **Model Scale** si hace falta para igualar la altura de 1.80 m.
3. Guarda el `.tres` (`Ctrl+S`) y pulsa **F5**:
   - `CharacterVisualRig` oculta el placeholder greybox automáticamente, monta tu `.glb`,
     enlaza el `AnimationTree` con los estados presentes y mantiene intactas las colisiones y
     la hurtbox de cabeza (`HeadArea`).
   - En el jugador local, el cuerpo en tercera persona sigue oculto para la cámara FPS y solo
     es visible para los demás jugadores en ENet y para todos los bots.
