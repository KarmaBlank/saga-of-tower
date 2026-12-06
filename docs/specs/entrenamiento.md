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

## 5. Teclas

F1 cajas · F2 muñeco · F3 DI · F4 tech · F5 grabar · F6 congelar ·
F7 avanzar un cuadro · F9 reiniciar · F10 tabla · RePág/AvPág vida del
muñeco. Todo también desde la pausa (para jugar con mando).
