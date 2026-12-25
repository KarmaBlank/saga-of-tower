import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/core/fixed/fx.dart';
import 'package:saga_of_tower/features/combat/domain/fighter_state.dart';
import 'package:saga_of_tower/features/combat/domain/input.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/move.dart';
import 'package:saga_of_tower/features/combat/domain/roster.dart';
import 'package:saga_of_tower/features/combat/domain/simulation.dart';

int idx(String id) => Roster.indexOf(id);

(Simulation, MatchState) duel(String a, String b, {int gap = 26}) {
  final sim = Simulation(rules: MatchRules.versus.copyNoCountdown());
  final s = MatchState();
  sim.reset(s, idx(a), idx(b));
  s.fighters[0].x = 0;
  s.fighters[1].x = gap * fx;
  return (sim, s);
}

extension on MatchRules {
  MatchRules copyNoCountdown() => const MatchRules(countdownFrames: 0);
}

void run(Simulation sim, MatchState s, int n, int Function(int t) p1,
    [int p2 = 0]) {
  for (var t = 0; t < n; t++) {
    sim.step(s, p1(t), p2);
  }
}

void main() {
  test('el agarre de comando de Bruno pasa el escudo y hace daño', () {
    final (sim, s) = duel('bruno', 'kael', gap: 40);
    final hp = s.fighters[1].hp;
    var grabbed = false;
    for (var t = 0; t < 90; t++) {
      sim.step(s, t == 2 ? Btn.right | Btn.special : 0, Btn.shield);
      if (s.fighters[1].act == Act.grabbed) grabbed = true;
    }
    expect(grabbed, isTrue);
    expect(s.fighters[1].hp, lessThan(hp));
  });

  test('el antiaéreo de Bruno agarra al que salta', () {
    final (sim, s) = duel('bruno', 'kael', gap: 14);
    var grabbed = false;
    for (var t = 0; t < 60; t++) {
      final p2 = t < 3 ? Btn.jump : 0;
      final p1 = t == 8 ? Btn.special : 0;
      final wasAir = !s.fighters[1].grounded;
      sim.step(s, p1, p2);
      if (s.fighters[1].act == Act.grabbed && wasAir) grabbed = true;
    }
    expect(grabbed, isTrue);
  });

  test('la armadura aguanta el golpe y el ataque sigue', () {
    final (sim, s) = duel('acero', 'kael', gap: 30);
    // Acero arranca el Puño de piedra; Kael le tira un jab encima.
    sim.step(s, Btn.special, 0);
    var interrupted = false;
    for (var t = 0; t < 12; t++) {
      sim.step(s, 0, t == 0 ? Btn.weak : 0);
      if (s.fighters[0].act != Act.attack) interrupted = true;
    }
    expect(interrupted, isFalse);
    expect(s.fighters[0].armorFrame, greaterThan(0));
    expect(s.fighters[0].hp, lessThan(FighterState.maxHp));
  });

  test('el agarre le gana a la armadura', () {
    final (sim, s) = duel('acero', 'kael', gap: 30);
    sim.step(s, Btn.special, 0);
    var grabbed = false;
    for (var t = 0; t < 12; t++) {
      sim.step(s, 0, t == 0 ? Btn.grab : 0);
      if (s.fighters[0].act == Act.grabbed) grabbed = true;
    }
    expect(grabbed, isTrue);
  });

  test('la granada rebota, explota y golpea', () {
    final (sim, s) = duel('hollin', 'kael', gap: 90);
    final hp = s.fighters[1].hp;
    var boom = false;
    for (var t = 0; t < 160; t++) {
      sim.step(s, t == 1 ? Btn.special : 0, 0);
      if (s.projectiles.any((p) => p.active && p.boom > 0)) boom = true;
    }
    expect(boom, isTrue);
    expect(s.fighters[1].hp, lessThan(hp));
  });

  test('la carga se queda hasta detonarla con otro especial abajo', () {
    final (sim, s) = duel('hollin', 'kael', gap: 30);
    run(sim, s, 60, (t) => t == 1 ? Btn.down | Btn.special : 0);
    final c4 = s.projectiles.where((p) => p.active).toList();
    expect(c4, hasLength(1));
    expect(c4.first.boom, 0);
    expect(c4.first.y, 0);
    final hp = s.fighters[1].hp;
    // Kael camina encima y Hollín la detona.
    run(sim, s, 60, (t) => t == 30 ? Btn.down | Btn.special : 0);
    expect(s.fighters[1].hp, lessThan(hp));
    expect(s.projectiles.where((p) => p.active && p.boom == 0), isEmpty);
  });

  test('el misil busca la altura del rival', () {
    final (sim, s) = duel('hollin', 'kael', gap: 200);
    s.fighters[1].y = 60 * fx; // rival en el aire (no cae: lo sostenemos)
    final ys = <int>[];
    for (var t = 0; t < 60; t++) {
      sim.step(s, t == 1 ? Btn.right | Btn.special : 0, 0);
      s.fighters[1]
        ..y = 60 * fx
        ..vy = 0
        ..grounded = false;
      for (final p in s.projectiles) {
        if (p.active && p.boom == 0) ys.add(p.y);
      }
    }
    expect(ys, isNotEmpty);
    expect(ys.last, greaterThan(ys.first));
  });

  test('los personajes nuevos son deterministas (mismo checksum)', () {
    int play() {
      final (sim, s) = duel('hollin', 'bruno', gap: 60);
      for (var t = 0; t < 400; t++) {
        final a = [Btn.special, Btn.down | Btn.special, Btn.right | Btn.special,
            Btn.weak, 0, 0][t % 6];
        final b = [Btn.right | Btn.special, Btn.down | Btn.special, Btn.grab,
            0, Btn.left, 0][(t ~/ 7) % 6];
        sim.step(s, t % 9 == 0 ? a : 0, t % 11 == 0 ? b : 0);
      }
      return s.checksum();
    }

    expect(play(), play());
  });

  test('cada personaje tiene todos sus golpes y los lanzamientos de comando'
      ' que usa', () {
    for (final ch in Roster.all) {
      for (final m in ch.moves.values) {
        for (final hb in m.hitboxes) {
          if (hb.throwInto != null) {
            expect(ch.moves.containsKey(hb.throwInto), isTrue,
                reason: '${ch.name}: ${m.name}');
          }
        }
      }
      for (final slot in [MoveSlot.jab, MoveSlot.nspecial, MoveSlot.sspecial,
          MoveSlot.uspecial, MoveSlot.dspecial, MoveSlot.grab,
          MoveSlot.superArt]) {
        expect(ch.moves.containsKey(slot), isTrue, reason: ch.name);
      }
    }
  });

  // --- Agarres con recorrido y agarre aéreo con dirección
  // (docs/specs/personajes.md).

  /// Bruno salta, atrapa en el aire a Kael que saltó y mantiene [dir].
  (Simulation, MatchState) airGrab(int dir) {
    final (sim, s) = duel('bruno', 'kael', gap: 16);
    var held = false;
    for (var t = 0; t < 80 && !held; t++) {
      final p1 = t == 0 ? Btn.jump : (t == 12 ? Btn.special : 0);
      sim.step(s, p1, t < 4 ? Btn.jump : 0);
      held = s.fighters[0].act == Act.grabbing && !s.fighters[0].grounded;
    }
    expect(held, isTrue, reason: 'lo atrapa en el aire');
    // Flota mientras lo sostiene.
    final y = s.fighters[0].y;
    sim.step(s, 0, 0);
    expect(s.fighters[0].y, y);
    for (var t = 0; t < 6; t++) {
      sim.step(s, dir, 0);
    }
    return (sim, s);
  }

  test('agarre aéreo: arriba lo lanza para arriba (Catapulta)', () {
    final (sim, s) = airGrab(Btn.up);
    expect(s.fighters[0].moveSlot, MoveSlot.airThrowU);
    var maxY = 0;
    for (var t = 0; t < 40; t++) {
      sim.step(s, 0, 0);
      if (s.fighters[1].y > maxY) maxY = s.fighters[1].y;
    }
    // Con la física del juego (NIVEL 2) el golpeado cae con la gravedad
    // común: sube algo menos que antes (50).
    expect(maxY, greaterThan(40 * fx));
  });

  test('agarre aéreo: abajo lo clava en el piso y rebota (Bomba)', () {
    final (sim, s) = airGrab(Btn.down);
    expect(s.fighters[0].moveSlot, MoveSlot.airThrowD);
    var touched = false, bouncedUp = false;
    for (var t = 0; t < 40; t++) {
      sim.step(s, 0, 0);
      final d = s.fighters[1];
      if (d.y == 0) touched = true;
      if (touched && d.act == Act.hitstun && d.y > 6 * fx) bouncedUp = true;
    }
    expect(touched, isTrue);
    expect(bouncedUp, isTrue);
  });

  test('agarre aéreo: atrás lo pasa por detrás', () {
    final (sim, s) = airGrab(Btn.left);
    expect(s.fighters[0].moveSlot, MoveSlot.airThrowB);
    for (var t = 0; t < 20; t++) {
      sim.step(s, 0, 0);
    }
    expect(s.fighters[1].x, lessThan(s.fighters[0].x));
  });

  test('el Suplex lo levanta por encima y lo azota detrás', () {
    final (sim, s) = duel('bruno', 'kael', gap: 40);
    var maxY = 0;
    for (var t = 0; t < 60; t++) {
      sim.step(s, t == 2 ? Btn.right | Btn.special : 0, 0);
      final d = s.fighters[1];
      if (d.act == Act.grabbed && d.y > maxY) maxY = d.y;
    }
    expect(maxY, greaterThan(25 * fx), reason: 'lo levanta');
    expect(s.fighters[1].x, lessThan(s.fighters[0].x), reason: 'cae detrás');
  });

  test('ráfaga de Acero: débil, débil, débil = jab, directo, gancho', () {
    final (sim, s) = duel('acero', 'kael', gap: 22);
    final seen = <MoveSlot>[];
    for (var t = 0; t < 70; t++) {
      sim.step(s, t.isEven ? Btn.weak : 0, 0);
      final m = s.fighters[0].moveSlot;
      if (m != null && (seen.isEmpty || seen.last != m)) seen.add(m);
    }
    expect(seen.take(3), [MoveSlot.jab, MoveSlot.jab2, MoveSlot.jab3]);
  });

  test('sin ráfaga propia (Kael), el débil repite el jab', () {
    final (sim, s) = duel('kael', 'brisa', gap: 22);
    for (var t = 0; t < 40; t++) {
      sim.step(s, t.isEven ? Btn.weak : 0, 0);
      expect(s.fighters[0].moveSlot, isNot(MoveSlot.jab2));
    }
  });

  test('los lanzamientos con recorrido son deterministas', () {
    MatchState go() {
      final (sim, s) = airGrab(Btn.down);
      for (var t = 0; t < 30; t++) {
        sim.step(s, 0, 0);
      }
      return s;
    }

    expect(go().checksum(), go().checksum());
  });
}
