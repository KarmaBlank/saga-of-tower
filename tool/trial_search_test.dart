// Herramienta (no es prueba del juego): busca rutas largas para los retos
// con la física del juego. Haz de búsqueda: a cada ruta que sale contra
// todos los muñecos le agrega un paso más.
//   flutter test tool/trial_search_test.dart --dart-define=CHAR=kael
//     [--dart-define=START=190] [--dart-define=PREFIX=grab,uthrow]
import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/core/fixed/fx.dart';
import 'package:saga_of_tower/features/combat/domain/input.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/move.dart';
import 'package:saga_of_tower/features/combat/domain/roster.dart';
import 'package:saga_of_tower/features/combat/domain/simulation.dart';
import 'package:saga_of_tower/features/training/domain/combo_trial.dart';

const charId = String.fromEnvironment('CHAR', defaultValue: 'kael');
const startX = int.fromEnvironment('START', defaultValue: -13);
const prefix = String.fromEnvironment('PREFIX');
const vsArg = String.fromEnvironment('VS');
const beam = int.fromEnvironment('BEAM', defaultValue: 30);
const maxLen = int.fromEnvironment('LEN', defaultValue: 13);

int idOf(String id) => Roster.all.indexWhere((c) => c.id == id);

final vocab = <String, ComboStep>{
  'jab': const ComboStep(MoveSlot.jab, Btn.weak),
  'jab2': const ComboStep(MoveSlot.jab2, Btn.weak),
  'jab3': const ComboStep(MoveSlot.jab3, Btn.weak),
  'ftilt': const ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
  'utilt': const ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
  'dtilt': const ComboStep(MoveSlot.dtilt, Btn.weak, StepDir.down),
  'dash': const ComboStep.dash(),
  'dashAttack': const ComboStep(MoveSlot.dashAttack, Btn.weak, StepDir.forward),
  'grab': const ComboStep(MoveSlot.grab, Btn.grab),
  'uthrow': const ComboStep.throwTo(MoveSlot.uthrow, StepDir.up),
  'dthrow': const ComboStep.throwTo(MoveSlot.dthrow, StepDir.down),
  'fthrow': const ComboStep.throwTo(MoveSlot.fthrow, StepDir.forward),
  'hop': const ComboStep.shortHop(),
  'ff': const ComboStep.fastFall(),
  'nair': const ComboStep(MoveSlot.nair, Btn.weak),
  'fair': const ComboStep(MoveSlot.fair, Btn.weak, StepDir.forward),
  'uair': const ComboStep(MoveSlot.uair, Btn.weak, StepDir.up),
  'dair': const ComboStep(MoveSlot.dair, Btn.weak, StepDir.down),
  'nairS': const ComboStep(MoveSlot.nairStrong, Btn.strong),
  'fairS': const ComboStep(MoveSlot.fairStrong, Btn.strong, StepDir.forward),
  'uairS': const ComboStep(MoveSlot.uairStrong, Btn.strong, StepDir.up),
  'ustrong': const ComboStep(MoveSlot.ustrong, Btn.strong, StepDir.up),
  'fstrong': const ComboStep(MoveSlot.fstrong, Btn.strong, StepDir.forward),
  'nspec': const ComboStep(MoveSlot.nspecial, Btn.special),
  'sspec': const ComboStep(MoveSlot.sspecial, Btn.special, StepDir.forward),
  'uspec': const ComboStep(MoveSlot.uspecial, Btn.special, StepDir.up),
  'aU': const ComboStep.throwTo(MoveSlot.airThrowU, StepDir.up),
  'aD': const ComboStep.throwTo(MoveSlot.airThrowD, StepDir.down),
  'aF': const ComboStep.throwTo(MoveSlot.airThrowF, StepDir.forward),
  'w8': const ComboStep.wait(8),
  'w16': const ComboStep.wait(16),
};

/// Corre la ruta contra [dummy]; devuelve (pasos logrados, golpes del combo,
/// x final del muñeco).
(int, int, int) run(int c, int dummy, List<ComboStep> steps, {int di = 0}) {
  final trial = ComboTrial('x', '', steps, startX: startX);
  final sim = Simulation(rules: MatchRules.practice);
  final s = MatchState();
  sim.reset(s, c, dummy);
  s.fighters[0].x = startX * fx;
  s.fighters[1].x = (startX + 26) * fx;
  final bot = TrialBot(trial), tr = TrialTracker(trial);
  var maxCombo = 0, wall = 0;
  for (var i = 0; i < 400 && !tr.complete; i++) {
    sim.step(s, bot.input(s, 0), di);
    tr.record(s);
    if (s.fighters[1].combo > maxCombo) maxCombo = s.fighters[1].combo;
    if (s.fighters[1].wallFrame == s.frame) wall++;
  }
  return (tr.best, maxCombo, wall);
}

void main() {
  test('búsqueda', () {
    final c = idOf(charId);
    final ch = Roster.all[c];
    final vs = vsArg.isNotEmpty
        ? vsArg.split(',')
        : ComboTrials.designedAgainst[charId]!;
    final usable = {
      for (final e in vocab.entries)
        if (e.value.slot == null ||
            e.value.slot == MoveSlot.grab ||
            e.value.kind == StepKind.throwDir ||
            ch.has(e.value.slot!))
          e.key: e.value,
    };
    var frontier = <List<String>>[
      prefix.isEmpty ? <String>[] : prefix.split(',')
    ];
    final best = <(int, String)>[];
    for (var depth = frontier.first.length; depth < maxLen; depth++) {
      final next = <(int, List<String>)>[];
      for (final route in frontier) {
        for (final k in usable.keys) {
          if (route.isEmpty && (k == 'ff' || k.startsWith('w'))) continue;
          if (route.isNotEmpty && route.last == k && !k.startsWith('j')) continue;
          final r = [...route, k];
          final steps = [for (final x in r) usable[x]!];
          var ok = true, hits = 1000, walls = 0;
          for (final v in vs) {
            final (b, h, w) = run(c, idOf(v), steps);
            if (b < steps.length) { ok = false; break; }
            if (h < hits) hits = h;
            walls += w;
          }
          if (!ok) continue;
          // Combo variado y que se mueva: golpes distintos, aéreos, pared y
          // remate fuerte; nada repetido más de dos veces.
          final atk = r.where((x) => usable[x]!.slot != null).toList();
          final reps = atk.length - atk.toSet().length;
          if (atk.any((x) => atk.where((y) => y == x).length > 2)) continue;
          final aer = atk.where((x) => usable[x]!.slot!.isAerial).toSet().length;
          final score = atk.length * 10 + aer * 6 + hits * 2 +
              (walls > 0 ? 15 : 0) - reps * 6 +
              (r.last.endsWith('S') || r.last.contains('strong') ? 10 : 0);
          next.add((score, r));
        }
      }
      if (next.isEmpty) break;
      next.sort((a, b) => b.$1.compareTo(a.$1));
      frontier = [for (final e in next.take(beam)) e.$2];
      for (final e in next.take(3)) {
        best.add((e.$1, e.$2.join(',')));
      }
      // ignore: avoid_print
      print('largo ${depth + 1}: ${next.length} rutas; mejor ${next.first.$1} ${next.first.$2.join(',')}');
    }
    best.sort((a, b) => b.$1.compareTo(a.$1));
    for (final b in best.take(12)) {
      // ignore: avoid_print
      print('RUTA ${b.$1} ${b.$2}');
    }
  });
}
