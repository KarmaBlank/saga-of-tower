import '../../combat/domain/match_state.dart';
import '../../combat/domain/roster.dart';
import '../../combat/domain/simulation.dart';
import '../../combat/domain/stage.dart';

/// De qué modo salió la partida grabada (docs/specs/replays.md §2).
enum ReplayMode {
  versus('VERSUS'),
  versusCpu('VS CPU'),
  online('EN LÍNEA'),
  netSim('SIM. RED');

  const ReplayMode(this.label);
  final String label;
}

/// Escenarios que un replay puede nombrar (por índice: el orden no se
/// cambia, solo se agrega al final).
const List<StageDef> replayStages = [StageDef.tower];

/// Una partida grabada: el estado inicial (personajes, escenario, reglas,
/// versión) y la entrada de cada jugador en cada cuadro. No es un video:
/// la simulación determinista la vuelve a jugar (docs/specs/replays.md).
class Replay {
  Replay({
    required this.gameVersion,
    required this.recordedAt,
    required this.mode,
    required this.characterIds,
    required this.stageIndex,
    required this.rules,
    required this.inputs0,
    required this.inputs1,
    this.finalChecksum = 0,
  }) : assert(inputs0.length == inputs1.length);

  /// Versión del juego que la grabó (`X.Y.Z`).
  final String gameVersion;

  /// Segundos desde 1970 (UTC). Solo para el nombre y la lista.
  final int recordedAt;
  final ReplayMode mode;

  /// `CharacterDef.id` de P1 y P2 (por id, no por índice: sobrevive a
  /// cambios de orden del roster).
  final List<String> characterIds;
  final int stageIndex;
  final MatchRules rules;
  final List<int> inputs0;
  final List<int> inputs1;

  /// `MatchState.checksum()` después del último cuadro. Al reproducir se
  /// compara: si no da igual, la simulación cambió desde que se grabó.
  final int finalChecksum;

  int get frames => inputs0.length;

  /// Índice en `Roster.all` del personaje de [player], o -1 si ya no está.
  int characterIndex(int player) =>
      Roster.all.indexWhere((c) => c.id == characterIds[player]);

  /// ¿Esta versión del juego tiene todo lo que el replay nombra?
  bool get playable =>
      characterIndex(0) >= 0 &&
      characterIndex(1) >= 0 &&
      stageIndex >= 0 &&
      stageIndex < replayStages.length;

  String characterName(int player) {
    final i = characterIndex(player);
    return i < 0 ? characterIds[player] : Roster.all[i].name;
  }

  Simulation newSimulation() =>
      Simulation(rules: rules, stage: replayStages[stageIndex]);

  /// Deja [state] en el cuadro 0 de la partida.
  void resetState(Simulation sim, MatchState state) =>
      sim.reset(state, characterIndex(0), characterIndex(1));

  Replay copyWith({List<int>? inputs0, List<int>? inputs1, int? finalChecksum}) =>
      Replay(
        gameVersion: gameVersion,
        recordedAt: recordedAt,
        mode: mode,
        characterIds: characterIds,
        stageIndex: stageIndex,
        rules: rules,
        inputs0: inputs0 ?? this.inputs0,
        inputs1: inputs1 ?? this.inputs1,
        finalChecksum: finalChecksum ?? this.finalChecksum,
      );

  /// Cuadros de `gameOver` que se graban antes de cortar: el cartel de
  /// resultados de la partida sale con `phaseFrame > 80`.
  static const int resultsFrame = 80;

  /// Vuelve a jugar la grabación entera, la corta donde aparece el cartel
  /// de resultados (lo que sigue es el menú, sin interés) y anota el
  /// checksum del estado final. Se corre al guardar.
  Replay finalized() {
    final sim = newSimulation();
    final s = MatchState();
    resetState(sim, s);
    var n = 0;
    while (n < frames) {
      sim.step(s, inputs0[n], inputs1[n]);
      n++;
      if (s.phase == MatchPhase.gameOver && s.phaseFrame > resultsFrame) break;
    }
    return copyWith(
      inputs0: n == frames ? inputs0 : inputs0.sublist(0, n),
      inputs1: n == frames ? inputs1 : inputs1.sublist(0, n),
      finalChecksum: s.checksum(),
    );
  }
}

/// Junta las entradas de una partida mientras se juega. Las entradas
/// llegan cuadro por cuadro y en orden (en línea, solo las confirmadas).
class ReplayRecorder {
  ReplayRecorder({
    required this.gameVersion,
    required this.recordedAt,
    required this.mode,
    required int char0,
    required int char1,
    required this.rules,
    this.stageIndex = 0,
  }) : characterIds = [Roster.all[char0].id, Roster.all[char1].id];

  final String gameVersion;
  final int recordedAt;
  final ReplayMode mode;
  final List<String> characterIds;
  final MatchRules rules;
  final int stageIndex;
  final List<int> _in0 = [];
  final List<int> _in1 = [];

  int get frames => _in0.length;

  void add(int input0, int input1) {
    _in0.add(input0);
    _in1.add(input1);
  }

  /// Como [add], para fuentes que numeran los cuadros (el rollback):
  /// un cuadro fuera de orden indica un error y se ignora.
  void addAt(int frame, int input0, int input1) {
    if (frame != _in0.length) return;
    add(input0, input1);
  }

  /// La grabación tal cual (sin recortar ni checksum: ver
  /// [Replay.finalized]).
  Replay build() => Replay(
        gameVersion: gameVersion,
        recordedAt: recordedAt,
        mode: mode,
        characterIds: List.of(characterIds),
        stageIndex: stageIndex,
        rules: rules,
        inputs0: List.of(_in0),
        inputs1: List.of(_in1),
      );
}
