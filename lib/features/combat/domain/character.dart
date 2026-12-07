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

  /// Saltos en el aire: 1 para todos (2 contando el del suelo).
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

/// Arquetipo de juego (docs/specs/personajes.md §2). Cada uno gana y
/// pierde contra otros: el piedra, papel o tijera también va entre
/// personajes.
enum Archetype {
  allRounder('EQUILIBRADO', 'De todo un poco: buen punto de partida.'),
  aerial('AÉREO', 'Combos en el aire y acarreo a la pared volando.'),
  specialist('ESPECIALISTA', 'Un golpe que decide la partida si entra.'),
  grappler('AGARRADOR', 'Agarres de comando: rompe escudos y castiga.'),
  trapper('TRAMPERO', 'Granadas, misiles y cargas: controla la pantalla.'),
  pressure('PRESIÓN EN EL SUELO', 'Cadenas en el suelo, armadura y pared.');

  const Archetype(this.label, this.blurb);
  final String label;
  final String blurb;
}

/// Accesorio de la cabeza (lo único que distingue a los muñecos además
/// del tamaño y el color del jugador).
enum Accessory { bandana, ponytail, curl, mohawk, cap, cropped }

/// Aspecto de un personaje: lo lee la vista, nunca la simulación.
class CharacterLook {
  const CharacterLook({
    this.accessory = Accessory.bandana,
    this.headR = 7,
    this.torso = 8,
    this.limb = 5,
    this.fist = 3.2,
  });

  final Accessory accessory;

  /// Radio de la cabeza, grosor del torso y de brazos/piernas y tamaño
  /// del puño, en px a escala 1 (altura 52).
  final double headR, torso, limb, fist;
}

/// Un personaje jugable: números + set de ataques.
class CharacterDef {
  const CharacterDef({
    required this.id,
    required this.name,
    required this.title,
    required this.stats,
    required this.moves,
    this.archetype = Archetype.allRounder,
    this.look = const CharacterLook(),
  });

  final String id;
  final String name;
  final Archetype archetype;
  final CharacterLook look;

  /// Subtítulo para la selección.
  final String title;
  final FighterStats stats;
  final Map<MoveSlot, MoveDef> moves;

  MoveDef move(MoveSlot s) => moves[s]!;

  bool has(MoveSlot s) => moves.containsKey(s);
}
