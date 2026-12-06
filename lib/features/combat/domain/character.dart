import 'move.dart';

/// Números de movimiento de un luchador (milésimas de px por cuadro).
class FighterStats {
  const FighterStats({
    this.walk = 1600,
    this.dash = 3400,
    this.run = 3000,
    this.dashFrames = 12,
    this.jumpSquat = 4,
    this.fullJump = 7200,
    this.shortHop = 4600,
    this.doubleJump = 6600,
    this.gravity = 320,
    this.maxFall = 4200,
    this.fastFall = 6400,
    this.airAccel = 210,
    this.airMax = 2400,
    this.airFriction = 70,
    this.groundFriction = 220,
    this.weight = 100,
    this.airDash = 5000,
    this.airDashFrames = 10,
    this.height = 52,
    this.width = 18,
    this.airJumps = 1,
  });

  /// Saltos en el aire (Pompa: 5, como un globo).
  final int airJumps;

  final int walk, dash, run, dashFrames, jumpSquat;
  final int fullJump, shortHop, doubleJump;
  final int gravity, maxFall, fastFall;
  final int airAccel, airMax, airFriction, groundFriction;

  /// 100 = medio. Más peso, menos empuje.
  final int weight;
  final int airDash, airDashFrames;

  /// Caja de daño (px).
  final int height, width;
}

/// Un personaje jugable: números + set de ataques.
class CharacterDef {
  const CharacterDef({
    required this.id,
    required this.name,
    required this.title,
    required this.stats,
    required this.moves,
  });

  final String id;
  final String name;

  /// Subtítulo para la selección.
  final String title;
  final FighterStats stats;
  final Map<MoveSlot, MoveDef> moves;

  MoveDef move(MoveSlot s) => moves[s]!;
}
