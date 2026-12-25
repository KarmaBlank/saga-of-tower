import 'combo_physics.dart';
import 'fighter_state.dart';

/// Fase de la partida.
enum MatchPhase { countdown, fight, roundEnd, gameOver }

/// Reglas con que se arma una partida (iguales en ambas PCs).
class MatchRules {
  const MatchRules({
    this.roundsToWin = 2,
    this.roundSeconds = 99,
    this.training = false,
    this.countdownFrames = 120,
    this.roundEndFrames = 150,
    this.physics = ComboPhysics.standard,
  });

  /// Física de combo (índice en `ComboPhysics.all`). Va en cada replay:
  /// los de antes se ven con la suya.
  final int physics;

  /// Rounds para ganar la partida (2 = al mejor de 3).
  final int roundsToWin;

  /// Tiempo por round; al acabarse gana quien tenga más vida.
  final int roundSeconds;

  /// Entrenamiento: vida que se rellena, sin tiempo ni cuenta regresiva.
  final bool training;
  final int countdownFrames;

  /// Pausa luego del KO o del tiempo, antes del siguiente round.
  final int roundEndFrames;

  int get roundFrames => roundSeconds * 60;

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

  /// Round actual (1, 2, 3...).
  int round = 1;

  /// Cuadros que le quedan al reloj del round.
  int clock = 0;

  /// Ganador del último round: -1 = nadie aún, 2 = empate.
  int roundWinner = -1;

  /// Ganador de la partida: -1 = sin ganador todavía; 2 = empate.
  int winner = -1;

  /// Nivel de física de combo (índice en `ComboPhysics.all`; 0 = hoy).
  /// Solo el entrenamiento lo cambia.
  int physics = 0;

  MatchState copy() => MatchState()..copyFrom(this);

  void copyFrom(MatchState o) {
    frame = o.frame;
    phase = o.phase;
    phaseFrame = o.phaseFrame;
    characters[0] = o.characters[0];
    characters[1] = o.characters[1];
    round = o.round;
    clock = o.clock;
    roundWinner = o.roundWinner;
    winner = o.winner;
    physics = o.physics;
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
    mix(round);
    mix(clock);
    mix(roundWinner);
    mix(winner);
    // Solo si no es la de hoy: los checksums de los replays no cambian.
    if (physics != 0) mix(physics);
    for (final f in fighters) {
      f.hashFields.forEach(mix);
    }
    for (final p in projectiles) {
      p.hashFields.forEach(mix);
    }
    return h;
  }
}
