import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/core/fixed/fx.dart';
import 'package:saga_of_tower/features/combat/domain/fighter_state.dart';
import 'package:saga_of_tower/features/combat/domain/roster.dart';
import 'package:saga_of_tower/features/combat/presentation/body_motion.dart';
import 'package:saga_of_tower/features/combat/presentation/stick_rig.dart';

FighterState hurtInAir() => FighterState()
  ..act = Act.hitstun
  ..grounded = false
  ..y = 80 * fx
  ..vy = 200
  ..hitstunLeft = 30
  ..lastHitFrame = 10
  ..lastHitDamage = 80
  ..pendingAngle = 85;

void main() {
  final c = Roster.all.first;

  test('golpeado en el aire flotando: la pose no queda quieta', () {
    final m = BodyMotion();
    final f = hurtInAir()..hitlag = 3;
    m.apply(Pose.stance, f, c, 1, 0); // ve la pausa: recuerda el ángulo
    f.hitlag = 0;
    final poses = [
      for (var t = 1; t <= 30; t++) m.apply(Pose.stance, f, c, 1, t.toDouble())
    ];
    final first = poses.first, last = poses.last;
    // Ningún tramo de 6 cuadros con la mano quieta.
    for (var k = 0; k + 6 < poses.length; k++) {
      var move = 0.0;
      for (var j = k; j < k + 6; j++) {
        move += (poses[j + 1].handF - poses[j].handF).distance;
      }
      expect(move, greaterThan(0.5), reason: 'cuadros ${k + 1}-${k + 7}');
    }
    expect((first.spin - last.spin).abs(), greaterThan(0.1), reason: 'va rotando');
  });

  test('golpe hacia arriba arquea; de lado pliega', () {
    final up = BodyMotion().apply(Pose.stance, hurtInAir()..hitlag = 2, c, 1, 0);
    final side = BodyMotion().apply(
        Pose.stance, hurtInAir()..hitlag = 2..pendingAngle = 180, c, 1, 0);
    expect(up.lean, lessThan(Pose.stance.lean), reason: 'pecho al cielo');
    expect(side.lean, greaterThan(Pose.stance.lean), reason: 'se dobla');
  });

  test('el K.O. se comprime en la pausa y se estira al salir', () {
    final f = hurtInAir()
      ..hp = 0
      ..hitlag = 16
      ..lastHitFrame = 100;
    expect(BodyMotion.stretch(f, 108), lessThan(0.85));
    f
      ..hitlag = 0
      ..vx = 7000
      ..act = Act.hitstun;
    expect(BodyMotion.stretch(f, 126), greaterThan(1.1));
    expect(BodyMotion.stretch(f, 170), 1);
  });
}
