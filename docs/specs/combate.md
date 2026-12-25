# Combate — Borrador

Fusión de dos géneros (referencia del dueño: *Card Sagas Wars*):

- **Se juega como un juego de plataformas**: botón de salto (arriba en el
  stick es una dirección, no saltar), débil / fuerte / especial según la
  dirección, doble salto, dash aéreo, escudo, parry, DI, tech, juggles,
  autocancel.
- **Los combos salen como en Smash Ultimate**: por posicionamiento y
  ventaja de cuadros (salto corto, caída rápida, autocancel, juggles),
  **sin cancels en el suelo**. En el aire, en cambio, los combos son de
  juego de pelea 2D: **cadena aérea** (§6.2) y remate con un aéreo fuerte.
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
sin zonas de KO.** (El motor admite plataformas atravesables, `PlatformDef`,
con bajada manteniendo abajo 5 cuadros; la Torre no tiene y solo las usa
un escenario de prueba.)

- **Paredes**: nadie las atraviesa. Quien va en tumble y llega a la pared
  a más de 2,5 px/cuadro **rebota** (55 % de la velocidad, 4 cuadros de
  impacto): extiende combos en la esquina. **Tech en pared**: si el
  lanzado apretó escudo a tiempo (la misma ventana de 20 cuadros del tech
  de piso), en vez de rebotar se pega a la pared y queda en el aire,
  **intangible 20 cuadros**; con salto mantenido sale impulsado hacia
  afuera. Así nadie queda rebotando siempre hacia el mismo lado.
- **Esquina**: el arrinconado no se mueve; el empuje entre luchadores
  mueve al otro.
- **Rodar atraviesa**: mientras rueda (roll con escudo, tech rodando,
  levantarse rodando) no hay empuje entre cuerpos: rodar hacia el rival
  lo deja **a sus espaldas** (castiga al que tiró un golpe esperando que
  te quedaras o rodaras hacia afuera). Al terminar, si quedaron
  encimados, se separan hacia el lado al que llegó cada uno.
- **Bordes de la cámara**: los luchadores no se separan más de **270 px**
  (`StageDef.maxSeparation`); el borde frena como una pared (sin rebote).
- **Techo**: frena la subida y rebota la mitad del lanzamiento.

## 5. Movimiento

| Regla | Valor |
|---|---|
| Saltos | **2** (suelo + 1 en el aire) para **todos** los personajes, Pompa incluida. |
| Salto corto / completo | soltar o mantener salto durante el jumpsquat (4 cuadros) |
| Mirada | **mira al rival** en el suelo (como un juego de pelea clásico). En el aire **mantiene la orientación del salto**: pasar por encima es un **cross-up** (el aéreo pega por detrás). **Al tocar el suelo se da vuelta al instante** hacia el rival (también durante el lag de aterrizaje), igual que en los juegos de pelea 2D; también con el doble salto, al levantarse y en el tech en el sitio. No hay aéreo atrás: atrás + ataque en el aire es el neutral |
| Caminar / correr | stick apenas inclinado camina (hacia atrás al 80 %); **al fondo hace dash y corre**, como en Smash. También botón dash o doble toque. **Inercia**: caminar y correr aceleran (0,42 px/cuadro²) y al revertir patina con la fricción del piso |
| Velocidades (Kael) | caminar 1,9 px/cuadro, dash 4,7, correr 4,2, fricción del piso 0,3. Brisa 2,3 / 5,4 / 4,9; Pompa 1,5 / 3,9 / 3,4 (punto medio entre la v0.3 y la v0.4.0, que se sentía demasiado rápida). Correr es claramente más rápido que caminar (antes parecía «caminar rápido») |
| Backdash | stick al fondo hacia atrás: dash corto sin darse vuelta |
| Dash dance | durante el dash, el stick al fondo hacia el otro lado arranca **al instante** un dash nuevo para ese lado (adelante / paso atrás), como en Melee |
| Peso (Kael) | gravedad 0,42 px/cuadro², caída máx. 6,0 (rápida 8,4), salto 8,2 / corto 5,2 / doble 7,6. Salto completo ≈ 40 cuadros, corto ≈ 25. **Se cae más rápido de lo que se sube** (como en Melee y Rivals); antes caía a 4,2 y se sentía «globo» |
| Esquiva / dash aéreo | **escudo + dirección** en el aire: dash intangible (cuadros 2-10) en esa de las 8 direcciones, sin gravedad. **Escudo solo**: esquiva en el sitio (intangible 3-18). **1 por salto** (entre las dos); se recupera al tocar suelo o recibir golpe. El botón de dash en el aire hace lo mismo (sin dirección: adelante) |
| Control aéreo | **con peso**: acelera 0,32 px/cuadro² (máximo en ~8 cuadros) y frena 0,12 al soltar el stick (~20 cuadros); cambiar de dirección acelera ×1,8 (antes 0,21 / 0,07 / ×1,5: se sentía «tanque»). Brisa 0,37, Pompa 0,38. Los aéreos se pueden mover mientras salen |
| Fast fall | tocar abajo en el ápice o cayendo (también durante aéreos) |
| Wavedash | **salto + escudo + lado a la vez** (o escudo durante el jump squat): desliza por el piso hacia ese lado (estado `slide`, como en Rivals): arranca al 90 % del dash aéreo y frena con fricción 0,17 (menos de la mitad de la del piso: patina largo y parejo, ~60 px), intangible 8 cuadros, 7 de lag. Pasado el lag se actúa **sin perder el impulso**: atacar, saltar, escudo o dash salen deslizando; caminar o agacharse frenan de a poco; sin tocar nada sigue patinando hasta bajar de media caminata. También a mano: saltar y escudo + diagonal abajo apenas despega (waveland: mismo deslizamiento, el resto del dash intangible sigue) |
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
  Los pisotones y picadas (especial abajo de Kael y Brisa) **se cortan
  al tocar el piso**: pasan al lag de aterrizaje del movimiento, como los
  aéreos (cerca del piso no hay lugar para la animación entera). El
  especial lateral de Kael y Brisa **frena de a poco** y termina con
  impulso (~3,2 px/cuadro): no se corta en seco.

