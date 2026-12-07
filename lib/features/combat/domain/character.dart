import 'move.dart';

/// Números de movimiento de un luchador (milésimas de px por cuadro).
class FighterStats {
  const FighterStats({
    this.walk = 1900,
    this.dash = 4700,
    this.run = 4200,
    this.dashFrames = 12,
    this.jumpSquat = 4,
    this.fullJump = 8200,
    this.shortHop = 5200,
    this.doubleJump = 7600,
    this.gravity = 420,
    this.maxFall = 6000,
    this.fastFall = 8400,
    this.airAccel = 320,
    this.airMax = 2400,
    this.airFriction = 120,
    this.groundFriction = 300,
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
