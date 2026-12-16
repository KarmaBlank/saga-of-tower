import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/core/fixed/fx.dart';
import 'package:saga_of_tower/features/combat/domain/fighter_state.dart';
import 'package:saga_of_tower/features/combat/domain/input.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/move.dart';
import 'package:saga_of_tower/features/combat/domain/roster.dart';
import 'package:saga_of_tower/features/combat/domain/simulation.dart';
import 'package:saga_of_tower/features/combat/domain/stage.dart';
import 'package:saga_of_tower/features/training/domain/dummy.dart';

/// Arma una partida de entrenamiento (sin cuenta regresiva).
(Simulation, MatchState) newMatch({MatchRules rules = MatchRules.practice}) {
  final sim = Simulation(rules: rules);
  final s = MatchState();
  sim.reset(s, 0, 0);
  return (sim, s);
}

/// Escenario de prueba con plataformas (la Torre no tiene, pero el motor
/// las admite).
(Simulation, MatchState) platformMatch() {
  final sim = Simulation(
    rules: MatchRules.practice,
    stage: const StageDef(
      name: 'prueba',
      wallLeft: -300,
      wallRight: 300,
      ceiling: 240,
      spawnX: 80,
      platforms: [PlatformDef(-170, -75, 56), PlatformDef(75, 170, 56)],
    ),
  );
  final s = MatchState();
  sim.reset(s, 0, 0);
  return (sim, s);
}

void run(Simulation sim, MatchState s, int frames, [int p1 = 0, int p2 = 0]) {
  for (var i = 0; i < frames; i++) {
    sim.step(s, p1, p2);
  }
}

