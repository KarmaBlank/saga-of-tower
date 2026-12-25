# Audio — Borrador

## 1. Qué suena

Por ahora solo los **golpes** (lo que más aporta al feedback). Sin
archivos: todo se sintetiza por código al arrancar
(`lib/features/audio/data/hit_sfx.dart`).

| Evento | Sonido |
|---|---|
| Golpe flojo (< 6 de daño) | chasquido corto y agudo + «thump» que baja de tono |
| Golpe mediano (6–11) | más largo y más grave |
| Golpe fuerte (≥ 12) | largo, grave y saturado («crunch») |
| Bloqueo en escudo | «tink» metálico |
| Parry | campanazo brillante que sube |
| Golpe dentro de un combo (golpe 2 en adelante) | **el mismo golpe** con una variante: sube medio semitono por golpe (tope de 4 semitonos) y suma un eco seco a los ~28 ms («ta-tak»). Se oye que el combo sigue sin notas agudas aparte (el «pim» anterior molestaba) |
| Counter | golpe fuerte + campanazo metálico grave y largo |
| Golpe del K.O. | golpe fuerte más grave, estampido que baja de 75 a 34 Hz y retumbe de 1,8 s: cubre la cámara lenta, nunca queda en silencio |
| Rebote contra la pared (no el tech) | golpe sordo grave y piedra que cruje (0,6 s) |
| Cartel «ROUND N» | campana grave de torre que queda sonando (1,6 s): cubre la espera hasta el «¡PELEA!» |
| Cartel «¡PELEA!» | golpe seco con un barrido que sube (0,7 s) |

**Suena lo que se ve**: los golpes se detectan en el estado que se
dibuja (en la cámara del K.O., cuando se ve el impacto), en el juego y
en los videos de replays.

**La torre** (docs/specs/animacion.md §5.2;
`lib/features/audio/data/floor_sfx.dart`), también sintetizados:

| Evento | Sonido |
|---|---|
| Grieta (fin por tiempo) | chasquidos secos y crujido corto de piedra (0,45 s) |
| Rotura del piso (cuando el que perdió cae al piso) | golpe grave que baja de tono, retumbe de piedra y cascotes que siguen cayendo (1,3 s) |
| Caída | viento que sube y se va (1,2 s) |
| Aterrizaje | golpe sordo en madera (0,4 s) |

## 2. Cómo

- PCM 16 bits mono a 22 050 Hz. Cada sonido se sintetiza al arrancar y
  se registra una vez en el motor (`AudioEngine.register`), que da su
  número; tocarlo es mandar ese número.
- **Motor** (`audio_engine.dart`): un **isolate propio** abre `waveOut`
  de winmm (mono, 22 050 Hz, 16 bits) con 3 búferes de 256 muestras
  (~35 ms de cola) y aviso por evento (`CALLBACK_EVENT`): espera el aviso
  o 4 ms, rellena los búferes terminados con la mezcla y deja pasar los
  mensajes del juego. Búferes y cabeceras nunca se liberan (el driver
  los lee desde su hilo). Si el juego se traba un momento, el audio
  sigue.
- **Mezclador** (`domain/mixer.dart`, Dart puro y probado): suma hasta
  12 voces a la vez (con una más cae la más vieja) y limita a −1..1.
- **Por qué no `PlaySoundW`**: hasta v0.4.6 se usaba
  `PlaySoundW(SND_MEMORY | SND_ASYNC)`, que toca un sonido a la vez y es
  una causa documentada de corrupción del heap al llamarlo seguido (el
  juego se cerró una vez con `0xc0000374`). La prueba a mano
  `dart run tool/audio_smoke.dart` toca 40 sonidos encimados con el motor
  real, sin abrir el juego.
- **Solo vista**: `HitSfx.watch(estado)` se llama una vez por cuadro
  dibujado y suena cuando aparece un golpe nuevo (`lastHitFrame` /
  `parryFrame` distintos de los ya sonados). La simulación no sabe nada
  del audio, así el rollback sigue determinista (un golpe mal predicho
  puede sonar de más: es aceptable).
- En las pruebas (`FLUTTER_TEST`) y fuera de Windows no suena nada.

## 3. Pendiente

Pasos, saltos,
silbido de los ataques al aire, música y volumen en opciones.
