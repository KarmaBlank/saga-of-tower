import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/features/audio/data/floor_sfx.dart';
import 'package:saga_of_tower/features/combat/domain/fighter_state.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/simulation.dart';
import 'package:saga_of_tower/features/combat/presentation/floor_break.dart';
import 'package:saga_of_tower/features/combat/presentation/ko_cinematic.dart';
import 'package:saga_of_tower/features/combat/presentation/match_renderer.dart';


/// Una partida simulada con la vista de la torre mirando cada cuadro,
/// como la pantalla (cámara del K.O. primero, la torre después).
class _Rig {
  _Rig({this.lag = 0}) {
    sim.reset(s, 0, 1);
  }
  final int lag;
  final sim = Simulation();
  final s = MatchState();
  final ko = KoCinematic();
  final tower = FloorBreak();
  final shots = <FloorShot>[];
  final events = <(int, FloorSfx)>[];

  void step({int n = 1}) {
    for (var t = 0; t < n; t++) {
      sim.step(s, 0, 0);
      ko.record(s);
      final confirmed = s.frame - lag;
      final shot = ko.next(s, confirmed);
      final f = tower.next(s, confirmed, sim.rules, waiting: shot.replay);
      shots.add(f);
      for (final e in f.events) {
        events.add((s.frame, e));
      }
    }
  }

  void toFight() {
    while (s.phase != MatchPhase.fight) {
      step();
    }
    step(n: 30);
  }

  /// K.O. de [loser] (o de los dos).
  void knockOut(List<int> losers) {
    for (final i in losers) {
      s.fighters[i].hp = 0;
    }
    step();
    expect(s.phase, MatchPhase.roundEnd);
  }
}

