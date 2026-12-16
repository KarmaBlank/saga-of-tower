import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/core/fixed/fx.dart';
import 'package:saga_of_tower/features/combat/domain/fighter_state.dart';
import 'package:saga_of_tower/features/combat/domain/input.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/roster.dart';
import 'package:saga_of_tower/features/combat/domain/simulation.dart';
import 'package:saga_of_tower/features/combat/presentation/match_renderer.dart';

/// Tiras de animación sin abrir el juego (no es una prueba de CI): cada
/// fila es un ataque o movimiento, cuadro a cuadro, recortado alrededor
/// del luchador → `build/shots/tira_<personaje>_<hoja>.png`.
/// `flutter test tool/render_strips_test.dart`
class _Row {
  const _Row(this.name, this.input,
      {this.air = false, this.hold = 0, this.frames = 30, this.launch = 0});
  final String name;

  /// Si no es 0: arranca lanzado (tumble) con esta velocidad vertical,
  /// para ver el hitstun / tumble.
  final int launch;
  final int input;
  final bool air;

  /// Dirección mantenida mientras dura.
  final int hold;
  final int frames;
}

const _ground = [
  _Row('jab', Btn.weak, frames: 18),
  _Row('ftilt', Btn.weak | Btn.right, frames: 22),
  _Row('utilt', Btn.weak | Btn.up, frames: 22),
  _Row('dtilt', Btn.weak | Btn.down, frames: 20),
  _Row('fstrong', Btn.strong | Btn.right, frames: 44),
  _Row('ustrong', Btn.strong | Btn.up, frames: 44),
  _Row('dstrong', Btn.strong | Btn.down, frames: 44),
  _Row('grab', Btn.grab, frames: 30),
  _Row('correr', Btn.right | Btn.run, hold: Btn.right | Btn.run, frames: 40),
  _Row('caminar', Btn.right, hold: Btn.right, frames: 40),
  _Row('caminar atras', Btn.left, hold: Btn.left, frames: 40),
  _Row('backdash', Btn.left | Btn.run, frames: 30),
  _Row('wavedash', Btn.jump | Btn.shield | Btn.right, frames: 40),
];

const _air = [
  _Row('nair', Btn.weak, air: true),
  _Row('fair', Btn.weak | Btn.right, air: true),
  _Row('uair', Btn.weak | Btn.up, air: true),
  _Row('dair', Btn.weak | Btn.down, air: true),
  _Row('nair F', Btn.strong, air: true, frames: 40),
  _Row('fair F', Btn.strong | Btn.right, air: true, frames: 40),
  _Row('uair F', Btn.strong | Btn.up, air: true, frames: 40),
  _Row('dair F', Btn.strong | Btn.down, air: true, frames: 40),
  _Row('nspecial', Btn.special, frames: 36),
  _Row('sspecial', Btn.special | Btn.right, frames: 36),
  _Row('dash ataque', Btn.right | Btn.run, hold: Btn.right | Btn.run, frames: 40),
  _Row('salto', Btn.jump, hold: Btn.jump, frames: 40),
  _Row('uspecial', Btn.special | Btn.up, frames: 50),
  _Row('dspecial', Btn.special | Btn.down, frames: 64),
];

const _hit = [
  _Row('lanzado fuerte', 0, launch: 7500, frames: 64),
  _Row('lanzado medio', 0, launch: 5000, frames: 64),
  // El rival está a la derecha: roll hacia él (voltereta adelante) y
  // alejándose (voltereta atrás).
  _Row('roll adelante', Btn.shield | Btn.right, hold: Btn.shield),
  _Row('roll atras', Btn.shield | Btn.left, hold: Btn.shield),
];

const int _every = 2, cols = 16, cell = 64, zoom = 3;

void main() {
  testWidgets('tiras', (tester) async {
    await tester.runAsync(() async {
      final out = Directory('build/shots')..createSync(recursive: true);
      for (var ch = 0; ch < Roster.all.length; ch++) {
        for (final (sheet, rows) in [('suelo', _ground), ('aire', _air), ('golpes', _hit)]) {
          final rec = ui.PictureRecorder();
          final c = ui.Canvas(rec);
          final w = cols * cell * zoom, h = rows.length * cell * zoom;
          c.drawRect(ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
              ui.Paint()..color = const ui.Color(0xFF202030));
          for (var ri = 0; ri < rows.length; ri++) {
            final row = rows[ri];
            final sim = Simulation(rules: MatchRules.practice);
            final s = MatchState();
            sim.reset(s, ch, 0);
            s.fighters[0].x = -60 * fx;
            s.fighters[1].x = 200 * fx;
            final r = MatchRenderer()..options.plain = true;
            for (var i = 0; i < 30; i++) {
              sim.step(s, 0, 0);
              r.render(s, sim).dispose();
            }
            if (row.air) {
              sim.step(s, Btn.jump, 0);
              for (var i = 0; i < 9; i++) {
                sim.step(s, Btn.jump, 0);
                r.render(s, sim).dispose();
              }
            }
            if (row.name.startsWith('roll')) {
              s.fighters[1].x = 60 * fx; // el rival cerca, a la derecha
              for (var i = 0; i < 4; i++) {
                sim.step(s, Btn.shield, 0);
                r.render(s, sim).dispose();
              }
            }
            if (row.launch != 0) {
              final f = s.fighters[0];
              f
                ..act = Act.hitstun
                ..actFrame = 0
                ..tumble = true
                ..grounded = false
                ..y = 4 * fx
                ..vx = -row.launch ~/ 2
                ..vy = row.launch
                ..hitstunLeft = row.launch * 6 ~/ fx + 4
                ..lastHitFrame = s.frame;
            }
            var dashAtk = row.name == 'dash ataque';
            final every = row.launch != 0 ? 4 : (row.name.startsWith('roll') ? 2 : _every);
            for (var k = 0; k < cols * every; k++) {
              var input = k == 0 ? row.input : row.hold;
              if (dashAtk && k == 14) input |= Btn.weak;
              // Wavedash: la dirección se mantiene hasta deslizar.
              if (row.name == 'wavedash' && k < 6) input |= Btn.right;
              sim.step(s, input, 0);
              final img = r.render(s, sim);
              if (k % every == 0) {
                final f = s.fighters[0];
                final p = r.toScreen(f.x, f.y);
                final src = ui.Rect.fromLTWH(p.dx - cell / 2, p.dy - cell + 12,
                    cell.toDouble(), cell.toDouble());
                final dst = ui.Rect.fromLTWH((k ~/ every) * cell * zoom * 1.0,
                    ri * cell * zoom * 1.0, cell * zoom * 1.0, cell * zoom * 1.0);
                c.drawImageRect(img, src, dst,
                    ui.Paint()..filterQuality = ui.FilterQuality.none);
                if (f.act == Act.attack) {
                  // Marca roja: cuadros con caja de golpe activa.
                  c.drawRect(ui.Rect.fromLTWH(dst.left, dst.top, dst.width, 3),
                      ui.Paint()..color = const ui.Color(0xFFFF3030));
                }
              }
              img.dispose();
            }
          }
          final big = await rec.endRecording().toImage(w, h);
          final data = await big.toByteData(format: ui.ImageByteFormat.png);
          File('${out.path}/tira_${ch}_$sheet.png')
              .writeAsBytesSync(data!.buffer.asUint8List());
        }
      }
    });
  });
}
