// Herramienta: arma un replay de muestra con la física del juego. Kael
// gasta a Brisa con combos y la remata con «De punta a punta» de modo que
// el K.O. caiga en el último golpe (rompe el piso de la torre).
//   flutter test tool/showcase_replay_test.dart --dart-define=OUT=...sotr
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/core/fixed/fx.dart';
import 'package:saga_of_tower/features/combat/domain/fighter_state.dart';
import 'package:saga_of_tower/features/combat/domain/input.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/move.dart';
import 'package:saga_of_tower/features/combat/domain/roster.dart';
import 'package:saga_of_tower/features/combat/domain/simulation.dart';
import 'package:saga_of_tower/features/replay/data/replay_codec.dart';
import 'package:saga_of_tower/features/replay/domain/replay.dart';
import 'package:saga_of_tower/features/training/domain/combo_trial.dart';

const out = String.fromEnvironment('OUT');
const attackerId = String.fromEnvironment('P1', defaultValue: 'kael');
const victimId = String.fromEnvironment('P2', defaultValue: 'brisa');
const finisherName = String.fromEnvironment('FINAL', defaultValue: 'De punta a punta');
const fillerName = String.fromEnvironment('FILL', defaultValue: 'Diez golpes');
const finalX = int.fromEnvironment('FX', defaultValue: 120);

int idOf(String id) => Roster.all.indexWhere((c) => c.id == id);

void main() {
  test('replay de muestra', () {
    final c0 = idOf(attackerId), c1 = idOf(victimId);
    final trials = ComboTrials.of(attackerId);
    final fin = trials.firstWhere((t) => t.name == finisherName);
    final fill = trials.firstWhere((t) => t.name == fillerName);
    const jab = ComboTrial('jab', '', [ComboStep(MoveSlot.jab, Btn.weak)]);
    final sim = Simulation();
    final s = MatchState();
    sim.reset(s, c0, c1);
    final rec = ReplayRecorder(gameVersion: 'muestra', recordedAt: 1798000000,
        mode: ReplayMode.versus, char0: c0, char1: c1, rules: sim.rules);
    void step(int a) {
      rec.add(a, 0);
      sim.step(s, a, 0);
    }

    bool ready() {
      final d = s.fighters[1];
      return s.phase == MatchPhase.fight &&
          (d.act == Act.idle || d.act == Act.walk) &&
          s.fighters[0].act == Act.idle;
    }

    /// ¿Con la vida de ahora, el remate mata justo en el último golpe?
    var lastBest = 0, lastDamage = 0;
    int tryFinal(MatchState from, ComboTrial fin) {
      final t = from.copy();
      final bot = TrialBot(fin), tr = TrialTracker(fin);
      for (var i = 0; i < 400; i++) {
        sim.step(t, bot.input(t, 0), 0);
        tr.record(t);
        if (t.fighters[1].hp <= 0) return tr.done;
      }
      lastBest = tr.best;
      lastDamage = from.fighters[1].hp - t.fighters[1].hp;
      return -1;
    }

    var combos = 0;
    int? finalStart;
    var finalName = '';
    var tries = 0;
    const offsets = [0, -15];
    void go(ComboTrial t) {
      final bot = TrialBot(t);
      var guard = 0;
      while (!bot.finished && guard++ < 400) {
        step(bot.input(s, 0));
        if (s.phase != MatchPhase.fight) break;
      }
      for (var i = 0; i < 14; i++) {
        step(0);
      }
      combos++;
    }
    /// Los dos caminan a su lugar (el P2 también: es un replay armado).
    bool place(int x0, int x1) {
      for (var i = 0; i < 300; i++) {
        final e0 = x0 - s.fighters[0].x ~/ fx, e1 = x1 - s.fighters[1].x ~/ fx;
        if (e0.abs() <= 2 && e1.abs() <= 2) {
          for (var k = 0; k < 6; k++) {
            step(0);
          }
          return ready();
        }
        int dir(int e) => e.abs() <= 2 ? 0 : (e > 0 ? Btn.right : Btn.left);
        rec.add(dir(e0), dir(e1));
        sim.step(s, dir(e0), dir(e1));
      }
      return false;
    }
    while (rec.frames < 60 * 95 && s.phase == MatchPhase.fight ||
        s.phase == MatchPhase.countdown) {
      if (!ready()) {
        step(0);
        continue;
      }
      final d = s.fighters[1];
      if (d.hp > 900) {
        place(-150, -124);
        go(fill);
        continue;
      }
      // Acercarse caminando (el P2 queda quieto) y probar los remates.
      final a0 = s.fighters[0];
      final dx = (d.x - a0.x) ~/ fx;
      if (dx.abs() > 27) {
        step(dx > 0 ? Btn.right : Btn.left);
        continue;
      }
      ComboTrial? hit;
      for (final t in [fin, ...trials.where((t) => t.steps.length >= 8 && t != fin)]) {
        if (tryFinal(s, t) == t.steps.length) {
          hit = t;
          break;
        }
      }
      // ignore: avoid_print
      print('vida ${d.hp} en x ${a0.x ~/ fx} dx $dx: ${hit?.name ?? 'ninguno'} (remate: ${tryFinal(s, fin)} / $lastBest)');
      if (hit != null) {
        finalStart = rec.frames;
        finalName = hit.name;
        go(hit);
        break;
      }
      if (d.hp < 150) break;
      // El remate sale entero pero no mata: bajarle vida sin probar más.
      if (lastBest == fin.steps.length && d.hp > lastDamage + 30) {
        go(jab);
        continue;
      }
      // Probar otros lugares antes de seguir bajándole vida.
      if (tries < offsets.length) {
        final o = offsets[tries++];
        place(finalX + o - 50, finalX + o + 26);
        continue;
      }
      tries = 0;
      go(jab);
    }
    // Hasta el final del round y un poco de la cuenta siguiente.
    for (var i = 0; i < 400; i++) {
      step(0);
    }
    final ko = s.phase != MatchPhase.fight;
    // ignore: avoid_print
    print('combos $combos, remate «$finalName» desde el cuadro $finalStart, K.O.: $ko, '
        'cuadros ${rec.frames}');
    final replay = rec.build().finalized();
    if (out.isNotEmpty) File(out).writeAsBytesSync(ReplayCodec.encode(replay));
  });
}