Cada ataque es datos (`roster.dart`): cuadros, cajas de golpe circulares
(cuadros activos, daño, ángulo, empuje base y crecimiento), eventos
(impulsos, proyectiles), lag de aterrizaje y ventanas de autocancel.

**Armadura** (`armorFrom..armorTo`, como el power crush de Tekken): en
esos cuadros recibe el daño pero no se interrumpe (medio congelamiento).
No para agarres ni el súper, y no salva de un golpe que mata. Piedra,
papel o tijera: armadura le gana al golpe, el agarre le gana a la
armadura.

**Agarres de comando** (`HitboxDef.throwInto`): un especial cuya caja
agarra (pasa el escudo) y dispara enseguida su lanzamiento propio
(`MoveSlot.cmdThrowA/B/C`), sin elegir dirección. Con `grabAir` atrapa
también al rival en el aire (antiaéreo). Pierden contra el salto y los
golpes; si fallan, quedan muy expuestos.

**Agarre en el aire con dirección**: un especial con `grabAir` y sin
`throwInto` sujeta (`grabbing`) también en el aire. Ahí el que agarra
**flota** (sin gravedad) y elige con el stick desde el cuadro 3:
↑ / ↓ / → / ← = `airThrowU/D/F/B` (si no elige, a los 20 cuadros tira
adelante). Sin pummel en el aire. En el suelo sigue como un agarre
normal. Los re-agarres en el aire cuentan para el tope de 3.

**Lanzamientos con recorrido** (`MoveDef.carry`, claves `CarryKey`): el
agarrado sigue un recorrido relativo al que lanza (x adelante, y arriba,
o «al piso»), interpolado en enteros cuadro a cuadro, en vez de quedarse
quieto hasta el golpe. `hop` sube el cuerpo del que lanza y `spin` gira
al agarrado: las dos cosas son solo vista; la posición del agarrado sí es
de la simulación (de ahí sale el lanzamiento). Si el golpe del
lanzamiento lo encuentra en el piso con ángulo hacia abajo, **rebota
hacia arriba** (como cualquier meteoro en el suelo).

**Ráfaga del débil** (`jab2`, `jab3`): quien las tiene encadena débil,
débil, débil (1-2-3) apenas termina cada golpe, conecte o no; los demás
repiten el jab desde el cuadro 10. Los tres cuentan como jab en la
cadena de suelo: del tercero sigue tilt → fuerte → especial.

