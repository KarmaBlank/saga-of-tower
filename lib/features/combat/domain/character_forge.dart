import 'character.dart';
import 'move.dart';

/// Generador de personajes (docs/specs/personajes.md §3): arma un
/// [CharacterDef] completo a partir del arquetipo, tres perillas
/// ([power], [speed], [reach]) y solo los golpes que lo hacen distinto
/// (`signature`). Todo lo demás sale de un set base probado (el de Kael),
/// escalado. Dart puro y determinista: el resultado son los mismos datos
/// enteros de siempre.
///
/// - [power] 100 = normal: daño y empuje de los golpes base.
/// - [speed] 100 = normal; 120 = 20 % más lento (arranque, activos y
///   duración); 90 = más rápido.
/// - [reach] 100 = normal: distancia de las cajas de golpe.
abstract final class CharacterForge {
  static CharacterDef build({
    required String id,
    required String name,
    required String title,
    required Archetype archetype,
    FighterStats? stats,
    CharacterLook look = const CharacterLook(),
    int power = 100,
    int speed = 100,
    int reach = 100,
    int grabRange = 18,
    int throwPower = 100,
    Map<MoveSlot, MoveDef> signature = const {},
    Map<MoveSlot, String> names = const {},
  }) {
    final base = <MoveSlot, MoveDef>{
      for (final m in _baseMoves)
        m.slot: scale(m, power: power, speed: speed, reach: reach),
      ..._grabs(grabRange, throwPower),
      ..._strongAerials(reach: 22 * reach ~/ 100, power: power),
      MoveSlot.superArt: _superArt,
    };
    return CharacterDef(
      id: id,
      name: name,
      title: title,
      archetype: archetype,
      look: look,
      stats: stats ?? presetStats(archetype),
      moves: {
        for (final e in {...base, ...signature}.entries)
          e.key: names.containsKey(e.key) ? rename(e.value, names[e.key]!) : e.value,
      },
    );
  }

  /// Estadísticas de partida por arquetipo (se pueden pisar).
  static FighterStats presetStats(Archetype a) => switch (a) {
        Archetype.allRounder => const FighterStats(),
        Archetype.aerial => const FighterStats(walk: 2200, dash: 5200,
            run: 4700, gravity: 400, fullJump: 8000, doubleJump: 7800,
            airMax: 2700, airAccel: 360, weight: 88, height: 48, width: 16),
        Archetype.specialist => const FighterStats(weight: 90),
        Archetype.grappler => const FighterStats(walk: 1600, dash: 4300,
            run: 3800, dashFrames: 14, gravity: 460, fullJump: 7600,
            shortHop: 4800, doubleJump: 6800, airMax: 2100, weight: 109,
            height: 58, width: 22, airDash: 4400, maxFall: 6400,
            fastFall: 8800),
        Archetype.trapper => const FighterStats(walk: 1800, dash: 4500,
            run: 4000, gravity: 430, fullJump: 8000, weight: 98),
        Archetype.pressure => const FighterStats(walk: 2100, dash: 5000,
            run: 4500, dashFrames: 11, gravity: 470, fullJump: 7600,
            shortHop: 4800, doubleJump: 6900, airMax: 2200, weight: 106,
            height: 54),
      };

  /// Copia [m] escalada. Los cuadros se escalan desde el cuadro 1 (un
  /// golpe que sale en 4 sigue saliendo en 4 si [speed] es 100).
  static MoveDef scale(MoveDef m,
      {int power = 100, int speed = 100, int reach = 100}) {
    int t(int f) => f <= 0 ? f : 1 + (f - 1) * speed ~/ 100;
    HitboxDef hb(HitboxDef h) => HitboxDef(
          start: t(h.start),
          end: t(h.end) < t(h.start) ? t(h.start) : t(h.end),
          x: h.x * reach ~/ 100,
          y: h.y,
          r: h.r,
          damage: h.damage * power ~/ 100,
          angle: h.angle,
          baseKb: h.baseKb * (100 + (power - 100) ~/ 2) ~/ 100,
          growth: h.growth,
          fixedKb: h.fixedKb,
          group: h.group,
          hitstunBonus: h.hitstunBonus,
          meteorOnGroundBounces: h.meteorOnGroundBounces,
          grab: h.grab,
          grabAir: h.grabAir,
          throwInto: h.throwInto,
          fixedDamage: h.fixedDamage,
          rest: h.rest,
        );
    return MoveDef(
      slot: m.slot,
      name: m.name,
      total: t(m.total),
      hitboxes: [for (final h in m.hitboxes) hb(h)],
      events: [
        for (final e in m.events)
          MoveEvent(t(e.frame), e.kind, vx: e.vx, vy: e.vy),
      ],
      landingLag: m.landingLag,
      autoCancelEarly: m.autoCancelEarly,
      autoCancelLate: m.autoCancelLate == 0 ? 0 : t(m.autoCancelLate),
      helplessAfter: m.helplessAfter,
      intangibleFrom: m.intangibleFrom,
      intangibleTo: m.intangibleTo == 0 ? 0 : t(m.intangibleTo),
      projectile: m.projectile,
      allowDrift: m.allowDrift,
      gravityScale: m.gravityScale,
      oncePerAir: m.oncePerAir,
      keepOnLand: m.keepOnLand,
      hopFromGround: m.hopFromGround,
      holdStrike: m.holdStrike,
      armorFrom: m.armorFrom,
      armorTo: m.armorTo == 0 ? 0 : t(m.armorTo),
      carry: m.carry,
    );
  }

