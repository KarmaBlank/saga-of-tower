import 'move.dart';

/// Remates aéreos (fuerte en el aire) propios de cada personaje
/// (docs/specs/personajes.md, «Remates»). Antes eran los mismos cuatro
/// golpes para todos, escalados; ahora cada uno remata a su manera: no
/// cambian solo la pose, cambian cómo se mueve y qué hace el golpe.
///
/// Reglas comunes (las de [MoveSlot.isStrongAerial]): más lentos que los
/// aéreos débiles, lag de aterrizaje alto, lanzan lejos con el empuje
/// normal y solo se cancelan en un especial.
abstract final class Remates {
  /// Golpes que arrastran (autolink) y un último que lanza.
  static List<HitboxDef> _drag({
    required int first,
    required int hits,
    required int every,
    required int x,
    required int y,
    required int r,
    required int damage,
    required HitboxDef last,
  }) =>
      [
        for (var k = 0; k < hits; k++)
          HitboxDef(
              start: first + k * every,
              end: first + k * every + 1,
              x: x,
              y: y,
              r: r,
              damage: damage,
              angle: autolinkAngle,
              baseKb: 0,
              growth: 0,
              fixedKb: true,
              group: k),
        last,
      ];

  /// Kael (todoterreno): los clásicos, cada uno con su forma.
  static Map<MoveSlot, MoveDef> kael() => {
        MoveSlot.nairStrong: const MoveDef(slot: MoveSlot.nairStrong,
            name: 'Patada giratoria (remate)', total: 34, landingLag: 16,
            autoCancelLate: 28, hitboxes: [
              HitboxDef(start: 9, end: 12, x: 4, y: 24, r: 20, damage: 120,
                  angle: 45, baseKb: 4200, growth: 40),
            ]),
        MoveSlot.fairStrong: const MoveDef(slot: MoveSlot.fairStrong,
            name: 'Patada voladora (remate)', total: 38, landingLag: 18,
            autoCancelLate: 32, events: [
              MoveEvent(10, MoveEventKind.addVelocity, vx: 1400),
            ], hitboxes: [
              HitboxDef(start: 11, end: 14, x: 24, y: 22, r: 13, damage: 150,
                  angle: 32, baseKb: 4600, growth: 45),
            ]),
        MoveSlot.uairStrong: const MoveDef(slot: MoveSlot.uairStrong,
            name: 'Chilena (remate)', total: 34, landingLag: 14,
            autoCancelLate: 28, hitboxes: [
              HitboxDef(start: 9, end: 11, x: 2, y: 50, r: 15, damage: 140,
                  angle: 88, baseKb: 5000, growth: 45),
            ]),
        MoveSlot.dairStrong: const MoveDef(slot: MoveSlot.dairStrong,
            name: 'Hachazo (remate)', total: 40, landingLag: 20,
            autoCancelLate: 34, hitboxes: [
              HitboxDef(start: 13, end: 15, x: 8, y: 6, r: 14, damage: 150,
                  angle: 280, baseKb: 4000, growth: 40),
            ]),
      };

