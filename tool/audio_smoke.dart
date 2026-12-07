// Prueba a mano del motor de audio real (waveOut), sin abrir el juego:
//   C:\tools\flutter\bin\dart.bat run tool/audio_smoke.dart
// Toca 40 «pims» bajitos, muy seguidos y encimados, y termina. Si el FFI
// estuviera mal, el proceso se cae aquí y no dentro del juego.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:saga_of_tower/features/audio/data/audio_engine.dart';

Future<void> main() async {
  final e = AudioEngine.instance;
  if (e == null) {
    stdout.writeln('sin motor (no es Windows)');
    return;
  }
  final ids = [
    for (var k = 0; k < 6; k++)
      e.register(Float32List.fromList([
        for (var n = 0; n < 2500; n++)
          0.05 *
              math.sin(2 * math.pi * 880 * math.pow(2, k / 12) * n /
                  AudioEngine.rate) *
              math.exp(-n / 600),
      ])),
  ];
  for (var i = 0; i < 40; i++) {
    e.play(ids[i % ids.length]);
    await Future<void>.delayed(const Duration(milliseconds: 30));
  }
  await Future<void>.delayed(const Duration(milliseconds: 300));
  stdout.writeln('motor: ${e.status} · 40 sonidos sin caerse');
  exit(0);
}
