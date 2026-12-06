import '../../input/data/input_hub.dart';
import '../../training/domain/dummy.dart';
import '../../training/domain/frame_meter.dart';
import '../domain/fighter_state.dart';
import '../domain/match_state.dart';
import '../domain/simulation.dart';

/// Lo que la pantalla de partida necesita: un estado para dibujar y un
/// tick de 60 Hz. Cada modo (local, entrenamiento, simulador de red, en
/// línea) es un driver distinto; la pantalla no sabe de red.
abstract class MatchDriver {
  Simulation get sim;
  MatchState get state;
  String get modeName;

  /// Un cuadro de 60 Hz. [hub] ya fue consultado (`poll`) este cuadro.
  void tick(InputHub hub);

  /// ¿La pausa detiene la simulación? (En línea no: el otro sigue.)
  bool get canFreeze => true;

  /// Texto de estado (red, avisos). `null` = nada.
  String? get status => null;

  /// Personajes de la partida (para la revancha).
  int get char0 => state.characters[0];
  int get char1 => state.characters[1];

  void restart();
  void dispose() {}
}

/// Una fila del historial de entradas del entrenamiento.
class InputHistoryEntry {
  InputHistoryEntry(this.input);
  final int input;
  int frames = 1;
}

/// Partida local: versus en la misma PC o entrenamiento.
class LocalDriver extends MatchDriver {
  LocalDriver({required this.training, required int c0, required int c1})
      : sim = Simulation(
            rules: training ? MatchRules.practice : MatchRules.versus) {
    meter = FrameMeter(sim);
    sim.reset(state, c0, c1);
  }

  final bool training;
  @override
  final Simulation sim;
  @override
  final MatchState state = MatchState();
  late final FrameMeter meter;
  final DummyBrain dummy = DummyBrain();

  bool frozen = false;
  int _steps = 0;
  bool recording = false;
  final List<InputHistoryEntry> history = [];

  /// Vida a la que vuelve el muñeco tras cada combo (décimas).
  int dummyHp = FighterState.maxHp;

  @override
  String get modeName => training ? 'ENTRENAMIENTO' : 'VERSUS';

  void stepOnce() => _steps++;

  void toggleRecording() {
    if (recording) {
      recording = false;
      dummy.stance = DummyStance.playback;
      dummy.restartPlayback();
    } else {
      recording = true;
      dummy.recording.clear();
    }
  }

  @override
  void tick(InputHub hub) {
    if (frozen && _steps == 0) return;
    if (_steps > 0) _steps--;
    var p1 = hub.read(0);
    int p2;
    if (training) {
      if (recording) {
        // El control del P1 maneja al muñeco mientras se graba.
        dummy.recording.add(p1);
        p2 = p1;
        p1 = 0;
      } else {
        p2 = dummy.input(state);
      }
    } else {
      p2 = hub.read(1);
    }
    _history(p1);
    sim.step(state, p1, p2);
    if (training) {
      meter.record(state);
      // Al terminar un combo la vida se rellena: el muñeco a la elegida,
      // el jugador al máximo.
      for (var i = 0; i < 2; i++) {
        final f = state.fighters[i];
        final target = i == 1 ? dummyHp : FighterState.maxHp;
        if (f.hp != target && state.frame - f.lastHitFrame > 90 &&
            (f.act == Act.idle || f.act == Act.walk || f.act == Act.crouch)) {
          f.hp = target;
        }
      }
    }
  }

  void _history(int input) {
    if (history.isNotEmpty && history.last.input == input) {
      history.last.frames++;
    } else {
      history.add(InputHistoryEntry(input));
      if (history.length > 18) history.removeAt(0);
    }
  }

  @override
  void restart() {
    final c0 = state.characters[0], c1 = state.characters[1];
    sim.reset(state, c0, c1);
    state.fighters[1].hp = dummyHp;
    dummy.restartPlayback();
  }
}
