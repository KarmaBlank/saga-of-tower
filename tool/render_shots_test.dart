import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/features/combat/domain/fighter_state.dart';
import 'package:saga_of_tower/features/combat/domain/input.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/simulation.dart';
import 'package:saga_of_tower/features/combat/presentation/match_renderer.dart';
import 'package:saga_of_tower/features/training/domain/dummy.dart';

/// Capturas sin abrir el juego (no es una prueba de CI): dibuja momentos
/// de una partida a build/shots/*.png, ampliados ×2 sin suavizado.
/// `flutter test tool/render_shots_test.dart`
void main() {
  testWidgets('capturas', (tester) async {
    await tester.runAsync(() async {
      final out = Directory('build/shots')..createSync(recursive: true);
      final sim = Simulation(rules: MatchRules.practice);
      final s = MatchState();
      sim.reset(s, 0, 1);
      final r = MatchRenderer()..options.showBoxes = false;
      final cpuA = DummyBrain()..stance = DummyStance.cpu;
      final cpuB = DummyBrain()..stance = DummyStance.cpu;

      Future<void> shot(String name) async {
        final img = r.render(s, sim);
        final rec = ui.PictureRecorder();
        final c = ui.Canvas(rec);
        c.drawImageRect(img, ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
            const ui.Rect.fromLTWH(0, 0, 1280, 720), // ×4
            ui.Paint()..filterQuality = ui.FilterQuality.none);
        final big = await rec.endRecording().toImage(1280, 720);
        final data = await big.toByteData(format: ui.ImageByteFormat.png);
        File('${out.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      }

      for (var i = 0; i < 40; i++) {
        sim.step(s, Btn.right, Btn.left);
      }
      await shot('01_caminando');
      sim.step(s, Btn.strong | Btn.right, 0);
      for (var i = 0; i < 15; i++) {
        sim.step(s, 0, 0);
      }
      await shot('02_fuerte_lateral');
      r.options.showBoxes = true;
      for (var i = 0; i < 3; i++) {
        sim.step(s, 0, 0);
      }
      await shot('03_impacto_cajas');
      r.options.showBoxes = false;
      // Feedback de golpe: impacto (congelamiento) y estela del lanzado.
      sim.reset(s, 0, 1);
      for (var i = 0; i < 40; i++) {
        sim.step(s, Btn.right, Btn.left);
        r.render(s, sim).dispose();
      }
      sim.step(s, Btn.strong | Btn.right, 0);
      var guard = 0;
      while (s.fighters[1].lastHitFrame != s.frame && guard++ < 40) {
        sim.step(s, 0, 0);
        r.render(s, sim).dispose();
      }
      await shot('05_impacto');
      for (var i = 0; i < 4; i++) {
        sim.step(s, 0, 0);
        r.render(s, sim).dispose();
      }
      await shot('06_impacto_4');
      for (var i = 0; i < 16; i++) {
        sim.step(s, 0, 0);
        r.render(s, sim).dispose();
      }
      await shot('07_lanzado');
      // Combo aéreo alto: la cámara sube con los dos (el piso sale de
      // cuadro).
      s.fighters[0]
        ..y = 150 * 1000
        ..grounded = false;
      s.fighters[1]
        ..y = 160 * 1000
        ..x = s.fighters[0].x + 20 * 1000
        ..grounded = false;
      for (var i = 0; i < 40; i++) {
        s.fighters[0]
          ..y = 150 * 1000
          ..vy = 0;
        s.fighters[1]
          ..y = 160 * 1000
          ..vy = 0
          ..act = Act.hitstun
          ..hitstunLeft = 30;
        sim.step(s, 0, 0);
        r.render(s, sim).dispose();
      }
      await shot('08_combo_aereo');
      // Súper: destello (pantalla oscura + anillo) y el disparo.
      sim.reset(s, 0, 1);
      s.fighters[0].x = -20 * 1000;
      s.fighters[1].x = 30 * 1000;
      for (var i = 0; i < 20; i++) {
        sim.step(s, 0, 0);
        r.render(s, sim).dispose();
      }
      s.fighters[0].meter = FighterState.meterMax;
      sim.step(s, Btn.strong | Btn.special, 0);
      for (var i = 0; i < 12; i++) {
        sim.step(s, 0, 0);
        r.render(s, sim).dispose();
      }
      await shot('09_super_destello');
      for (var i = 0; i < 16; i++) {
        sim.step(s, 0, 0);
        r.render(s, sim).dispose();
      }
      await shot('10_super_golpe');
      for (var t = 0; t < 400; t++) {
        sim.step(s, cpuA.cpuInput(s, 0), cpuB.cpuInput(s, 1));
        if (t % 100 == 99) await shot('04_cpu_$t');
      }
    });
  });
}
