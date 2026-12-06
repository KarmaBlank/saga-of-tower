import 'fighter_state.dart';

/// Fase de la partida.
enum MatchPhase { countdown, fight, gameOver }

/// Reglas con que se arma una partida (iguales en ambas PCs).
class MatchRules {
  const MatchRules({
    this.stocks = 3,
    this.training = false,
    this.countdownFrames = 150,
  });

  final int stocks;

  /// Entrenamiento: vidas infinitas, sin cuenta regresiva.
  final bool training;
  final int countdownFrames;

  static const versus = MatchRules();
  static const practice = MatchRules(training: true, countdownFrames: 0);
}

/// Estado completo de la partida en un cuadro. Lo que el rollback guarda
/// y restaura: con este objeto + las entradas, el siguiente cuadro es
/// siempre el mismo.
class MatchState {
  MatchState()
      : fighters = [FighterState(), FighterState()],
        projectiles = List.generate(maxProjectiles, (_) => ProjectileState());

  static const int maxProjectiles = 6;

  int frame = 0;
  MatchPhase phase = MatchPhase.countdown;
  int phaseFrame = 0;

  /// Índices en `Roster.all`.
  final List<int> characters = [0, 0];
  final List<FighterState> fighters;
  final List<ProjectileState> projectiles;

  /// -1 = sin ganador todavía; 2 = empate.
  int winner = -1;

  MatchState copy() => MatchState()..copyFrom(this);

  void copyFrom(MatchState o) {
    frame = o.frame;
    phase = o.phase;
    phaseFrame = o.phaseFrame;
    characters[0] = o.characters[0];
    characters[1] = o.characters[1];
    winner = o.winner;
    for (var i = 0; i < 2; i++) {
      fighters[i].copyFrom(o.fighters[i]);
    }
    for (var i = 0; i < maxProjectiles; i++) {
      projectiles[i].copyFrom(o.projectiles[i]);
    }
  }

  /// FNV-1a de 32 bits sobre todos los campos: si dos PCs dan distinto,
  /// se desincronizaron.
  int checksum() {
    var h = 0x811c9dc5;
    void mix(int v) {
      // 4 bytes por valor (los campos caben en 32 bits con signo).
      for (var s = 0; s < 32; s += 8) {
        h ^= (v >> s) & 0xff;
        h = (h * 0x01000193) & 0xffffffff;
      }
    }

    mix(frame);
    mix(phase.index);
    mix(phaseFrame);
    mix(characters[0]);
    mix(characters[1]);
    mix(winner);
    for (final f in fighters) {
      f.hashFields.forEach(mix);
    }
    for (final p in projectiles) {
      p.hashFields.forEach(mix);
    }
    return h;
  }
}
