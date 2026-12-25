import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/core/fixed/fx.dart';
import 'package:saga_of_tower/features/combat/domain/combo_physics.dart';
import 'package:saga_of_tower/features/combat/domain/fighter_state.dart';
import 'package:saga_of_tower/features/combat/domain/input.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/roster.dart';
import 'package:saga_of_tower/features/combat/domain/simulation.dart';

int idOf(String id) => Roster.all.indexWhere((c) => c.id == id);

/// Arriba fuerte de Kael contra [dummy] quieto; devuelve el hitstun y el
/// empuje que recibe.
(int, int) launch(String dummy, int level) {
  final sim = Simulation(rules: MatchRules.practice);
  final s = MatchState();
  sim.reset(s, idOf('kael'), idOf(dummy));
  s.physics = level;
  s.fighters[0].x = 0;
  s.fighters[1].x = 20 * fx;
  for (var i = 0; i < 40; i++) {
    sim.step(s, i < 2 ? Btn.up | Btn.strong : 0, 0);
    final d = s.fighters[1];
    if (d.hitlag > 0 && d.act == Act.hitstun) return (d.hitstunLeft, d.pendingKb);
  }
  fail('no pegó');
}

void main() {
  test('la de hoy no cambia: pausa del impacto 3 + daño/3', () {
    for (var d = 0; d <= 400; d += 10) {
      expect(ComboPhysics.hoy.hitlag(d), (3 + d ~/ 30).clamp(3, 20));
    }
    expect(MatchRules.versus.physics, ComboPhysics.standard);
    expect(ComboPhysics.all[ComboPhysics.standard], ComboPhysics.nivel2,
        reason: 'el juego usa el NIVEL 2');
  });

  test('pausa nueva: el flojo igual, el fuerte más larga', () {
    final p = ComboPhysics.nivel2;
    expect(p.hitlag(30), ComboPhysics.hoy.hitlag(30));
    expect(p.hitlag(60), ComboPhysics.hoy.hitlag(60));
    expect(p.hitlag(140), greaterThan(ComboPhysics.hoy.hitlag(140) + 2));
    expect(p.hitlag(400), 20);
  });

  test('física común: Pompa y Bruno reciben el mismo empuje y hitstun', () {
    final pompa = launch('pompa', 2), bruno = launch('bruno', 2);
    expect(pompa, bruno);
    final hoyP = launch('pompa', 0), hoyB = launch('bruno', 0);
    expect(hoyP == hoyB, isFalse, reason: 'hoy el peso cambia el empuje');
  });

  test('más nivel = más hitstun con el mismo golpe', () {
    final h = [for (var l = 0; l < 4; l++) launch('kael', l).$1];
    for (var l = 1; l < 4; l++) {
      expect(h[l], greaterThan(h[l - 1]));
    }
  });

  test('el nivel viaja con el estado (rollback) y entra al checksum', () {
    final sim = Simulation();
    final a = MatchState(), b = MatchState();
    sim.reset(a, 0, 1);
    sim.reset(b, 0, 1);
    expect(a.checksum(), b.checksum());
    b.physics = 3;
    expect(a.checksum() == b.checksum(), isFalse);
    a.copyFrom(b);
    expect(a.physics, 3);
    expect(a.copy().checksum(), b.checksum());
    // Determinista: dos corridas con el mismo nivel dan lo mismo.
    final x = MatchState()..physics = 2, y = MatchState()..physics = 2;
    sim.reset(x, 0, 5);
    sim.reset(y, 0, 5);
    x.physics = 2;
    y.physics = 2;
    for (var i = 0; i < 600; i++) {
      final inp = (i * 7919 >> 3) & Btn.all;
      sim.step(x, inp, (i * 104729 >> 4) & Btn.all);
      sim.step(y, inp, (i * 104729 >> 4) & Btn.all);
    }
    expect(x.checksum(), y.checksum());
    expect(x.fighters[0].hp + x.fighters[1].hp, lessThan(2 * FighterState.maxHp + 1));
  });

  test('apretar pummel sin parar no sujeta para siempre (NIVEL 2)', () {
    int heldFor(int level) {
      final sim = Simulation(rules: MatchRules.practice);
      final s = MatchState();
      sim.reset(s, idOf('kael'), idOf('kael'));
      s.physics = level;
      s.fighters[0].x = 0;
      s.fighters[1].x = 18 * fx;
      var held = 0;
      for (var i = 0; i < 300; i++) {
        sim.step(s, i < 3 ? Btn.grab : (i.isEven ? Btn.weak : 0), 0);
        if (s.fighters[1].act == Act.grabbed) held++;
      }
      return held;
    }
    expect(heldFor(0), greaterThan(250), reason: 'HOY sigue como antes');
    expect(heldFor(ComboPhysics.standard), lessThan(80));
  });
}
