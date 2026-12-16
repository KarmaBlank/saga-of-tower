import 'character.dart';
import 'forged_characters.dart';
import 'move.dart';
import 'remates.dart';

/// Los luchadores del juego (docs/specs/personajes.md). Todos sus números
/// viven aquí: cambiar un cuadro de un ataque es cambiar esta tabla (y el
/// entrenamiento lo muestra solo, porque lee estos mismos datos).
abstract final class Roster {
  static final List<CharacterDef> all = [
    kael,
    brisa,
    pompa,
    ForgedCharacters.bruno,
    ForgedCharacters.hollin,
    ForgedCharacters.acero,
  ];

  static CharacterDef byId(String id) =>
      all.firstWhere((c) => c.id == id, orElse: () => kael);

  static int indexOf(String id) {
    final i = all.indexWhere((c) => c.id == id);
    return i < 0 ? 0 : i;
  }

  /// Golpes de un multi-hit que arrastran (autolink) + uno final que lanza.
  static List<HitboxDef> multiHit({
    required int firstFrame,
    required int hits,
    required int every,
    required int x,
    required int y,
    required int r,
    required int damageEach,
    required HitboxDef last,
    int linkHitstun = 0,
  }) =>
      [
        for (var i = 0; i < hits; i++)
          HitboxDef(
            start: firstFrame + i * every,
            end: firstFrame + i * every + 1,
            x: x,
            y: y,
            r: r,
            damage: damageEach,
            angle: autolinkAngle,
            baseKb: 0,
            growth: 0,
            fixedKb: true,
            group: i,
            // Drag-down: si caés con el rival enganchado, queda aturdido
            // a tu lado (agarre, fuerte o jab reset).
            hitstunBonus: linkHitstun,
          ),
        last,
      ];

  /// Agarre y los 4 lanzamientos (los lanzamientos no chocan: su caja
  /// golpea al agarrado en el cuadro start). [power] escala el empuje.
  /// Súper «ASSAULT» (igual para todos por ahora): destello de 24 cuadros
  /// con el rival congelado y el que la tira intangible; después sale
  /// disparado hacia adelante y el que toca sale volando lejos.
  static const MoveDef superArt = MoveDef(
    slot: MoveSlot.superArt,
    name: 'ASSAULT (súper)',
    total: 60,
    intangibleFrom: 1,
    intangibleTo: 36,
    allowDrift: false,
    gravityScale: 0,
    landingLag: 10,
    events: [
      MoveEvent(1, MoveEventKind.setVelocity, vx: 0, vy: 0),
      MoveEvent(25, MoveEventKind.setVelocity, vx: 7600, vy: 0),
      MoveEvent(37, MoveEventKind.setVelocity, vx: 1200),
    ],
    hitboxes: [
      HitboxDef(start: 25, end: 36, x: 14, y: 26, r: 18, damage: 260,
          angle: 38, baseKb: 6200, growth: 30, hitstunBonus: 20),
    ],
  );

  /// Aéreos fuertes (fuerte en el aire): remates. Más lentos que los
  /// débiles, con más lag al aterrizar, y lanzan lejos con el empuje
  /// normal (no el del combo aéreo). Se encadena HACIA ellos desde un
  /// aéreo débil o un especial; después de un fuerte no se sigue.
  static Map<MoveSlot, MoveDef> strongAerials({required int reach, int power = 100}) => {
        MoveSlot.nairStrong: MoveDef(slot: MoveSlot.nairStrong,
            name: 'Giro fuerte (remate)', total: 34, landingLag: 16,
            autoCancelLate: 28, hitboxes: [
              HitboxDef(start: 9, end: 12, x: 0, y: 26, r: 20, damage: 120,
                  angle: 45, baseKb: 4200 * power ~/ 100, growth: 40),
            ]),
        MoveSlot.fairStrong: MoveDef(slot: MoveSlot.fairStrong,
            name: 'Adelante fuerte (remate)', total: 38, landingLag: 18,
            autoCancelLate: 32, hitboxes: [
              HitboxDef(start: 11, end: 13, x: reach, y: 26, r: 12,
                  damage: 150, angle: 35, baseKb: 4600 * power ~/ 100,
                  growth: 45),
            ]),
        MoveSlot.uairStrong: MoveDef(slot: MoveSlot.uairStrong,
            name: 'Arriba fuerte (remate)', total: 34, landingLag: 14,
            autoCancelLate: 28, hitboxes: [
              HitboxDef(start: 9, end: 11, x: 4, y: 48, r: 14, damage: 140,
                  angle: 88, baseKb: 5000 * power ~/ 100, growth: 45),
            ]),
        MoveSlot.dairStrong: MoveDef(slot: MoveSlot.dairStrong,
            name: 'Meteoro fuerte (remate)', total: 40, landingLag: 20,
            autoCancelLate: 34, hitboxes: [
              HitboxDef(start: 13, end: 15, x: 2, y: 0, r: 13, damage: 150,
                  angle: 270, baseKb: 4000 * power ~/ 100, growth: 40),
            ]),
      };

