# Animación procedural y arte — Borrador

## 1. Pixel art

La partida se dibuja en una imagen de **320×180** con trazos sin
suavizado y se escala por el mayor entero que entra (1080p = ×6, 720p =
×4), con filtro «nearest». Fuente: Press Start 2P (OFL).

## 2. Muñecos de palitos

Esqueleto: cadera, torso, cabeza, brazos y piernas de dos huesos con
**IK** (rodillas adelante, codos atrás). Las extremidades de atrás van
más oscuras. Referencia de estilo del dueño: *A Few Quick Matches*
(muñecos gruesos de un color, poses muy exageradas): el cuerpo son
**tubos** de puntas redondas, no líneas: extremidades de 5 px, torso de
8 px (un bloque tan ancho como la cabeza), cabeza plana de 7 px de radio
sin contorno, puño adelante apenas más grande. Un solo color; lo de
atrás apenas más oscuro. **Guardia de peleador**: rodillas dobladas,
pies abiertos, puños frente a la cara, respiración visible. **Los golpes
son estocadas**: la cadera viaja hacia adelante (`hipX`) y la pierna de
atrás se estira, así todo el cuerpo entra en el golpe. Accesorio por personaje: bandana de Kael, coleta de Brisa,
que se mueven según la velocidad. **Pompa**: cabeza redonda grande
(radio 11 × escala) con un rulo arriba; cuerpo bajito.

**Identidad por personaje**: cada uno tiene su color (Kael rojo, Brisa
turquesa, Pompa rosa, Bruno ámbar, Hollín verde lima, Acero acero
claro), con contorno oscuro de 1 px para recortarse sobre el fondo. El
jugador se lee aparte: triangulito del color del jugador (P1 naranja,
P2 azul) sobre la cabeza y, en el HUD, el marco de la barra y la
etiqueta P1/P2; la barra y el nombre van del color del personaje.
**Espejo** (mismo personaje): el P2 usa el tono claro de esa paleta.

## 3. Cómo se anima

Nada de clips: todo sale del estado de la simulación.

- Caminar/correr: ciclo de pasos por la distancia recorrida, a la medida
  de la zancada (media zancada 9 caminando, 15 corriendo, × altura/52):
  el pie apoyado retrocede justo lo que avanza el cuerpo, sin patinar.
  Caminar: siempre un pie en el piso, torso casi derecho. Correr: cada
  pie apoya menos de la mitad del ciclo, así que hay un momento con los
  dos en el aire; al despegar el talón sube hacia atrás, la rodilla llega
  alta adelante, la cadera sube en el vuelo y baja al apoyar, torso
  inclinado y brazos doblados que bombean opuestos a las piernas. Las
  piernas casi no se suavizan (el suavizado de la pose les come la
  zancada).
- Cada desplazamiento con su lenguaje corporal (no solo más rápido):
  **caminar** es la guardia que avanza (puños arriba y quietos; hacia
  atrás echado para atrás con la guardia cerrada); **dash** arranca
  tirándose adelante con la pierna de atrás estirada empujando y después
  corre; **backdash** es un saltito atrás mirando al rival, guardia
  arriba, que cae flexionado (polvo al impulsar y al caer); **wavedash**
  patina agachado con las piernas abiertas, la pierna del avance
  estirada, el torso echado contra el deslizamiento, brazos abiertos,
  polvo al tocar el piso y una raya de roce detrás de los pies.
- Salto con peso: la **sentadilla** se hunde más que agachado y tira los
  brazos atrás; el **despegue** (5 cuadros) sale estirado, piernas abajo
  y brazos arriba, y recién después recoge; al **aterrizar** aplasta de
  golpe y se levanta suave. Estos cuadros van sin suavizar (si no, con 3-4
  cuadros no se llegan a ver).
- Aire: piernas recogidas al subir, estiradas al caer; voltereta en el
  doble salto; fast fall con brazos arriba.
- Golpes recibidos: golpe flojo = el cuerpo se dobla hacia atrás desde la
  cadera, brazos colgando que se recuperan de a poco (sin sacudirse).
- **Lanzado / tumble**: sale **estirado y arqueado** (brazos atrás,
  piernas adelante, como un muñeco de trapo) y gira hacia atrás con una
  velocidad que **se frena sola** (0,03 + 0,12·e^(−τ/20) rad/cuadro, ~2/3
  de vuelta por segundo); en ~30 cuadros se va **recogiendo**. El ángulo
  sale del tiempo de vuelo desde que terminó el congelamiento del impacto,
  así es continuo entre el hitstun y el tumble.
