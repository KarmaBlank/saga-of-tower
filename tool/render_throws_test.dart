import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/core/fixed/fx.dart';
import 'package:saga_of_tower/features/combat/domain/input.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/roster.dart';
import 'package:saga_of_tower/features/combat/domain/simulation.dart';
import 'package:saga_of_tower/features/combat/presentation/match_renderer.dart';

/// Hoja de agarres de Bruno (no es una prueba de CI): cada fila un
/// agarre con su lanzamiento, cuadro a cuadro, con el rival al lado →
/// `build/shots/tira_agarres_bruno.png`.
/// `flutter test tool/render_throws_test.dart`
class _Row {
  const _Row(this.name, this.inputs, {this.air = false});
  final String name;

  /// Entrada por cuadro (desde el cuadro 0 de la fila).
  final int Function(int k) inputs;
  final bool air;
}

final _rows = [
  _Row('suplex', (k) => k == 0 ? Btn.right | Btn.special : 0),
  _Row('martinete', (k) => k == 0 ? Btn.down | Btn.special : 0),
  _Row('gigante', (k) => k == 0 ? Btn.grab : (k == 10 ? Btn.right : 0)),
  _Row('al piso', (k) => k == 0 ? Btn.grab : (k == 10 ? Btn.down : 0)),
  _Row('aire arriba', (k) => k == 0 ? Btn.special : (k < 14 ? 0 : Btn.up), air: true),
  _Row('aire abajo', (k) => k == 0 ? Btn.special : (k < 14 ? 0 : Btn.down), air: true),
  _Row('aire adelante', (k) => k == 0 ? Btn.special : (k < 14 ? 0 : Btn.right), air: true),
  _Row('aire atras', (k) => k == 0 ? Btn.special : (k < 14 ? 0 : Btn.left), air: true),
];

const int every = 3, cols = 16, cell = 112, zoom = 2;

void main() {
  testWidgets('agarres', (tester) async {
    await tester.runAsync(() async {
      final out = Directory('build/shots')..createSync(recursive: true);
      final rec = ui.PictureRecorder();
      final c = ui.Canvas(rec);
      final w = cols * cell * zoom, h = _rows.length * cell * zoom;
      c.drawRect(ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
          ui.Paint()..color = const ui.Color(0xFF202030));
      for (var ri = 0; ri < _rows.length; ri++) {
        final row = _rows[ri];
        final sim = Simulation(rules: MatchRules.practice);
        final s = MatchState();
        sim.reset(s, Roster.indexOf('bruno'), Roster.indexOf('kael'));
        s.fighters[0].x = -20 * fx;
        s.fighters[1].x = (row.air ? -4 : 4) * fx;
        final r = MatchRenderer()..options.plain = true;
        for (var i = 0; i < 20; i++) {
          sim.step(s, 0, 0);
          r.render(s, sim).dispose();
        }
        if (row.air) {
          // Los dos saltan; Bruno lo atrapa arriba.
          for (var i = 0; i < 8; i++) {
            sim.step(s, Btn.jump, Btn.jump);
            r.render(s, sim).dispose();
          }
        }
        for (var k = 0; k < cols * every; k++) {
          sim.step(s, row.inputs(k), 0);
          final img = r.render(s, sim);
          if (k % every == 0) {
            final f = s.fighters[0];
            final p = r.toScreen(f.x, 0);
            final src = ui.Rect.fromLTWH(p.dx - cell / 2 + 10, p.dy - cell + 16,
                cell.toDouble(), cell.toDouble());
            final dst = ui.Rect.fromLTWH((k ~/ every) * cell * zoom * 1.0,
                ri * cell * zoom * 1.0, cell * zoom * 1.0, cell * zoom * 1.0);
            c.drawImageRect(img, src, dst,
                ui.Paint()..filterQuality = ui.FilterQuality.none);
          }
          img.dispose();
        }
      }
      final big = await rec.endRecording().toImage(w, h);
      final data = await big.toByteData(format: ui.ImageByteFormat.png);
      File('${out.path}/tira_agarres_bruno.png')
          .writeAsBytesSync(data!.buffer.asUint8List());
    });
  });
}
