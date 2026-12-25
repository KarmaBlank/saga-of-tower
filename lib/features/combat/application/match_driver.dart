import '../../../core/fixed/fx.dart';
import '../../cpu/domain/cpu_player.dart';
import '../../input/data/input_hub.dart';
import '../../replay/application/replay_sink.dart';
import '../../replay/domain/replay.dart';
import '../../training/domain/combo_trial.dart';
import '../../training/domain/dummy.dart';
import '../../training/domain/frame_meter.dart';
import '../domain/fighter_state.dart';
import '../domain/input.dart';
import '../domain/match_state.dart';
import '../domain/roster.dart';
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

  /// Los estados hasta este cuadro ya no cambian (en línea, el rollback
  /// puede rehacer los más nuevos). Local: todos.
  int get confirmedFrame => state.frame;

  /// Solo vista: avisar de cada cuadro simulado, incluidos los que rehace
  /// un rollback. Local no hace falta (la pantalla mira tras cada tick).
  void watchFrames(void Function(MatchState s) f) {}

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
  LocalDriver({
    required this.training,
    required int c0,
    required int c1,
    this.cpu = false,
    this.replays,
  }) : sim = Simulation(
            rules: training ? MatchRules.practice : MatchRules.versus) {
    meter = FrameMeter(sim);
    sim.reset(state, c0, c1);
    // El entrenamiento arranca con el primer reto de combo a la vista.
    if (training) cycleTrial(1);
    _startRecording();
  }

  final bool training;

  /// A dónde se guardan las partidas (el entrenamiento no se graba).
  final ReplaySink? replays;
  ReplayRecorder? _recorder;

  void _startRecording() {
    if (training || replays == null) return;
    _recorder = startRecording(
        mode: cpu ? ReplayMode.versusCpu : ReplayMode.versus,
        rules: sim.rules,
        char0: state.characters[0],
        char1: state.characters[1]);
  }

  /// Entrega lo grabado (si hay) y deja de grabar.
  void _flushRecording() {
    final r = _recorder;
    _recorder = null;
    if (r != null) replays?.save(r.build());
  }

  /// Versus contra la PC: el P2 lo maneja [cpuPlayer].
  final bool cpu;
  final CpuPlayer cpuPlayer = CpuPlayer(1);

  // --- Retos de combo (entrenamiento) -------------------------------

  /// Reto elegido (índice en [trials]) o -1 = ninguno.
  int trialIndex = -1;
  TrialTracker? tracker;

  /// Demostración en curso: el bot maneja al P1.
  TrialBot? demo;
  int _trialIdle = 0;

  List<ComboTrial> get trials =>
      ComboTrials.of(Roster.all[state.characters[0]].id);
  ComboTrial? get trial =>
      trialIndex < 0 || trialIndex >= trials.length ? null : trials[trialIndex];

  /// -1 / +1 entre «ninguno» y los retos del personaje.
  void cycleTrial(int delta) {
    final n = trials.length + 1;
    trialIndex = (trialIndex + 1 + delta) % n;
    if (trialIndex < 0) trialIndex += n;
    trialIndex -= 1;
    demo = null;
    final t = trial;
    tracker = t == null ? null : TrialTracker(t);
    if (t != null) _placeForTrial();
  }

  /// La PC hace el reto para mostrar cómo sale.
  void playDemo() {
    if (trial == null) cycleTrial(1);
    final t = trial;
    if (t == null) return;
    tracker?.reset();
    _placeForTrial();
    demo = TrialBot(t);
    _demoAge = 0;
  }

  int _prevP1 = 0;
  int _demoAge = 0;

  void _placeForTrial() {
    restart();
    final x = trial?.startX ?? -13;
    state.fighters[0].x = x * fx;
    state.fighters[1].x = (x + 26) * fx;
  }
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
  String get modeName =>
      training ? 'ENTRENAMIENTO' : (cpu ? 'VERSUS CPU' : 'VERSUS');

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
    final pressed = p1 & ~_prevP1 & Btn.buttons;
    _prevP1 = p1;
    final bot = demo;
    if (bot != null) {
      // Un botón NUEVO del jugador corta la demostración (el que se usó
      // para elegirla en la pausa sigue apretado al empezar: no cuenta).
      if (pressed != 0 && _demoAge > 10 && !bot.finished) {
        demo = null;
      } else {
        _demoAge++;
        p1 = bot.input(state, 0);
      }
    }
    int p2;
    if (cpu) {
      p2 = cpuPlayer.input(state);
    } else if (training && trial != null && !recording) {
      p2 = 0; // en los retos el muñeco se queda quieto
    } else if (training) {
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
    final rec = _recorder;
    rec?.add(p1, p2);
    sim.step(state, p1, p2);
    if (rec != null &&
        state.phase == MatchPhase.gameOver &&
        state.phaseFrame > Replay.resultsFrame) {
      _flushRecording(); // sale el cartel de resultados: fin de la grabación
    }
    if (training) {
      meter.record(state);
      _trialTick();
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

  void _trialTick() {
    final t = tracker;
    if (t == null) return;
    t.record(state);
    final a = state.fighters[0], d = state.fighters[1];
    if (t.complete) {
      // Cartel de «¡LOGRADO!» y vuelta a empezar.
      if (state.frame - t.completedFrame > 120) {
        demo = null;
        t.reset();
        _placeForTrial();
      }
      return;
    }
    final settled = a.act == Act.idle && d.act == Act.idle;
    if (demo != null && demo!.finished && settled) {
      demo = null;
      _placeForTrial();
      return;
    }
    // Tras un intento fallido, vuelve a ponerlos cerca.
    if (t.done == 0 && settled && (a.x - d.x).abs() > 60 * fx) {
      if (++_trialIdle > 45) {
        _trialIdle = 0;
        _placeForTrial();
      }
    } else {
      _trialIdle = 0;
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
    _flushRecording();
    final c0 = state.characters[0], c1 = state.characters[1];
    final physics = state.physics;
    sim.reset(state, c0, c1);
    // En entrenamiento la física elegida sigue al reiniciar.
    if (training) state.physics = physics;
    state.fighters[1].hp = dummyHp;
    dummy.restartPlayback();
    _startRecording();
  }

  @override
  void dispose() => _flushRecording();
}
