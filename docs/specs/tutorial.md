# Tutorial — Borrador

## 1. Para qué

Para quien no viene de juegos de pelea: enseñar lo básico jugando, una
cosa a la vez, sin leer un manual. Cada lección dice **qué hacer** (con
las teclas del teclado y del mando) y **por qué importa**, siempre con el
piedra, papel o tijera del juego: golpe, escudo, agarre, esquiva.

## 2. Flujo

- Menú principal → **Tutorial** → elegir personaje (el rival es el
  muñeco) → lecciones una tras otra.
- Panel arriba: «LECCIÓN n/12», título, casillas de avance (se llenan en
  verde), qué hacer y, en azul, por qué.
- Al completar sale «¡BIEN!» (crece suave, sin destellos) y a los 90
  cuadros (`TutorialDriver.doneHold`) empieza la siguiente.
- Al final: «¡TUTORIAL COMPLETO!» y la sugerencia de seguir en
  Entrenamiento (retos de combo) o contra la CPU.
- Pausa: elegir lección (← →), **Saltar lección**, **Repetir lección**,
  menú principal.
- En el tutorial nadie pierde: la vida se rellena al quedar libre y el
  reloj es ∞ (reglas de práctica). No se graban replays.

## 3. Lecciones

| # | Lección | Muñeco | Se cumple cuando… | Veces |
|---|---|---|---|---|
| 1 | Caminar | quieto | caminaste 70 px a cada lado | 2 lados |
| 2 | Correr | quieto | arrancas un dash | 3 |
| 3 | Saltar | quieto | haces el salto doble | 2 |
| 4 | Salto corto | quieto | sale un salto corto | 2 |
| 5 | Los tres botones | quieto | le pegas con débil, fuerte y especial | 3 tipos |
| 6 | Cadena | quieto | combo de 3 con un cancel (estela azul) | 1 |
| 7 | Escudo | ataca | bloqueas (o parry) un golpe | 3 |
| 8 | Agarre | con escudo | lo agarras | 2 |
| 9 | Esquivar | quieto | rodar, esquiva en el sitio o aérea | 3 |
| 10 | Tech | te lanza | techeas al caer | 2 |
| 11 | DI | te lanza | sales volando con una dirección sostenida | 2 |
| 12 | Súper | quieto | sale el súper (medidor siempre lleno) | 1 |

Muñeco con guion (`tutorDummyInput`, determinista):

- **quieto**: nada.
- **con escudo**: escudo sostenido; su escudo no se rompe en la lección.
- **ataca**: se acerca y tira un débil cada 40 cuadros.
- **te lanza**: se acerca y, con el jugador en el suelo y libre, tira un
  fuerte arriba cada 50 cuadros (te manda a tumble: tech y DI).

## 4. Código

- `tutorial/domain/tutorial.dart`: `Lesson` (título, texto, por qué,
  meta, muñeco, comprobación) y `TutorialProgress`. Cada comprobación
  mira el cuadro anterior y el actual (más la entrada del jugador) y
  devuelve el avance; la memoria de la lección (`LessonMemory`) se borra
  al empezar.
- `tutorial/application/tutorial_driver.dart`: `TutorialDriver`
  (simulación local con reglas de práctica) y el muñeco.
- `tutorial/presentation/tutorial_overlay.dart`: el panel.

## 5. Pruebas

- Con cada personaje, un «alumno» scripteado completa **cada** lección
  haciendo lo que dice el texto, y la siguiente empieza sola.
- Quedarse quieto no completa ninguna lección.
- El panel se arma sin desbordes en cada lección y al final.
