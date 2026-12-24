import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/roster.dart';
import 'package:saga_of_tower/features/combat/presentation/match_renderer.dart';

void main() {
  test('cada personaje tiene su color, distinto de los demás', () {
    final colors = {
      for (final ch in Roster.all) PlayerPalette.byCharacter[ch.id]!.main,
    };
    expect(colors.length, Roster.all.length);
  });

  test('espejo: el P2 usa otro tono', () {
    final s = MatchState()..characters[0] = 0..characters[1] = 0;
    expect(PlayerPalette.fighter(s, 1).main, isNot(PlayerPalette.fighter(s, 0).main));
    s.characters[1] = 1;
    expect(PlayerPalette.fighter(s, 1).main, PlayerPalette.byCharacter[Roster.all[1].id]!.main);
  });
}