  /// Brisa (aérea, viento): rápida, se mueve con el golpe y multi-golpe.
  static Map<MoveSlot, MoveDef> brisa() => {
        // Tornado: gira dos vueltas arrastrando y suelta hacia arriba.
        MoveSlot.nairStrong: MoveDef(slot: MoveSlot.nairStrong,
            name: 'Tornado (remate)', total: 36, landingLag: 14,
            autoCancelLate: 30, gravityScale: 40,
            hitboxes: _drag(first: 6, hits: 4, every: 3, x: 0, y: 24, r: 18,
                damage: 22,
                last: const HitboxDef(start: 19, end: 21, x: 0, y: 26, r: 20,
                    damage: 50, angle: 62, baseKb: 3900, growth: 36,
                    group: 4))),
        // Corte de viento: sale en 7 y se tira adelante con la patada.
        MoveSlot.fairStrong: const MoveDef(slot: MoveSlot.fairStrong,
            name: 'Corte de viento (remate)', total: 32, landingLag: 14,
            autoCancelLate: 26, events: [
              MoveEvent(6, MoveEventKind.setVelocity, vx: 3600, vy: 1200),
            ], hitboxes: [
              HitboxDef(start: 7, end: 11, x: 22, y: 22, r: 13, damage: 120,
                  angle: 28, baseKb: 4200, growth: 40),
            ]),
        // Molino al cielo: sube girando con tres golpes y lanza arriba.
        MoveSlot.uairStrong: MoveDef(slot: MoveSlot.uairStrong,
            name: 'Molino al cielo (remate)', total: 36, landingLag: 12,
            autoCancelLate: 30, events: const [
              MoveEvent(5, MoveEventKind.setVelocity, vy: 4200),
            ],
            hitboxes: _drag(first: 6, hits: 2, every: 4, x: 2, y: 44, r: 16,
                damage: 30,
                last: const HitboxDef(start: 14, end: 16, x: 2, y: 48, r: 17,
                    damage: 70, angle: 88, baseKb: 4400, growth: 42,
                    group: 2))),
        // Picada: se lanza en diagonal hacia abajo con la patada estirada;
        // el que toca va al piso.
        MoveSlot.dairStrong: const MoveDef(slot: MoveSlot.dairStrong,
            name: 'Picada (remate)', total: 38, landingLag: 14,
            autoCancelLate: 30, allowDrift: false, events: [
              MoveEvent(8, MoveEventKind.setVelocity, vx: 4200, vy: -7200),
            ], hitboxes: [
              HitboxDef(start: 9, end: 22, x: 10, y: 2, r: 12, damage: 120,
                  angle: 295, baseKb: 3400, growth: 36,
                  meteorOnGroundBounces: true),
            ]),
      };

  /// Pompa (globo dormilón): todo con el cuerpo, grande y lento.
  static Map<MoveSlot, MoveDef> pompa() => {
        // Inflarse: el cuerpo entero se infla y empuja todo alrededor.
        MoveSlot.nairStrong: const MoveDef(slot: MoveSlot.nairStrong,
            name: 'Inflarse (remate)', total: 40, landingLag: 16,
            autoCancelLate: 34, gravityScale: 30, hitboxes: [
              HitboxDef(start: 12, end: 16, x: 0, y: 26, r: 30, damage: 110,
                  angle: 50, baseKb: 3700, growth: 38),
            ]),
        // Cabezazo globo: se tira de cabeza, horizontal.
        MoveSlot.fairStrong: const MoveDef(slot: MoveSlot.fairStrong,
            name: 'Cabezazo globo (remate)', total: 40, landingLag: 18,
            autoCancelLate: 34, events: [
              MoveEvent(9, MoveEventKind.setVelocity, vx: 3000, vy: 600),
            ], hitboxes: [
              HitboxDef(start: 10, end: 14, x: 18, y: 30, r: 16, damage: 140,
                  angle: 36, baseKb: 4000, growth: 42),
            ]),
        // Rebote: la cabeza-globo golpea arriba y lo hace flotar.
        MoveSlot.uairStrong: const MoveDef(slot: MoveSlot.uairStrong,
            name: 'Rebote (remate)', total: 36, landingLag: 12,
            autoCancelLate: 30, events: [
              MoveEvent(10, MoveEventKind.setVelocity, vy: 3200),
            ], hitboxes: [
              HitboxDef(start: 10, end: 13, x: 0, y: 50, r: 19, damage: 130,
                  angle: 90, baseKb: 4300, growth: 42),
            ]),
        // Planchazo: cae de panza, ancho; en el piso rebota al rival.
        MoveSlot.dairStrong: const MoveDef(slot: MoveSlot.dairStrong,
            name: 'Planchazo (remate)', total: 42, landingLag: 22,
            autoCancelLate: 36, allowDrift: false, events: [
              MoveEvent(9, MoveEventKind.setVelocity, vx: 0, vy: -7600),
            ], hitboxes: [
              HitboxDef(start: 10, end: 26, x: 0, y: 4, r: 18, damage: 130,
                  angle: 280, baseKb: 3400, growth: 36,
                  meteorOnGroundBounces: true),
            ]),
      };