  static Map<MoveSlot, MoveDef> grabSet({required int grabRange, int power = 100}) => {
        MoveSlot.grab: MoveDef(slot: MoveSlot.grab, name: 'Agarre', total: 30,
            hitboxes: [
              HitboxDef(start: 6, end: 8, x: grabRange, y: 26, r: 10,
                  damage: 0, grab: true),
            ]),
        MoveSlot.fthrow: MoveDef(slot: MoveSlot.fthrow,
            name: 'Lanzamiento adelante', total: 26, hitboxes: [
              HitboxDef(start: 10, end: 10, x: 0, y: 0, r: 1, damage: 80,
                  angle: 35, baseKb: 3000 * power ~/ 100, growth: 30),
            ]),
        MoveSlot.bthrow: MoveDef(slot: MoveSlot.bthrow,
            name: 'Lanzamiento atrás', total: 28, hitboxes: [
              HitboxDef(start: 12, end: 12, x: 0, y: 0, r: 1, damage: 100,
                  angle: 145, baseKb: 3300 * power ~/ 100, growth: 32),
            ]),
        MoveSlot.uthrow: MoveDef(slot: MoveSlot.uthrow,
            name: 'Lanzamiento arriba (a combo aéreo)', total: 18, hitboxes: [
              HitboxDef(start: 10, end: 10, x: 0, y: 0, r: 1, damage: 60,
                  angle: 90, baseKb: 4300 * power ~/ 100, growth: 0,
                  hitstunBonus: 8),
            ]),
        MoveSlot.dthrow: MoveDef(slot: MoveSlot.dthrow,
            name: 'Lanzamiento abajo (a combo)', total: 18, hitboxes: [
              HitboxDef(start: 10, end: 10, x: 0, y: 0, r: 1, damage: 60,
                  // Lo arrastra por el piso hacia adelante (sigue en el suelo:
              // dash y re-agarre si hiciste pummel, o tilt).
              angle: 0, baseKb: 2200 * power ~/ 100, growth: 6,
              // Margen para re-agarrar a mano (chaingrab): ~20 cuadros.
              hitstunBonus: 10),
            ]),
      };

