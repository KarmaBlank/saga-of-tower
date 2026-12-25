// Busca con fuerza bruta cómo sigue Acero el combo del replay de prueba
// con cada nivel de física (mismo arranque; desde el +1540 cambia la
// física). Escribe un replay por nivel para los videos.
// flutter test tool/combo_search_test.dart --dart-define=OUTDIR=...
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/features/combat/domain/fighter_state.dart';
import 'package:saga_of_tower/features/combat/domain/input.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/simulation.dart';
import 'package:saga_of_tower/features/replay/data/replay_codec.dart';
import 'package:saga_of_tower/features/replay/domain/replay.dart';

const path = 'C:/Users/joses/Documents/Saga of Tower/replays/2026-12-16_12-29-54_ACERO_vs_BRISA.sotr';
const switchAt = 1540, hitAt = 1563;

/// Un tramo de persecución: espera, salta (o doble salto) y Uair.
List<int> chase(MatchState s, int wait, int gap, {required bool full}) {
  final out = <int>[];
  final a = s.fighters[0], d = s.fighters[1];
  int toward() => d.x < a.x ? Btn.left : Btn.right;
  for (var i = 0; i < wait; i++) { out.add(toward()); }
  final hold = full ? 5 : 1;
  for (var i = 0; i < hold; i++) { out.add(Btn.jump | toward()); }
  for (var i = 0; i < gap; i++) { out.add(toward()); }
  out.add(Btn.up | Btn.weak);
  return out;
}

(int, List<int>)? search(Simulation sim, MatchState from, List<int> p1, int base, int hitsWanted) {
  (int, List<int>)? best;
  for (var w = 0; w <= 30; w++) {
    for (var g = 0; g <= 24; g++) {
      final s = from.copy();
      final seq = chase(s, w, g, full: true);
      var n = 0;
      for (; n < seq.length + 30; n++) {
        final f = base + n;
        sim.step(s, n < seq.length ? seq[n] : 0, p1[f]);
        if (s.fighters[1].combo >= hitsWanted) break;
        if (s.fighters[1].act != Act.hitstun && s.fighters[1].act != Act.tumble) { n = 999; break; }
      }
      if (n < 999 && s.fighters[1].combo >= hitsWanted) {
        // El mejor: el que deja más hitstun para seguir.
        final score = s.fighters[1].hitstunLeft * 100 - n;
        if (best == null || score > best.$1) best = (score, [...seq, for (var k = seq.length; k <= n; k++) 0]);
      }
    }
  }
  return best;
}

void main() {
  test('búsqueda', () {
    final r = ReplayCodec.decode(File(path).readAsBytesSync());
    const outDir = String.fromEnvironment('OUTDIR', defaultValue: 'build/combo');
    Directory(outDir).createSync(recursive: true);
    for (var l = 0; l < 4; l++) {
      final sim = r.newSimulation();
      final s = MatchState();
      r.resetState(sim, s);
      for (var n = 0; n < hitAt; n++) {
        if (n == switchAt) s.physics = l;
        sim.step(s, r.inputs0[n], r.inputs1[n]);
      }
      final inputs = [...r.inputs0];
      var at = hitAt, hits = 1;
      final steps = <String>[];
      while (hits < 4) {
        final found = search(sim, s, r.inputs1, at, hits + 1);
        if (found == null) break;
        final seq = found.$2;
        for (var k = 0; k < seq.length; k++) {
          inputs[at + k] = seq[k];
          sim.step(s, seq[k], r.inputs1[at + k]);
        }
        at += seq.length;
        hits++;
        steps.add('+${at - hitAt}');
      }
      // Lo que sigue: soltar todo (el replay real ya no sirve).
      for (var k = at; k < inputs.length; k++) { inputs[k] = 0; }
      final d = s.fighters[1];
      // ignore: avoid_print
      print('NIVEL $l: $hits golpes, daño ${(FighterState.maxHp - d.hp) ~/ 10 - 0}, golpes en $steps');
      final out = Replay(gameVersion: r.gameVersion, recordedAt: r.recordedAt,
          mode: r.mode, characterIds: r.characterIds, stageIndex: r.stageIndex,
          rules: r.rules, inputs0: inputs, inputs1: r.inputs1);
      File('$outDir/acero_nivel$l.sotr').writeAsBytesSync(ReplayCodec.encode(out));
    }
  });
}
