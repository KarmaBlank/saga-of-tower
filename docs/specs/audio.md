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
| Golpe dentro de un combo (golpe 2 en adelante) | el golpe + un «pim» que sube **un semitono por golpe** (do6 hacia arriba, 14 niveles), como en Killer Instinct: se oye que el combo sigue |
| Counter | golpe fuerte + campanazo metálico grave y largo |

## 2. Cómo

- PCM 16 bits mono a 22 050 Hz, empaquetado como WAV en memoria nativa
  que vive todo el juego.
- Se toca con `PlaySoundW` de winmm (asíncrono, desde memoria), la misma
  DLL que usan los mandos. `PlaySound` toca un sonido a la vez: uno nuevo
  corta al anterior (alcanza para golpes cortos).
- **Solo vista**: `HitSfx.watch(estado)` se llama una vez por cuadro
  dibujado y suena cuando aparece un golpe nuevo (`lastHitFrame` /
  `parryFrame` distintos de los ya sonados). La simulación no sabe nada
  del audio, así el rollback sigue determinista (un golpe mal predicho
  puede sonar de más: es aceptable).
- En las pruebas (`FLUTTER_TEST`) y fuera de Windows no suena nada.

## 3. Pendiente

Mezcla de varios sonidos a la vez (waveOut/XAudio2), pasos, saltos,
silbido de los ataques al aire, música y volumen en opciones.