  // ------------------------------------------------------------------
  // KAEL — equilibrado, puños y patadas pesadas.
  // ------------------------------------------------------------------
  static final CharacterDef kael = CharacterDef(
    id: 'kael',
    name: 'KAEL',
    title: 'El escalador',
    archetype: Archetype.allRounder,
    stats: const FighterStats(),
    moves: {
      MoveSlot.jab: const MoveDef(slot: MoveSlot.jab, name: 'Jab', total: 18,
          hitboxes: [
            HitboxDef(start: 4, end: 6, x: 20, y: 30, r: 9, damage: 30,
                angle: 0, baseKb: 1600, growth: 8, hitstunBonus: 5),
          ]),
      MoveSlot.ftilt: const MoveDef(slot: MoveSlot.ftilt, name: 'Tilt lateral',
          total: 22, hitboxes: [
            HitboxDef(start: 7, end: 9, x: 26, y: 24, r: 9, damage: 70,
                angle: 0, baseKb: 1900, growth: 10, hitstunBonus: 7),
          ]),
      MoveSlot.utilt: const MoveDef(slot: MoveSlot.utilt, name: 'Tilt arriba',
          total: 22, hitboxes: [
            // Arco: primero barre adelante (pega al que está al lado) y
            // después arriba de la cabeza.
            HitboxDef(start: 5, end: 6, x: 20, y: 24, r: 11, damage: 60,
                angle: 90, baseKb: 4200, growth: 10),
            HitboxDef(start: 7, end: 10, x: 12, y: 44, r: 12, damage: 60,
                angle: 90, baseKb: 4200, growth: 10),
          ]),
      MoveSlot.dtilt: const MoveDef(slot: MoveSlot.dtilt, name: 'Tilt abajo',
          total: 20, hitboxes: [
            HitboxDef(start: 6, end: 8, x: 24, y: 6, r: 8, damage: 60,
                angle: 78, baseKb: 2100, growth: 20),
          ]),
      MoveSlot.dashAttack: const MoveDef(slot: MoveSlot.dashAttack,
          name: 'Ataque en carrera', total: 34, events: [
            MoveEvent(1, MoveEventKind.setVelocity, vx: 3800),
          ], hitboxes: [
            HitboxDef(start: 7, end: 12, x: 18, y: 18, r: 10, damage: 90,
                angle: 60, baseKb: 2600, growth: 28),
          ]),
      MoveSlot.fstrong: const MoveDef(slot: MoveSlot.fstrong,
          name: 'Fuerte lateral', total: 44, hitboxes: [
            HitboxDef(start: 12, end: 14, x: 28, y: 30, r: 12, damage: 150,
                angle: 30, baseKb: 3000, growth: 50, hitstunBonus: 6),
          ]),
      MoveSlot.ustrong: const MoveDef(slot: MoveSlot.ustrong,
          name: 'Fuerte arriba', total: 48, hitboxes: [
            HitboxDef(start: 10, end: 14, x: 15, y: 44, r: 14, damage: 130,
                angle: 88, baseKb: 2800, growth: 40),
          ]),
      MoveSlot.dstrong: const MoveDef(slot: MoveSlot.dstrong,
          name: 'Fuerte abajo', total: 46, hitboxes: [
            HitboxDef(start: 12, end: 14, x: 24, y: 6, r: 10, damage: 140,
                angle: 30, baseKb: 3000, growth: 55),
            HitboxDef(start: 12, end: 14, x: -24, y: 6, r: 10, damage: 140,
                angle: 150, baseKb: 3000, growth: 55),
          ]),
      MoveSlot.nair: const MoveDef(slot: MoveSlot.nair, name: 'Aéreo neutral',
          total: 34, landingLag: 6, autoCancelEarly: 3, autoCancelLate: 18,
          hitboxes: [
            HitboxDef(start: 4, end: 7, x: 12, y: 26, r: 13, damage: 70,
                angle: 75, baseKb: 2000, growth: 14, hitstunBonus: 6),
            HitboxDef(start: 8, end: 20, x: 12, y: 26, r: 11, damage: 40,
                angle: 75, baseKb: 1600, growth: 10, hitstunBonus: 4),
          ]),
      MoveSlot.fair: const MoveDef(slot: MoveSlot.fair, name: 'Aéreo adelante',
          total: 36, landingLag: 14, autoCancelEarly: 2, autoCancelLate: 30,
          hitboxes: [
            HitboxDef(start: 9, end: 12, x: 22, y: 28, r: 10, damage: 120,
                angle: 40, baseKb: 2600, growth: 40),
          ]),
      MoveSlot.uair: const MoveDef(slot: MoveSlot.uair, name: 'Aéreo arriba',
          total: 30, landingLag: 8, autoCancelLate: 24, hitboxes: [
            HitboxDef(start: 6, end: 10, x: 4, y: 56, r: 12, damage: 90,
                angle: 85, baseKb: 2200, growth: 30),
          ]),
      MoveSlot.dair: MoveDef(slot: MoveSlot.dair,
          name: 'Aéreo abajo (drag-down)', total: 40, landingLag: 10,
          autoCancelEarly: 3, autoCancelLate: 34,
          hitboxes: multiHit(firstFrame: 8, hits: 4, every: 3, x: 2, y: -2,
              r: 11, damageEach: 20, linkHitstun: 20,
              last: const HitboxDef(start: 20, end: 22, x: 2, y: -2, r: 12,
                  damage: 50, angle: 70, baseKb: 2400, growth: 24, group: 4))),
      MoveSlot.nspecial: const MoveDef(slot: MoveSlot.nspecial,
          name: 'Orbe', total: 40, landingLag: 10,
          projectile: ProjectileDef(vx: 3600, life: 70, spawnX: 22, spawnY: 32,
              hitbox: HitboxDef(start: 0, end: 0, x: 0, y: 0, r: 7,
                  damage: 60, angle: 30, baseKb: 1800, growth: 14)),
          events: [MoveEvent(14, MoveEventKind.projectile)]),
      MoveSlot.sspecial: const MoveDef(slot: MoveSlot.sspecial,
          name: 'Embestida', total: 40, landingLag: 12, oncePerAir: true,
          gravityScale: 30, events: [
            // Frena de a poco y sale con impulso (no se corta en seco).
            MoveEvent(10, MoveEventKind.setVelocity, vx: 6000, vy: 800),
            MoveEvent(19, MoveEventKind.setVelocity, vx: 4800),
            MoveEvent(22, MoveEventKind.setVelocity, vx: 3900),
            MoveEvent(26, MoveEventKind.setVelocity, vx: 3200),
          ], hitboxes: [
            HitboxDef(start: 11, end: 18, x: 20, y: 30, r: 11, damage: 100,
                angle: 40, baseKb: 2600, growth: 35),
          ]),
      MoveSlot.uspecial: MoveDef(slot: MoveSlot.uspecial,
          name: 'Ascenso (recuperación)', total: 42, landingLag: 14,
          helplessAfter: true, intangibleFrom: 1, intangibleTo: 5,
          events: const [
            MoveEvent(6, MoveEventKind.setVelocity, vx: 1500, vy: 9000),
          ],
          hitboxes: multiHit(firstFrame: 6, hits: 2, every: 4, x: 8, y: 40,
              r: 12, damageEach: 35,
              last: const HitboxDef(start: 14, end: 17, x: 8, y: 48, r: 13,
                  damage: 50, angle: 85, baseKb: 2600, growth: 40,
                  group: 2))),
      MoveSlot.dspecial: const MoveDef(slot: MoveSlot.dspecial,
          name: 'Pisotón (meteoro)', total: 40, landingLag: 18,
          hopFromGround: true,
          events: [
            MoveEvent(8, MoveEventKind.setVelocity, vx: 0, vy: -9000),
          ], hitboxes: [
            HitboxDef(start: 8, end: 30, x: 0, y: 0, r: 12, damage: 90,
                angle: 280, baseKb: 2500, growth: 30,
                meteorOnGroundBounces: true),
          ]),
      MoveSlot.getupAttack: const MoveDef(slot: MoveSlot.getupAttack,
          name: 'Ataque al levantarse', total: 34, intangibleFrom: 1,
          intangibleTo: 12, hitboxes: [
            HitboxDef(start: 12, end: 14, x: 20, y: 8, r: 10, damage: 60,
                angle: 30, baseKb: 2200, growth: 20),
            HitboxDef(start: 12, end: 14, x: -20, y: 8, r: 10, damage: 60,
                angle: 150, baseKb: 2200, growth: 20),
          ]),
      ...grabSet(grabRange: 18),
        ...strongAerials(reach: 22),
        ...Remates.kael(),
        MoveSlot.superArt: superArt,
    },
  );

