/// El escenario (docs/specs/combate.md §4): una plataforma principal sólida
/// con dos orillas, plataformas atravesables y zonas de KO. Coordenadas en
/// píxeles del mundo, y hacia arriba, 0 = suelo principal.
class Platform {
  const Platform(this.left, this.right, this.y);
  final int left, right, y;
}

class StageDef {
  const StageDef({
    required this.name,
    required this.mainLeft,
    required this.mainRight,
    required this.mainDepth,
    required this.platforms,
    required this.blastLeft,
    required this.blastRight,
    required this.blastBottom,
    required this.blastTop,
    required this.spawnX,
  });

  final String name;

  /// Plataforma principal sólida: de [mainLeft] a [mainRight], arriba en
  /// y = 0 y de [mainDepth] px de alto.
  final int mainLeft, mainRight, mainDepth;
  final List<Platform> platforms;
  final int blastLeft, blastRight, blastBottom, blastTop;

  /// x inicial de P1 (P2 en espejo).
  final int spawnX;

  /// El piso de la Torre: el único escenario por ahora.
  static const tower = StageDef(
    name: 'Piso 1 — La Torre',
    mainLeft: -230,
    mainRight: 230,
    mainDepth: 70,
    platforms: [
      Platform(-165, -70, 72),
      Platform(70, 165, 72),
      Platform(-50, 50, 136),
    ],
    blastLeft: -420,
    blastRight: 420,
    blastBottom: -190,
    blastTop: 330,
    spawnX: 90,
  );
}