  /// Bruno (agarrador): golpes de peso, lentos y con armadura.
  static Map<MoveSlot, MoveDef> bruno() => {
        // Lariat giratorio: brazos abiertos, dos golpes en la vuelta.
        MoveSlot.nairStrong: const MoveDef(slot: MoveSlot.nairStrong,
            name: 'Lariat giratorio (remate)', total: 40, landingLag: 18,
            autoCancelLate: 34, hitboxes: [
              HitboxDef(start: 11, end: 13, x: 18, y: 30, r: 16, damage: 70,
                  angle: autolinkAngle, baseKb: 0, growth: 0, fixedKb: true),
              HitboxDef(start: 16, end: 18, x: -16, y: 30, r: 16, damage: 90,
                  angle: 140, baseKb: 4600, growth: 42, group: 1),
            ]),
        // Doble martillo: los dos puños juntos de arriba hacia adelante y
        // abajo; el que toca va al piso.
        MoveSlot.fairStrong: const MoveDef(slot: MoveSlot.fairStrong,
            name: 'Doble martillo (remate)', total: 44, landingLag: 20,
            autoCancelLate: 38, hitboxes: [
              HitboxDef(start: 15, end: 17, x: 22, y: 20, r: 16, damage: 170,
                  angle: 300, baseKb: 3600, growth: 40,
                  meteorOnGroundBounces: true),
            ]),
        // Cabezazo de toro: arriba, aguanta los golpes mientras sube.
        MoveSlot.uairStrong: const MoveDef(slot: MoveSlot.uairStrong,
            name: 'Cabezazo de toro (remate)', total: 38, landingLag: 14,
            autoCancelLate: 32, armorFrom: 5, armorTo: 13, events: [
              MoveEvent(9, MoveEventKind.setVelocity, vy: 2400),
            ], hitboxes: [
              HitboxDef(start: 10, end: 13, x: 4, y: 58, r: 17, damage: 160,
                  angle: 86, baseKb: 5200, growth: 45),
            ]),
        // Codazo volador: cae en picada con el codo.
        MoveSlot.dairStrong: const MoveDef(slot: MoveSlot.dairStrong,
            name: 'Codazo volador (remate)', total: 44, landingLag: 22,
            autoCancelLate: 38, allowDrift: false, events: [
              MoveEvent(10, MoveEventKind.setVelocity, vx: 0, vy: -8600),
            ], hitboxes: [
              HitboxDef(start: 11, end: 26, x: 6, y: 6, r: 15, damage: 170,
                  angle: 270, baseKb: 4200, growth: 42,
                  meteorOnGroundBounces: true),
            ]),
      };

  /// Hollín (trampero, explosivos): los remates explotan y lo empujan.
  static Map<MoveSlot, MoveDef> hollin() => {
        // Petardo: se hace bola y revienta una carga alrededor.
        MoveSlot.nairStrong: const MoveDef(slot: MoveSlot.nairStrong,
            name: 'Petardo (remate)', total: 38, landingLag: 16,
            autoCancelLate: 32, hitboxes: [
              HitboxDef(start: 13, end: 15, x: 0, y: 26, r: 26, damage: 120,
                  angle: 60, baseKb: 4000, growth: 40),
            ]),
        // Escopetazo: el lanzacohetes a quemarropa; el retroceso lo tira
        // para atrás.
        MoveSlot.fairStrong: const MoveDef(slot: MoveSlot.fairStrong,
            name: 'Escopetazo (remate)', total: 40, landingLag: 18,
            autoCancelLate: 34, events: [
              MoveEvent(13, MoveEventKind.setVelocity, vx: -2600, vy: 1600),
            ], hitboxes: [
              HitboxDef(start: 13, end: 14, x: 28, y: 28, r: 16, damage: 150,
                  angle: 24, baseKb: 4700, growth: 44),
            ]),
        // Mortero: dispara hacia arriba; el retroceso lo baja.
        MoveSlot.uairStrong: const MoveDef(slot: MoveSlot.uairStrong,
            name: 'Mortero (remate)', total: 36, landingLag: 14,
            autoCancelLate: 30, events: [
              MoveEvent(11, MoveEventKind.setVelocity, vy: -2200),
            ], hitboxes: [
              HitboxDef(start: 11, end: 12, x: 2, y: 62, r: 18, damage: 140,
                  angle: 88, baseKb: 5000, growth: 45),
            ]),
        // Granada abajo: la suelta entre los pies; la explosión manda al
        // rival al piso y a Hollín para arriba (salto cohete).
        MoveSlot.dairStrong: const MoveDef(slot: MoveSlot.dairStrong,
            name: 'Granada abajo (remate)', total: 40, landingLag: 16,
            autoCancelLate: 34, events: [
              MoveEvent(14, MoveEventKind.setVelocity, vy: 5200),
            ], hitboxes: [
              HitboxDef(start: 14, end: 15, x: 0, y: -8, r: 20, damage: 140,
                  angle: 275, baseKb: 3800, growth: 40,
                  meteorOnGroundBounces: true),
            ]),
      };

