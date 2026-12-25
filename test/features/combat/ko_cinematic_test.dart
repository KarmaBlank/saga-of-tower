import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/features/audio/data/hit_sfx.dart';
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
  test('el golpe del K.O. suena en el tick en que se ve el impacto', () {
    final sim = Simulation();
    final s = MatchState();
    final ko = KoCinematic();
    sim.reset(s, 0, 0);
    final seen = [-1000, -1000], parry = [-1000, -1000];
    while (s.phase != MatchPhase.fight || s.phaseFrame < 40) {
      sim.step(s, 0, 0);
      ko.record(s);
      HitSfx.detect(ko.next(s, s.frame).state, seen, parry, (_) {});
    }
    // Golpe que mata (como lo deja _applyHit).
    s.fighters[1]
      ..hp = 0
      ..lastHitFrame = s.frame + 1
      ..lastHitDamage = 80;
    sim.step(s, 0, 0);
    ko.record(s);
    final k = KoCinematic.koFrame(s)!;
    int? soundAt, impactAt;
    for (var t = 0; t < 80; t++) {
      final shot = ko.next(s, s.frame);
      if (shot.flash == 2) impactAt = t;
      HitSfx.detect(shot.state, seen, parry, (key) {
        if (key.kind == SfxKind.ko) soundAt = t;
      });
      sim.step(s, 0, 0);
      ko.record(s);
    }
    expect(k, greaterThan(0));
    expect(impactAt, 0);
    expect(soundAt, impactAt, reason: 'sonido e impacto en el mismo tick');
  });

  test('local: arranca en el K.O., va en cámara lenta y vuelve al presente', () {
    final sim = Simulation();
    final s = MatchState();
    final ko = KoCinematic();
    final k = _playToKo(sim, s, ko, confirmedLag: 0);
    final shown = <int>[];
    var zoomed = false, negative = false, negatives = 0;
    for (var t = 0; t < 140; t++) {
      final shot = ko.next(s, s.frame);
      if (shot.replay) shown.add(shot.state.frame);
      zoomed |= shot.zoom;
      negative |= shot.flash == 2;
      if (shot.flash != 0) negatives++;
      sim.step(s, 0, 0);
      ko.record(s);
    }
    expect(shown.length, KoCinematic.length);
    expect(shown.first, k, reason: 'sin rebobinar: arranca en el golpe');
    expect(shown.where((f) => f == k + 3).length, 1, reason: 'el golpe a velocidad normal');
    expect(shown.where((f) => f == k + 12).length, 1, reason: 'la pausa entera, a velocidad normal');
    expect(shown.where((f) => f == k + 26).length, 3, reason: '×⅓ al salir volando');
    expect(shown.contains(k + 50) || shown.contains(k + 51), isTrue);
    expect(shown.last, greaterThanOrEqualTo(k + 61), reason: 'alcanza el presente');
    expect(zoomed && negative, isTrue);
    expect(negatives, 1, reason: 'el negativo dura un solo tick');
    // Termina en el presente: no hay otro salto al volver.
    expect(s.frame - shown.last, lessThanOrEqualTo(110));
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
