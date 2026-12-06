# Combate — Borrador

Juego de pelea de plataformas 1 contra 1 con cámara fija de frente. Se
juega como un juego de plataformas (saltos, orillas, zonas de KO), pero
con **botón de salto**: arriba en el stick es una dirección, no saltar.

## 1. Paso fijo y determinismo

- La simulación avanza en cuadros de **1/60 s** exactos (`FixedStepLoop`
  con acumulador), sin importar los Hz del monitor.
- `Simulation.step(estado, entradaP1, entradaP2)` es **determinista**:
  solo enteros (`lib/core/fixed/fx.dart`, 1 px = 1000), seno por tabla,
  orden fijo. Es lo que permite el rollback (ver `rollback.md`).
- El estado completo es `MatchState` (copiable y con checksum FNV-1a).

## 2. Unidades

Píxeles del mundo = píxeles de la imagen de 640×360. Velocidades en
milésimas de px por cuadro. Daño en décimas de %.

## 3. Entrada

10 bits por cuadro (`Btn`): ←→↑↓, débil, fuerte, especial, salto,
escudo, dash. Las pulsaciones se guardan en un **búfer de 5 cuadros**.

## 4. Escenario

`StageDef.tower`: plataforma principal sólida de 460 px con dos orillas,
tres plataformas atravesables (bajar: tocar abajo; o mantener abajo en
fast fall), zonas de KO a ±420 / -190 / +330.

## 5. Movimiento

| Regla | Valor |
|---|---|
| Saltos | **2** (suelo + 1 en el aire). Caer de una orilla deja 1. |
| Salto corto / completo | soltar o mantener salto durante el jumpsquat (4 cuadros) |
| Dash en el suelo | botón dash, doble toque o dash dance; luego carrera |
| Dash aéreo | **1 por salto**, 8 direcciones; se recupera al tocar suelo, orilla o recibir golpe |
| Fast fall | tocar abajo en el ápice o cayendo (también durante aéreos) |
| Esquiva aérea | escudo en el aire, 1 por salto, intangible 3-18 |
| Orilla | se agarra cayendo cerca; intangible 40 cuadros; subir (hacia adentro/arriba), saltar, rodar (escudo), atacar (débil/fuerte), soltar (afuera/abajo) |
| Recuperación | especial arriba: sube y queda en **caída indefensa** hasta tocar suelo u orilla |

## 6. Ataques

Cada dirección hace algo (`MoveSlot`):

- **Débil** en el suelo: jab (encadenable desde el cuadro 10), tilt
  lateral, arriba, abajo; en carrera: ataque en carrera.
- **Fuerte** en el suelo: lateral, arriba, abajo (también con stick C).
- **Débil o fuerte en el aire**: aéreo neutral, adelante, atrás, arriba,
  abajo.
- **Especial**: neutral (proyectil), lateral (1 vez por salto), arriba
  (recuperación), abajo.

Cada ataque es datos (`roster.dart`): cuadros, cajas de golpe circulares
(cuadros activos, daño, ángulo, empuje base y crecimiento), eventos
(impulsos, proyectiles), lag de aterrizaje y ventanas de autocancel.

## 7. Golpes

- **Hitlag** (congelamiento) en ambos: `3 + daño/3` cuadros (máx. 20).
- **Empuje** = base + % × crecimiento, dividido por el peso.
- **Hitstun** = empuje × 4 + 3 cuadros.
- **DI**: al terminar el hitlag, la dirección mantenida desvía el ángulo
  hasta **15°** (seno de la diferencia).
- **Tumble**: empuje ≥ 4 px/cuadro. Al terminar el hitstun en el aire se
  puede actuar (saltar, atacar, dash); el escudo NO esquiva: sirve para
  tecnear.
- **Tech**: apretar escudo en hitstun/tumble abre una ventana de 20
  cuadros (y bloquea otro intento por 40). Tocar el suelo dentro de la
  ventana: tech en el sitio (sin dirección) o rodando a izquierda/derecha.
  Sin tech: **queda en el suelo** (golpeable); se levanta con arriba,
  salto o escudo, rodando con una dirección, o atacando.
- **Multi-hit y drag-downs**: golpes con ángulo *autolink* arrastran al
  golpeado con la velocidad del atacante; el último lanza.
- **Juggles**: salen solos del hitstun vs. la ventaja del atacante.
- **Meteoros** en el suelo rebotan hacia arriba.

## 8. Escudo y parry

- Escudo: 50 de vida, se gasta sosteniéndolo y bloqueando; se rompe →
  aturdido 200 cuadros. Desde el escudo: saltar, rodar (lado), esquivar
  en el lugar (abajo).
- **Parry**: los primeros 5 cuadros de un escudo recién puesto. Si llega
  un golpe, el atacante queda aturdido 40 cuadros y el que hizo parry no
  recibe nada. Anti-spam: 30 cuadros entre ventanas.
- Aturdimiento en escudo: `2 + daño × 0,8`.

## 9. Aterrizaje y autocancel

Aterrizar durante un aéreo da su lag de aterrizaje, **salvo** que caiga
en su ventana de autocancel (al principio o al final): ahí es lag normal
(3). Con fast fall se busca llegar al suelo dentro de esa ventana.

## 10. Vidas

Versus: 3 vidas, % de daño acumulado. Entrenamiento: infinitas.