- **Giros suavizados**: cuando termina un giro (tumble, voltereta) el
  cuerpo se endereza por el camino más corto en unos cuadros, sin saltar
  ni desenrollar vueltas. Los ataques con vueltas no se suavizan.
- **Roll** (roll con escudo, tech rodando, levantarse rodando): se
  agacha, se hace **bola** (rodillas al pecho, cabeza metida) y da **una
  vuelta como una rueda**: el giro va con el avance, sin patinar. Se
  dibuja **mirando al rival del principio** durante todo el roll (en la
  simulación mira al revés de donde va): hacia él es **voltereta
  adelante**, alejándose **voltereta atrás**. Al final se abre a la
  guardia. Tira «roll adelante / roll atras» en la hoja de golpes.
- **Ataques**: cada uno define 2 poses clave (`MovePose`: preparación y
  golpe, y vueltas opcionales). Estilo exagerado: la preparación tira el
  cuerpo hacia atrás y el golpe extiende el miembro del todo con el
  cuerpo metido. Agregar un ataque nuevo es escribir esas 2 poses.
- **Arcos**: al interpolar, manos y pies viajan en arco alrededor del
  hombro y la cadera (ángulo por el camino más corto + largo), no en
  línea recta: un brazo que va de abajo a arriba barre por adelante en
  vez de encogerse a través del cuerpo. Los pies apoyados en las dos
  poses se deslizan por el piso.
- **Débil y fuerte** (`_AttackWeight`): la misma pose se anima distinto
  según el peso del golpe.

  | | Débil (jab, tilts, aéreos) | Especial | Fuerte (fuertes, remates, súper) |
  |---|---|---|---|
  | Preparación | 75 % (compacta) | 100 % | 120 % + sigue enroscándose y tiembla |
  | Cadera al cargar | −0,6 px | −1,2 px | −3 px |
  | Primer cuadro activo | 110 % | 115 % | 125 % |
  | Sigue de largo | 5 % | 10 % | 18 % |
  | Sostiene el golpe | 0 cuadros | 1 | 4 |
  | Asienta al volver | 0,8 px | 1,6 px | 3,2 px |

  Inicio: llega a la preparación en el 55 % del arranque y la sostiene; el
  cuadro antes del impacto ya avanza ~40 % hacia el golpe (cuadro de
  transición, así no salta de una pose a la otra). Recuperación: después
  de sostener, vuelve con **salida rápida y llegada suave** (nunca se
  queda congelado en el golpe). `holdStrike`: el ataque sostiene la pose
  hasta 14 cuadros antes del final (Descanso de Pompa: dormida,
  respirando). Durante el ataque casi no se suaviza (el golpe se ve seco).
- **Tilt arriba ≠ fuerte arriba** (poses base): el tilt es un molinete
  rápido de un brazo por encima de la cabeza con las rodillas dobladas;
  el fuerte se hunde en cuclillas y explota en puntas de pie, arqueado,
  con los dos brazos al cielo.
- Un resorte suaviza solo la vista (también disimula los saltos del
  rollback).

## 4. Efectos

**Peso de los golpes**: el golpeado tiembla durante el congelamiento del impacto, y los golpes fuertes (8+ de daño) sacuden la cámara unos cuadros. **Estela** de los golpes: en los cuadros activos, el miembro que más se
movió deja un barrido del color claro del jugador (hasta 3 cuadros
atrás, cada vez más transparente); no en los giros ni en saltos
bruscos. Chispas de golpe según el daño, tech,
knockdown, indicador de luchador fuera de pantalla. **Polvo** en nubes
redondas que crecen y se desvanecen (dash, carrera, frenada, wavedash,
salto y aterrizaje; el aterrizaje con más lag levanta más). **Esquiva /
intangible**: cuerpo translúcido y estela de fantasmas del color claro
(no un anillo: no se confunde con el parry). **Caída rápida**: destello
en el cuerpo al empezar y rayas de velocidad mientras dura. **Candado**
sobre la cabeza con protección de re-agarre. **Zzz** sobre Pompa mientras
duerme el Descanso.

**Parry** (se tiene que ver quién lo hizo): el que paró se pone blanco
brillante los 10 primeros cuadros (la pausa del impacto) y después queda
con un aura blanca alrededor del cuerpo que se apaga en ~26 cuadros; de
su cuerpo salen dos anillos que se abren y 8 destellos en estrella. El
que recibió el parry solo muestra el mareo.

