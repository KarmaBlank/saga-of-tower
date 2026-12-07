import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/core/fixed/fx.dart';
import 'package:saga_of_tower/features/combat/domain/fighter_state.dart';
import 'package:saga_of_tower/features/combat/domain/input.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/roster.dart';
import 'package:saga_of_tower/features/tutorial/application/tutorial_driver.dart';
import 'package:saga_of_tower/features/tutorial/domain/tutorial.dart';

/// Un jugador que hace lo que dice cada lección (para probar que todas se
/// pueden completar).
int student(int lesson, MatchState s, int t) {
  final me = s.fighters[0], foe = s.fighters[1];
  final dist = (foe.x - me.x) ~/ fx;
  final toward = dist >= 0 ? Btn.right : Btn.left;
  final close = dist.abs() < 22;
  int approach(int press) => close ? press : toward;
  switch (lesson) {
    case 0: // caminar
      return t < 260 ? Btn.right : Btn.left;
    case 1: // correr
      return t % 40 == 0 ? (((t ~/ 40).isEven ? Btn.right : Btn.left) | Btn.dash) : 0;
    case 2: // saltar y salto doble
      final k = t % 90;
      return k < 4 || (k >= 20 && k < 24) ? Btn.jump : 0;
    case 3: // salto corto
      return t % 60 == 0 ? Btn.jump : 0;
    case 4: // los tres botones
      final b = [Btn.weak, Btn.strong, Btn.special][(t ~/ 90) % 3];
      return approach(t % 30 == 0 ? b : 0);
    case 5: // cadena: jab → tilt → especial
      if (!close && me.act != Act.attack) return toward;
      return switch (t % 60) {
        0 => Btn.weak,
        8 => Btn.down | Btn.weak,
        18 => Btn.special,
        _ => 0,
      };
    case 6: // escudo
      return Btn.shield;
    case 7: // agarre
      return approach(t % 20 == 0 ? Btn.grab : 0);
    case 8: // esquivar
      return switch (t % 50) {
        < 10 => Btn.shield,
        10 => Btn.shield | Btn.right,
        _ => 0,
      };
    case 9: // tech
      final falling = me.vy + me.lvy < 0;
      if (!me.grounded && falling && me.y < 30 * fx) {
        return t.isEven ? Btn.shield : 0;
      }
      return 0;
    case 10: // DI
      return me.hitlag > 0 ? Btn.left : 0;
    case 11: // súper
      return t % 20 == 0 ? Btn.strong | Btn.special : 0;
  }
  return 0;
}

void main() {
  for (var c = 0; c < Roster.all.length; c++) {
    group('tutorial con ${Roster.all[c].name}', () {
      for (var i = 0; i < Tutorial.lessons.length; i++) {
        test('se puede completar: ${Tutorial.lessons[i].title}', () {
          final d = TutorialDriver(c0: c, c1: 0)..startLesson(i);
          var t = 0;
          for (; t < 1800 && d.progress.doneFrame < 0; t++) {
            d.step(student(i, d.state, t));
          }
          expect(d.progress.doneFrame, greaterThanOrEqualTo(0),
              reason: 'avance ${d.progress.progress}/'
                  '${Tutorial.lessons[i].goal} tras $t cuadros');
          // Tras el cartel pasa sola a la siguiente.
          for (var k = 0; k <= TutorialDriver.doneHold + 1; k++) {
            d.step(0);
          }
          expect(d.progress.lesson, i + 1);
        });
      }
    });
  }

  test('quedarse quieto no completa nada', () {
    for (var i = 0; i < Tutorial.lessons.length; i++) {
      final d = TutorialDriver(c0: 0, c1: 0)..startLesson(i);
      for (var t = 0; t < 600; t++) {
        d.step(0);
      }
      expect(d.progress.doneFrame, -1, reason: Tutorial.lessons[i].title);
    }
  });

  test('en el tutorial nadie pierde vida para siempre', () {
    final d = TutorialDriver(c0: 0, c1: 0)..startLesson(6);
    for (var t = 0; t < 900; t++) {
      d.step(0);
    }
    expect(d.state.fighters[0].hp, greaterThan(0));
    expect(d.state.phase, isNot(MatchPhase.gameOver));
    expect(FighterState.maxHp, greaterThan(0));
  });
}