**Proyectiles** (`ProjectileDef`): cada ataque puede tener el suyo (el
estado guarda de qué ataque salió). Pueden tener gravedad y rebote
(granadas), aceleración y búsqueda de altura (misil), explosión (radio
grande, golpea una vez, `explosionFrames`), explotar o no al tocar
(`contactExplodes`), ser a distancia (`remote`: repetir el ataque
detona la carga puesta) y un tope por dueño (`maxActive`). Todo entero,
en el estado del rollback (`ProjectileState`).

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
- **Lanzamiento abajo**: deja al rival a ~28 px, en el suelo, con **10
  cuadros extra de hitstun**: contra pesos medios hay ~11 cuadros para
  volver a agarrar **sin moverse**; contra livianos (Pompa) se desliza más
  lejos pero queda más aturdido: dash y agarre.
- **Chaingrab**: agarrar a alguien que sigue en hitstun (p. ej. tras un
  lanzamiento abajo) cuenta como re-agarre del mismo combo
  (`grabChain`). Se puede encadenar hasta **3 agarres por combo**
  (`maxChainGrabs`).
- **Protección de re-agarre** (como en *Rivals of Aether 2*): al ser
  lanzado o soltarse **del tercer agarre** queda **75 cuadros** sin poder
  ser agarrado (`regrabGuard`, candado sobre la cabeza).

### 6.2 Cancels

**En el suelo, cadena** (como en los juegos de pelea 2D): un golpe que
**conectó** (golpe o escudo, hasta 12 cuadros después) se cancela en uno
de **rango mayor**: jab → tilt (o ataque en carrera) → fuerte →
especial. Normal → especial sí; especial → normal nunca. Cada golpe una
vez por cadena; la cadena se reinicia cuando el golpe termina sin
cancelar. El jab además se repite desde el cuadro 10. En escudo la
cadena es presión, pero los fuertes y especiales quedan cortos de
ventaja: el rival castiga fuera del escudo (§8).

**Paso adelante**: los golpes de suelo empiezan con un impulso hacia
adelante (`groundLunge`) que hasta el último cuadro activo frena con
media fricción: el cuerpo entra con el golpe (jab ~8 px, ráfaga 1-2-3
~27, tilt adelante ~19, tilt abajo ~6, fuerte adelante ~30). Una cadena empuja al rival hacia
la pared (*carry*, como en Tekken) y el que pega no queda clavado.

**En el aire, combos de juego de pelea 2D**:

- **Cadena aérea**: un aéreo o especial que **conectó** (el rival está en
  hitstun o tumble, hasta **12 cuadros** después del golpe, contando el
  congelamiento) se cancela en **otro aéreo o especial distinto** que
  todavía no se usó en la cadena (cada uno una vez). No entran los que
  tienen caja de descanso ni el súper. La cadena se reinicia al tocar el
  suelo o cuando el rival sale del hitstun.
- **Aéreos fuertes = remates**: fuerte en el aire (con dirección) saca el
  aéreo fuerte (neutral, adelante, arriba, abajo): más lento, empuje
  entero, lanza lejos. Se puede encadenar **hacia** un aéreo fuerte pero
  no **desde** él: termina el combo (p. ej. arriba débil → arriba fuerte).
- **Cancel en salto**: un aéreo débil, tilt arriba o fuerte arriba que
  conectó se cancela con **salto**: en el suelo pasa al jump squat; en el
  aire gasta el salto doble, que en ese caso es un **salto corto de
  persecución** (4,6 px/cuadro). El **primer** salto en el aire reinicia
  la cadena (serie, salto, serie); los siguientes no (Pompa, con 5
  saltos, no hace infinitos).

Ejemplo (reto de Kael «Serie, salto, serie»): tilt arriba, salto corto,
neutral, arriba, adelante, salto, neutral, arriba, **arriba fuerte**.

Para el resto, el siguiente golpe tiene que salir **antes de que
termine el hitstun**: ataques rápidos, acercarse corriendo, salto corto +
aéreo + caída rápida para aterrizar dentro del autocancel, y juggles
sobre el rival en el aire.

## 7. Golpes

- **Hitlag** (congelamiento) en ambos: `3 + daño/3` cuadros (máx. 20).
  Todos estos números del golpeado viven en
  `domain/combo_physics.dart` (ver §12, física de combo de prueba).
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
- **SDI** (como en Melee): durante el congelamiento del impacto, cada
  toque **nuevo** del stick (dirección distinta a la del cuadro anterior)
  corre al golpeado **3 px** en esa dirección. Mantener no hace nada.
  Sirve para salirse de los multi-golpes y escapar de combos.