  /// Acero (presión, boxeador): rápidos, todo con los puños.
  static Map<MoveSlot, MoveDef> acero() => {
        // Uno-dos en el aire: izquierda que arrastra y derecha que lanza.
        MoveSlot.nairStrong: MoveDef(slot: MoveSlot.nairStrong,
            name: 'Uno-dos (remate)', total: 32, landingLag: 14,
            autoCancelLate: 26,
            hitboxes: _drag(first: 6, hits: 1, every: 4, x: 18, y: 30, r: 12,
                damage: 40,
                last: const HitboxDef(start: 11, end: 13, x: 22, y: 30, r: 13,
                    damage: 100, angle: 40, baseKb: 4300, growth: 42,
                    group: 1))),
        // Superman: se tira con el puño adelante, plano: a la pared.
        MoveSlot.fairStrong: const MoveDef(slot: MoveSlot.fairStrong,
            name: 'Superman (remate)', total: 36, landingLag: 16,
            autoCancelLate: 30, events: [
              MoveEvent(7, MoveEventKind.setVelocity, vx: 5000, vy: 1000),
            ], hitboxes: [
              HitboxDef(start: 9, end: 13, x: 24, y: 30, r: 12, damage: 150,
                  angle: 15, baseKb: 4600, growth: 44),
            ]),
        // Gancho ascendente: sube con el uppercut.
        MoveSlot.uairStrong: const MoveDef(slot: MoveSlot.uairStrong,
            name: 'Gancho ascendente (remate)', total: 34, landingLag: 12,
            autoCancelLate: 28, events: [
              MoveEvent(8, MoveEventKind.setVelocity, vy: 5200),
            ], hitboxes: [
              HitboxDef(start: 9, end: 13, x: 8, y: 50, r: 14, damage: 140,
                  angle: 84, baseKb: 4900, growth: 45),
            ]),
        // Martillazo: puño de martillo hacia abajo, sale rápido.
        MoveSlot.dairStrong: const MoveDef(slot: MoveSlot.dairStrong,
            name: 'Martillazo (remate)', total: 34, landingLag: 16,
            autoCancelLate: 28, hitboxes: [
              HitboxDef(start: 9, end: 11, x: 10, y: 8, r: 13, damage: 140,
                  angle: 275, baseKb: 3900, growth: 40,
                  meteorOnGroundBounces: true),
            ]),
      };

