# Combate — Borrador

Fusión de dos géneros (referencia del dueño: *Card Sagas Wars*):

- **Se juega como un juego de plataformas**: botón de salto (arriba en el
  stick es una dirección, no saltar), débil / fuerte / especial según la
  dirección, doble salto, dash aéreo, escudo, parry, DI, tech, juggles,
  autocancel.
- **Los combos salen como en Smash Ultimate**: por posicionamiento y
  ventaja de cuadros (salto corto, caída rápida, autocancel, juggles),
  **sin cancels**.
- **El formato es de juego de pelea clásico**: arena cerrada con paredes,
  piso plano sin plataformas, **barras de vida**, **rounds** y reloj.
  Nadie sale de la arena: se gana bajando la vida.

Cámara de frente, cercana, que sigue a los luchadores como en un juego
de pelea clásico (docs/specs/animacion.md §5).

## 1. Paso fijo y determinismo

- La simulación avanza en cuadros de **1/60 s** exactos (`FixedStepLoop`
  con acumulador), sin importar los Hz del monitor.
- `Simulation.step(estado, entradaP1, entradaP2)` es **determinista**:
  solo enteros (`lib/core/fixed/fx.dart`, 1 px = 1000), seno por tabla,
  orden fijo. Es lo que permite el rollback (ver `rollback.md`).
- El estado completo es `MatchState` (copiable y con checksum FNV-1a).

## 2. Unidades

Píxeles del mundo = píxeles de la imagen de 640×360. Velocidades en
milésimas de px por cuadro. Daño y vida en décimas (vida máxima 1600).

## 3. Entrada

12 bits por cuadro (`Btn`): ←→↑↓, débil, fuerte, especial, salto,
escudo, dash, agarre y **carrera** (no es botón: el stick inclinado al
fondo en horizontal). Las pulsaciones se guardan en un **búfer de 5
cuadros**, que no envejece durante el hitlag (se puede apretar el
siguiente golpe en el congelamiento).

## 4. Escenario

`StageDef.tower`: arena de 600 px (paredes en x = ±300), piso plano en
y = 0 de pared a pared y techo a 240 px. **Sin plataformas, sin orillas y
sin zonas de KO.**

- **Paredes**: nadie las atraviesa. Quien va en tumble y llega a la pared
  a más de 2,5 px/cuadro **rebota** (55 % de la velocidad, 4 cuadros de
  impacto): extiende combos en la esquina.
- **Esquina**: el arrinconado no se mueve; el empuje entre luchadores
  mueve al otro.
- **Bordes de la cámara**: los luchadores no se separan más de **270 px**
  (`StageDef.maxSeparation`); el borde frena como una pared (sin rebote).
- **Techo**: frena la subida y rebota la mitad del lanzamiento.

## 5. Movimiento

| Regla | Valor |
|---|---|
| Saltos | **2** (suelo + 1 en el aire). |
| Salto corto / completo | soltar o mantener salto durante el jumpsquat (4 cuadros) |
| Mirada | **mira al rival** en el suelo (como un juego de pelea clásico). En el aire **mantiene la orientación del salto** y se da vuelta al caer o con el doble salto: pasar por encima es un **cross-up** (el aéreo pega por detrás). No hay aéreo atrás: atrás + ataque en el aire es el neutral |
| Caminar / correr | stick apenas inclinado camina (hacia atrás al 80 %); **al fondo hace dash y corre**, como en Smash. También botón dash o doble toque. **Inercia**: caminar y correr aceleran (0,26 px/cuadro²) y al revertir patina con la fricción del piso |
| Backdash | stick al fondo hacia atrás: dash corto sin darse vuelta |
| Esquiva / dash aéreo | **escudo + dirección** en el aire: dash intangible (cuadros 2-10) en esa de las 8 direcciones, sin gravedad. **Escudo solo**: esquiva en el sitio (intangible 3-18). **1 por salto** (entre las dos); se recupera al tocar suelo o recibir golpe. El botón de dash en el aire hace lo mismo (sin dirección: adelante) |
| Control aéreo | acelera rápido (máximo en ~9 cuadros) y frena al soltar el stick (~20 cuadros); cambiar de dirección acelera el doble. Los aéreos se pueden mover mientras salen |
| Fast fall | tocar abajo en el ápice o cayendo (también durante aéreos) |
| Wavedash | **salto + escudo + lado a la vez** (o escudo durante el jump squat): desliza por el piso hacia ese lado, intangible 8 cuadros, 10 de lag de aterrizaje. También a mano: saltar y escudo + diagonal abajo apenas despega (el resto del dash intangible sigue en el deslizamiento) |
| Especial arriba | sube (antiaéreo / escape) y queda en **caída indefensa** hasta tocar suelo |
| Recuperarse | salir del hitstun/tumble actuando en el aire, tech al caer o levantarse del suelo |

## 6. Ataques

Cada dirección hace algo (`MoveSlot`):

- **Débil** en el suelo: jab (encadenable desde el cuadro 10), tilt
  lateral, arriba, abajo; en carrera: ataque en carrera.
- **Fuerte** en el suelo: lateral, arriba, abajo (también con stick C).
- **Débil o fuerte en el aire**: aéreo neutral, adelante, arriba, abajo
  (sin aéreo atrás: siempre se mira al rival).
- **Especial**: neutral (proyectil), lateral (1 vez por salto), arriba,
  abajo. El especial abajo es aéreo: desde el suelo pasa por el **jump
  squat** y sale en un salto corto (no se puede tirar pegado al piso).

