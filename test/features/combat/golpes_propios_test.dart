import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/features/combat/domain/move.dart';
import 'package:saga_of_tower/features/combat/domain/roster.dart';
import 'package:saga_of_tower/features/combat/presentation/stick_rig.dart';

/// docs/specs/personajes.md §3: cada personaje remata a su manera.
void main() {
  const remates = [
    MoveSlot.nairStrong,
    MoveSlot.fairStrong,
    MoveSlot.uairStrong,
    MoveSlot.dairStrong,
  ];

  test('ningún remate se repite entre personajes', () {
    for (final sl in remates) {
      final names = [for (final c in Roster.all) c.move(sl).name];
      expect(names.toSet().length, names.length, reason: '$sl: $names');
    }
  });

  test('el remate no hereda la pose del aéreo débil', () {
    for (final c in Roster.all) {
      for (final sl in remates) {
        expect(identical(StickAnimator.posesOf(c, sl),
                StickAnimator.posesOf(c, sl.poseBase)), isFalse,
            reason: '${c.id} $sl');
      }
    }
  });

  test('Hollín y Acero no copian los aéreos de Kael', () {
    final kael = Roster.all.firstWhere((c) => c.id == 'kael');
    for (final id in ['hollin', 'acero']) {
      final c = Roster.all.firstWhere((c) => c.id == id);
      for (final sl in [MoveSlot.nair, MoveSlot.fair, MoveSlot.uair,
          MoveSlot.dair]) {
        expect(c.move(sl).name, isNot(kael.move(sl).name), reason: '$id $sl');
      }
    }
  });
}