**Feedback del golpe** (lo que hace que un golpe «se sienta»):

- **Chispa de golpe estilo pelea 2D** (radio base `9 + daño/7` px: un
  fuerte es del tamaño del personaje). Las capas se superponen y duran
  varios cuadros:
  - **Brillo**: gradiente blanco → dorado → transparente durante el
    congelamiento, que después se apaga en 12 cuadros.
  - **Anillos** que se abren: dos, y tres en los fuertes. Uno del color
    claro del que pega y otro blanco, desfasados 3 cuadros.
  - **Rayos** blancos largos y finos en punta: 7, y 10 en los fuertes.
  - **Fuego** en los fuertes: bolas naranjas y amarillas que se abren y
    suben durante 16 cuadros.
  - **Launcher desde el suelo**: cuchillas blancas hacia arriba en los
    pies del golpeado.
  - **Bloqueo**: anillo celeste chico.

  El ruido de la chispa es determinista (sale del cuadro del golpe).
- **Súper**: pantalla casi negra durante el destello (los luchadores se
  ven encima, brillantes) y un anillo partido en 4 arcos que gira y se
  cierra sobre el rival, con rayos que convergen.
- **Contador «N HITS»**: número grande blanco en cursiva (inclinado) con
  borde oscuro y «HITS» chico al lado, del lado del que pega; salta un
  poco en cada golpe.
- **Cámara en combo aéreo**: sube con los dos hasta centrarlos (hasta
  170 px); el piso puede salir de cuadro.
- **Temblor de cámara** desde los golpes medianos (daño ≥ 4): amplitud
  `daño/28` px durante el congelamiento + 6 cuadros, decreciendo; los
  fuertes (≥ 10) también sacuden en vertical.
- **Destello de pantalla**: golpes fuertes (≥ 12 de daño) ponen la
  pantalla blanca al 35 % y 15 % los 2 primeros cuadros.
- **Estela de humo** del lanzado: mientras vuela rápido (> 3,8 px/cuadro)
  en hitstun o tumble, deja una nube cada 3 cuadros que sube y se
  desvanece en 24.
- **Sonido** (ver `audio.md`).
- **Estela de cancel**: mientras dura un golpe que salió cancelando otro
  (cadena, salto de persecución) el luchador deja fantasmas **azules**:
  se lee «estoy en combo». Sale de `cancelFrame`.
- **COUNTER**: cartel enorme rojo en cursiva con borde blanco que entra
  grande, se asienta y se desvanece (~1 s), del lado de quien pega. Se
  compone **una vez** como imagen y solo se escala y desvanece esa imagen
  (rearmar el texto con sombras cada cuadro bajaba ~40 FPS).
- **Tech fallado**: cae **aplastado** (brazos y piernas abiertos), rebota
  un poco y queda tirado; onda en el piso, polvo a los dos lados,
  cascotes y un **splash**: corona de gotas blancas que salta del
  impacto y cae, una mancha aplastada que se encoge y un destello corto.
  Sin cartel de texto. Con tech se ve como siempre (chispas a los lados).
- **Golpe contra la pared** (sin tech): onda aplastada sobre la pared,
  grietas, rayos, cascotes y el mismo splash, saliendo de la pared.
- **Armadura**: contorno naranja mientras dura; al aguantar un golpe, un
  anillo naranja que se abre.
- **Proyectiles**: orbe, cuchilla de viento, granada (luz que parpadea
  más rápido cuando le falta poco), misil (inclinado según su vuelo, con
  llama) y carga (bloque con luz roja). Las explosiones son una bola que
  se abre, anillo y chispas, sin destellos de pantalla completa.
- **Aspecto por personaje**: accesorio (bandana, coleta, rulo, cresta,
  gorra, pelo al ras), radio de cabeza, grosor de torso, brazos y puño
  salen de `CharacterLook` (datos del personaje, solo vista).
- **Poses propias por personaje** (`characterPoses`): cada golpe que lo
  identifica tiene su silueta; nada de especiales que se vean como los de
  otro.
- **Utilería** (`MovePose.prop`): granada en la mano hasta que sale,
  lanzacohetes al hombro con fogonazo atrás, hélice que gira sobre la
  cabeza, carga en la mano / detonador con antena cuando hay una puesta.
- **Lanzamientos con recorrido**: el que lanza sube el cuerpo (`hop`) y
  el agarrado gira (`spin`) según las claves del lanzamiento; el agarrado
  va donde lo pone la simulación.

