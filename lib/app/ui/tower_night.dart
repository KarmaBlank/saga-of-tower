import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// Arte de la noche de la Torre (docs/specs/sistema_diseno.md §7): el
/// cielo lejano del escenario y del fondo de los menús, y las nubes.
/// Se dibuja una vez y se guarda (solo vista; nada que titile).
abstract final class TowerNight {
  static const double farW = 560, farH = 280;

  static ui.Image? _far;
  static List<ui.Image>? _clouds;

  static Paint _px(Color c) => Paint()
    ..color = c
    ..isAntiAlias = false;

  /// Cielo, estrellas, luna, cordilleras y torres (560×280). La fila 252
  /// queda a la altura del suelo con la cámara abajo del todo.
  static ui.Image far() => _far ??= _buildFar();

  /// Nubes de pixel redondeadas (cada una una imagen chica).
  static List<ui.Image> clouds() => _clouds ??= [
        for (var i = 0; i < 4; i++) _buildCloud(i),
      ];

  static ui.Image _buildFar() {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    const w = farW, h = farH;
    // Cielo índigo con el horizonte apenas más cálido (todo oscuro: los
    // luchadores tienen que resaltar encima, contraste ≥ 3:1).
    c.drawRect(
      const Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = ui.Gradient.linear(const Offset(0, 0), const Offset(0, h), const [
          Color(0xFF0B0E26),
          Color(0xFF15173A),
          Color(0xFF241F45),
          Color(0xFF2E2547),
        ], const [0, 0.45, 0.8, 1]),
    );
    final rnd = math.Random(7);
    // Estrellas fijas (no titilan).
    for (var i = 0; i < 70; i++) {
      final x = rnd.nextInt(w.toInt()).toDouble();
      final y = rnd.nextInt(170).toDouble();
      final a = 0.25 + rnd.nextDouble() * 0.45;
      c.drawRect(Rect.fromLTWH(x, y, 1, 1),
          _px(Color.fromRGBO(196, 196, 232, a)));
      if (i % 9 == 0) {
        final p = _px(Color.fromRGBO(196, 196, 232, a * 0.5));
        c.drawRect(Rect.fromLTWH(x - 1, y, 1, 1), p);
        c.drawRect(Rect.fromLTWH(x + 1, y, 1, 1), p);
        c.drawRect(Rect.fromLTWH(x, y - 1, 1, 1), p);
        c.drawRect(Rect.fromLTWH(x, y + 1, 1, 1), p);
      }
    }
    // Luna pálida con halo de un paso y dos manchas.
    // Luna chica y alta (pocas veces queda detrás de un luchador).
    const moon = Offset(452, 112);
    c.drawCircle(moon, 15, _px(const Color(0x1AB8B4D6)));
    c.drawCircle(moon, 12, _px(const Color(0xFFA9A5C6)));
    c.drawCircle(moon + const Offset(-4, -3), 3, _px(const Color(0xFF9692B6)));
    c.drawCircle(moon + const Offset(4, 4), 2, _px(const Color(0xFF9692B6)));
    // Dos cordilleras (la de atrás más clara: aire entre medio).
    void range(double base, double amp, double f1, double f2, double ph,
        Color col) {
      final path = Path()..moveTo(0, h);
      for (var x = 0.0; x <= w; x += 2) {
        final y = base -
            amp * (0.55 * math.sin(x * f1 + ph) + 0.3 * math.sin(x * f2 + ph * 2) +
                0.15 * math.sin(x * 0.11 + ph));
        path.lineTo(x, y.roundToDouble());
      }
      path
        ..lineTo(w, h)
        ..close();
      c.drawPath(path, _px(col));
    }

    range(196, 26, 0.021, 0.047, 1.3, const Color(0xFF221D3E));
    range(222, 18, 0.033, 0.071, 4.1, const Color(0xFF1A1631));
    // La Torre lejana: pisos que se angostan, techo en punta y ventanas
    // tenues (fijas).
    const towerC = Color(0xFF141128);
    const lit = Color(0xFF5C4E5E);
    var tx = 128.0, tw = 40.0, ty = 250.0;
    for (var floor = 0; floor < 6; floor++) {
      final fh = 26.0 - floor * 2;
      c.drawRect(Rect.fromLTWH(tx, ty - fh, tw, fh), _px(towerC));
      c.drawRect(Rect.fromLTWH(tx - 2, ty - fh, tw + 4, 2), _px(towerC));
      if (floor.isEven) {
        c.drawRect(Rect.fromLTWH(tx + tw / 2 - 1, ty - fh + 8, 2, 4), _px(lit));
      }
      ty -= fh;
      tx += 3;
      tw -= 6;
    }
    final roof = Path()
      ..moveTo(tx - 4, ty)
      ..lineTo(tx + tw / 2, ty - 22)
      ..lineTo(tx + tw + 4, ty)
      ..close();
    c.drawPath(roof, _px(towerC));
    // Torres chicas sobre la cordillera de adelante.
    for (final (x, th, tw2) in [(40.0, 46.0, 10.0), (262.0, 34.0, 8.0),
        (330.0, 52.0, 12.0), (486.0, 40.0, 9.0), (528.0, 28.0, 8.0)]) {
      final top = 236 - th;
      c.drawRect(Rect.fromLTWH(x, top, tw2, h - top), _px(towerC));
      final spire = Path()
        ..moveTo(x - 1, top)
        ..lineTo(x + tw2 / 2, top - 8)
        ..lineTo(x + tw2 + 1, top)
        ..close();
      c.drawPath(spire, _px(towerC));
      c.drawRect(Rect.fromLTWH(x + tw2 / 2 - 1, top + 8, 2, 3), _px(lit));
    }
    // Neblina baja que une el fondo con la arena (sin corte duro).
    c.drawRect(
      const Rect.fromLTWH(0, 220, w, 60),
      Paint()
        ..shader = ui.Gradient.linear(const Offset(0, 220), const Offset(0, 280), const [
          Color(0x002E2547),
          Color(0xAA2E2547),
        ]),
    );
    final pic = rec.endRecording();
    final img = pic.toImageSync(w.toInt(), h.toInt());
    pic.dispose();
    return img;
  }

  static ui.Image _buildCloud(int seed) {
    final rnd = math.Random(30 + seed);
    final w = 44 + rnd.nextInt(30), h = 14 + rnd.nextInt(6);
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    // Bultos redondos sobre una base plana: forma de nube de pixel (opaca;
    // la transparencia se pone al dibujarla, así no se marcan los cruces).
    final body = _px(const Color(0xFF2C2852));
    final top = _px(const Color(0xFF3B3668));
    final blobs = <(double, double, double)>[];
    var x = 6.0;
    while (x < w - 6) {
      final r = 4.0 + rnd.nextInt(5);
      blobs.add((x, h - 5.0 - r * 0.6, r));
      x += r * 1.2;
    }
    for (final (bx, by, r) in blobs) {
      c.drawCircle(Offset(bx, by - 1), r, top);
    }
    for (final (bx, by, r) in blobs) {
      c.drawCircle(Offset(bx, by + 1), r, body);
    }
    c.drawRect(Rect.fromLTWH(2, h - 6.0, w - 4.0, 4), body);
    final pic = rec.endRecording();
    final img = pic.toImageSync(w, h);
    pic.dispose();
    return img;
  }
}