- **Gravedad de juggle**: el golpeado en el aire, mientras dura el
  hitstun, cae con el **75 %** de su gravedad y el **80 %** de su caída
  máxima: los juggles de abajo hacia arriba salen aunque el movimiento
  normal pese.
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
  primera caja de golpe) da **10 cuadros más de hitstun**, un
  congelamiento **12 cuadros más largo para los dos** (como en Guilty
  Gear: se nota el golpe que cortó el ataque), el cartel **COUNTER**
  grande y su sonido.
- **Contador de combo**: del lado de quien pega, «N HITS» y el daño del
  combo.
- **Lanzamiento abajo**: arrastra al rival por el piso hacia adelante
  (sigue en el suelo): re-agarrar (chaingrab) o seguir con un tilt.
- **Daño fijo** (`fixedDamage`): el golpe ignora el escalado de combo
  (Descanso de Pompa).
- **Protección de re-agarre**: se ve un candado sobre la cabeza.
- **Juggles**: salen solos del hitstun vs. la ventaja del atacante.
- **Meteoros** en el suelo rebotan hacia arriba.

## 8. Escudo y parry

- Escudo: 50 de vida, se gasta sosteniéndolo y bloqueando; se rompe →
  aturdido 200 cuadros. **Fuera del escudo (OoS)**, sin soltarlo: saltar
  (y de ahí cualquier aéreo o wavedash), agarre, fuerte + arriba (fuerte
  arriba), especial + arriba (especial arriba), rodar (lado), esquivar en
  el lugar (abajo).
- **Parry**: los primeros 5 cuadros de un escudo recién puesto. Si llega
  un golpe, el atacante queda aturdido 40 cuadros y el que hizo parry no
  recibe nada. Anti-spam: 30 cuadros entre ventanas.
- Aturdimiento en escudo: `2 + daño × 0,8`.

## 9. Aterrizaje y autocancel

**Aterrizar de un salto** (sin ataque): depende del stick al tocar el
piso. A fondo hacia el rival → sigue **corriendo** (no queda «sembrado»);
apenas inclinado → **camina**; suelto → cae quieto (lag normal de 3).

Aterrizar durante un aéreo da su lag de aterrizaje, **salvo** que caiga
en su ventana de autocancel (al principio o al final): ahí es lag normal
(3). Con fast fall se busca llegar al suelo dentro de esa ventana.

## 9.0 Medidor y súper

- **Medidor** (`meter`, 0–1000): el que pega suma el daño que hizo; el
  que recibe, la mitad. Se mantiene entre rounds. El súper no carga
  medidor. **Barra** abajo de cada lado, grande (300 × 22), con
  «SÚPER N %» y marcas de cuarto. Llena: «SÚPER LISTO», brillo que late
  (~1 por segundo) y arriba un aviso que late con qué apretar:
  «¡SÚPER! FUERTE + ESPECIAL (Y+B · K+L)».
- **Súper «ASSAULT»**: con el medidor lleno, **fuerte + especial**
  juntos (en el suelo o en el aire; si no salieron en el mismo cuadro,
  el segundo botón en los primeros 3 cuadros del ataque lo convierte).
  Gasta todo el medidor.
  - Cuadros 1–24: **destello**. La pantalla se oscurece, un anillo se
    cierra sobre el rival y el rival queda **congelado**. El que la tira es
    intangible del cuadro 1 al 36.
  - Cuadro 25: sale disparado hacia adelante (7,6 px/cuadro, sin
    gravedad). La caja de golpe (radio 18) está activa del 25 al 36: 26 de
    daño, ángulo 38°, empuje fuerte, +20 de hitstun.
  - Total 60 cuadros.
- **Combo aéreo**: si el que pega también está en el aire (y no hizo
  caída rápida), el golpeado en hitstun que va cayendo cae con el **15 %**
  de su gravedad (caída máxima 35 %). **Casi flota** mientras recibe
  golpe tras golpe; subiendo sube normal. La cámara sube con ellos hasta
  centrarlos. Cuando el aéreo o especial que pega es parte de un combo
  (el rival ya venía golpeado o hay cadena) y los dos están en el aire:
  - el empuje **no crece** con el daño del combo y se aplica al **55 %**
    (el rival queda cerca), sin tumble;
  - el que pega **queda colgado**: sube a 2,4 px/cuadro (salvo caída
    rápida) y lo acompaña de lado a 1,2 px/cuadro;
  - desde el golpe 6 el hitstun se acorta un 6 % por golpe (mínimo 50 %):
    no hay infinitos;
  - los meteoros y los aéreos fuertes empujan entero (rematan).

