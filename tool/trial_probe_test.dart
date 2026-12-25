// Herramienta: hasta dónde llega cada reto con la física del juego.
import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/features/combat/domain/roster.dart';
import 'package:saga_of_tower/features/training/domain/combo_trial.dart';

import '../test/features/training/combo_trial_test.dart' show runTrial;

void main() {
  test('sondeo', () {
    for (var c = 0; c < Roster.all.length; c++) {
      final ch = Roster.all[c];
      for (final t in ComboTrials.of(ch.id)) {
        final vs = t.against ?? ComboTrials.designedAgainst[ch.id] ?? [];
        final res = [
          for (final v in vs)
            '${v.substring(0, 2)}:${runTrial(c, Roster.all.indexWhere((x) => x.id == v), t).best}'
        ];
        // ignore: avoid_print
        print('${ch.id.padRight(6)} ${t.name.padRight(28)} /${t.steps.length} ${res.join(' ')}');
      }
    }
  });
}