  /// Aéreos débiles de Hollín (antes, copia de los de Kael): pies y
  /// culata del lanzacohetes, golpes que duran y ocupan espacio.
  static Map<MoveSlot, MoveDef> aereosHollin() => {
        // Patada de humo: sale lenta pero queda mucho tiempo.
        MoveSlot.nair: const MoveDef(slot: MoveSlot.nair,
            name: 'Patada de humo', total: 36, landingLag: 7,
            autoCancelEarly: 3, autoCancelLate: 26, hitboxes: [
              HitboxDef(start: 6, end: 9, x: 10, y: 22, r: 14, damage: 60,
                  angle: 60, baseKb: 1900, growth: 14, hitstunBonus: 6),
              HitboxDef(start: 10, end: 24, x: 10, y: 22, r: 13, damage: 35,
                  angle: 60, baseKb: 1500, growth: 10, hitstunBonus: 4),
            ]),
        // Culatazo: golpe seco con el tubo, largo y que empuja recto.
        MoveSlot.fair: const MoveDef(slot: MoveSlot.fair,
            name: 'Culatazo', total: 34, landingLag: 12,
            autoCancelEarly: 2, autoCancelLate: 28, hitboxes: [
              HitboxDef(start: 8, end: 11, x: 26, y: 28, r: 10, damage: 100,
                  angle: 20, baseKb: 2600, growth: 34),
            ]),
        // Chispazo: chispa del tubo hacia arriba, grande y débil.
        MoveSlot.uair: const MoveDef(slot: MoveSlot.uair,
            name: 'Chispazo', total: 32, landingLag: 8,
            autoCancelLate: 26, hitboxes: [
              HitboxDef(start: 7, end: 9, x: 2, y: 58, r: 16, damage: 80,
                  angle: 88, baseKb: 2300, growth: 28),
            ]),
        // Pisotón cohete: patada abajo que lo hace rebotar si pega.
        MoveSlot.dair: const MoveDef(slot: MoveSlot.dair,
            name: 'Pisotón cohete', total: 36, landingLag: 12,
            autoCancelEarly: 3, autoCancelLate: 30, events: [
              MoveEvent(9, MoveEventKind.setVelocity, vy: 2600),
            ], hitboxes: [
              HitboxDef(start: 9, end: 12, x: 3, y: -4, r: 12, damage: 90,
                  angle: 290, baseKb: 2200, growth: 24),
            ]),
      };

  /// Aéreos débiles de Acero (antes, copia de los de Kael): puños
  /// rápidos de poco lag, para seguir presionando.
  static Map<MoveSlot, MoveDef> aereosAcero() => {
        // Codazos: dos codazos rápidos, uno a cada lado.
        MoveSlot.nair: const MoveDef(slot: MoveSlot.nair,
            name: 'Codazos', total: 28, landingLag: 5,
            autoCancelEarly: 3, autoCancelLate: 20, hitboxes: [
              HitboxDef(start: 3, end: 5, x: 14, y: 30, r: 11, damage: 40,
                  angle: 70, baseKb: 1500, growth: 6, hitstunBonus: 8),
              HitboxDef(start: 8, end: 10, x: -12, y: 30, r: 11, damage: 50,
                  angle: 110, baseKb: 1800, growth: 12, group: 1),
            ]),
        // Jab aéreo: el más rápido; poco empuje, ideal para seguir.
        MoveSlot.fair: const MoveDef(slot: MoveSlot.fair,
            name: 'Jab aéreo', total: 26, landingLag: 7,
            autoCancelEarly: 2, autoCancelLate: 20, hitboxes: [
              HitboxDef(start: 5, end: 7, x: 22, y: 32, r: 10, damage: 70,
                  angle: 35, baseKb: 1900, growth: 16, hitstunBonus: 6),
            ]),
        // Gancho corto: uppercut que sale en 4.
        MoveSlot.uair: const MoveDef(slot: MoveSlot.uair,
            name: 'Gancho corto', total: 26, landingLag: 7,
            autoCancelLate: 20, hitboxes: [
              HitboxDef(start: 4, end: 7, x: 8, y: 52, r: 11, damage: 80,
                  angle: 80, baseKb: 2100, growth: 26),
            ]),
        // Rodillazo abajo: rodilla que levanta al de abajo (no hunde).
        MoveSlot.dair: const MoveDef(slot: MoveSlot.dair,
            name: 'Rodillazo abajo', total: 32, landingLag: 9,
            autoCancelEarly: 3, autoCancelLate: 26, hitboxes: [
              HitboxDef(start: 6, end: 9, x: 6, y: 2, r: 12, damage: 80,
                  angle: 75, baseKb: 2200, growth: 22),
            ]),
      };
}
