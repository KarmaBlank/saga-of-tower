# Netcode con rollback — Borrador

El en línea es central. Modelo **GGPO**: cada PC simula la partida
completa; solo viajan las entradas.

## 1. Requisito: determinismo

Ver `combate.md` §1. La prueba `test/netcode/rollback_session_test.dart`
juega miles de cuadros en dos «PCs» con red mala y exige el mismo estado.

## 2. Contrato

`RollbackTransport` (`lib/netcode/contracts/`): `sendUnreliable`,
`sendReliable`, `drain`. El rollback no sabe qué red hay debajo.

## 3. Sesión (`RollbackSession`)

- **Retardo de entrada** (0-6 cuadros, por defecto 2): oculta parte del
  ping sin rollback.
- **Predicción**: entrada remota que falta = la última confirmada.
- **Rollback**: llega una entrada distinta a la predicha → cargar el
  estado de ese cuadro y re-simular hasta el presente en el mismo tick.
- **Máximo de predicción**: 8 cuadros; más adelante se espera.
- **Sincronía**: si una PC va por delante (promedio de 60 cuadros), salta
  1-4 ticks.
- **Checksums** cada 30 cuadros confirmados por el canal confiable;
  distinto = desync (se muestra en el HUD).
- Paquetes de entrada: `I|desde|ack|cuadro|adelanto|e1,e2,…` (base 36),
  repiten todo lo no confirmado (resisten pérdida).
- **Entradas confirmadas** (`onConfirmed`): cada cuadro cuyas dos
  entradas ya son definitivas sale una vez y en orden, nunca con una
  predicción. Lo usa la grabación de replays (`replays.md` §2).

## 4. Multiplexor

`ChannelMux` etiqueta los mensajes (`L` lobby, `G<n>` partida n) para
que la revancha no reciba paquetes de la partida anterior.

## 5. Simulador de red

`LoopbackTransport` con latencia, jitter y pérdida. Menú «Simulador de
red»: juegas contra una CPU que corre en una segunda PC simulada.

## 6. P2P

`WebRtcTransport`: canal `inp` (sin orden, `maxRetransmits: 0`) y `ctl`
(confiable). Señalización por Firestore REST (copiada de Ecos del
Tiempo), solo para armar la conexión. STUN de Google; sin TURN todavía
(NAT estricta puede fallar).

## 7. Lobby

Crear sala (código de 5 letras) o unirse. Cada lado manda su personaje
(`H|i`); el host elige el retardo y empieza (`S|n|p1|p2|retardo|física`). El saludo es `H|personaje|física`.

**Física y versiones distintas**: la física de combo la elige el
anfitrión (docs/specs/combate.md §12): la nueva solo si el saludo del
rival dice que también la tiene; si no (versión anterior, saludo sin
física), la de antes (0), y el lobby lo avisa. Si el anfitrión es de
una versión anterior, su `S` no trae física y el otro usa 0. Con la
física 0 esta versión simula igual que la 0.4.17 (todos los cambios de
la simulación dependen de la física; comprobado reproduciendo partidas
grabadas con la 0.4.17, `tool/compat_test.dart`), así que no se
desincronizan.
Revancha: vuelve al lobby y el host empieza otra.

## Pendiente

- TURN propio para NAT estrictas.
- Proyecto de Firebase propio (hoy comparte el de Ecos del Tiempo).
- Espectadores y repeticiones (las entradas ya alcanzan para grabarlas).
