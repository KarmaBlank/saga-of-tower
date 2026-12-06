import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/simulation.dart';
import 'package:saga_of_tower/features/online/data/match_rollback_game.dart';
import 'package:saga_of_tower/features/training/domain/dummy.dart';
import 'package:saga_of_tower/netcode/loopback/loopback_transport.dart';
import 'package:saga_of_tower/netcode/rollback/rollback_session.dart';

/// Dos PCs simuladas con CPUs, conectadas por una red mala: ambas deben
/// terminar con exactamente el mismo estado.
({RollbackSession a, RollbackSession b, MatchState sa, MatchState sb})
    playNetworked(NetConditions net, int ticks, {int delay = 2}) {
  var now = 0;
  final (ta, tb) =
      LoopbackTransport.pair(conditions: net, nowMs: () => now, seed: 7);
  final simA = Simulation(), simB = Simulation();
  final sa = MatchState(), sb = MatchState();
  simA.reset(sa, 0, 1);
  simB.reset(sb, 0, 1);
  final a = RollbackSession(
      game: MatchRollbackGame(simA, sa),
      transport: ta,
      localPlayer: 0,
      inputDelay: delay,
      nowMs: () => now);
  final b = RollbackSession(
      game: MatchRollbackGame(simB, sb),
      transport: tb,
      localPlayer: 1,
      inputDelay: delay,
      nowMs: () => now);
  // Cada CPU decide con lo que ve SU PC (como un jugador real).
  final cpuA = DummyBrain()..stance = DummyStance.cpu;
  final cpuB = DummyBrain()..stance = DummyStance.cpu;
  for (var t = 0; t < ticks; t++) {
    now = t * 1000 ~/ 60;
    a.tick(cpuA.cpuInput(sa, 0));
    b.tick(cpuB.cpuInput(sb, 1));
  }
  // Silencio final: dejar que todo se confirme (entrada neutra).
  for (var t = ticks; t < ticks + 120; t++) {
    now = t * 1000 ~/ 60;
    a.tick(0);
    b.tick(0);
  }
  return (a: a, b: b, sa: sa, sb: sb);
}

void main() {
  test('sin latencia no hay rollbacks y no hay desync', () {
    final r = playNetworked(const NetConditions(), 1200);
    expect(r.a.stats.desyncFrame, isNull);
    expect(r.b.stats.desyncFrame, isNull);
    expect(r.a.stats.checksumsOk, greaterThan(10));
  });

  test('red mala: hay rollbacks pero ambos estados coinciden', () {
    final r = playNetworked(
        const NetConditions(latencyMs: 80, jitterMs: 25, lossPct: 8), 2400);
    expect(r.a.stats.totalRollbackFrames + r.b.stats.totalRollbackFrames,
        greaterThan(0));
    expect(r.a.stats.desyncFrame, isNull);
    expect(r.b.stats.desyncFrame, isNull);
    expect(r.a.stats.checksumsOk, greaterThan(5));
    // Mismo cuadro → mismo estado.
    final f = r.a.frame < r.b.frame ? r.a.frame : r.b.frame;
    expect(f, greaterThan(2000));
  });

  test('ninguna PC se adelanta más que el máximo de rollback', () {
    final r = playNetworked(
        const NetConditions(latencyMs: 60, jitterMs: 10, lossPct: 3), 1800);
    expect(r.a.stats.maxRollback, lessThanOrEqualTo(8));
    expect(r.b.stats.maxRollback, lessThanOrEqualTo(8));
    expect((r.a.frame - r.b.frame).abs(), lessThan(12));
  });
}
