import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/core/fixed/fx.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/roster.dart';
import 'package:saga_of_tower/features/combat/domain/simulation.dart';
import 'package:saga_of_tower/features/training/domain/combo_trial.dart';

/// Corre el reto con el bot contra un muñeco quieto. Devuelve el tracker.
TrialTracker runTrial(int char, int dummyChar, ComboTrial trial, {bool log = false}) {
  final sim = Simulation(rules: MatchRules.practice);
  final s = MatchState();
  sim.reset(s, char, dummyChar);
  s.fighters[0].x = 0;
  s.fighters[1].x = 26 * fx;
  final bot = TrialBot(trial);
  final tracker = TrialTracker(trial);
  for (var i = 0; i < 300 && !tracker.complete; i++) {
    final in0 = bot.input(s, 0);
    sim.step(s, in0, 0);
    tracker.record(s);
    if (log) {
      final a = s.fighters[0], d = s.fighters[1];
      // ignore: avoid_print
      print('$i in=$in0 a=${a.act.name}/${a.moveSlot?.name}:${a.actFrame} '
          'd=${d.act.name} hs=${d.hitstunLeft} combo=${d.combo} '
          'dx=${(d.x - a.x) ~/ fx} dy=${(d.y - a.y) ~/ fx} done=${tracker.done}');
    }
  }
  return tracker;
}

void main() {
  for (var c = 0; c < Roster.all.length; c++) {
    final ch = Roster.all[c];
    for (final trial in ComboTrials.of(ch.id)) {
      for (var dummy = 0; dummy < Roster.all.length; dummy++) {
        final vs = ComboTrials.designedAgainst[ch.id];
        if (vs != null && !vs.contains(Roster.all[dummy].id)) continue;
        test('${ch.name}: «${trial.name}» sale contra ${Roster.all[dummy].name}', () {
          final t = runTrial(c, dummy, trial);
          expect(t.best, trial.steps.length,
              reason: 'llegó a ${t.best}/${trial.steps.length}');
        });
      }
    }
  }
}
