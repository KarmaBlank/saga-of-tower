# CPU — Borrador

## 1. Meta

Un rival para jugar solo («Versus CPU») que pelee como se enseña: usa
los mismos combos que los retos del entrenamiento.

## 2. Comportamiento

`CpuPlayer(me, level)` devuelve los bits de entrada de un cuadro a
partir del estado de la partida (igual que un jugador; no hace trampa).
Es determinista: mismo estado + misma memoria → misma entrada.

- **Golpeado**: DI hacia arriba o afuera; tech al caer (normal y difícil).
- **Tumble sin hitstun** (normal y difícil): cuando el hitstun termina y
  sigue cayendo en tumble ya puede actuar (el contador de combo se corta
  ahí). Tras un tiempo de reacción (10 cuadros en normal, 6 en difícil)
  escapa del juggle: salto en el aire alejándose, esquiva aérea o un
  aéreo si el rival está cerca. Fácil se queda cayendo.
- **En el suelo**: se levanta tras un rato, hacia arriba o rodando.
- **Lejos** (> 30 px): se acerca caminando; corriendo si está a más de
  110 px. A veces salta o tira el especial.
- **Cerca**: arranca un reto de combo de su personaje (`TrialBot`) y lo
  sigue paso a paso; si un paso no sale en 90 cuadros, lo abandona. Tras
  un combo espera un poco (menos en difícil).
- **Defensa**: si el rival ataca cerca, escudo (más seguido en difícil).
  Si el rival se cubre cerca, **agarre**.

## 3. Dificultad

Fácil · Normal · Difícil (en la selección de personajes). Cambia la
frecuencia de decisión, de defensa, la espera entre combos y, en fácil,
la mitad de las veces tira un golpe suelto en vez de un combo.

## 4. Pruebas

`test/features/cpu/cpu_player_test.dart`: contra un jugador quieto le
saca vida, gana rounds y hace combos de 3+ golpes; CPU contra CPU es
determinista.