  // ------------------------------------------------------------------
  // BRISA — liviana y rápida; multi-hits y meteoro en el aéreo abajo.
  // ------------------------------------------------------------------
  static final CharacterDef brisa = CharacterDef(
    id: 'brisa',
    name: 'BRISA',
    title: 'La que no toca el suelo',
    archetype: Archetype.aerial,
    look: const CharacterLook(accessory: Accessory.ponytail),
    stats: const FighterStats(walk: 2300, dash: 5400, run: 4900,
        dashFrames: 10, gravity: 400, fullJump: 8000, shortHop: 5000,
        doubleJump: 7800, airMax: 2800, airAccel: 370, weight: 85,
        airDash: 5600, height: 48, width: 16, maxFall: 5600, fastFall: 8000),
    moves: {
      MoveSlot.jab: const MoveDef(slot: MoveSlot.jab, name: 'Jab', total: 14,
          hitboxes: [
            HitboxDef(start: 3, end: 4, x: 18, y: 28, r: 8, damage: 25,
                angle: 0, baseKb: 1500, growth: 6, hitstunBonus: 5),
          ]),
      MoveSlot.ftilt: const MoveDef(slot: MoveSlot.ftilt, name: 'Tilt lateral',
          total: 22, hitboxes: [
            HitboxDef(start: 5, end: 7, x: 24, y: 20, r: 8, damage: 60,
                angle: 0, baseKb: 1500, growth: 8, hitstunBonus: 7),
          ]),
      MoveSlot.utilt: const MoveDef(slot: MoveSlot.utilt, name: 'Tilt arriba',
          total: 20, hitboxes: [
            HitboxDef(start: 4, end: 5, x: 21, y: 22, r: 11, damage: 50,
                angle: 90, baseKb: 4000, growth: 10),
            HitboxDef(start: 6, end: 9, x: 16, y: 40, r: 13, damage: 50,
                angle: 90, baseKb: 4000, growth: 10),
          ]),
      MoveSlot.dtilt: const MoveDef(slot: MoveSlot.dtilt, name: 'Tilt abajo',
          total: 16, hitboxes: [
            HitboxDef(start: 5, end: 6, x: 22, y: 5, r: 8, damage: 45,
                angle: 80, baseKb: 1900, growth: 16),
          ]),
      MoveSlot.dashAttack: MoveDef(slot: MoveSlot.dashAttack,
          name: 'Barrida en carrera', total: 38,
          events: const [MoveEvent(1, MoveEventKind.setVelocity, vx: 4200)],
          hitboxes: multiHit(firstFrame: 6, hits: 2, every: 4, x: 16, y: 14,
              r: 10, damageEach: 25,
              last: const HitboxDef(start: 14, end: 16, x: 16, y: 14, r: 11,
                  damage: 45, angle: 55, baseKb: 3000, growth: 24,
                  group: 2))),
      MoveSlot.fstrong: const MoveDef(slot: MoveSlot.fstrong,
          name: 'Fuerte lateral', total: 44, hitboxes: [
            HitboxDef(start: 13, end: 15, x: 28, y: 26, r: 10, damage: 140,
                angle: 36, baseKb: 3000, growth: 58),
          ]),
      MoveSlot.ustrong: const MoveDef(slot: MoveSlot.ustrong,
          name: 'Fuerte arriba', total: 42, hitboxes: [
            HitboxDef(start: 9, end: 13, x: 14, y: 42, r: 13, damage: 120,
                angle: 90, baseKb: 2700, growth: 40),
          ]),
      MoveSlot.dstrong: const MoveDef(slot: MoveSlot.dstrong,
          name: 'Fuerte abajo', total: 40, hitboxes: [
            HitboxDef(start: 10, end: 12, x: 22, y: 5, r: 10, damage: 120,
                angle: 28, baseKb: 2900, growth: 52),
            HitboxDef(start: 10, end: 12, x: -22, y: 5, r: 10, damage: 120,
                angle: 152, baseKb: 2900, growth: 52),
          ]),
      MoveSlot.nair: MoveDef(slot: MoveSlot.nair,
          name: 'Aéreo neutral (giro)', total: 32, landingLag: 5,
          autoCancelEarly: 3, autoCancelLate: 21,
          hitboxes: multiHit(firstFrame: 5, hits: 4, every: 3, x: 0, y: 24,
              r: 14, damageEach: 15, linkHitstun: 16,
              last: const HitboxDef(start: 17, end: 19, x: 0, y: 24, r: 15,
                  damage: 40, angle: 50, baseKb: 2300, growth: 26,
                  group: 4))),
      MoveSlot.fair: const MoveDef(slot: MoveSlot.fair, name: 'Aéreo adelante',
          total: 30, landingLag: 9, autoCancelEarly: 2, autoCancelLate: 24,
          hitboxes: [
            HitboxDef(start: 6, end: 8, x: 22, y: 24, r: 10, damage: 90,
                angle: 42, baseKb: 2300, growth: 36),
          ]),
      MoveSlot.uair: MoveDef(slot: MoveSlot.uair, name: 'Aéreo arriba',
          total: 28, landingLag: 7, autoCancelLate: 22,
          hitboxes: multiHit(firstFrame: 5, hits: 2, every: 3, x: 0, y: 52,
              r: 11, damageEach: 25,
              last: const HitboxDef(start: 11, end: 13, x: 0, y: 54, r: 12,
                  damage: 50, angle: 88, baseKb: 2300, growth: 30,
                  group: 2))),
      MoveSlot.dair: const MoveDef(slot: MoveSlot.dair,
          name: 'Aéreo abajo (meteoro)', total: 36, landingLag: 14,
          autoCancelLate: 30, hitboxes: [
            HitboxDef(start: 12, end: 14, x: 4, y: -2, r: 10, damage: 110,
                angle: 285, baseKb: 2400, growth: 34,
                meteorOnGroundBounces: true),
          ]),
      MoveSlot.nspecial: const MoveDef(slot: MoveSlot.nspecial,
          name: 'Cuchilla de viento', total: 32, landingLag: 8,
          projectile: ProjectileDef(vx: 5200, life: 45, spawnX: 20, spawnY: 28,
              look: ProjectileLook.wind,
              hitbox: HitboxDef(start: 0, end: 0, x: 0, y: 0, r: 6,
                  damage: 40, angle: 40, baseKb: 1500, growth: 10)),
          events: [MoveEvent(10, MoveEventKind.projectile)]),
      MoveSlot.sspecial: const MoveDef(slot: MoveSlot.sspecial,
          name: 'Patada ráfaga', total: 36, landingLag: 10, oncePerAir: true,
          gravityScale: 20, events: [
            MoveEvent(8, MoveEventKind.setVelocity, vx: 6400, vy: 600),
            MoveEvent(17, MoveEventKind.setVelocity, vx: 5000),
            MoveEvent(20, MoveEventKind.setVelocity, vx: 4000),
            MoveEvent(24, MoveEventKind.setVelocity, vx: 3300),
          ], hitboxes: [
            HitboxDef(start: 9, end: 16, x: 18, y: 20, r: 10, damage: 85,
                angle: 45, baseKb: 2400, growth: 32),
          ]),
      MoveSlot.uspecial: MoveDef(slot: MoveSlot.uspecial,
          name: 'Espiral (recuperación)', total: 40, landingLag: 12,
          helplessAfter: true, intangibleFrom: 1, intangibleTo: 4,
          events: const [
            MoveEvent(5, MoveEventKind.setVelocity, vx: 2000, vy: 9600),
          ],
          hitboxes: multiHit(firstFrame: 5, hits: 3, every: 3, x: 0, y: 36,
              r: 13, damageEach: 20,
              last: const HitboxDef(start: 15, end: 17, x: 0, y: 44, r: 14,
                  damage: 40, angle: 88, baseKb: 2500, growth: 36,
                  group: 3))),
      MoveSlot.dspecial: const MoveDef(slot: MoveSlot.dspecial,
          name: 'Picada', total: 34, landingLag: 14,
          hopFromGround: true, events: [
            MoveEvent(7, MoveEventKind.setVelocity, vx: 4500, vy: -6500),
          ], hitboxes: [
            HitboxDef(start: 7, end: 22, x: 10, y: 4, r: 9, damage: 80,
                angle: 50, baseKb: 2300, growth: 30),
          ]),
      MoveSlot.getupAttack: const MoveDef(slot: MoveSlot.getupAttack,
          name: 'Ataque al levantarse', total: 30, intangibleFrom: 1,
          intangibleTo: 10, hitboxes: [
            HitboxDef(start: 10, end: 12, x: 18, y: 8, r: 10, damage: 50,
                angle: 30, baseKb: 2100, growth: 18),
            HitboxDef(start: 10, end: 12, x: -18, y: 8, r: 10, damage: 50,
                angle: 150, baseKb: 2100, growth: 18),
          ]),
      ...grabSet(grabRange: 16, power: 95),
        ...strongAerials(reach: 20, power: 90),
        ...Remates.brisa(),
        MoveSlot.superArt: superArt,
    },
  );

