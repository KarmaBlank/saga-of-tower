import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/features/combat/domain/fighter_state.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/simulation.dart';
import 'package:saga_of_tower/features/cpu/domain/cpu_player.dart';

void main() {
  test('CPU contra un jugador quieto: lo golpea y gana rounds', () {
    final sim = Simulation(rules: MatchRules.versus);
    final s = MatchState();
    sim.reset(s, 0, 1);
    final cpu = CpuPlayer(1);
    var maxCombo = 0;
    var minHp = FighterState.maxHp;
    for (var i = 0; i < 60 * 60 && s.phase != MatchPhase.gameOver; i++) {
      sim.step(s, 0, cpu.input(s));
      if (s.fighters[0].combo > maxCombo) maxCombo = s.fighters[0].combo;
      if (s.fighters[0].hp < minHp) minHp = s.fighters[0].hp;
    }
    expect(minHp, lessThan(FighterState.maxHp));
    expect(s.fighters[1].rounds, greaterThanOrEqualTo(1));
    expect(maxCombo, greaterThanOrEqualTo(3), reason: 'hace combos');
  });

  test('CPU contra CPU: partida completa y determinista', () {
    int play() {
      final sim = Simulation(rules: MatchRules.versus);
      final s = MatchState();
      sim.reset(s, 0, 1);
      final a = CpuPlayer(0), b = CpuPlayer(1, level: 3);
      for (var i = 0; i < 60 * 60 * 3 && s.phase != MatchPhase.gameOver; i++) {
        sim.step(s, a.input(s), b.input(s));
      }
      return s.checksum();
    }

    expect(play(), play());
  });
}