void main() {
  test('trig de tabla', () {
    expect(isin(0), 0);
    expect(isin(90), 1024);
    expect(icos(180), -1024);
    expect(isin(270), -1024);
    expect(isin(-90), -1024);
  });

  test('determinismo: misma entrada → mismo checksum', () {
    int playOut() {
      final sim = Simulation();
      final s = MatchState();
      sim.reset(s, 0, 1);
      final a = DummyBrain()..stance = DummyStance.cpu;
      final b = DummyBrain()..stance = DummyStance.cpu;
      for (var i = 0; i < 3000; i++) {
        sim.step(s, a.input(s, me: 0), b.input(s, me: 1));
      }
      return s.checksum();
    }

    expect(playOut(), playOut());
  });

  test('copy() reproduce exactamente el futuro', () {
    final (sim, s) = newMatch(rules: MatchRules.versus);
    final cpu = DummyBrain()..stance = DummyStance.cpu;
    final cpu2 = DummyBrain()..stance = DummyStance.cpu;
    for (var i = 0; i < 400; i++) {
      sim.step(s, cpu.input(s, me: 0), cpu2.input(s, me: 1));
    }
    final snap = s.copy();
    final inputs = <(int, int)>[];
    for (var i = 0; i < 300; i++) {
      final ins = (cpu.input(s, me: 0), cpu2.input(s, me: 1));
      inputs.add(ins);
      sim.step(s, ins.$1, ins.$2);
    }
    for (final ins in inputs) {
      sim.step(snap, ins.$1, ins.$2);
    }
    expect(snap.checksum(), s.checksum());
  });

  test('salto corto, salto completo y solo 2 saltos', () {
    final (sim, s) = newMatch();
    final f = s.fighters[0];
    // Salto completo: mantener.
    var maxY = 0;
    for (var i = 0; i < 60; i++) {
      sim.step(s, Btn.jump, 0);
      if (f.y > maxY) maxY = f.y;
    }
    run(sim, s, 60);
    expect(f.grounded, isTrue);
    final (sim2, s2) = newMatch();
    final g = s2.fighters[0];
    var maxShort = 0;
    sim2.step(s2, Btn.jump, 0);
    for (var i = 0; i < 60; i++) {
      sim2.step(s2, 0, 0);
      if (g.y > maxShort) maxShort = g.y;
    }
    expect(maxShort, lessThan(maxY));

    // Dos saltos: el tercero no hace nada.
    final (sim3, s3) = newMatch();
    final h = s3.fighters[0];
    sim3.step(s3, Btn.jump, 0);
    run(sim3, s3, 20, Btn.jump);
    sim3.step(s3, 0, 0);
    sim3.step(s3, Btn.jump, 0); // doble salto
    expect(h.jumpsLeft, 0);
    run(sim3, s3, 5);
    final vyBefore = h.vy;
    sim3.step(s3, Btn.jump, 0); // tercero: ignorado
    expect(h.vy, lessThanOrEqualTo(vyBefore));
    expect(h.jumpsLeft, 0);
  });

  test('un solo dash aéreo por salto', () {
    final (sim, s) = newMatch();
    final f = s.fighters[0];
    sim.step(s, Btn.jump, 0);
    run(sim, s, 8, Btn.jump);
    sim.step(s, Btn.dash | Btn.right, 0);
    expect(f.act, Act.airDash);
    run(sim, s, 15);
    sim.step(s, Btn.dash | Btn.left, 0);
    expect(f.act, isNot(Act.airDash));
  });

  test('fast fall cae más rápido', () {
    final (sim, s) = newMatch();
    final f = s.fighters[0];
    sim.step(s, Btn.jump, 0);
    run(sim, s, 30, Btn.jump);
    while (f.vy > 0) {
      sim.step(s, 0, 0);
    }
    sim.step(s, Btn.down, 0);
    expect(f.fastFall, isTrue);
    expect(f.vy, -s.fighters[0].vy.abs());
  });

  test('autocancel: aterrizar a tiempo quita el lag', () {
    int landingLagFor(int waitBeforeNair) {
      final (sim, s) = newMatch();
      final f = s.fighters[0];
      sim.step(s, Btn.jump, 0); // salto corto
      run(sim, s, waitBeforeNair);
      sim.step(s, Btn.weak, 0); // aéreo neutral
      for (var i = 0; i < 80 && !f.grounded; i++) {
        sim.step(s, 0, 0);
      }
      return f.act == Act.land ? f.timer : 0;
    }

    final lags = {for (var w = 4; w < 40; w++) landingLagFor(w)};
    // Hay al menos un timing con autocancel (lag normal) y otro con lag.
    expect(lags, contains(Simulation.normalLandingLag));
    expect(lags.any((l) => l > Simulation.normalLandingLag), isTrue);
  });

  test('golpe fuerte: hitstun, tumble y tech al caer', () {
    final (sim, s) = newMatch();
    final a = s.fighters[0], d = s.fighters[1];
    a.x = 0;
    d.x = 25 * fx;
    sim.step(s, Btn.strong | Btn.right, 0);
    var hit = false;
    var techd = false;
    for (var i = 0; i < 300; i++) {
      // El muñeco aprieta escudo cerca del suelo.
      final near = !d.grounded && d.y < 30 * fx && d.vy + d.lvy < 0;
      sim.step(s, 0, near && (s.frame & 1) == 0 ? Btn.shield : 0);
      if (d.act == Act.hitstun && d.tumble) hit = true;
      if (d.act == Act.tech || d.act == Act.techRoll) techd = true;
    }
    expect(hit, isTrue);
    expect(techd, isTrue);
  });

  test('sin tech queda en el suelo (knockdown)', () {
    final (sim, s) = newMatch();
    final a = s.fighters[0], d = s.fighters[1];
    a.x = 0;
    d.x = 25 * fx;
    sim.step(s, Btn.strong | Btn.right, 0);
    var down = false;
    for (var i = 0; i < 300; i++) {
      sim.step(s, 0, 0);
      if (d.act == Act.knockdown) down = true;
    }
    expect(down, isTrue);
  });

  test('DI cambia la trayectoria', () {
    int finalY(int di) {
      final (sim, s) = newMatch();
      final a = s.fighters[0], d = s.fighters[1];
      a.x = 0;
      d.x = 25 * fx;
      sim.step(s, Btn.strong | Btn.right, 0);
      var maxY = 0;
      for (var i = 0; i < 60; i++) {
        sim.step(s, 0, di);
        if (d.y > maxY) maxY = d.y;
      }
      return maxY;
    }

    expect(finalY(Btn.up), greaterThan(finalY(Btn.down)));
  });

  test('parry: escudo recién puesto aturde al atacante', () {
    final (sim, s) = newMatch();
    final a = s.fighters[0], d = s.fighters[1];
    a.x = 0;
    d.x = 22 * fx;
    sim.step(s, Btn.weak, 0); // jab, activo en el cuadro 4
    sim.step(s, 0, 0);
    sim.step(s, 0, Btn.shield); // escudo justo antes del golpe
    var parried = false;
    for (var i = 0; i < 6; i++) {
      sim.step(s, 0, Btn.shield);
      if (a.act == Act.parried) parried = true;
    }
    expect(parried, isTrue);
    expect(d.hp, FighterState.maxHp);
  });

  test('escudo bloquea sin daño', () {
    final (sim, s) = newMatch();
    final a = s.fighters[0], d = s.fighters[1];
    a.x = 0;
    d.x = 22 * fx;
    run(sim, s, 20, 0, Btn.shield); // escudo puesto (sin ventana de parry)
    sim.step(s, Btn.weak, Btn.shield);
    run(sim, s, 8, 0, Btn.shield);
    expect(d.hp, FighterState.maxHp);
    expect(d.shieldHp, lessThan(FighterState.shieldMax));
  });

  test('multi-hit arrastra (autolink) y el último lanza', () {
    final (sim, s) = newMatch();
    final a = s.fighters[0], d = s.fighters[1];
    a.x = 0;
    d.x = 0;
    d.y = 0;
    // Saltar y hacer aéreo abajo de Kael sobre el muñeco.
    sim.step(s, Btn.jump, 0);
    run(sim, s, 22, Btn.jump);
    sim.step(s, Btn.down | Btn.weak, 0);
    var hits = 0;
    var last = -1;
    for (var i = 0; i < 60; i++) {
      sim.step(s, 0, 0);
      if (d.lastHitFrame != last && d.lastHitFrame == s.frame) {
        hits++;
        last = d.lastHitFrame;
      }
    }
    expect(a.moveSlot == null || a.moveSlot == MoveSlot.dair, isTrue);
    expect(hits, greaterThanOrEqualTo(2));
  });

  test('sin vida: K.O., round para el otro y luego round 2', () {
    final (sim, s) = newMatch(rules: MatchRules.versus);
    run(sim, s, MatchRules.versus.countdownFrames + 1);
    final a = s.fighters[0], d = s.fighters[1];
    a.x = 0;
    d.x = 25 * fx;
    d.hp = 10;
    sim.step(s, Btn.strong | Btn.right, 0);
    run(sim, s, 40);
    expect(s.phase, MatchPhase.roundEnd);
    expect(s.roundWinner, 0);
    expect(a.rounds, 1);
    run(sim, s, 80);
    expect(d.act, Act.ko); // quedó tirado, sin tech
    run(sim, s, MatchRules.versus.roundEndFrames);
    expect(s.round, 2);
    expect(d.hp, FighterState.maxHp);
    expect(a.rounds, 1);
  });

  test('se acaba el tiempo: gana quien tenga más vida', () {
    final (sim, s) = newMatch(rules: MatchRules.versus);
    run(sim, s, MatchRules.versus.countdownFrames + 1);
    s.fighters[0].hp = 500;
    s.clock = 2;
    run(sim, s, 3);
    expect(s.phase, MatchPhase.roundEnd);
    expect(s.roundWinner, 1);
  });

  test('2 rounds ganados: fin de la partida', () {
    final (sim, s) = newMatch(rules: MatchRules.versus);
    s.fighters[1].rounds = 1;
    run(sim, s, MatchRules.versus.countdownFrames + 1);
    s.fighters[0].hp = 0;
    run(sim, s, 2 + MatchRules.versus.roundEndFrames);
    expect(s.phase, MatchPhase.gameOver);
    expect(s.winner, 1);
  });

  test('las paredes encierran la arena (no hay caída)', () {
    final (sim, s) = newMatch();
    final f = s.fighters[0];
    s.fighters[1].x = (sim.stage.wallLeft + 120) * fx;
    run(sim, s, 400, Btn.left | Btn.dash);
    expect(f.grounded, isTrue);
    expect(f.x, greaterThanOrEqualTo(sim.stage.wallLeft * fx));
    expect(f.x, lessThan((sim.stage.wallLeft + 30) * fx));
  });

  test('tumble contra la pared rebota', () {
    final (sim, s) = newMatch();
    final d = s.fighters[1];
    s.fighters[0].x = (sim.stage.wallRight - 150) * fx;
    d
      ..x = (sim.stage.wallRight - 30) * fx
      ..y = 60 * fx
      ..grounded = false
      ..act = Act.tumble
      ..tumble = true
      ..lvx = 9000;
    var bounced = false;
    for (var i = 0; i < 10; i++) {
      sim.step(s, 0, 0);
      if (d.wallFrame == s.frame) bounced = true;
    }
    expect(bounced, isTrue);
    expect(d.lvx, lessThan(0));
  });

  test('escalado de combo: menos daño en combos largos', () {
    expect(Simulation.scaledDamage(100, 1), 100);
    expect(Simulation.scaledDamage(100, 5), 80);
    expect(Simulation.scaledDamage(100, 20), 30);
  });

  test('siempre de frente: caminar atrás no lo da vuelta', () {
    final (sim, s) = newMatch();
    final a = s.fighters[0];
    s.fighters[1].x = 80 * fx;
    run(sim, s, 20, Btn.left);
    expect(a.facing, 1);
    expect(a.x, lessThan(-sim.stage.spawnX * fx));
    // Al cruzar al otro lado mira para el otro lado.
    s.fighters[1].x = -200 * fx;
    run(sim, s, 2);
    expect(a.facing, -1);
  });

  test('stick: inclinar camina, al fondo corre; atrás al fondo es paso atrás', () {
    final (sim, s) = newMatch();
    final a = s.fighters[0];
    s.fighters[1].x = 200 * fx;
    run(sim, s, 6, Btn.right);
    expect(a.act, Act.walk);
    run(sim, s, 30, Btn.right | Btn.run);
    expect(a.act, Act.run);
    run(sim, s, 30);
    sim.step(s, Btn.left | Btn.run, 0);
    expect(a.act, Act.dash);
    expect(a.vx, lessThan(0));
    expect(a.facing, 1);
  });

  test('agarre: pasa el escudo y el lanzamiento arriba lanza', () {
    final (sim, s) = newMatch();
    final a = s.fighters[0], d = s.fighters[1];
    a.x = 0;
    d.x = 24 * fx;
    run(sim, s, 10, 0, Btn.shield);
    sim.step(s, Btn.grab, Btn.shield);
    var grabbed = false;
    for (var i = 0; i < 12; i++) {
      sim.step(s, 0, Btn.shield);
      if (d.act == Act.grabbed) grabbed = true;
    }
    expect(grabbed, isTrue);
    run(sim, s, 2, Btn.up);
    run(sim, s, 20);
    expect(d.hp, lessThan(FighterState.maxHp));
    expect(d.y, greaterThan(0));
  });

  test('cadena en el suelo: un jab que conecta se cancela en un fuerte', () {
    final (sim, s) = newMatch();
    final a = s.fighters[0], d = s.fighters[1];
    a.x = 0;
    d.x = 26 * fx;
    sim.step(s, Btn.weak, 0);
    run(sim, s, 4);
    expect(a.hitMask, isNot(0));
    sim.step(s, Btn.strong | Btn.right, 0);
    run(sim, s, 3);
    expect(a.moveSlot, MoveSlot.fstrong);
  });

  test('cadena en el suelo: normal → especial sí, especial → normal no', () {
    final (sim, s) = newMatch();
    final a = s.fighters[0], d = s.fighters[1];
    a.x = 0;
    d.x = 26 * fx;
    sim.step(s, Btn.weak | Btn.right, 0); // tilt adelante
    var guard = 0;
    while (a.hitMask == 0 && guard++ < 20) {
      sim.step(s, Btn.right, 0);
    }
    sim.step(s, Btn.special | Btn.right, 0);
    run(sim, s, 12, Btn.right); // pasa el congelamiento del impacto
    expect(a.moveSlot, MoveSlot.sspecial);
    guard = 0;
    while (a.hitMask == 0 && guard++ < 30) {
      sim.step(s, 0, 0);
    }
    sim.step(s, Btn.weak, 0);
    run(sim, s, 12);
    expect(a.moveSlot, MoveSlot.sspecial, reason: 'el especial no se cancela');
  });

  test('sin aéreo atrás: atrás + débil en el aire es el neutral', () {
    final (sim, s) = newMatch();
    final a = s.fighters[0];
    s.fighters[1].x = 200 * fx;
    sim.step(s, Btn.jump, 0);
    run(sim, s, 8, Btn.jump);
    sim.step(s, Btn.left | Btn.weak, 0);
    expect(a.moveSlot, MoveSlot.nair);
  });

  test('borde de cámara: no se alejan más de la distancia máxima', () {
    final (sim, s) = newMatch();
    run(sim, s, 200, Btn.left | Btn.run, Btn.right | Btn.run);
    final sep = s.fighters[1].x - s.fighters[0].x;
    expect(sep, lessThanOrEqualTo(sim.stage.maxSeparation * fx));
  });

  /// Agarra al P2 y lo lanza abajo; `pummel` = golpe sujetando antes.
  void grabAndThrowDown(Simulation sim, MatchState s, {bool pummel = false}) {
    s.fighters[0].x = 0;
    s.fighters[1].x = 24 * fx;
    sim.step(s, Btn.grab, 0);
    run(sim, s, 14);
    expect(s.fighters[1].act, Act.grabbed);
    if (pummel) {
      sim.step(s, Btn.weak, 0);
      run(sim, s, 20);
    }
    run(sim, s, 2, Btn.down);
    run(sim, s, 16);
  }

  test('chaingrab: se re-agarra hasta el tope y ahí aparece la protección', () {
    final (sim, s) = newMatch();
    final d = s.fighters[1];
    final hp = d.hp;
    grabAndThrowDown(sim, s, pummel: true);
    expect(d.hp, lessThan(hp - Simulation.pummelDamage));
    expect(d.regrabGuard, 0); // 1.er agarre: libre
    for (var g = 2; g <= Simulation.maxChainGrabs; g++) {
      // Re-agarre de pie mientras sigue aturdido.
      expect(d.act, Act.hitstun);
      s.fighters[0].x = d.x - 24 * fx;
      sim.step(s, Btn.grab, 0);
      run(sim, s, 14);
      expect(d.act, Act.grabbed);
      expect(d.grabChain, g);
      run(sim, s, 2, Btn.down);
      run(sim, s, 16);
    }
    expect(d.regrabGuard, greaterThan(0)); // tope: candado
  });

  /// Deja al P2 tirado en el suelo (no tecneó), al lado del P1.
  void knockDown(Simulation sim, MatchState s) {
    final d = s.fighters[1];
    s.fighters[0].x = 0;
    d
      ..x = 22 * fx
      ..act = Act.knockdown
      ..actFrame = 2
      ..grounded = true;
  }

  test('jab reset: el jab al que está tirado lo obliga a levantarse', () {
    final (sim, s) = newMatch();
    knockDown(sim, s);
    final d = s.fighters[1];
    sim.step(s, Btn.weak, 0);
    var forced = false;
    for (var i = 0; i < 10 && !forced; i++) {
      sim.step(s, 0, 0);
      forced = d.act == Act.getup && d.timer == 1;
    }
    expect(forced, isTrue);
    expect(sim.intangible(s, 1), isFalse);
  });

  test('jab reset: un golpe fuerte al que está tirado lo lanza', () {
    final (sim, s) = newMatch();
    knockDown(sim, s);
    final d = s.fighters[1];
    sim.step(s, Btn.strong | Btn.right, 0);
    var launched = false;
    for (var i = 0; i < 30 && !launched; i++) {
      sim.step(s, 0, 0);
      launched = d.act == Act.hitstun;
    }
    expect(launched, isTrue);
  });

  test('wavedash: esquiva en diagonal al piso desliza', () {
    final (sim, s) = newMatch();
    s.fighters[1].x = 200 * fx;
    final f = s.fighters[0];
    final x0 = f.x;
    sim.step(s, Btn.jump, 0);
    run(sim, s, 3);
    sim.step(s, Btn.shield | Btn.right | Btn.down, 0);
    run(sim, s, 3, Btn.right | Btn.down);
    expect(f.grounded, isTrue);
    run(sim, s, 12);
    expect(f.x - x0, greaterThan(30 * fx));
  });

  test('en el aire, escudo + dirección = dash aéreo intangible', () {
    final (sim, s) = newMatch();
    s.fighters[1].x = 200 * fx;
    final f = s.fighters[0];
    sim.step(s, Btn.jump, 0);
    run(sim, s, 8);
    sim.step(s, Btn.shield | Btn.right, 0);
    run(sim, s, 2, Btn.right);
    expect(f.act, Act.airDash);
    expect(sim.intangible(s, 0), isTrue);
    expect(f.vx, greaterThan(0));
  });

  test('en el aire, escudo solo = esquiva en el sitio', () {
    final (sim, s) = newMatch();
    final f = s.fighters[0];
    sim.step(s, Btn.jump, 0);
    run(sim, s, 8);
    sim.step(s, Btn.shield, 0);
    run(sim, s, 3);
    expect(f.act, Act.airDodge);
    expect(sim.intangible(s, 0), isTrue);
  });

  test('especial abajo en el suelo: primero jump squat y sale en el aire', () {
    final (sim, s) = newMatch();
    s.fighters[1].x = 200 * fx;
    final f = s.fighters[0];
    sim.step(s, Btn.special | Btn.down, 0);
    run(sim, s, 2, Btn.down);
    expect(f.act, Act.jumpSquat);
    var airborneStomp = false;
    for (var i = 0; i < 12 && !airborneStomp; i++) {
      sim.step(s, Btn.down, 0);
      airborneStomp = f.act == Act.attack &&
          f.moveSlot == MoveSlot.dspecial &&
          !f.grounded;
    }
    expect(airborneStomp, isTrue);
    // Nunca golpea desde el piso: sube antes de que salga la caja.
    var maxY = 0;
    for (var i = 0; i < 10; i++) {
      sim.step(s, 0, 0);
      if (f.y > maxY) maxY = f.y;
    }
    expect(maxY, greaterThan(10 * fx));
  });

  test('pisotón que toca el piso se corta con lag de aterrizaje', () {
    final (sim, s) = newMatch();
    s.fighters[1].x = 200 * fx;
    final f = s.fighters[0];
    sim.step(s, Btn.special | Btn.down, 0);
    var landed = -1;
    for (var i = 0; i < 40 && landed < 0; i++) {
      sim.step(s, 0, 0);
      if (f.act == Act.land) landed = i;
    }
    expect(landed, greaterThan(0), reason: 'cae y pasa a aterrizaje');
    expect(f.timer, Roster.all[0].move(MoveSlot.dspecial).landingLag);
  });

  test('especial lado en el aire: sale con impulso (no frena en seco)', () {
    final (sim, s) = newMatch();
    s.fighters[1].x = 300 * fx;
    final f = s.fighters[0];
    f.x = -200 * fx;
    f.y = 120 * fx;
    f.grounded = false;
    sim.step(s, Btn.special | Btn.right, 0);
    expect(f.moveSlot, MoveSlot.sspecial);
    final total = Roster.all[0].move(MoveSlot.sspecial).total;
    while (f.act == Act.attack) {
      sim.step(s, Btn.right, 0);
    }
    expect(f.actFrame, lessThanOrEqualTo(2));
    expect(total, greaterThan(20));
    expect(f.vx, greaterThan(2400), reason: 'conserva el impulso al terminar');
  });

  test('wavedash fácil: salto + escudo + lado a la vez desliza intangible', () {
    final (sim, s) = newMatch();
    s.fighters[1].x = 200 * fx;
    final f = s.fighters[0];
    final x0 = f.x;
    sim.step(s, Btn.jump | Btn.shield | Btn.right, 0);
    var slid = false, intang = false;
    for (var i = 0; i < 20; i++) {
      sim.step(s, Btn.right, 0);
      if (f.act == Act.slide && f.vx > 0) {
        slid = true;
        intang = intang || sim.intangible(s, 0);
      }
    }
    expect(slid, isTrue);
    expect(intang, isTrue);
    expect(f.grounded, isTrue);
    expect(f.x - x0, greaterThan(25 * fx));
  });

  test('counter: pegarle mientras arranca su ataque da más hitstun', () {
    int stunWith(bool counter) {
      final (sim, s) = newMatch();
      s.fighters[0].x = 0;
      s.fighters[1].x = 24 * fx;
      s.fighters[1].facing = -1;
      if (counter) {
        // El P2 arranca un fuerte (lento) y el P1 lo interrumpe con jab.
        sim.step(s, Btn.weak, Btn.strong | Btn.left);
      } else {
        sim.step(s, Btn.weak, 0);
      }
      for (var i = 0; i < 12; i++) {
        sim.step(s, 0, 0);
        if (s.fighters[1].act == Act.hitstun) break;
      }
      if (counter) expect(s.fighters[1].counterFrame, greaterThan(0));
      return s.fighters[1].hitstunLeft;
    }
    expect(stunWith(true), greaterThan(stunWith(false)));
  });

  test('fuera del escudo: agarre y fuerte arriba sin soltarlo', () {
    for (final (btn, slot) in [
      (Btn.grab, MoveSlot.grab),
      (Btn.strong | Btn.up, MoveSlot.ustrong),
    ]) {
      final (sim, s) = newMatch();
      s.fighters[1].x = 200 * fx;
      final f = s.fighters[0];
      run(sim, s, 4, Btn.shield);
      expect(f.act, Act.shield);
      sim.step(s, Btn.shield | btn, 0);
      expect(f.act, Act.shieldDrop, reason: 'demora fuera del escudo');
      run(sim, s, 6, Btn.shield);
      expect(f.act, Act.attack);
      expect(f.moveSlot, slot);
    }
  });

  test('plataformas: se atraviesan subiendo, se aterriza arriba y abajo baja', () {
    final (sim, s) = platformMatch();
    final f = s.fighters[0];
    final p = sim.stage.platforms[0];
    f.x = (p.left + p.right) ~/ 2 * fx;
    s.fighters[1].x = f.x + 120 * fx;
    sim.step(s, Btn.jump, 0);
    run(sim, s, 60, Btn.jump);
    expect(f.grounded, isTrue);
    expect(f.platform, 0);
    expect(f.y, p.y * fx);
    // Abajo sostenido: la atraviesa y cae al piso.
    run(sim, s, 50, Btn.down);
    run(sim, s, 30);
    expect(f.grounded, isTrue);
    expect(f.platform, -1);
    expect(f.y, 0);
  });

  test('plataformas: caminando por el borde se cae', () {
    final (sim, s) = platformMatch();
    final f = s.fighters[0];
    final p = sim.stage.platforms[1];
    s.fighters[1].x = 60 * fx;
    f
      ..x = (p.right - 4) * fx
      ..y = p.y * fx
      ..platform = 1
      ..grounded = true;
    run(sim, s, 40, Btn.right);
    expect(f.platform, -1);
    expect(f.y, 0);
  });

  /// Pompa (P1) contra Kael (P2), a la distancia dada.
  (Simulation, MatchState) pompaMatch(int dist) {
    final sim = Simulation(rules: MatchRules.practice);
    final s = MatchState();
    sim.reset(s, 2, 0);
    s.fighters[0].x = 0;
    s.fighters[1].x = dist * fx;
    return (sim, s);
  }

  /// Cuadros que Pompa pasa en el Descanso tras pedirlo.
  int restFrames(Simulation sim, MatchState s) {
    sim.step(s, Btn.special | Btn.down, 0);
    var n = 1;
    while (s.fighters[0].act == Act.attack && n < 400) {
      sim.step(s, 0, 0);
      n++;
    }
    return n;
  }

  test('Descanso: si pega quita el 60 % y despierta antes', () {
    final (sim, s) = pompaMatch(12);
    final hp0 = s.fighters[1].hp;
    final n = restFrames(sim, s);
    expect(hp0 - s.fighters[1].hp, 960);
    expect(n, lessThan(200 - 50));
  });

  test('Descanso: si falla se queda dormida todo el movimiento', () {
    final (sim, s) = pompaMatch(150);
    final hp0 = s.fighters[1].hp;
    final n = restFrames(sim, s);
    expect(s.fighters[1].hp, hp0);
    expect(n, greaterThanOrEqualTo(195));
  });

  test('dash dance: el stick al otro lado durante el dash lo da vuelta ya', () {
    final (sim, s) = newMatch();
    final f = s.fighters[0];
    s.fighters[1].x = 200 * fx;
    sim.step(s, Btn.right | Btn.run, 0);
    run(sim, s, 3, Btn.right | Btn.run);
    expect(f.act, Act.dash);
    expect(f.vx, greaterThan(0));
    sim.step(s, Btn.left | Btn.run, 0);
    expect(f.act, Act.dash);
    expect(f.vx, lessThan(0));
    sim.step(s, Btn.right | Btn.run, 0);
    expect(f.vx, greaterThan(0));
  });

  test('roll hacia el rival: lo atraviesa y queda a sus espaldas', () {
    final (sim, s) = newMatch();
    final f = s.fighters[0], foe = s.fighters[1];
    f.x = 0;
    foe.x = 24 * fx;
    run(sim, s, 4, Btn.shield);
    sim.step(s, Btn.shield | Btn.right, 0);
    expect(f.act, Act.roll);
    run(sim, s, 50, 0);
    expect(f.x, greaterThan(foe.x), reason: 'pasó al otro lado');
    expect(f.facing, -1, reason: 'al terminar mira al rival');
    run(sim, s, 30, 0);
    final minDist = (Roster.all[0].stats.width * 2) * fx ~/ 2;
    expect(f.x - foe.x, greaterThanOrEqualTo(minDist - fx),
        reason: 'no quedan encimados');
  });

  test('SDI: tocar el stick durante el congelamiento corre al golpeado', () {
    double moved(List<int> taps) {
      final (sim, s) = newMatch();
      s.fighters[0].x = 0;
      s.fighters[1].x = 24 * fx;
      final d = s.fighters[1];
      sim.step(s, Btn.strong | Btn.right, 0);
      var guard = 0;
      while (d.hitlag == 0 && guard++ < 40) {
        sim.step(s, 0, 0);
      }
      final x0 = d.x;
      for (final tap in taps) {
        sim.step(s, 0, tap);
      }
      return (d.x - x0) / fx;
    }

    // Sin tocar: no se mueve durante el congelamiento.
    final still = moved([0, 0, 0, 0]);
    // Dos toques nuevos hacia afuera (lejos del que pega) alternando con
    // neutro. Hacia el que pega lo frena su cuerpo.
    final sdi = moved([Btn.right, 0, Btn.right, 0]);
    expect(sdi, greaterThan(still + 5));
  });

  test('súper: con el medidor lleno, fuerte + especial congela y pega', () {
    final (sim, s) = newMatch();
    final a = s.fighters[0], d = s.fighters[1];
    a.x = 0;
    d.x = 40 * fx;
    a.meter = FighterState.meterMax;
    final hp0 = d.hp;
    sim.step(s, Btn.strong | Btn.special, 0);
    expect(a.moveSlot, MoveSlot.superArt);
    expect(a.meter, 0);
    expect(d.hitlag, greaterThan(15));
    run(sim, s, 50);
    expect(hp0 - d.hp, greaterThan(150));
  });

  test('súper: sin medidor lleno sale el ataque normal', () {
    final (sim, s) = newMatch();
    final a = s.fighters[0];
    a.meter = FighterState.meterMax - 1;
    sim.step(s, Btn.strong | Btn.special, 0);
    expect(a.moveSlot, isNot(MoveSlot.superArt));
  });

  test('medidor: pegar lo carga', () {
    final (sim, s) = newMatch();
    s.fighters[0].x = 0;
    s.fighters[1].x = 22 * fx;
    sim.step(s, Btn.weak, 0);
    run(sim, s, 20);
    expect(s.fighters[0].meter, greaterThan(0));
    expect(s.fighters[1].meter, greaterThan(0));
  });

  test('aéreo fuerte: fuerte en el aire sale el remate, débil el normal', () {
    final (sim, s) = newMatch();
    final f = s.fighters[0];
    s.fighters[1].x = 200 * fx;
    sim.step(s, Btn.jump, 0);
    run(sim, s, 8, Btn.jump);
    sim.step(s, Btn.strong | Btn.up, 0);
    expect(f.moveSlot, MoveSlot.uairStrong);
    final (sim2, s2) = newMatch();
    s2.fighters[1].x = 200 * fx;
    sim2.step(s2, Btn.jump, 0);
    run(sim2, s2, 8, Btn.jump);
    sim2.step(s2, Btn.weak | Btn.up, 0);
    expect(s2.fighters[0].moveSlot, MoveSlot.uair);
  });

  test('cadena aérea: un aéreo que conecta se cancela en otro', () {
    final (sim, s) = newMatch();
    final a = s.fighters[0], d = s.fighters[1];
    a
      ..x = 0
      ..y = 80 * fx
      ..grounded = false
      ..act = Act.air;
    d
      ..x = 16 * fx
      ..y = 80 * fx
      ..grounded = false
      ..act = Act.air;
    sim.step(s, Btn.weak, 0); // aéreo neutral
    expect(a.moveSlot, MoveSlot.nair);
    var chained = false;
    for (var k = 0; k < 30 && !chained; k++) {
      // tocar arriba + débil apenas conecta
      sim.step(s, (k & 1) == 0 ? Btn.weak | Btn.up : Btn.up, 0);
      chained = a.moveSlot == MoveSlot.uair;
    }
    expect(chained, isTrue);
    expect(a.chainUsed, isNot(0));
  });
}
