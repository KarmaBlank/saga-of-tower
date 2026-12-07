import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/core/fixed/fx.dart';
import 'package:saga_of_tower/features/combat/domain/fighter_state.dart';
import 'package:saga_of_tower/features/combat/domain/input.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/simulation.dart';

/// Salta corriendo hacia el rival y cae con [landing] apretado; devuelve
/// la acción unos cuadros después de tocar el piso.
Act landWith(int landing) {
  final sim = Simulation(rules: MatchRules.practice);
  final s = MatchState();
  sim.reset(s, 0, 0);
  s.fighters[0].x = -240 * fx;
  s.fighters[1].x = 200 * fx;
  const run = Btn.right | Btn.run;
  for (var t = 0; t < 30; t++) {
    sim.step(s, run, 0);
  }
  expect(s.fighters[0].act, Act.run);
  sim.step(s, run | Btn.jump, 0);
  var t = 0;
  // Sube y baja (con el stick como en el aterrizaje).
  while (s.fighters[0].grounded && t++ < 10) {
    sim.step(s, run | Btn.jump, 0);
  }
  while (!s.fighters[0].grounded && t++ < 200) {
    sim.step(s, landing, 0);
  }
  for (var k = 0; k < 2; k++) {
    sim.step(s, landing, 0);
  }
  return s.fighters[0].act;
}

void main() {
  test('cae con el stick a fondo: sigue corriendo', () {
    expect(landWith(Btn.right | Btn.run), Act.run);
  });

  test('cae con el stick apenas inclinado: camina', () {
    expect(landWith(Btn.right), Act.walk);
  });

  test('cae con el stick suelto: queda quieto', () {
    expect(landWith(0), anyOf(Act.land, Act.idle));
  });
}
