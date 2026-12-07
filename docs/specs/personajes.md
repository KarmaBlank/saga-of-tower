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
- **`signature`**: solo los golpes que lo hacen distinto; pisan a los
  base.
- **Aspecto** (`CharacterLook`): accesorio, cabeza, torso, brazos, puño.

Un personaje nuevo = arquetipo + perillas + 4–8 golpes firma + aspecto.
Para que tenga retos de combo, agregarlos en `combo_trial.dart` (la
prueba los corre con el bot). El tutorial se prueba solo con cada
personaje del roster.

## 4. Los nuevos

### Bruno — agarrador (como la Reina de Rivals 2 o Incineroar)

Pesado (110 de peso, 58 de alto) y lento.
- **Abrazo de oso** (→ + especial): se lanza y agarra → Suplex.
- **Martinete** (↓ + especial): agarre corto con armadura al arrancar; el
  que más daño hace sin medidor.
- **Atrapa al vuelo** (especial): agarre antiaéreo → Bomba al suelo.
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

### Acero — presión en el suelo (como Bryan o Dragunov de Tekken 7)

Golpes rápidos (speed 92), jab con más hitstun, aire flojo.
- **Puño de piedra** (especial): armadura larga.
- **Directo volador** (→ + especial): lo estampa contra la pared y se
  sigue en el suelo.
- **Serpiente** (↓ + especial): lanzador bajo.
- **Barrida** (↓ + débil) que lo tira.
- **Gancho al cielo** (↑ + especial).

## 5. Pruebas

- `test/features/combat/new_mechanics_test.dart`: agarre de comando pasa
  el escudo, antiaéreo atrapa al que salta, armadura aguanta, agarre le
  gana a la armadura, granada explota y golpea, la carga se detona, el
  misil busca altura, determinismo (mismo checksum dos veces).
- Retos de combo de cada personaje con el bot
  (`combo_trial_test.dart`) y el tutorial con los seis.
