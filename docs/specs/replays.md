# Replays — Borrador

Guardar partidas y volver a verlas. Un replay **no es un video**: es el
estado inicial de la partida más la entrada de cada jugador en cada
cuadro; la simulación determinista (`combate.md` §1) la vuelve a jugar y
el renderer de siempre la dibuja.

## 1. Qué se graba

| Modo | Se graba | Fuente de las entradas |
|---|---|---|
| Versus local | Sí | Las dos que recibe `Simulation.step` |
| Versus CPU | Sí | Ídem (la de la CPU ya es una entrada más) |
| En línea | Sí | Las **confirmadas** de `RollbackSession` |
| Simulador de red | Sí | Las confirmadas de la sesión del P1 |
| Entrenamiento | No | (el muñeco, los retos y los rellenos de vida tocan el estado por fuera de la simulación) |

Se graba siempre, sin opción por ahora. Partidas de menos de 600
cuadros (10 s, cuenta regresiva incluida) no se guardan: son salidas al
menú apenas empezar.

## 2. Grabación (`ReplayRecorder`)

- Local (`LocalDriver`): cada tick agrega `(p1, p2)` antes de
  `Simulation.step`. Se entrega al aparecer el cartel de resultados
  (`gameOver` con `phaseFrame > 80`, `Replay.resultsFrame`), y si no, al
  reiniciar o salir de la partida.
- En línea (`OnlineDriver`, `NetSimDriver`): `RollbackSession.onConfirmed`
  entrega cada cuadro una vez, en orden, cuando las dos entradas son
  definitivas (`rollback.md` §3). Nunca entra una predicción. Se entrega
  al salir de la partida (incluida la revancha, que abre otra sesión).
- Al guardar, `Replay.finalized()` vuelve a jugar la grabación entera, la
  **corta** en el cartel de resultados (en línea el menú sigue mandando
  cuadros) y anota el **checksum** (`MatchState.checksum`) del estado
  final. Corre en otro isolate (`ReplayStore`): no traba la partida. Una
  partida de 80 s se re-simula en ~15 ms.
- Grabar es un extra: si falla (sin carpeta, disco lleno) la partida no
  se entera.

## 3. Formato `.sotr` (`ReplayCodec`)

Binario, enteros en varint (7 bits por byte):

```text
"SOTR"  u8 formato (= 2; el 1 se sigue leyendo)
str versión del juego · varint fecha (s desde 1970, UTC) · u8 modo
str id de P1 · str id de P2            (CharacterDef.id, no el índice)
varint escenario (índice en replayStages)
varint rounds para ganar · varint segundos por round
varint cuadros de cuenta regresiva · varint cuadros de fin de round
u8 entrenamiento · u8 física de combo (solo formato 2; en el 1 = 0, HOY)
varint cuadros · varint checksum final
u8 compresión (0 nada, 1 zlib) · varint largo · cuerpo
```

Cuerpo: las entradas de P1 y después las de P2, **por tramos**: cantidad
de tramos y, por cada uno, `(entrada en zigzag, cuadros)`. Una entrada
se repite muchos cuadros seguidos, así que los tramos ya son chicos; zlib
(nivel 9) se usa solo si achica. Medido: una partida CPU contra CPU de
4658 cuadros (78 s) ocupa **1,4 KB** (6,1 KB sin zlib).

Un formato nuevo sube el byte de formato; el juego rechaza (con aviso)
los que no conoce. Un archivo cortado o dañado da `FormatException` y
sale marcado como DAÑADO en la lista.

## 4. Carpeta

`Documentos\Saga of Tower\replays\` (la carpeta Documentos real, por
`SHGetKnownFolderPath`: sirve aunque esté movida a OneDrive; si falla,
`%USERPROFILE%\Documents`). Nombre:
`AAAA-MM-DD_hh-mm-ss_P1_vs_P2.sotr` (hora local, nombres solo con
letras y números); si ya existe se agrega `_2`, `_3`...

## 5. Pantalla de Replays

Menú principal → **Replays**: lista con el más nuevo arriba, de a 8 por
página (fecha, personajes, modo, duración). Elegir uno lo reproduce en la
pantalla de partida (`ReplayDriver`) con el HUD normal. También: abrir
la carpeta en el Explorador.

Controles durante el replay (cualquier mando o teclado):

| Acción | Botón | Teclado |
|---|---|---|
| Pausa / seguir | Débil | Espacio |
| Avanzar un cuadro (queda en pausa) | Fuerte | Flecha derecha |
| Velocidad x0.5 → x1 → x2 | Especial | 1 / 2 / 3 |
| Menú (velocidad, cuadro a cuadro, desde el principio, cajas de golpe, volver, menú principal) | Start | Esc |

Al final sale «FIN DEL REPLAY» con el mismo menú.

## 6. Versiones

La simulación cambia entre versiones (balance, física), así que un
replay viejo puede no verse igual. Por eso:

- La lista marca con `! vX.Y.Z` los grabados en otra versión, con una
  línea que explica el aviso.
- Durante el replay, la línea de estado dice «Grabado en vX.Y.Z: puede
  no verse igual».
- Al terminar se compara el checksum final con el grabado; si no da
  igual, la línea de estado dice «NO COINCIDE CON LA GRABACIÓN».
- Si el replay nombra un personaje o escenario que esta versión no tiene,
  no se abre (aviso en la lista).

## 7. Pruebas

`test/features/replay/replay_test.dart`:

- CPU contra CPU grabada → `finalized` → codificar → decodificar →
  reproducir: el checksum final es el de la partida en vivo; desde el
  principio otra vez da lo mismo; pesa menos de 8 KB.
- Sin comprimir se lee igual; archivos ajenos o cortados dan
  `FormatException`.
- Los cuadros después del cartel de resultados se recortan al guardar.
- Aviso de versión y checksum que no coincide.
- Controles: cuadro a cuadro deja en pausa; ciclo de velocidades.
- En línea con red mala (rollbacks): las dos PCs graban la misma partida
  y reproducirla da el estado de la sesión.
- `ReplayStore`: no guarda partidas cortas, guarda en la carpeta, la
  lista las lee y no pisa un archivo con el mismo nombre.

## Pendiente

- Opción para no grabar y para borrar replays desde el juego.
- Retroceder (guardar estados cada N cuadros para saltar atrás).
- Nombres de los jugadores en línea.
