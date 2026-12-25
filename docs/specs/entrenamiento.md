# Entrenamiento — Borrador

## 1. Qué es

Modo contra un muñeco con vida que se rellena tras cada combo, sin reloj, y herramientas de análisis.

## 2. Datos de frames

`FrameData.of(move)` sale de los mismos datos que usa la simulación
(nunca se escriben a mano). Convención: el cuadro en que se aprieta es
el 1. **Inicio** = primer cuadro activo; **Activo** = rangos; 
**Recuperación** = total − último activo; **En escudo** = aturdimiento
del escudo − (total − inicio) − 1; aéreos: lag de aterrizaje y ventanas
de autocancel. Tabla completa con F10.

## 3. Medidor de frames

Dos filas (P1, P2), un cuadro por celda; el hitlag no cuenta. Colores:
inicio verde, activo rojo, recuperación azul, lag de aterrizaje violeta,
hitstun amarillo, escudo naranja, esquiva/tech blanco, en el suelo café,
aturdido rosa, movimiento gris claro, libre gris oscuro. Franja celeste
arriba = intangible. Marca blanca abajo = golpe / parry / tech.
Al volver ambos a neutral calcula la **ventaja** (+ = P1 actúa antes).

## 4. Muñeco

Postura: quieto, agachado, saltando, escudo, CPU, reproducir grabación.
DI: ninguno, adentro, afuera, arriba, abajo. Tech: ninguno, en el sitio,
izquierda, derecha, al azar. Vida a la que vuelve tras cada combo (100 a 1600).
Grabar: el control del P1 maneja al muñeco; al detener, lo repite.

## 5. Retos de combo

Cada reto puede fijar dónde empieza (`startX`): los de **acarreo a la
pared** empiezan cerca de ella y la alcanzan con el combo (en el suelo:
Kael y Acero; en el aire: Brisa). El lanzamiento de un agarre de comando
cuenta como el especial que agarró.

Para aprender a combear: cada personaje trae retos (`combo_trial.dart`),
una lista de pasos con botón y dirección («↓ + Débil (A / J)») y un
consejo de timing, arriba al centro. Como en el suelo no hay cancels, los pasos
también enseñan movimiento: **salto corto**, **caída rápida** (abajo en
el aire), **correr** (stick al fondo) y esperar (un ritmo: la
demostración espera hasta que el rival queda tirado, y después de una
espera la cadena sigue aunque el contador de combo del juego vuelva a
empezar, como en el jab reset). Se marca ✓ cada paso que
**conecta** dentro del mismo combo (un multi-golpe cuenta una vez; los
pasos de movimiento cuentan al hacerlos con el rival todavía en el
combo); si el combo se corta, vuelve a
empezar. Al completarlo: «¡LOGRADO!» y se reinicia la posición.
Los retos tienen **nivel**: **principiante** (cadenas cortas, juggles),
**avanzado** y **experto** (combos largos de 8 a 10 pasos con cadena en el
suelo, cancel en salto, series en el aire y remate). Avanzado y experto
son **verdaderos**: el contador de combo nunca se corta (el seguimiento
vuelve a empezar si se corta), probados contra DI neutro. Y siempre hay
piedra, papel o tijera: cada reto experto tiene una prueba que exige que
**algún DI lo saque del combo** (el DI hacia donde el atacante no lo
esperaba). Se ordenan por nivel; el nivel sale en la lista y en la
pausa. Cada reto puede decir contra quién sale (`against`); si no, los
del personaje. La demostración salta **hacia el rival** (como una
persona) y solo la corta un botón **nuevo** (el que se usó para elegirla
en la pausa ya no la corta al instante).
El entrenamiento abre en el reto 1; **1 / 2** (anterior / siguiente) o
la pausa cambian de reto.
**Demostración** (**3** / pausa): la PC hace el reto con el P1 para ver el
timing; cualquier botón la corta. Cada reto tiene una prueba que lo
completa contra los muñecos para los que fue pensado
(`ComboTrials.designedAgainst`: los combos dependen del peso y el tamaño
del rival; los tres contra Kael y Brisa)
(`combo_trial_test.dart`). Retos destacados: **Chaingrab** de Kael
(agarre, abajo, agarre sin moverse… tres veces, pummel y arriba) y **Nana y
Descanso** de Pompa (Nana aturde, dash, Descanso) y **Serie, salto,
serie** de Kael (cadena aérea, salto de persecución, otra cadena y
remate con arriba fuerte). El muñeco no actúa durante un reto. La
demostración no aprieta golpes de suelo en el aire (encadenaría un
aéreo): espera a estar cerca del piso.

## 6. Teclas

F1 cajas · F2 muñeco · F3 DI · F4 tech · F5 grabar · F6 congelar ·
F7 avanzar un cuadro · F9 reiniciar · F10 tabla · RePág/AvPág vida del
muñeco · **1 / 2** cambiar reto · **3** demostración (F11 / F12 también,
pero en muchas laptops son teclas de volumen o brillo). Todo también
desde la pausa (para jugar con mando: «Reto de combo» con izquierda /
derecha y «Ver demostración del reto»).

**Bot de los retos y el súper**: con el medidor lleno, fuerte y especial
casi juntos (o uno en el búfer) son el súper. El bot espera a que pase
la ventana antes de apretar el otro botón, como haría una persona, así
un combo largo no se convierte en súper sin querer.
