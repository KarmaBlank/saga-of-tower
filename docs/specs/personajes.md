# Personajes — Borrador

## 1. Para qué

Cada personaje es un **arquetipo**: una forma de ganar con su propio
piedra, papel o tijera. Entre arquetipos también: el trampero le gana al
agarrador (lo mantiene lejos), el agarrador al que se cubre, la presión
y el aéreo al trampero (se le meten encima), y así.

## 2. Arquetipos (`Archetype`)

| Arquetipo | Quién | Cómo gana | Contra qué sufre |
|---|---|---|---|
| Equilibrado | Kael | de todo un poco, cadenas y agarre | nada en especial |
| Aéreo | Brisa | combos en el aire, acarreo volando a la pared | armadura, antiaéreos |
| Especialista | Pompa | un golpe que decide (Descanso) | presión constante |
| Agarrador | Bruno | 3 agarres de comando, armadura, mucho daño por entrada | trampero, el que salta con cuidado |
| Trampero | Hollín | granadas que rebotan, misil que busca, carga a distancia | el que se mete rápido |
| Presión en el suelo | Acero | cadenas en el suelo, armadura, estampar en la pared | aire, zona |

La selección muestra el arquetipo y una línea de qué hace.

## 3. Generador (`CharacterForge`)

`CharacterForge.build(id, nombre, título, arquetipo, ...)` arma el
personaje completo:

- **Estadísticas** por arquetipo (`presetStats`), o las que se le pasen.
- **Golpes base** (los de Kael) escalados con tres perillas: `power`
  (daño y empuje), `speed` (arranque, activos y duración; 100 = igual,
  más = más lento) y `reach` (distancia de las cajas).
- Agarre y lanzamientos (`grabRange`, `throwPower`), aéreos fuertes y
  súper.
- **Remates (aéreos fuertes) propios**: cada personaje tiene los suyos
  (`remates.dart`), con forma, movimiento y efecto distintos, no solo
  otra pose. Los remates nunca heredan la pose del aéreo débil.

  | | Neutral | Adelante | Arriba | Abajo |
  |---|---|---|---|---|
  | Kael | Patada giratoria | Patada voladora (avanza) | Chilena | Hachazo (meteoro) |
  | Brisa | Tornado (arrastra, flota) | Corte de viento (se lanza, sale en 7) | Molino al cielo (sube, 3 golpes) | Picada (diagonal, meteoro) |
  | Pompa | Inflarse (enorme, flota) | Cabezazo globo (se tira) | Rebote (sube) | Planchazo (cae, meteoro) |
  | Bruno | Lariat giratorio (2 golpes, lanza atrás) | Doble martillo (meteoro) | Cabezazo de toro (armadura) | Codazo volador (cae, meteoro) |
  | Hollín | Petardo (radio grande) | Escopetazo (retroceso atrás) | Mortero (retroceso abajo) | Granada abajo (salto cohete) |
  | Acero | Uno-dos (2 golpes) | Superman (se lanza plano, a la pared) | Gancho ascendente (sube) | Martillazo (sale en 9) |

- **Aéreos débiles propios** de Hollín (patada de humo que dura,
  culatazo, chispazo, pisotón cohete que rebota) y Acero (codazos,
  jab aéreo de poco lag, gancho corto que sale en 4, rodillazo que
  levanta): antes eran copia de los de Kael.
- **`signature`**: solo los golpes que lo hacen distinto; pisan a los
  base.
- **`names`**: nombres propios para los golpes del set base («Manotazo»
  en vez de «Jab»).
- **Poses propias** (`characterPoses` en `stick_rig.dart`) para cada golpe
  que lo identifica, con **utilería** en la mano si hace falta (`Prop`:
  granada, lanzacohetes, hélice, carga / detonador). Un personaje no debe
  verse como otro con distinto nombre: cada especial con su silueta.
- **Aspecto** (`CharacterLook`): accesorio, cabeza, torso, brazos, puño.

Un personaje nuevo = arquetipo + perillas + 4–8 golpes firma + aspecto.
Para que tenga retos de combo, agregarlos en `combo_trial.dart` (la
prueba los corre con el bot). El tutorial se prueba solo con cada
personaje del roster.

## 4. Los nuevos

