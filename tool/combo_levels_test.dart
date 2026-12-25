// Mide los retos de combo con cada nivel de física (docs/specs/combate.md).
// flutter test tool/combo_levels_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/core/fixed/fx.dart';
import 'package:saga_of_tower/features/combat/domain/combo_physics.dart';
import 'package:saga_of_tower/features/combat/domain/fighter_state.dart';
import 'package:saga_of_tower/features/combat/domain/input.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/roster.dart';
import 'package:saga_of_tower/features/combat/domain/simulation.dart';
import 'package:saga_of_tower/features/training/domain/combo_trial.dart';

class Run {
  int steps = 0, total = 0, hits = 0, damage = 0, frames = 0;
}

Run run(int char, int dummy, ComboTrial trial, int level) {
  final sim = Simulation(rules: MatchRules.practice);
  final s = MatchState();
  sim.reset(s, char, dummy);
  s.physics = level;
  s.fighters[0].x = trial.startX * fx;
  s.fighters[1].x = (trial.startX + 26) * fx;
  final bot = TrialBot(trial);
  final tr = TrialTracker(trial);
  final r = Run()..total = trial.steps.length;
  var first = -1, last = -1;
  for (var i = 0; i < 360 && !tr.complete; i++) {
    sim.step(s, bot.input(s, 0), 0);
    tr.record(s);
    final d = s.fighters[1];
    if (d.combo > r.hits) {
      r.hits = d.combo;
      if (first < 0) first = i;
    }
    final inStun = d.act == Act.hitstun || d.act == Act.tumble || d.hitlag > 0;
    if (first >= 0 && inStun) last = i;
  }
  r.steps = tr.best;
  r.damage = FighterState.maxHp - s.fighters[1].hp;
  r.frames = first < 0 ? 0 : last - first + 1;
  return r;
}

void main() {
  test('niveles', () {
    final out = StringBuffer();
    for (var c = 0; c < Roster.all.length; c++) {
      final ch = Roster.all[c];
      for (final trial in ComboTrials.of(ch.id)) {
        for (var dm = 0; dm < Roster.all.length; dm++) {
          final vs = trial.against ?? ComboTrials.designedAgainst[ch.id];
          if (vs != null && !vs.contains(Roster.all[dm].id)) continue;
          final cells = [
            for (var l = 0; l < ComboPhysics.all.length; l++) run(c, dm, trial, l)
          ];
          out.writeln('${ch.name}|${trial.name}|${Roster.all[dm].name}|'
              '${cells.map((r) => '${r.steps}/${r.total} ${r.hits}g ${r.damage ~/ 10}d ${r.frames}f').join('|')}');
        }
      }
    }
    // ignore: avoid_print
    print(out);
  });
  test('combos más largos al azar contra la pared', () {
    for (var l = 0; l < ComboPhysics.all.length; l++) {
      var top = (hits: 0, frames: 0, damage: 0, who: '');
      var topTrace = '';
      final all = <int>[];
      for (var c = 0; c < Roster.all.length; c++) {
        for (var dm = 0; dm < Roster.all.length; dm++) {
          for (var seed = 1; seed <= 6; seed++) {
            final r = longest(c, dm, l, seed * 31 + c);
            all.add(r.hits);
            if (r.hits > top.hits) {
              topTrace = lastTrace;
              top = (hits: r.hits, frames: r.frames, damage: r.damage,
                  who: '${Roster.all[c].name} vs ${Roster.all[dm].name}');
            }
          }
        }
      }
      all.sort();
      // ignore: avoid_print
      print('LARGO ${ComboPhysics.all[l].name}: mediana ${all[all.length ~/ 2]} golpes, '
          'máximo ${top.hits} golpes en ${top.frames} cuadros (${top.who})');
      // ignore: avoid_print
      print('  golpes: $topTrace');
    }
  });
  test('contra cada personaje (todos los retos, sin filtro de rival)', () {
    for (var dm = 0; dm < Roster.all.length; dm++) {
      final ok = List.filled(ComboPhysics.all.length, 0);
      var n = 0;
      for (var c = 0; c < Roster.all.length; c++) {
        for (final trial in ComboTrials.of(Roster.all[c].id)) {
          n++;
          for (var l = 0; l < ComboPhysics.all.length; l++) {
            final r = run(c, dm, trial, l);
            if (r.steps == r.total) ok[l]++;
          }
        }
      }
      // ignore: avoid_print
      print('VS ${Roster.all[dm].name}: ${ok.join(' / ')} de $n');
    }
  });
}

/// Combo más largo que encuentra un bot al azar (semillas fijas) contra un
/// muñeco quieto pegado a la pared: busca infinitos.
final trace = <String>[];
var lastTrace = '';
({int hits, int frames, int damage}) longest(int char, int dummy, int level, int seed) {
  final sim = Simulation(rules: MatchRules.practice);
  final s = MatchState();
  sim.reset(s, char, dummy);
  s.physics = level;
  s.fighters[1].x = (sim.stage.wallRight - 20) * fx;
  s.fighters[0].x = (sim.stage.wallRight - 50) * fx;
  var rng = seed * 2654435761 + 1;
  int next() => rng = (rng * 1103515245 + 12345) & 0x7fffffff;
  const pads = [Btn.weak, Btn.strong, Btn.special, Btn.jump, Btn.grab, Btn.dash, 0];
  const dirs = [0, Btn.up, Btn.down, Btn.right, Btn.left, Btn.up | Btn.right];
  var best = (hits: 0, frames: 0, damage: 0);
  var start = -1, hp0 = 0, input = 0;
  for (var i = 0; i < 1800; i++) {
    if (i % 3 == 0) input = pads[next() % pads.length] | dirs[next() % dirs.length];
    // MASH=true: el muñeco hace DI y aprieta (como una persona que quiere
    // salir); sin eso, un muñeco quieto se deja reagarrar sin fin.
    final mash = const bool.fromEnvironment('MASH')
        ? [Btn.left | Btn.up, Btn.right | Btn.up, Btn.jump, Btn.shield][(i ~/ 7) % 4]
        : 0;
    sim.step(s, i % 3 == 2 ? 0 : input, mash);
    final d = s.fighters[1];
    final stun = d.act == Act.hitstun || d.act == Act.tumble || d.hitlag > 0 ||
        d.act == Act.grabbed;
    if (stun && start < 0) { start = i; hp0 = d.hp + 1; trace.clear(); }
    if (stun && d.lastHitFrame == s.frame) {
      trace.add('${s.fighters[0].moveSlot?.name ?? s.fighters[0].act.name}${d.grounded ? '' : '^'}');
    }
    if (!stun && start >= 0) {
      if (d.combo > best.hits) {
        best = (hits: d.combo, frames: i - start, damage: hp0 - d.hp);
        lastTrace = trace.join(' ');
      }
      start = -1;
    }
    if (d.hp < 400) d.hp = FighterState.maxHp;
  }
  return best;
}


