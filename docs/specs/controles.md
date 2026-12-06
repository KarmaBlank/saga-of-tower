# Controles — Borrador

## 1. Meta

Cualquier control funciona de una, y todo se puede reasignar.

## 2. Acciones

Arriba, abajo, izquierda, derecha, débil, fuerte, especial, salto,
escudo (también parry y tech), dash, fuerte en 4 direcciones (stick C) y
pausa.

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

Teclado 1: WASD, J débil, K fuerte, L especial, Espacio salto, I escudo,
U dash, Esc pausa. XInput: stick/cruceta, A débil, B especial, X/Y salto,
RB/RT escudo, LT dash, LB fuerte, stick derecho = fuerte direccional.
Genérico: un punto de partida (cada marca numera distinto).
