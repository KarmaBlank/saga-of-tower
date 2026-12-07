import '../../../core/fixed/fx.dart';
import '../../combat/application/match_driver.dart';
import '../../combat/domain/fighter_state.dart';
import '../../combat/domain/input.dart';
import '../../combat/domain/match_state.dart';
import '../../combat/domain/simulation.dart';
import '../../input/data/input_hub.dart';
import '../domain/tutorial.dart';

/// Tutorial guiado (docs/specs/tutorial.md): lecciones una tras otra
/// contra un muñeco con guion. Local, sin grabar replays.
class TutorialDriver extends MatchDriver {
  TutorialDriver({required int c0, required int c1})
      : sim = Simulation(rules: MatchRules.practice) {
    sim.reset(state, c0, c1);
    startLesson(0);
  }

  @override
  final Simulation sim;
  @override
  final MatchState state = MatchState();
  final MatchState _prev = MatchState();
  final TutorialProgress progress = TutorialProgress();
  int _dummyLast = 0;

  /// Cuadros que se queda el cartel de «¡BIEN!» antes de pasar.
  static const int doneHold = 90;

  @override
  String get modeName => 'TUTORIAL';

  bool get finished => progress.finished;

  void startLesson(int index) {
    final c0 = state.characters[0], c1 = state.characters[1];
    sim.reset(state, c0, c1);
    progress.start(index, state.frame);
    if (finished) return;
    final l = progress.current;
    // Caminar empieza al centro; el resto, cerca del muñeco.
    state.fighters[0].x = (index == 0 ? -10 : -40) * fx;
    state.fighters[1].x = (index == 0 ? 60 : 40) * fx;
    if (l.dummy == TutorDummy.attacker || l.dummy == TutorDummy.launcher) {
      state.fighters[1].x = 70 * fx;
    }
    _dummyLast = 0;
  }

  void nextLesson() => startLesson(progress.lesson + 1);
  void prevLesson() => startLesson((progress.lesson - 1).clamp(0, 999));

  @override
  void restart() => startLesson(progress.lesson.clamp(0, progress.total - 1));

  @override
  void tick(InputHub hub) => step(hub.read(0));

  /// Un cuadro con la entrada [p1] del jugador (las pruebas lo llaman
  /// directo).
  void step(int p1) {
    if (finished) {
      sim.step(state, p1, 0);
      return;
    }
    final l = progress.current;
    final me = state.fighters[0], foe = state.fighters[1];
    if (l.fullMeter) me.meter = FighterState.meterMax;
    if (l.dummy == TutorDummy.shield) foe.shieldHp = FighterState.shieldMax;
    final p2 = _dummyLast = tutorDummyInput(l.dummy, state, _dummyLast);
    _prev.copyFrom(state);
    sim.step(state, p1, p2);
    // Vida siempre llena: en el tutorial nadie pierde.
    for (final f in state.fighters) {
      if (state.frame - f.lastHitFrame > 60 && f.hp < FighterState.maxHp &&
          (f.act == Act.idle || f.act == Act.walk)) {
        f.hp = FighterState.maxHp;
      }
    }
    progress.record(_prev, state, p1);
    if (progress.doneFrame >= 0 &&
        state.frame - progress.doneFrame > doneHold) {
      nextLesson();
    }
  }
}

/// Entrada del muñeco del tutorial según [kind]. Determinista (solo mira
/// el estado); [last] es su entrada del cuadro anterior.
int tutorDummyInput(TutorDummy kind, MatchState s, int last) {
  final f = s.fighters[1], foe = s.fighters[0];
  if (f.act == Act.hitstun || f.act == Act.tumble || f.hitlag > 0 ||
      f.act == Act.grabbed) {
    return 0;
  }
  if (f.act == Act.knockdown) return f.actFrame > 30 ? Btn.up : 0;
  final dist = (foe.x - f.x) ~/ fx;
  final toward = dist >= 0 ? Btn.right : Btn.left;
  final free = f.act == Act.idle || f.act == Act.walk;
  switch (kind) {
    case TutorDummy.idle:
      return 0;
    case TutorDummy.shield:
      return f.grounded ? Btn.shield : 0;
    case TutorDummy.attacker:
      if (dist.abs() > 30) return free ? toward : 0;
      // Un débil cada ~2/3 de segundo (un solo cuadro: es una pulsación).
      return free && s.frame % 40 == 0 ? Btn.weak : 0;
    case TutorDummy.launcher:
      if (dist.abs() > 34) return free ? toward : 0;
      final foeReady = foe.grounded &&
          (foe.act == Act.idle || foe.act == Act.walk || foe.act == Act.crouch);
      return free && foeReady && s.frame % 50 == 0 ? Btn.up | Btn.strong : 0;
  }
}