Todo derivado del estado (no hay partículas que guardar).

## 4.1 Fondo y accesibilidad

- El fondo usa colores **apagados y fríos** (azul pizarra), con poco
  contraste entre sí y sin franjas ni tramados que vibren: los
  luchadores (naranja y azul saturados) se leen encima con contraste
  ≥ 3:1. Nada de naranjas ni azules fuertes en el fondo.
- Luna chica y pálida; torres apenas más claras que el cielo; ventanas
  tenues; nubes casi transparentes.
- **Destello de pantalla** en golpes fuertes: suave (14 % el primer
  cuadro, 6 % el segundo) y como mucho uno cada 20 cuadros (menos de 3
  por segundo, la guía contra crisis por fotosensibilidad).

## 5. Cámara

Como en un juego de pelea clásico: cercana (los luchadores ocupan ~⅓ del
alto) y **sigue el punto medio** de los dos, suavizada. No muestra más de
30 px detrás de cada pared. Si alguien vuela alto, sube (hasta 110 px).
El fondo lejano (cielo, torres) se mueve a la mitad (paralaje); el piso y
las paredes, con el mundo. Es solo vista: si el rollback salta en el
tiempo, la cámara se reubica sin suavizado.

### 5.1 Impacto del K.O.

Cuando la vida de alguien llega a 0, la vista muestra el K.O. con
cuadros que guardó, **sin rebobinar** (la simulación sigue a 60 Hz por
detrás, en el fin de round de 150 cuadros):

| Tramo (cuadros respecto del K.O.) | Velocidad |
|---|---|
| 0 a +24 | ×1: el golpe llega a velocidad normal; en el mismo cuadro suenan el golpe del K.O. y su cola, empieza la pausa (24 cuadros) y la sacudida. El cuerpo se comprime a lo largo del golpe (§6). |
| +24 a +32 | ×⅓ con acercamiento suave hasta ×1,5: sale volando, estirado |
| +32 a +48 | ×1,6, el acercamiento se va |
| +48 a +64 | ×2,7: la vista alcanza el presente, sin salto |

64 ticks en total. Las posiciones se **interpolan** entre los cuadros
guardados y la animación avanza en fracciones de cuadro (§6): nada se
queda quieto ni salta. Un solo tick de **negativo** en blanco y negro
en el impacto (antes eran 2 más un blanco: tapaban el contacto). El
cartel de K.O. entra después.

**Sonido**: suena lo que se ve. Los golpes se detectan en el estado que
se dibuja, no en el simulado: antes el golpe del K.O. sonaba cuando la
simulación pasaba por él y la cámara lenta rebobinaba, así que el
impacto que se veía quedaba mudo (docs/specs/audio.md).

**En línea**: solo arranca cuando el cuadro del K.O. está confirmado
(entradas definitivas de los dos), así un K.O. predicho que el rollback
deshace nunca se muestra. Las copias se guardan en cada cuadro
simulado, también en los que rehace un rollback, así que muestran lo
que de verdad pasó. Si el K.O. desaparece (rollback, nuevo round), la
vista vuelve al presente. Código: `presentation/ko_cinematic.dart`.

**Clips verticales para redes** (`tool/vertical_clip_test.dart`): la
imagen chica es de 135×240 (×8 = 1080×1920) o, con `VW=216`, de 216×384
(×5: entran los dos al empezar un round, a 160 px uno del otro). Usan
la misma vista que el juego (cámara del K.O. y la torre) y, tras el
K.O., la cámara sigue al que cae. Los textos van en inglés.

### 5.2 La torre: el K.O. rompe el piso

Solo vista (`presentation/floor_break.dart`), en el tiempo que ya hay
entre rounds: el round no se alarga y la simulación no cambia (los
replays viejos se ven igual, con la torre encima).

**Round por K.O.**: el piso se rompe cuando el que pierde **cae al
piso** tras salir volando (y terminó la cámara del §5.1): su golpe
contra el piso es lo que lo rompe, un solo impacto y un solo sonido
grande, sin espera con él acostado. Si a los 110 cuadros del fin de
round no cayó, se rompe igual.