  /// El mismo golpe con otro nombre (el set base con la identidad del
  /// personaje: «Manotazo» en vez de «Jab»).
  static MoveDef rename(MoveDef m, String name) => MoveDef(
        slot: m.slot,
        name: name,
        total: m.total,
        hitboxes: m.hitboxes,
        events: m.events,
        landingLag: m.landingLag,
        autoCancelEarly: m.autoCancelEarly,
        autoCancelLate: m.autoCancelLate,
        helplessAfter: m.helplessAfter,
        intangibleFrom: m.intangibleFrom,
        intangibleTo: m.intangibleTo,
        projectile: m.projectile,
        allowDrift: m.allowDrift,
        gravityScale: m.gravityScale,
        oncePerAir: m.oncePerAir,
        keepOnLand: m.keepOnLand,
        hopFromGround: m.hopFromGround,
        holdStrike: m.holdStrike,
        armorFrom: m.armorFrom,
        armorTo: m.armorTo,
        carry: m.carry,
      );

  /// Golpes en varias pasadas que arrastran (autolink) + uno final.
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
            hitstunBonus: linkHitstun,
          ),
        last,
      ];

  // ---------------------------------------------------------------- base

  /// Set base (los números de Kael, el equilibrado).
  static final List<MoveDef> _baseMoves = [
    const MoveDef(slot: MoveSlot.jab, name: 'Jab', total: 18, hitboxes: [
      HitboxDef(start: 4, end: 6, x: 20, y: 30, r: 9, damage: 30,
          angle: 0, baseKb: 1600, growth: 8, hitstunBonus: 5),
    ]),
    const MoveDef(slot: MoveSlot.ftilt, name: 'Tilt lateral', total: 22,
        hitboxes: [
          HitboxDef(start: 7, end: 9, x: 26, y: 24, r: 9, damage: 70,
              angle: 0, baseKb: 1900, growth: 10, hitstunBonus: 7),
        ]),
    const MoveDef(slot: MoveSlot.utilt, name: 'Tilt arriba', total: 22,
        hitboxes: [
          HitboxDef(start: 5, end: 6, x: 20, y: 24, r: 11, damage: 60,
              angle: 90, baseKb: 4200, growth: 10),
          HitboxDef(start: 7, end: 10, x: 12, y: 44, r: 12, damage: 60,
              angle: 90, baseKb: 4200, growth: 10),
        ]),
    const MoveDef(slot: MoveSlot.dtilt, name: 'Tilt abajo', total: 20,
        hitboxes: [
          HitboxDef(start: 6, end: 8, x: 24, y: 6, r: 8, damage: 60,
              angle: 78, baseKb: 2100, growth: 20),
        ]),
    const MoveDef(slot: MoveSlot.dashAttack, name: 'Ataque en carrera',
        total: 34, events: [
          MoveEvent(1, MoveEventKind.setVelocity, vx: 3800),
        ], hitboxes: [
          HitboxDef(start: 7, end: 12, x: 18, y: 18, r: 10, damage: 90,
              angle: 60, baseKb: 2600, growth: 28),
        ]),
    const MoveDef(slot: MoveSlot.fstrong, name: 'Fuerte lateral', total: 44,
        hitboxes: [
          HitboxDef(start: 12, end: 14, x: 28, y: 30, r: 12, damage: 150,
              angle: 30, baseKb: 3000, growth: 50, hitstunBonus: 6),
        ]),
    const MoveDef(slot: MoveSlot.ustrong, name: 'Fuerte arriba', total: 48,
        hitboxes: [
          HitboxDef(start: 10, end: 14, x: 15, y: 44, r: 14, damage: 130,
              angle: 88, baseKb: 2800, growth: 40),
        ]),
    const MoveDef(slot: MoveSlot.dstrong, name: 'Fuerte abajo', total: 46,
        hitboxes: [
          HitboxDef(start: 12, end: 14, x: 24, y: 6, r: 10, damage: 140,
              angle: 30, baseKb: 3000, growth: 55),
          HitboxDef(start: 12, end: 14, x: -24, y: 6, r: 10, damage: 140,
              angle: 150, baseKb: 3000, growth: 55),
        ]),
    const MoveDef(slot: MoveSlot.nair, name: 'Aéreo neutral', total: 34,
        landingLag: 6, autoCancelEarly: 3, autoCancelLate: 18, hitboxes: [
          HitboxDef(start: 4, end: 7, x: 12, y: 26, r: 13, damage: 70,
              angle: 75, baseKb: 2000, growth: 14, hitstunBonus: 6),
          HitboxDef(start: 8, end: 20, x: 12, y: 26, r: 11, damage: 40,
              angle: 75, baseKb: 1600, growth: 10, hitstunBonus: 4),
        ]),
    const MoveDef(slot: MoveSlot.fair, name: 'Aéreo adelante', total: 36,
        landingLag: 14, autoCancelEarly: 2, autoCancelLate: 30, hitboxes: [
          HitboxDef(start: 9, end: 12, x: 22, y: 28, r: 10, damage: 120,
              angle: 40, baseKb: 2600, growth: 40),
        ]),
    const MoveDef(slot: MoveSlot.uair, name: 'Aéreo arriba', total: 30,
        landingLag: 8, autoCancelLate: 24, hitboxes: [
          HitboxDef(start: 6, end: 10, x: 4, y: 56, r: 12, damage: 90,
              angle: 85, baseKb: 2200, growth: 30),
        ]),
    MoveDef(slot: MoveSlot.dair, name: 'Aéreo abajo', total: 40,
        landingLag: 10, autoCancelEarly: 3, autoCancelLate: 34,
        hitboxes: multiHit(firstFrame: 8, hits: 4, every: 3, x: 2, y: -2,
            r: 11, damageEach: 20, linkHitstun: 20,
            last: const HitboxDef(start: 20, end: 22, x: 2, y: -2, r: 12,
                damage: 50, angle: 70, baseKb: 2400, growth: 24,
                group: 4))),
    const MoveDef(slot: MoveSlot.nspecial, name: 'Orbe', total: 40,
        landingLag: 10,
        projectile: ProjectileDef(vx: 3600, life: 70, spawnX: 22, spawnY: 32,
            hitbox: HitboxDef(start: 0, end: 0, x: 0, y: 0, r: 7,
                damage: 60, angle: 30, baseKb: 1800, growth: 14)),
        events: [MoveEvent(14, MoveEventKind.projectile)]),
    const MoveDef(slot: MoveSlot.sspecial, name: 'Embestida', total: 40,
        landingLag: 12, oncePerAir: true, gravityScale: 30, events: [
          MoveEvent(10, MoveEventKind.setVelocity, vx: 6000, vy: 800),
          MoveEvent(19, MoveEventKind.setVelocity, vx: 4800),
          MoveEvent(22, MoveEventKind.setVelocity, vx: 3900),
          MoveEvent(26, MoveEventKind.setVelocity, vx: 3200),
        ], hitboxes: [
          HitboxDef(start: 11, end: 18, x: 20, y: 30, r: 11, damage: 100,
              angle: 40, baseKb: 2600, growth: 35),
        ]),
    MoveDef(slot: MoveSlot.uspecial, name: 'Ascenso', total: 42,
        landingLag: 14, helplessAfter: true, intangibleFrom: 1,
        intangibleTo: 5, events: const [
          MoveEvent(6, MoveEventKind.setVelocity, vx: 1500, vy: 9000),
        ],
        hitboxes: multiHit(firstFrame: 6, hits: 2, every: 4, x: 8, y: 40,
            r: 12, damageEach: 35,
            last: const HitboxDef(start: 14, end: 17, x: 8, y: 48, r: 13,
                damage: 50, angle: 85, baseKb: 2600, growth: 40, group: 2))),
    const MoveDef(slot: MoveSlot.dspecial, name: 'Pisotón', total: 40,
        landingLag: 18, hopFromGround: true, events: [
          MoveEvent(8, MoveEventKind.setVelocity, vx: 0, vy: -9000),
        ], hitboxes: [
          HitboxDef(start: 8, end: 30, x: 0, y: 0, r: 12, damage: 90,
              angle: 280, baseKb: 2500, growth: 30,
              meteorOnGroundBounces: true),
        ]),
    const MoveDef(slot: MoveSlot.getupAttack, name: 'Ataque al levantarse',
        total: 34, intangibleFrom: 1, intangibleTo: 12, hitboxes: [
          HitboxDef(start: 12, end: 14, x: 20, y: 8, r: 10, damage: 60,
              angle: 30, baseKb: 2200, growth: 20),
          HitboxDef(start: 12, end: 14, x: -20, y: 8, r: 10, damage: 60,
              angle: 150, baseKb: 2200, growth: 20),
        ]),
  ];

  static Map<MoveSlot, MoveDef> _grabs(int range, int power) => {
        MoveSlot.grab: MoveDef(slot: MoveSlot.grab, name: 'Agarre', total: 30,
            hitboxes: [
              HitboxDef(start: 6, end: 8, x: range, y: 26, r: 10, damage: 0,
                  grab: true),
            ]),
        MoveSlot.fthrow: MoveDef(slot: MoveSlot.fthrow,
            name: 'Lanzamiento adelante', total: 26, hitboxes: [
              HitboxDef(start: 10, end: 10, x: 0, y: 0, r: 1,
                  damage: 80 * power ~/ 100, angle: 35,
                  baseKb: 3000 * power ~/ 100, growth: 30),
            ]),
        MoveSlot.bthrow: MoveDef(slot: MoveSlot.bthrow,
            name: 'Lanzamiento atrás', total: 28, hitboxes: [
              HitboxDef(start: 12, end: 12, x: 0, y: 0, r: 1,
                  damage: 100 * power ~/ 100, angle: 145,
                  baseKb: 3300 * power ~/ 100, growth: 32),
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
                  angle: 0, baseKb: 2200 * power ~/ 100, growth: 6,
                  hitstunBonus: 10),
            ]),
      };

  static Map<MoveSlot, MoveDef> _strongAerials(
          {required int reach, int power = 100}) =>
      {
        MoveSlot.nairStrong: MoveDef(slot: MoveSlot.nairStrong,
            name: 'Giro fuerte (remate)', total: 34, landingLag: 16,
            autoCancelLate: 28, hitboxes: [
              HitboxDef(start: 9, end: 12, x: 0, y: 26, r: 20,
                  damage: 120 * power ~/ 100, angle: 45,
                  baseKb: 4200 * power ~/ 100, growth: 40),
            ]),
        MoveSlot.fairStrong: MoveDef(slot: MoveSlot.fairStrong,
            name: 'Adelante fuerte (remate)', total: 38, landingLag: 18,
            autoCancelLate: 32, hitboxes: [
              HitboxDef(start: 11, end: 13, x: reach, y: 26, r: 12,
                  damage: 150 * power ~/ 100, angle: 35,
                  baseKb: 4600 * power ~/ 100, growth: 45),
            ]),
        MoveSlot.uairStrong: MoveDef(slot: MoveSlot.uairStrong,
            name: 'Arriba fuerte (remate)', total: 34, landingLag: 14,
            autoCancelLate: 28, hitboxes: [
              HitboxDef(start: 9, end: 11, x: 4, y: 48, r: 14,
                  damage: 140 * power ~/ 100, angle: 88,
                  baseKb: 5000 * power ~/ 100, growth: 45),
            ]),
        MoveSlot.dairStrong: MoveDef(slot: MoveSlot.dairStrong,
            name: 'Meteoro fuerte (remate)', total: 40, landingLag: 20,
            autoCancelLate: 34, hitboxes: [
              HitboxDef(start: 13, end: 15, x: 2, y: 0, r: 13,
                  damage: 150 * power ~/ 100, angle: 270,
                  baseKb: 4000 * power ~/ 100, growth: 40),
            ]),
      };

  static const MoveDef _superArt = MoveDef(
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
}
