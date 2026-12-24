import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// PRUEBA «la torre» (rama visual/prueba): el piso de abajo de la azotea,
/// una biblioteca cálida (marrón y ámbar) que se distingue de la noche
/// índigo de un vistazo. Mismas medidas que el arte de la azotea:
/// [far] 560×280 (paralaje; la fila 252 es el suelo) y [near] en
/// coordenadas del mundo (x 0 = mundo −halfW; y = top es el suelo).
abstract final class FloorLibrary {
  static ui.Image? _far;
  static ui.Image? _near;

  static Paint _px(Color c) => Paint()
    ..color = c
    ..isAntiAlias = false;

  static const _spines = [
    Color(0xFF7A2E2A), Color(0xFF2F5A3A), Color(0xFF8A6A2A), Color(0xFF3A3F6A),
    Color(0xFF6A3A5A), Color(0xFF9A4A2A), Color(0xFF4A5A2A), Color(0xFF5A2A2A),
  ];

  /// Una estantería entre [x0] y [x1], de [y0] a [y1], con baldas cada 26.
  static void _shelf(Canvas c, double x0, double x1, double y0, double y1, math.Random rnd,
      {double dim = 1}) {
    Color k(Color col) => Color.lerp(const Color(0xFF140C08), col, dim)!;
    c.drawRect(Rect.fromLTRB(x0, y0, x1, y1), _px(k(const Color(0xFF3A2416))));
    for (var y = y0 + 4; y + 22 < y1; y += 26) {
      var x = x0 + 3;
      while (x < x1 - 4) {
        final bw = 2.0 + rnd.nextInt(3);
        final bh = 14.0 + rnd.nextInt(7);
        if (rnd.nextInt(9) == 0) {
          x += bw + 2; // hueco
          continue;
        }
        final col = k(_spines[rnd.nextInt(_spines.length)]);
        c.drawRect(Rect.fromLTWH(x, y + 22 - bh, bw, bh), _px(col));
        c.drawRect(Rect.fromLTWH(x, y + 22 - bh + 3, bw, 1),
            _px(k(const Color(0x55E8C080))));
        x += bw;
      }
      // Balda.
      c.drawRect(Rect.fromLTRB(x0, y + 22, x1, y + 25), _px(k(const Color(0xFF5A3A22))));
      c.drawRect(Rect.fromLTRB(x0, y + 22, x1, y + 23), _px(k(const Color(0xFF7A5232))));
    }
    // Laterales.
    c.drawRect(Rect.fromLTRB(x0, y0, x0 + 3, y1), _px(k(const Color(0xFF5A3A22))));
    c.drawRect(Rect.fromLTRB(x1 - 3, y0, x1, y1), _px(k(const Color(0xFF5A3A22))));
    c.drawRect(Rect.fromLTRB(x0 - 2, y0 - 4, x1 + 2, y0), _px(k(const Color(0xFF6A4428))));
  }

  /// Pared del fondo: estanterías lejanas, ventanal con luna y faroles.
  static ui.Image far() => _far ??= () {
        final rec = ui.PictureRecorder();
        final c = Canvas(rec);
        const w = 560.0, h = 280.0;
        c.drawRect(
          const Rect.fromLTWH(0, 0, w, h),
          Paint()
            ..shader = ui.Gradient.linear(const Offset(0, 0), const Offset(0, h), const [
              Color(0xFF1E120C),
              Color(0xFF2E1C12),
              Color(0xFF3A2416),
            ], const [0, 0.5, 1]),
        );
        final rnd = math.Random(11);
        // Ventanal en arco al centro, con luna fría.
        const wx = 250.0, ww = 60.0;
        final arch = Path()
          ..moveTo(wx, 230)
          ..lineTo(wx, 70)
          ..arcToPoint(const Offset(wx + ww, 70), radius: const Radius.circular(30))
          ..lineTo(wx + ww, 230)
          ..close();
        c.drawPath(arch, _px(const Color(0xFF1A2448)));
        c.drawCircle(const Offset(wx + 40, 80), 9, _px(const Color(0xFFD8DCF0)));
        c.drawRect(const Rect.fromLTWH(wx + ww / 2 - 1, 40, 2, 190), _px(const Color(0xFF2A1A10)));
        for (final y in [100.0, 150.0, 200.0]) {
          c.drawRect(Rect.fromLTWH(wx, y, ww, 2), _px(const Color(0xFF2A1A10)));
        }
        // Rayo de luna en el piso.
        final beam = Path()
          ..moveTo(wx, 230)
          ..lineTo(wx + ww, 230)
          ..lineTo(wx + ww + 30, h)
          ..lineTo(wx - 30, h)
          ..close();
        c.drawPath(beam, _px(const Color(0x182E3C78)));
        // Estanterías a los lados del ventanal (dos alturas).
        for (var x = 10.0; x < w - 60; x += 70) {
          if (x + 60 > wx - 10 && x < wx + ww + 10) continue;
          _shelf(c, x, x + 60, 50, 252, rnd, dim: 0.55);
        }
        // Faroles colgantes con su halo cálido.
        for (final x in [120.0, 440.0]) {
          c.drawLine(Offset(x, 0), Offset(x, 50), _px(const Color(0xFF2A1A10))..strokeWidth = 1);
          c.drawCircle(Offset(x, 60), 26, _px(const Color(0x22FFB050)));
          c.drawCircle(Offset(x, 60), 14, _px(const Color(0x33FFB050)));
          c.drawRect(Rect.fromLTWH(x - 4, 52, 8, 12), _px(const Color(0xFFFFC060)));
          c.drawRect(Rect.fromLTWH(x - 5, 50, 10, 2), _px(const Color(0xFF5A3A22)));
        }
        final pic = rec.endRecording();
        final img = pic.toImageSync(w.toInt(), h.toInt());
        pic.dispose();
        return img;
      }();

