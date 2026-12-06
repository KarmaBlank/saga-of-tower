/// El escenario (docs/specs/combate.md §4): una arena cerrada, como en los
/// juegos de pelea clásicos. Piso plano en y = 0, una pared a cada lado y
/// un techo. Sin plataformas ni orillas: nadie sale de la arena, se gana
/// bajando la barra de vida. Coordenadas en píxeles del mundo, y hacia
/// arriba.
class StageDef {
  const StageDef({
    required this.name,
    required this.wallLeft,
    required this.wallRight,
    required this.ceiling,
    required this.spawnX,
    this.maxSeparation = 270,
  });

  final String name;

  /// Paredes: x del borde interior de cada una.
  final int wallLeft, wallRight;

  /// Altura del techo (la cabeza no lo pasa).
  final int ceiling;

  /// x inicial de P1 (P2 en espejo).
  final int spawnX;

  /// Distancia máxima entre los luchadores: los bordes de la cámara
  /// frenan como paredes (como en un juego de pelea clásico).
  final int maxSeparation;

  /// El piso de la Torre: el único escenario por ahora.
  static const tower = StageDef(
    name: 'Piso 1 — La Torre',
    wallLeft: -300,
    wallRight: 300,
    ceiling: 240,
    spawnX: 80,
  );
}