Cada ataque es datos (`roster.dart`): cuadros, cajas de golpe circulares
(cuadros activos, daño, ángulo, empuje base y crecimiento), eventos
(impulsos, proyectiles), lag de aterrizaje y ventanas de autocancel.

### 6.1 Agarre, lanzamientos y re-agarre

Botón agarre (RB / Z / O). **Pasa el escudo**. Agarra a un rival en el
suelo, también en hitstun (como en Melee: re-agarres), salvo que tenga
**protección de re-agarre**. Sujeto (`grabbing` / `grabbed`): desde el
cuadro 6 se lanza con una dirección (adelante, atrás, arriba, abajo) o
con agarre; a los 50 cuadros lanza adelante solo. El lanzamiento golpea
directo al sujetado; atrás lo pasa del otro lado. Arriba lo levanta para
un juggle; abajo lo deja cerca para seguir en el suelo.

- **Pummel**: débil o fuerte sujetando = golpe de 2 de daño (16 cuadros;
  vuelve a contar el tiempo de sujetar).
- **Protección de re-agarre** (como en *Rivals of Aether 2*): al ser
  lanzado o soltarse queda **75 cuadros** sin poder ser agarrado
  (`regrabGuard`). **Si el que agarraba hizo pummel, no hay protección**:
  ahí se puede re-agarrar (chaingrab).

### 6.2 Sin cancels

Un ataque no se cancela en otro (solo el jab se repite desde el cuadro
10). Para encadenar, el siguiente golpe tiene que salir **antes de que
termine el hitstun**: ataques rápidos, acercarse corriendo, salto corto +
aéreo + caída rápida para aterrizar dentro del autocancel, y juggles
sobre el rival en el aire.

## 7. Golpes

- **Hitlag** (congelamiento) en ambos: `3 + daño/3` cuadros (máx. 20).
- **Daño**: resta vida. **Escalado de combo**: los 3 primeros golpes
  hacen daño completo, luego −10 % por golpe hasta un piso de 30 %.
- **Empuje** = base + E × crecimiento, dividido por el peso, con
  E = 40 + daño del combo actual (en unidades), máx. 160. Cada combo
  empieza con el mismo empuje y se va abriendo: los combos largos
  terminan solos.
- **Hitstun** = empuje × 6 + 4 cuadros (pensado para que los tilts y
  aéreos rápidos combeen sin cancels).
- **DI**: al terminar el hitlag, la dirección mantenida desvía el ángulo
  hasta **15°** (seno de la diferencia). En el entrenamiento se dibuja la
  trayectoria del lanzado (puntos amarillos), ya con el DI aplicado.
- **Tumble**: empuje ≥ 4 px/cuadro. Al terminar el hitstun en el aire se
  puede actuar (saltar, atacar, dash); el escudo NO esquiva: sirve para
  tecnear.
- **Tech**: apretar escudo en hitstun/tumble abre una ventana de 20
  cuadros (y bloquea otro intento por 40). Tocar el suelo dentro de la
  ventana: tech en el sitio (sin dirección) o rodando a izquierda/derecha.
  Sin tech: **queda en el suelo** (golpeable; caja de daño baja y ancha,
  45 % de la altura) y el combo sigue contando; se levanta con arriba,
  salto o escudo, rodando con una dirección, o atacando (levantarse es
  intangible los primeros 22 cuadros).
- **Jab reset** (como en Melee): un golpe flojo (empuje < 2,6 px/cuadro)
  al que está tirado lo obliga a **levantarse ya**, sin intangibilidad ni
  opciones: el atacante sigue el combo. Un golpe más fuerte lo lanza
  normalmente.
- **Multi-hit y drag-downs**: golpes con ángulo *autolink* arrastran al
  golpeado con la velocidad del atacante; el último lanza. **Drag-down**:
  los golpes de arrastre dan hitstun extra (Kael: aéreo abajo, 20; Brisa:
  aéreo neutral, 16): si caés con el rival enganchado queda aturdido a tu
  lado → agarre, fuerte o jab reset.
- **Counter**: golpear al rival mientras arranca su ataque (antes de su
  primera caja de golpe) da **10 cuadros más de hitstun** y el cartel
  COUNTER.
- **Contador de combo**: del lado de quien pega, «N HITS» y el daño del
  combo.
- **Lanzamiento abajo**: arrastra al rival por el piso hacia adelante
  (sigue en el suelo): correr y re-agarrar (si hubo pummel) o seguir con
  un tilt.
- **Protección de re-agarre**: se ve un candado sobre la cabeza.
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

## 10. Rounds

- Versus: **al mejor de 3** (2 rounds para ganar), **99 segundos** por
  round. Cuenta «ROUND n / ¡PELEA!» (120 cuadros) antes de cada uno.
- **K.O.**: la vida llega a 0 → sale volando hacia atrás y arriba (90
  cuadros de hitstun, sin tech) y queda tirado (`Act.ko`). Doble K.O. =
  round para los dos.
- **Tiempo**: gana el round quien tenga más vida; igual = para los dos.
- Tras el round, 150 cuadros sin control («K.O.» / «¡TIEMPO!») y se
  vuelve a empezar con vida llena; los rounds ganados se conservan.
- Entrenamiento: sin reloj; la vida nunca llega a 0 y se rellena al
  terminar cada combo.