## 9.1 Tabla de cuadros (competitivo)

Cuánto tarda cada cosa (a 60 Hz). «Actuable» = primer cuadro en que se
puede hacer otra cosa.

| Acción | Duración | Intangible | Actuable |
|---|---|---|---|
| Jump squat | 4 | — | 5 (sale en el aire) |
| Wavedash (salto + escudo + lado) | jump squat 4 + lag 7 | 8 en el deslizamiento | 8 tras aterrizar (sigue deslizando) |
| Waveland (dash aéreo al piso) | lag 7 | lo que quede del dash | 8 tras aterrizar (sigue deslizando) |
| Aterrizaje normal | 3 | — | 4 |
| Soltar escudo | 7 | — | 8 |
| Parry | ventana 5 al poner escudo | — | aturde 40 al atacante |
| Rodada | 30 | 4-16 | 31 |
| Esquiva en el sitio | 22 | 3-16 | 23 |
| Esquiva aérea (escudo solo) | 26 | 3-18 | 27 (en el aire) |
| Dash aéreo (escudo + dir) | `airDashFrames` | 2-10 | al terminar |
| Tech en el sitio | 26 | 1-20 | 27 |
| Tech rodando | 40 | 1-20 | 41 |
| Tech en pared | — | 20 | ya (en el aire) |
| Levantarse | 30 | 1-22 | 31 (escudo ya en el 31: parry posible) |
| Levantarse rodando | 36 | 1-22 | 37 |
| Levantada forzada (jab reset) | 30 | **no** | 31 |
| Agarre → lanzar | desde el 6 | — | — |
| Pummel | 16 | — | — |
| Especial abajo desde el suelo | jump squat 7 | — | sale en el aire |

**Fuera del escudo (OoS)**, como el «out of block» de los juegos de pelea
2D, cada opción tiene su demora (piedra, papel o tijera para el que
defiende):

| Opción OoS | Demora | Sale en | Riesgo |
|---|---|---|---|
| Salto → aéreo | 0 (jump squat 4) | ~4 + arranque del aéreo | aéreos flojos |
| Especial arriba | 0 | su arranque (intangible al empezar) | queda indefenso si falla |
| Fuerte arriba | 3 | 3 + su arranque | lento, castigable si falla |
| Agarre | 4 | 4 + 6 | pierde contra el que se aleja |
| Roll / esquiva | 0 | — | castigable al terminar |
| Todo lo demás (jab, tilts, especiales) | soltar escudo 7 | 7 + arranque | el más lento |

Un golpe es **seguro en escudo** si el aturdimiento de escudo
(`2 + daño × 0,8`) cubre lo que le queda de animación menos la opción
OoS más rápida del rival.

## 10. Personajes especiales

### 10.1 Pompa (la que canta y duerme)

Liviana (peso 65), flotante a propósito (gravedad 0,24 px/cuadro², caída máx. 3,2 px/cuadro), 2 saltos como todos y el mejor control aéreo (0,38). Muy buena para presionar por aire,
mala para aguantar golpes.

- **Nana** (especial arriba): canta alrededor (radio 24, cuadros 14-30).
  No empuja: **aturde 45 cuadros extra**. Lenta (48 cuadros): fallarla
  cuesta caro.
- **Descanso** (especial abajo): se duerme. La caja de golpe es **minúscula
  (radio 7, en su cuerpo) y dura 2 cuadros (2-3)**: hay que estar
  **encima** del rival. Si pega: **960 de daño fijo (60 % de la vida)**,
  sin escalado, y despierta 70 cuadros antes. Si falla: **duerme los 200
  cuadros** totalmente castigable. Para ganárselo: parry, Nana, el
  drag-down de su aéreo abajo, o leer una levantada / un aterrizaje.
  Desde el suelo no salta (`keepOnLand`, sin `hopFromGround`): es
  instantáneo pero hay que estar pegado.

## 11. Rounds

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

## 12. Física de combo: NIVEL 2

Para que el dueño elija **jugando** cómo se siente un combo: hitstun
largo que deje seguir hasta que el rival cae, sin que flote, y que lo
fácil de combear dependa del **tamaño** (la caja) y no del peso. Todos
los valores están en `lib/features/combat/domain/combo_physics.dart`.