  /// Piso de tablas, alfombra y estanterías altas como paredes.
  static ui.Image near({required double halfW, required double top, required double floor,
      required double wallLeft, required double wallRight}) =>
      _near ??= () {
        final rec = ui.PictureRecorder();
        final c = Canvas(rec);
        final w = halfW * 2, h = top + floor;
        final wl = halfW + wallLeft, wr = halfW + wallRight;
        final rnd = math.Random(5);
        // Mesa de lectura y velas detrás del piso (lejos de las paredes).
        for (final x in [halfW - 150, halfW + 110]) {
          c.drawRect(Rect.fromLTWH(x, top - 16, 40, 4), _px(const Color(0xFF5A3A22)));
          c.drawRect(Rect.fromLTWH(x + 3, top - 12, 3, 12), _px(const Color(0xFF3A2416)));
          c.drawRect(Rect.fromLTWH(x + 34, top - 12, 3, 12), _px(const Color(0xFF3A2416)));
          c.drawRect(Rect.fromLTWH(x + 8, top - 22, 8, 6), _px(const Color(0xFF7A2E2A)));
          c.drawRect(Rect.fromLTWH(x + 28, top - 24, 2, 8), _px(const Color(0xFFE8D8B0)));
          c.drawRect(Rect.fromLTWH(x + 28, top - 27, 2, 3), _px(const Color(0xFFFFC060)));
        }
        // Piso de tablas cálidas.
        c.drawRect(
          Rect.fromLTRB(0, top, w, h),
          Paint()
            ..shader = ui.Gradient.linear(Offset(0, top), Offset(0, h), const [
              Color(0xFF6A4228),
              Color(0xFF3A2416),
            ]),
        );
        c.drawRect(Rect.fromLTRB(0, top - 1, w, top), _px(const Color(0xFFC89060)));
        c.drawRect(Rect.fromLTRB(0, top, w, top + 2), _px(const Color(0xFF8A5A36)));
        var row = 0;
        for (var y = top + 2; y < h; y += 7, row++) {
          c.drawRect(Rect.fromLTRB(0, y + 6, w, y + 7), _px(const Color(0xFF2E1C12)));
          for (var x = (row * 23 % 48).toDouble(); x < w; x += 48) {
            c.drawRect(Rect.fromLTWH(x, y, 1, 6), _px(const Color(0xFF2E1C12)));
          }
        }
        // Alfombra roja con borde dorado en el centro.
        c.drawRect(Rect.fromLTRB(halfW - 90, top + 1, halfW + 90, top + 9),
            _px(const Color(0xFF6A1E22)));
        c.drawRect(Rect.fromLTRB(halfW - 90, top + 1, halfW + 90, top + 2),
            _px(const Color(0xFFC8A050)));
        c.drawRect(Rect.fromLTRB(halfW - 90, top + 8, halfW + 90, top + 9),
            _px(const Color(0xFFC8A050)));
        // Paredes: estanterías altas (los límites de la arena).
        _shelf(c, 0, wl, 0, top, rnd);
        _shelf(c, wr, w, 0, top, rnd);
        c.drawRect(Rect.fromLTWH(wl - 3, 0, 3, top), _px(const Color(0xFF8A5A36)));
        c.drawRect(Rect.fromLTWH(wr, 0, 3, top), _px(const Color(0xFF8A5A36)));
        final pic = rec.endRecording();
        final img = pic.toImageSync(w.toInt(), h.toInt());
        pic.dispose();
        return img;
      }();
}
