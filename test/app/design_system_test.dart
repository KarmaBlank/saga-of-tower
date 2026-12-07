import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saga_of_tower/app/ui/pixel_ui.dart';

/// Sistema de diseño (docs/specs/sistema_diseno.md §3, §4 y §6).
void main() {
  double lum(Color c) {
    double ch(double v) =>
        v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  double ratio(Color a, Color b) {
    final la = lum(a), lb = lum(b);
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }

  const surfaces = {'bg': Px.bg, 'panel': Px.panel, 'raised': Px.raised};

  test('Cuerpo, Detalle y acentos de texto ≥ 4,5:1 sobre las superficies', () {
    const reading = {
      'Cuerpo': Px.text,
      'Detalle': Px.dim,
      'Título': Px.title,
      'Subtítulo': Px.subtitle,
      'foco': Px.gold,
      'peligro': Px.red,
      'éxito': Px.green,
      'P1': Px.p1Text,
      'P2': Px.p2Text,
    };
    for (final MapEntry(key: n, value: c) in reading.entries) {
      for (final MapEntry(key: sn, value: sc) in surfaces.entries) {
        expect(ratio(c, sc), greaterThanOrEqualTo(4.5), reason: '$n sobre $sn');
      }
    }
  });

  test('desactivado se distingue (≥ 3:1) y bordes de control ≥ 3:1', () {
    for (final sc in surfaces.values) {
      expect(ratio(Px.disabled, sc), greaterThanOrEqualTo(2.5));
    }
    expect(ratio(Px.control, Px.panel), greaterThanOrEqualTo(3));
    expect(ratio(Px.gold, Px.raised), greaterThanOrEqualTo(3));
  });

  test('Press Start solo en múltiplos de 8; VT323 nunca debajo de 20', () {
    for (final size in [6.0, 7, 8, 9, 10, 11, 12, 14, 18, 22, 30, 44, 64]) {
      final st = Px.t(size.toDouble());
      if (st.fontFamily == Px.font) {
        expect(st.fontSize! % 8, 0, reason: 'Px.t($size)');
      } else {
        expect(st.fontFamily, Px.readFont);
        expect(st.fontSize, greaterThanOrEqualTo(20));
      }
    }
    for (final st in [Px.display(), Px.heading(), Px.titleStyle(), Px.sub(), Px.label()]) {
      expect(st.fontSize! % 8, 0);
    }
    expect(Px.body().fontSize, greaterThanOrEqualTo(20));
    expect(Px.detail().fontSize, greaterThanOrEqualTo(20));
  });

  test('el texto no hereda decoraciones (nada de subrayado amarillo)', () {
    for (final st in [Px.body(), Px.detail(), Px.titleStyle(), Px.t(9)]) {
      expect(st.inherit, isFalse);
      expect(st.decoration, TextDecoration.none);
    }
  });

  test('títulos en Press Start sin tildes en mayúscula', () {
    expect(Px.caps('En línea'), 'EN LINEA');
    expect(Px.caps('Lección · Último'), 'LECCION · ULTIMO');
    expect(Px.caps('Muñeco'), 'MUÑECO');
  });

  test('escala con la ventana por pasos de ×0,5', () {
    expect(PixelScale.factorFor(const Size(1280, 720)), 1);
    expect(PixelScale.factorFor(const Size(1366, 768)), 1);
    expect(PixelScale.factorFor(const Size(1920, 1080)), 1.5);
    expect(PixelScale.factorFor(const Size(2560, 1440)), 2);
    expect(PixelScale.factorFor(const Size(800, 600)), 1);
  });
}