### Bruno — agarrador (como la Reina de Rivals 2 o Incineroar)

Pesado (109 de peso, 58 de alto) y lento. Referencias: Potemkin y
Zangief (agarres que levantan y azotan), King (agarres encadenados),
Incineroar. Todo con el cuerpo: manotazo, codazo, cabezazo, panzazo,
sentón, terremoto. Sus agarres **llevan al rival** (recorrido):
- **Abrazo de oso** (→ + especial): se lanza y agarra → **Suplex**: lo
  pasa por encima de la cabeza y lo azota detrás.
- **Martinete** (↓ + especial): agarre corto con armadura al arrancar;
  lo da vuelta, salta con él cabeza abajo y lo clava (rebota). El que más
  daño hace sin medidor.
- **Atrapa al vuelo** (especial): agarre antiaéreo. **En el aire se elige
  hacia dónde**: ↑ Catapulta (lo lanza alto: doble salto y agarrarlo otra
  vez), ↓ Bomba al piso (lo clava, rebota hasta Bruno: Panzazo, o Sentón
  si lo agarró alto), → Al muro, ← Molino (por debajo, hacia atrás).
- Lanzamientos normales: → **Gigante** (dos vueltas), ↑ **Press**, ↓ **Al
  piso** (rebota: a combo).
- **Hombrazo** (→ + fuerte): con armadura.
- **Lariat giratorio** (↑ + especial): multigolpe, armadura al arrancar.

### Hollín — trampero (como Snake)

- **Granada** (especial): sale en arco, rebota, explota a los 1,5 s o al
  tocar al rival. Hasta 2 a la vez.
- **Misil** (→ + especial): arranca lento, acelera y busca la altura del
  rival; explota al tocar algo.
- **Carga C4** (↓ + especial): la deja en el piso; otra vez ↓ + especial
  la **detona** donde esté. Una a la vez; explota sola a los 30 s.
- **Hélice** (↑ + especial): se recupera, casi no pega.
- **Barrida larga** (↓ + débil): lo mantiene a distancia.
- **Patada de empuje** (→ + débil): lo saca de encima.
- **Barrida deslizante** (carrera + débil): entra por abajo y lo levanta.
- **Bazucazo a quemarropa** (→ + fuerte): lento, explota enfrente.
- Cada especial con su utilería: granada en la mano, lanzacohetes al
  hombro (rodilla en el piso), carga pegada al piso / detonador en alto,
  hélice sobre la cabeza.

### Acero — presión en el suelo (como Bryan o Dragunov de Tekken 7)

Golpes rápidos (speed 92), aire flojo. Boxeo y patadas secas, sin giros.
- **Ráfaga 1-2-3** (débil, débil, débil): jab, directo y gancho al
  hígado. Es la base de sus combos: del tercero sigue débil adelante →
  **Puño taladro** (→ + fuerte, a la pared) → especial.
- **Puño de piedra** (especial): armadura larga.
- **Directo volador** (→ + especial): lo estampa contra la pared y se
  sigue en el suelo.
- **Serpiente** (↓ + especial): lanzador bajo.
- **Barrida** (↓ + débil) que lo tira.
- **Gancho al cielo** (↑ + especial).

## 5. Pruebas

- `test/features/combat/golpes_propios_test.dart`: ningún remate se
  repite entre personajes, el remate no hereda la pose del aéreo débil y
  Hollín/Acero no copian los aéreos de Kael.
- `test/features/combat/new_mechanics_test.dart`: agarre de comando pasa
  el escudo, antiaéreo atrapa al que salta, armadura aguanta, agarre le
  gana a la armadura, granada explota y golpea, la carga se detona, el
  misil busca altura, determinismo (mismo checksum dos veces), agarre
  aéreo con dirección (arriba lo lanza alto, abajo lo clava y rebota,
  atrás lo pasa detrás), el Suplex lo levanta y lo deja detrás, la ráfaga
  1-2-3 de Acero (y Kael sigue repitiendo el jab).
- Hojas visuales: `tool/render_throws_test.dart` (agarres de Bruno) y
  `tool/render_strips_test.dart` (todos los personajes).
- Retos de combo de cada personaje con el bot
  (`combo_trial_test.dart`) y el tutorial con los seis.