void main() {
  test('K.O.: grieta, rotura, caída y aterrizaje en el piso de abajo antes del ¡PELEA!', () {
    final r = _Rig()..toFight();
    expect(r.shots.last.skin, 0, reason: 'empieza en la azotea');
    r.knockOut([1]);
    r.shots.clear();
    r.step(n: r.sim.rules.roundEndFrames + r.sim.rules.countdownFrames);
    final modes = r.shots.map((f) => f.mode).toList();
    final crack = modes.indexOf(FloorMode.crack);
    final fall = modes.indexOf(FloorMode.fall);
    final land = modes.indexOf(FloorMode.land);
    final done = modes.lastIndexOf(FloorMode.land);
    // Se rompe cuando el que pierde está en el piso y terminó la cámara
    // del K.O. (aquí no sale volando: el K.O. es forzado y ya está en el
    // piso).
    expect(crack, inInclusiveRange(KoCinematic.length - 2, KoCinematic.length + 1));
    expect(fall, greaterThan(crack));
    expect(land, greaterThan(fall));
    // 2 s como máximo desde la grieta hasta el aterrizaje.
    expect(done - crack, lessThanOrEqualTo(120));
    // Aterriza antes del ¡PELEA! (la partida no se alarga).
    final fightAt = r.sim.rules.roundEndFrames + r.sim.rules.countdownFrames - 1;
    expect(done, lessThan(fightAt));
    expect(r.s.phase, MatchPhase.fight);
    expect(r.shots.last.mode, FloorMode.none);
    expect(r.shots.last.skin, 1, reason: 'el round 2 es en la biblioteca');
    expect(r.events.map((e) => e.$2),
        [FloorSfx.crash, FloorSfx.fall, FloorSfx.land],
        reason: 'un solo impacto: sin grieta aparte');
    // En la caída, el que pierde cae tirado girando y el ganador parado.
    final mid = r.shots[fall + 30];
    expect(mid.spinners, [1]);
    expect(mid.state!.fighters[1].act, Act.ko);
    expect(mid.state!.fighters[0].act, Act.air);
    expect(mid.state!.fighters[1].y, lessThan(mid.state!.fighters[0].y),
        reason: 'el que pierde cae primero');
    // Si aterrizan antes de la cuenta, esperan en los lugares de salida.
    final waiting = r.shots[land + 5];
    expect(waiting.mode, FloorMode.land);
    expect(waiting.state!.fighters[0].x, -80 * 1000);
    expect(waiting.state!.fighters[1].x, 80 * 1000);
    expect(waiting.state!.fighters[1].act, Act.ko);
  });

  test('pisos alternados: azotea, biblioteca, azotea', () {
    final r = _Rig()..toFight();
    r.sim.rules; // mejor de 3 por defecto
    r.knockOut([1]);
    r.step(n: r.sim.rules.roundEndFrames + r.sim.rules.countdownFrames + 30);
    expect(r.shots.last.skin, 1);
    r.knockOut([0]);
    r.step(n: r.sim.rules.roundEndFrames + r.sim.rules.countdownFrames + 30);
    expect(r.shots.last.skin, 0);
  });

  test('por tiempo: el piso se agrieta y no se rompe', () {
    final r = _Rig()..toFight();
    r.s.clock = 1;
    r.step();
    expect(r.s.phase, MatchPhase.roundEnd);
    r.step(n: r.sim.rules.roundEndFrames + 30);
    expect(r.shots.any((f) => f.crack > 0), isTrue);
    expect(r.shots.any((f) => f.mode == FloorMode.fall), isFalse);
    expect(r.shots.last.skin, 0, reason: 'sigue en la azotea');
    expect(r.events.map((e) => e.$2), [FloorSfx.crack]);
  });

  test('último round: solo cae el que pierde y no hay aterrizaje', () {
    final r = _Rig()..toFight();
    r.s.fighters[0].rounds = r.sim.rules.roundsToWin - 1;
    r.knockOut([1]);
    r.step(n: r.sim.rules.roundEndFrames + 20);
    expect(r.s.phase, MatchPhase.gameOver);
    final falls = r.shots.where((f) => f.mode == FloorMode.fall).toList();
    expect(falls, isNotEmpty);
    expect(falls.every((f) => !f.follow), isTrue, reason: 'la cámara se queda arriba');
    final last = falls.last.state!;
    expect(last.fighters[0].y, 0, reason: 'el ganador queda en el piso');
    expect(last.fighters[1].y, lessThan(-200 * 1000));
    expect(r.shots.any((f) => f.mode == FloorMode.land), isFalse);
  });

  test('doble K.O.: caen los dos dando vueltas', () {
    final r = _Rig()..toFight();
    r.knockOut([0, 1]);
    r.step(n: 200);
    final fall = r.shots.firstWhere((f) => f.mode == FloorMode.fall && f.fallP > 0.3);
    expect(fall.spinners, [0, 1]);
  });

  test('en línea: no rompe el piso con un K.O. sin confirmar', () {
    final r = _Rig(lag: 10_000)..toFight();
    r.knockOut([1]);
    r.step(n: 140);
    expect(r.shots.every((f) => f.mode == FloorMode.none), isTrue);
  });

  test('en línea con atraso normal: igual aterriza antes del ¡PELEA!', () {
    final r = _Rig(lag: 8)..toFight();
    r.knockOut([1]);
    r.shots.clear();
    r.step(n: r.sim.rules.roundEndFrames + r.sim.rules.countdownFrames);
    final done = r.shots.map((f) => f.mode).toList().lastIndexOf(FloorMode.land);
    expect(done, greaterThan(0));
    expect(done, lessThan(r.sim.rules.roundEndFrames + r.sim.rules.countdownFrames - 1));
  });

  test('rebobinar antes del K.O. deshace la rotura', () {
    final r = _Rig()..toFight();
    final before = r.s.copy();
    r.knockOut([1]);
    r.step(n: KoCinematic.length + 20);
    expect(r.shots.last.mode, isNot(FloorMode.none));
    // El replay vuelve atrás.
    r.s.copyFrom(before);
    final f = r.tower.next(r.s, r.s.frame, r.sim.rules);
    expect(f.mode, FloorMode.none);
    expect(f.skin, 0);
    expect(r.tower.active, isFalse);
  });

  test('la caída se dibuja (y no deja estela de humo)', () {
    final r = _Rig()..toFight();
    r.knockOut([1]);
    final renderer = MatchRenderer();
    var drawn = 0;
    for (var t = 0; t < 260; t++) {
      r.step();
      final f = r.shots.last;
      renderer.render(f.state ?? r.s, r.sim, floor: f).dispose();
      if (f.mode == FloorMode.fall) drawn++;
    }
    expect(drawn, FloorBreak.fallTicks);
  });
}