| Tramo | Ticks | Qué pasa |
|---|---|---|
| Grieta | 4 | En el impacto: grietas gruesas (2 px, canto iluminado) desde el que cayó, hundido oscuro, temblor. Suena la rotura. |
| Rotura y caída | 66 | El piso se abre en un hueco que abarca a los dos; losas grandes (10-23 px) caen con ellos y algunos cascotes. Los dos caen 270 px al piso de abajo y la cámara baja con ellos. El que pierde cae primero, tirado como quedó y girando; el ganador cae con los brazos arriba agitándose y las piernas encogidas (no en guardia). Suena el viento. |
| Aterrizaje | 14 | En el piso de abajo, en los lugares de salida del round siguiente; polvo en los pies y temblor corto. El ganador se hunde hondo y tarda en levantarse. Suena el golpe en la madera. Si falta para la cuenta, esperan ahí (el que perdió, tirado). |

En total 84 ticks (1,4 s, menos de 2 s): terminan antes del «¡PELEA!»
del round siguiente, también en línea con un atraso normal. Mientras caen no hay carteles encima; el «ROUND N»
aparece al aterrizar.

**Escenarios**: dos, alternados por cada piso roto: azotea, biblioteca,
azotea... El escenario de un round = pisos rotos antes de él, módulo 2.
Al caer de la biblioteca se vuelve a una azotea (la torre tiene varias
terrazas); la etapa 2 suma pisos para que no se repita. **Por tiempo**:
el piso se agrieta (entre los dos) pero no se rompe y el round
siguiente sigue en el mismo escenario.

**Último round**: el piso se abre solo bajo el que pierde, que se va por
el hueco dando vueltas (4 + 30 ticks, antes de la pantalla de
resultados); el ganador queda arriba y la cámara no baja. **Doble K.O.**:
caen los dos dando vueltas.

**En línea**: arranca solo con el K.O. confirmado (como el §5.1). Si la
vista vuelve a antes del K.O. (replay rebobinado), la rotura se deshace
y se olvida ese piso roto. En entrenamiento y tutorial no hay torre.

**Rendimiento**: un cuadro de la caída dibuja dos escenarios (el de
abajo entero y el de arriba recortado sobre la línea del piso) más la
losa y unos 30 pedazos: ~1 ms en mediana, como un cuadro normal. El arte
de la biblioteca se arma al empezar la partida para que el primer cuadro
de la caída no dé un tirón. En la caída, el fondo lejano del piso de
abajo va pegado a su piso (sin paralaje): si no, quedaba una franja
vacía. El humo de los lanzados no deja estela mientras caen.

## 6. Movimiento secundario (Borrador)

Encima de la pose de cada estado (`stick_rig.dart`), la vista suma
movimiento que no cambia cuándo pega ni cuándo termina nada
(`presentation/body_motion.dart`; `RenderOptions.motion`, apagado = la
animación anterior, para los videos de antes y después):

- **Inercia**: manos, pies y cabeza son resortes que se quedan atrás
  cuando el cuerpo acelera y siguen de largo cuando frena; en el aire
  quedan arrastrados por la velocidad. Pesado y grande: resortes más
  lentos.
- **Golpe con dirección**: el golpeado se dobla según hacia dónde lo
  mandan (de lado: se pliega en C alrededor del impacto; hacia arriba:
  se arquea; hacia abajo: se cierra) y cuánto daño fue. La simulación
  borra el ángulo al terminar la pausa del impacto: la vista lo recuerda
  (si el rollback salta a otro golpe, sale de la velocidad).
- **En el aire golpeado nunca queda quieto**: se sacude, el torso sigue
  a la velocidad vertical y rota despacio hacia atrás.
- **Pausa del impacto**: se comprime a lo largo del golpe (los fuertes
  un poco; el K.O. hasta 24 % en 8 cuadros, con temblor) y al salir
  volando se **estira** a lo largo de la velocidad (hasta 28 %) y vuelve
  en 14 cuadros.
- **Aterrizaje con peso**: se hunde según la velocidad de caída y el
  cuerpo (pesado: más hondo y se recupera más lento).
- **Chispa con dirección** (reemplaza la del §4 con `motion`): chispazo
  chico de 2 cuadros, estrella fina en el punto de contacto, rayas hacia
  donde sale el golpeado, onda en arco hacia ese lado y un poco de fuego
  en los fuertes. Hueca en el medio: se ven las dos siluetas.
- **Cámara lenta del K.O.** (§5.1): posiciones interpoladas y animación
  en fracciones de cuadro (`StickAnimator.sub`, `dt` de los resortes).

Pendiente: anticipación y asentamiento por personaje en los ataques
(hoy dependen del golpe, no del cuerpo).