  // ------------------------------------------------------------------
  // POMPA — globo: liviana, flota (2 saltos, como todos), aéreos que duran y el
  // Descanso: un golpe con el cuerpo que casi no se puede pegar (caja
  // chica en el centro, 2 cuadros) pero que si entra saca el 60 % de la
  // vida. Si falla, se queda dormida 3 segundos: hay que ganárselo
  // (combo, parry, Nana o buen posicionamiento).
  // ------------------------------------------------------------------
  static final CharacterDef pompa = CharacterDef(
    id: 'pompa',
    name: 'POMPA',
    title: 'La que canta y duerme',
    archetype: Archetype.specialist,
    look: const CharacterLook(accessory: Accessory.curl, headR: 11),
    stats: const FighterStats(walk: 1500, dash: 3900, run: 3400,
        dashFrames: 12, gravity: 240, fullJump: 6600, shortHop: 4200,
        doubleJump: 5600, airMax: 3000, airAccel: 380, airFriction: 100,
        weight: 65, maxFall: 3200, fastFall: 5200, airDash: 4600,
        height: 40, width: 18),
    moves: {
      MoveSlot.jab: const MoveDef(slot: MoveSlot.jab, name: 'Jab', total: 16,
          hitboxes: [
            HitboxDef(start: 3, end: 4, x: 16, y: 22, r: 8, damage: 30,
                angle: 0, baseKb: 1500, growth: 6, hitstunBonus: 5),
          ]),
      MoveSlot.ftilt: const MoveDef(slot: MoveSlot.ftilt, name: 'Patadita',
          total: 24, hitboxes: [
            HitboxDef(start: 5, end: 7, x: 22, y: 14, r: 9, damage: 80,
                angle: 25, baseKb: 2000, growth: 20),
          ]),
      MoveSlot.utilt: const MoveDef(slot: MoveSlot.utilt, name: 'Tilt arriba',
          total: 24, hitboxes: [
            HitboxDef(start: 5, end: 5, x: 16, y: 18, r: 10, damage: 70,
                angle: 88, baseKb: 3800, growth: 10),
            HitboxDef(start: 6, end: 9, x: 6, y: 36, r: 12, damage: 70,
                angle: 88, baseKb: 3800, growth: 10),
          ]),
      MoveSlot.dtilt: const MoveDef(slot: MoveSlot.dtilt, name: 'Barrida',
          total: 20, hitboxes: [
            HitboxDef(start: 5, end: 6, x: 20, y: 4, r: 8, damage: 70,
                angle: 20, baseKb: 1800, growth: 12),
          ]),
      MoveSlot.dashAttack: const MoveDef(slot: MoveSlot.dashAttack,
          name: 'Cabezazo en carrera', total: 34,
          events: [MoveEvent(1, MoveEventKind.setVelocity, vx: 3200)],
          hitboxes: [
            HitboxDef(start: 5, end: 14, x: 14, y: 14, r: 10, damage: 70,
                angle: 60, baseKb: 2600, growth: 20),
          ]),
      MoveSlot.fstrong: const MoveDef(slot: MoveSlot.fstrong,
          name: 'Fuerte lateral', total: 46, hitboxes: [
            HitboxDef(start: 14, end: 16, x: 24, y: 18, r: 11, damage: 150,
                angle: 38, baseKb: 3000, growth: 56),
          ]),
      MoveSlot.ustrong: const MoveDef(slot: MoveSlot.ustrong,
          name: 'Fuerte arriba', total: 46, hitboxes: [
            HitboxDef(start: 12, end: 15, x: 6, y: 40, r: 13, damage: 140,
                angle: 90, baseKb: 2800, growth: 44),
          ]),
      MoveSlot.dstrong: const MoveDef(slot: MoveSlot.dstrong,
          name: 'Fuerte abajo', total: 42, hitboxes: [
            HitboxDef(start: 11, end: 13, x: 20, y: 4, r: 10, damage: 120,
                angle: 25, baseKb: 2600, growth: 48),
            HitboxDef(start: 11, end: 13, x: -20, y: 4, r: 10, damage: 120,
                angle: 155, baseKb: 2600, growth: 48),
          ]),
      MoveSlot.nair: const MoveDef(slot: MoveSlot.nair,
          name: 'Patada en el aire (dura)', total: 34, landingLag: 6,
          autoCancelEarly: 3, autoCancelLate: 24, hitboxes: [
            HitboxDef(start: 5, end: 7, x: 8, y: 16, r: 12, damage: 90,
                angle: 45, baseKb: 2200, growth: 30),
            HitboxDef(start: 8, end: 22, x: 8, y: 16, r: 11, damage: 50,
                angle: 45, baseKb: 1800, growth: 20),
          ]),
      MoveSlot.fair: const MoveDef(slot: MoveSlot.fair,
          name: 'Doble patada', total: 32, landingLag: 8,
          autoCancelEarly: 2, autoCancelLate: 26, hitboxes: [
            HitboxDef(start: 6, end: 8, x: 16, y: 14, r: 10, damage: 60,
                angle: 60, baseKb: 1600, growth: 10, hitstunBonus: 6),
            HitboxDef(start: 11, end: 13, x: 18, y: 14, r: 10, damage: 70,
                angle: 45, baseKb: 2000, growth: 28, group: 1),
          ]),
      MoveSlot.uair: const MoveDef(slot: MoveSlot.uair, name: 'Aéreo arriba',
          total: 30, landingLag: 7, autoCancelLate: 24, hitboxes: [
            HitboxDef(start: 6, end: 9, x: 2, y: 42, r: 12, damage: 90,
                angle: 85, baseKb: 2200, growth: 30),
          ]),
      MoveSlot.dair: MoveDef(slot: MoveSlot.dair,
          name: 'Taladro (drag-down)', total: 40, landingLag: 10,
          autoCancelEarly: 3, autoCancelLate: 34,
          hitboxes: multiHit(firstFrame: 8, hits: 4, every: 3, x: 0, y: -4,
              r: 10, damageEach: 20, linkHitstun: 20,
              last: const HitboxDef(start: 22, end: 24, x: 0, y: -4, r: 11,
                  damage: 40, angle: 80, baseKb: 1600, growth: 20,
                  group: 4))),
      MoveSlot.nspecial: const MoveDef(slot: MoveSlot.nspecial,
          name: 'Rodada', total: 46, landingLag: 12, events: [
            MoveEvent(10, MoveEventKind.setVelocity, vx: 5000),
            MoveEvent(32, MoveEventKind.setVelocity, vx: 1200),
          ], hitboxes: [
            HitboxDef(start: 10, end: 32, x: 6, y: 16, r: 12, damage: 100,
                angle: 40, baseKb: 2800, growth: 34),
          ]),
      MoveSlot.sspecial: const MoveDef(slot: MoveSlot.sspecial,
          name: 'Palmazo', total: 34, landingLag: 10, oncePerAir: true,
          gravityScale: 30, events: [
            MoveEvent(6, MoveEventKind.setVelocity, vx: 1500, vy: 800),
          ], hitboxes: [
            HitboxDef(start: 8, end: 10, x: 20, y: 20, r: 12, damage: 100,
                angle: 40, baseKb: 2400, growth: 34),
          ]),
      // Nana: aro grande que aturde mucho y no empuja. Lenta: si el rival
      // está cerca, da tiempo justo para acercarse y hacer el Descanso.
      MoveSlot.uspecial: const MoveDef(slot: MoveSlot.uspecial,
          name: 'Nana (aturde)', total: 48, landingLag: 10,
          gravityScale: 30, allowDrift: false, hitboxes: [
            HitboxDef(start: 14, end: 30, x: 0, y: 20, r: 24, damage: 10,
                angle: 90, baseKb: 0, growth: 0, fixedKb: true,
                hitstunBonus: 45),
          ]),
      // Descanso: caja chica en el centro del cuerpo, 2 cuadros. 60 % de
      // la vida sin escalado. Falla = dormida 200 cuadros; conecta =
      // despierta a los 70.
      MoveSlot.dspecial: const MoveDef(slot: MoveSlot.dspecial,
          name: 'Descanso (60 %)', total: 200, landingLag: 4,
          keepOnLand: true, holdStrike: true, allowDrift: false,
          hitboxes: [
            HitboxDef(start: 2, end: 3, x: 0, y: 20, r: 7,
                damage: 960, fixedDamage: true, // 60 % de 1600
                rest: true, angle: 80, baseKb: 5200, growth: 0,
                fixedKb: true),
          ]),
      MoveSlot.getupAttack: const MoveDef(slot: MoveSlot.getupAttack,
          name: 'Ataque al levantarse', total: 30, intangibleFrom: 1,
          intangibleTo: 10, hitboxes: [
            HitboxDef(start: 10, end: 12, x: 16, y: 8, r: 10, damage: 50,
                angle: 30, baseKb: 2100, growth: 18),
            HitboxDef(start: 10, end: 12, x: -16, y: 8, r: 10, damage: 50,
                angle: 150, baseKb: 2100, growth: 18),
          ]),
      ...grabSet(grabRange: 14, power: 90),
        ...strongAerials(reach: 18, power: 85),
        ...Remates.pompa(),
        MoveSlot.superArt: superArt,
    },
  );
}
