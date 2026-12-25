import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/simulation.dart';
import 'package:saga_of_tower/features/combat/presentation/ko_cinematic.dart';

/// Lleva una partida hasta el K.O. del P2 guardando cada cuadro en [ko].
/// Devuelve el cuadro del K.O.
int _playToKo(Simulation sim, MatchState s, KoCinematic ko,
    {required int confirmedLag}) {
  sim.reset(s, 0, 0);
  while (s.phase != MatchPhase.fight) {
    sim.step(s, 0, 0);
    ko.record(s);
  }
  for (var t = 0; t < 40; t++) {
    sim.step(s, 0, 0);
    ko.record(s);
    expect(ko.next(s, s.frame - confirmedLag).replay, isFalse);
  }
  s.fighters[1].hp = 0;
  sim.step(s, 0, 0);
  ko.record(s);
  expect(s.phase, MatchPhase.roundEnd);
  return KoCinematic.koFrame(s)!;
}

void main() {
  test('local: arranca en el K.O., va en cámara lenta y vuelve al presente', () {
    final sim = Simulation();
    final s = MatchState();
    final ko = KoCinematic();
    final k = _playToKo(sim, s, ko, confirmedLag: 0);
    final shown = <int>[];
    var zoomed = false, negative = false;
    for (var t = 0; t < 140; t++) {
      final shot = ko.next(s, s.frame);
      if (shot.replay) shown.add(shot.state.frame);
      zoomed |= shot.zoom;
      negative |= shot.flash == 2;
      sim.step(s, 0, 0);
      ko.record(s);
    }
    expect(shown.length, KoCinematic.length);
    expect(shown.first, k - 12);
    expect(shown.last, k + 40);
    expect(shown.contains(k + 10), isFalse, reason: 'salta la pausa quieta');
    expect(shown.where((f) => f == k + 4).length, 4, reason: '×¼ en el golpe');
    expect(zoomed && negative, isTrue);
    expect(ko.active, isFalse);
    // No se repite el mismo K.O.
    expect(ko.next(s, s.frame).replay, isFalse);
  });

  test('en línea: no arranca hasta que el K.O. está confirmado', () {
    final sim = Simulation();
    final s = MatchState();
    final ko = KoCinematic();
    final k = _playToKo(sim, s, ko, confirmedLag: 6);
    // Confirmado hasta antes del K.O.: en vivo.
    expect(ko.next(s, k - 1).replay, isFalse);
    // Confirmado: arranca.
    expect(ko.next(s, k).replay, isTrue);
  });

  test('si el rollback deshace el K.O., vuelve al presente', () {
    final sim = Simulation();
    final s = MatchState();
    final ko = KoCinematic();
    _playToKo(sim, s, ko, confirmedLag: 0);
    final before = MatchState()..copyFrom(s);
    expect(ko.next(s, s.frame).replay, isTrue);
    // El rollback vuelve a un estado sin K.O.
    s.phase = MatchPhase.fight;
    s.fighters[1].hp = 500;
    expect(ko.next(s, s.frame).replay, isFalse);
    expect(before.phase, MatchPhase.roundEnd);
  });
}