**El dueño eligió el NIVEL 2** jugando la muestra
(`ComboPhysics.standard`). Sale de `MatchRules.physics` y la Simulation
la copia a `MatchState.physics` al empezar (copiado por el rollback;
entra al checksum solo si no es 0):

- **Versus, CPU, retos, tutorial y entrenamiento**: NIVEL 2.
- **En línea**: el anfitrión manda la suya al empezar (`S|…|física`,
  docs/specs/rollback.md) y los dos simulan con esa. Un anfitrión de
  una versión anterior no la manda: se juega con HOY.
- **Replays**: cada uno guarda su física (formato 2,
  docs/specs/replays.md). Los grabados antes no la tienen y se ven con
  HOY, como se jugaron.
- **Entrenamiento**: sigue el selector (tecla 4 o «Física de combo» en
  la pausa) para comparar, también a mitad de un combo; reiniciar
  conserva la elegida. Se quita cuando el dueño lo confirme jugando la
  versión completa.

Los retos de combo están armados para el NIVEL 2 (§12.1).

**Pummel con tope** (solo física nueva): antes cada pummel volvía a
empezar el agarre y apretando sin parar no lo soltaba nunca (46 golpes
en 16 s, también con HOY). Ahora el reloj del agarre sigue: pasados 50
cuadros ya no hay pummel y lo lanza adelante. HOY queda igual para los
replays de antes.

### 12.1 Retos con el NIVEL 2

Siete retos largos se cortaban con la gravedad nueva. Se rearmaron con
rutas que recorren la pantalla (piso, lanzador, aire, de vuelta al piso,
relanzar, pared y remate) sin acortarlos: «Agarre y serie», «Diez
golpes», «Remolino» (antes «Salto corto y autocancel» de Brisa),
«Acarreo aéreo a la pared», «Viento arriba», «Diez de Pompa» y
«Catapulta y persecución» (antes «Catapulta y otra vez»). Nuevo: «De
punta a punta» (Kael, experto, de lejos hasta la pared). Las rutas salen
de `tool/trial_search_test.dart` (búsqueda en haz con el bot de los
retos contra todos los muñecos del reto).

**Infinitos** (`tool/combo_levels_test.dart`, bot al azar contra la
pared, con y sin muñeco que hace DI y aprieta): con el NIVEL 2 el combo
más largo es de 9-11 golpes (antes 31-48, todos de pummel).

| Valor | HOY | NIVEL 1 | NIVEL 2 | NIVEL 3 |
|---|---|---|---|---|
| Gravedad / caída máx. del golpeado (juggle) | 75 % / 80 % | 90 / 90 | 100 / 100 | 100 / 100 |
| Ídem en combo aéreo | 15 % / 35 % | 45 / 60 | 70 / 80 | 100 / 100 |
| El que pega «queda colgado» (sube a) | 2,4 px/c | 1,4 | 0,6 | 0 |
| Empuje en combo aéreo | 55 % | 60 % | 70 % | 80 % |
| Hitstun | empuje × 6 + 4 | × 1,15 + 1 | × 1,30 + 2 | × 1,50 + 3 |
| Física común en hitstun (gravedad 4,3, caída 6, peso 100 para todos) | no | sí | sí | sí |
| Pausa del impacto | 3 + d/3 | 3 + d/3 + d²/60 | ídem | ídem |

- **Física común**: mientras dura el hitstun todos caen igual y el
  empuje usa peso 100; fuera del hitstun cada uno conserva su salto y
  su caída (Pompa sigue flotando cuando se mueve sola).
- **Pausa del impacto nueva**: el flojo igual que hoy (3 de daño: 4
  cuadros), el fuerte más larga (14 de daño: 10 en vez de 7; 18: 14).
- Salto, jump squat (4 para todos) y el resto del movimiento no
  cambian.
- Los límites contra infinitos siguen: hitstun que se acorta desde el
  golpe 6 del combo aéreo (hasta la mitad), escalado de daño y DI.

Medición de la muestra (`tool/combo_levels_test.dart`, el bot de los retos con las
entradas pensadas para HOY, así que en los niveles nuevos subestima):
retos completos 102 / 96 / 89 / 88 de 102; contra Pompa (todos los
retos sin filtro de rival) 12 / 28 / 25 / 24 de 37. El combo más largo
que encuentra un bot al azar contra la pared no crece con el nivel.
`tool/combo_search_test.dart` busca a fuerza bruta cómo sigue Acero el
combo del replay de prueba en cada nivel (3 golpes y K.O. en todos:
hay que saltar antes).

