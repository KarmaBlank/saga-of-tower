# Controles — Borrador

## 1. Meta

Cualquier control funciona de una, y todo se puede reasignar.

## 2. Acciones

Arriba, abajo, izquierda, derecha, débil, fuerte, especial, salto,
escudo (también parry y tech), dash (y dash aéreo), agarre, fuerte en 4
direcciones (stick C) y pausa. **Fuerte en el aire** (botón o stick C)
saca el **aéreo fuerte** de esa dirección: el remate de los combos
aéreos. Correr no es una acción: es el stick
horizontal pasado el **82 %** (zona muerta para caminar: 28 %), con
los ajustes por defecto.

**Zona muerta y sensibilidad** (por perfil de mando, se guardan con las
asignaciones): la inclinación por debajo de la zona muerta no cuenta; el
resto se reescala a 0..1 y se multiplica por la sensibilidad
(`BindingSet.tilt`). Sobre ese valor: caminar > 0,04, demás direcciones
(arriba, abajo, stick C, gatillos) > ⅓, correr > 0,76. Por defecto zona
muerta 25 % y sensibilidad 100 %, que da los 28 / 50 / 82 % de siempre.
Rango: zona muerta 5–50 % (pasos de 5), sensibilidad 60–160 % (pasos de
10). Más sensibilidad = menos recorrido para correr o marcar dirección.

## 3. Dispositivos

Sin plugins, por FFI (`windows_gamepads.dart`), consultando una vez por
cuadro:

- **XInput**: mandos de Xbox y compatibles.
- **DirectInput 8** (`direct_input.dart`, COM por FFI con el formato
  `c_dfDIJoystick` armado a mano): cualquier HID de juego: adaptador
  **Mayflash GameCube en modo PC** (cada puerto es un mando, con su nombre
  real), mandos de PlayStation por USB, arcade sticks… Ejes en el orden
  que daba winmm (X, Y, Z, Rz, Ry, Rx) para no romper asignaciones; las
  del perfil viejo «Microsoft PC-joystick driver» pasan al primer mando
  genérico. **No se usa winmm** (`joyGetPosEx`): su hilo de avisos de
  Windows corrompe el heap al conectar un mando con el juego abierto
  (0xc0000374; el Mayflash aparece como 4 mandos de golpe).
- **Teclado**: dos distribuciones (WASD + JKL / flechas + numérico), por
  tecla física (no depende del idioma del teclado).

Mandos nuevos se detectan solos: cada 2 s se mira la cantidad de
dispositivos de Windows (`GetRawInputDeviceList`, barato) y solo si
cambió se enumera DirectInput. Un mando que deja de leerse se quita.

## 4. Pantalla de Controles

Por jugador: qué dispositivo usa (Automático = el P1 lee teclado y todos
los mandos libres) y la asignación de cada acción: se elige y se aprieta
lo que se quiera usar. Perfiles por tipo de dispositivo (teclado 1,
teclado 2, XInput, y uno por nombre de mando genérico). Se guarda en
`%APPDATA%\saga_of_tower\controles.json`. En los mandos además: **Zona
muerta del stick** y **Sensibilidad del stick** (◀ ▶), con una lectura en
vivo del stick horizontal en el panel de prueba (cuánto cuenta y si
camina o corre).

Reasignar: cuenta lo que se apriete en **cualquier** dispositivo del
jugador (no solo el de «Editando», que pasa a ser ese), y un botón que
estaba apretado al empezar (el mismo con que se eligió la acción) vuelve
a contar apenas se suelta: todo se hace con el mando, sin mouse.

Panel **MANDOS**: cada mando con su nombre corto y, si hay varios del
mismo modelo, su puerto («Mayflash GameCube · puerto 3»; el orden de
Windows, que en el Mayflash sigue al de los puertos), qué jugador lo lee
y ▶ en dorado mientras se lo toca. Los ids de mando son
`dj-<GUID de instancia>` (Windows lo guarda por puerto USB). Si el mando
elegido no está conectado, el jugador lee como en automático; los ids
viejos de winmm (`dj0`…) se cambian a automático al cargar.

## 5. Por defecto

| Acción | Xbox (XInput) | GameCube (Mayflash) | Teclado 1 | Teclado 2 |
|---|---|---|---|---|
| Salto | X | X | Espacio | Num 0 |
| Débil | A | A | J | Num 1 |
| Fuerte | Y | Y | K | Num 2 |
| Especial | B | B | L | Num 3 |
| Escudo | RT | R | I | — |
| Agarre | RB | Z | O | Num 6 |
| Dash (en el aire = esquiva) | LT, LB | L | U | — |
| Mover | stick / cruceta | stick | WASD | flechas |
| Súper (medidor lleno) | Y + B | Y + B | K + L | Num 2 + Num 3 |

Stick derecho / stick C = fuerte direccional. El GameCube por Mayflash
es un punto de partida (cada marca numera distinto).

Los perfiles guardados llevan `layout` (versión de la distribución por
defecto, hoy **2**): si no coincide se descartan y vuelven los de
fábrica.

## 6. Moverse por los menús

- Teclado: flechas o WASD, Intro/Espacio/J aceptan, Esc/Retroceso/K
  vuelven (cada tecla al apretarla).
- Mandos (`MenuNavFilter`, probado):
  - **Se combinan todos antes de mirar la pulsación**: un mando de Xbox
    aparece dos veces en Windows (XInput y DirectInput); antes cada copia
    daba su «arriba» y un toque saltaba dos opciones.
  - **Histéresis**: el stick cuenta al pasar de 0,6 y se suelta al bajar
    de 0,35; si tiembla cerca del umbral no repite.
  - **Solo el eje dominante**: subir con el stick un poco ladeado no
    cambia el valor de la opción.
  - **Mantener repite**: a los 24 cuadros, una vez cada 7.
  - Aceptar: débil o pausa; volver: especial. Lo que ya estaba apretado
    al abrir el menú no cuenta.
