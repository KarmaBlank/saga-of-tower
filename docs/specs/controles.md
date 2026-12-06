# Controles — Borrador

## 1. Meta

Cualquier control funciona de una, y todo se puede reasignar.

## 2. Acciones

Arriba, abajo, izquierda, derecha, débil, fuerte, especial, salto,
escudo (también parry y tech), dash (y dash aéreo), agarre, fuerte en 4
direcciones (stick C) y pausa. **Fuerte en el aire** (botón o stick C)
saca el **aéreo fuerte** de esa dirección: el remate de los combos
aéreos. Correr no es una acción: es el stick
horizontal pasado el **82 %** (zona muerta para caminar: 28 %).

## 3. Dispositivos

Sin plugins, por FFI (`windows_gamepads.dart`), consultando una vez por
cuadro:

- **XInput**: mandos de Xbox y compatibles.
- **winmm / DirectInput**: cualquier HID de juego: adaptador **Mayflash
  GameCube en modo PC** (cada puerto es un mando), mandos de PlayStation
  por USB, arcade sticks…
- **Teclado**: dos distribuciones (WASD + JKL / flechas + numérico), por
  tecla física (no depende del idioma del teclado).

Mandos nuevos se detectan solos (cada 2 s).

## 4. Pantalla de Controles

Por jugador: qué dispositivo usa (Automático = el P1 lee teclado y todos
los mandos libres) y la asignación de cada acción: se elige y se aprieta
lo que se quiera usar. Perfiles por tipo de dispositivo (teclado 1,
teclado 2, XInput, y uno por nombre de mando genérico). Se guarda en
`%APPDATA%\saga_of_tower\controles.json`.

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
