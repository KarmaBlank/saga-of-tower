import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/features/audio/domain/mixer.dart';

void main() {
  Float32List tone(int n, double v) => Float32List(n)..fillRange(0, n, v);

  test('sin voces da silencio', () {
    final out = Int16List(8)..fillRange(0, 8, 99);
    Mixer().render(out);
    expect(out.every((s) => s == 0), isTrue);
  });

  test('dos sonidos suenan a la vez (se suman)', () {
    final m = Mixer()
      ..register(0, tone(4, 0.25))
      ..register(1, tone(8, 0.25));
    m
      ..play(0)
      ..play(1);
    final out = Int16List(8);
    m.render(out);
    expect(out[0], (0.5 * 32767).truncate());
    expect(out[6], (0.25 * 32767).truncate());
    expect(m.activeVoices, 0, reason: 'los dos terminaron');
  });

  test('un sonido largo sigue en el búfer siguiente', () {
    final m = Mixer()..register(0, tone(10, 0.5));
    m.play(0, gain: 0.5);
    final a = Int16List(6), b = Int16List(6);
    m.render(a);
    m.render(b);
    expect(a[5], (0.25 * 32767).truncate());
    expect(b[3], (0.25 * 32767).truncate());
    expect(b[4], 0);
  });

  test('se limita a -1..1 y con demasiadas voces cae la más vieja', () {
    final m = Mixer(maxVoices: 2)..register(0, tone(4, 0.9));
    m
      ..play(0)
      ..play(0)
      ..play(0);
    expect(m.activeVoices, 2);
    final out = Int16List(4);
    m.render(out);
    expect(out[0], 32767);
  });
}
