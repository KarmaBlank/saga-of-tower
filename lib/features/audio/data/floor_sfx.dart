import 'dart:math' as math;
import 'dart:typed_data';

import 'audio_engine.dart';

/// Sonidos de la torre (docs/specs/audio.md §Torre): grieta, rotura del
/// piso, caída y aterrizaje. Sintetizados por código, como los golpes.
enum FloorSfx { crack, crash, fall, land }

class FloorSfxPlayer {
  FloorSfxPlayer._() {
    _engine = AudioEngine.instance;
    if (_engine == null) return;
    try {
      for (final k in FloorSfx.values) {
        _ids[k] = _engine!.register(samples(k));
      }
    } catch (_) {
      _engine = null;
    }
  }

  static final FloorSfxPlayer instance = FloorSfxPlayer._();
  AudioEngine? _engine;
  final Map<FloorSfx, int> _ids = {};

  void play(List<FloorSfx> events) {
    for (final e in events) {
      final id = _ids[e];
      if (id != null) _engine?.play(id);
    }
  }

  static const int _rate = AudioEngine.rate;
  static final Map<FloorSfx, Float32List> _cache = {};

  /// Muestras (-1..1, mono, [AudioEngine.rate] Hz).
  static Float32List samples(FloorSfx k) => _cache[k] ??= switch (k) {
        FloorSfx.crack => _crack(),
        FloorSfx.crash => _crash(),
        FloorSfx.fall => _fall(),
        FloorSfx.land => _land(),
      };

  /// Grieta: chasquidos secos y un crujido corto de piedra.
  static Float32List _crack() {
    final n = (_rate * 0.45).round();
    final out = Float32List(n);
    final rnd = math.Random(21);
    var lp = 0.0;
    for (var i = 0; i < n; i++) {
      final t = i / _rate;
      lp += (rnd.nextDouble() * 2 - 1 - lp) * 0.5;
      final snap = rnd.nextDouble() < 0.02 * math.exp(-t / 0.12) ? (rnd.nextDouble() - 0.5) * 1.6 : 0.0;
      out[i] = ((lp * math.exp(-t / 0.08) * 0.7 + snap) * 0.7).clamp(-1.0, 1.0);
    }
    return out;
  }

  /// Rotura: golpe grave que baja de tono, retumbe de piedra y cascotes
  /// que siguen cayendo.
  static Float32List _crash() {
    final n = (_rate * 1.3).round();
    final out = Float32List(n);
    final rnd = math.Random(9);
    var lp = 0.0, lp2 = 0.0, phase = 0.0;
    for (var i = 0; i < n; i++) {
      final t = i / _rate;
      final f = 38 + 50 * math.exp(-t / 0.08);
      phase += 2 * math.pi * f / _rate;
      final thump = math.sin(phase) * math.exp(-t / 0.22);
      lp += (rnd.nextDouble() * 2 - 1 - lp) * 0.22;
      lp2 += (lp - lp2) * 0.3;
      final rumble = lp2 * math.exp(-t / 0.5) * 2.2;
      final rubble = rnd.nextDouble() < 0.012 * math.exp(-t / 0.6) && t > 0.08
          ? (rnd.nextDouble() - 0.5) * 0.9
          : 0.0;
      out[i] = ((thump * 0.9 + rumble * 0.7 + rubble) * 0.75).clamp(-1.0, 1.0);
    }
    return out;
  }

  /// Caída: viento que sube y se va.
  static Float32List _fall() {
    final n = (_rate * 1.2).round();
    final out = Float32List(n);
    final rnd = math.Random(5);
    var a = 0.0, b = 0.0;
    for (var i = 0; i < n; i++) {
      final p = i / n;
      final cut = 0.02 + 0.1 * p;
      a += (rnd.nextDouble() * 2 - 1 - a) * cut;
      b += (a - b) * cut;
      out[i] = ((a - b) * math.sin(math.pi * p) * 1.4).clamp(-1.0, 1.0);
    }
    return out;
  }

  /// Aterrizaje: golpe sordo en madera.
  static Float32List _land() {
    final n = (_rate * 0.4).round();
    final out = Float32List(n);
    final rnd = math.Random(13);
    var lp = 0.0, phase = 0.0;
    for (var i = 0; i < n; i++) {
      final t = i / _rate;
      phase += 2 * math.pi * (72 + 40 * math.exp(-t / 0.03)) / _rate;
      lp += (rnd.nextDouble() * 2 - 1 - lp) * 0.35;
      out[i] = ((math.sin(phase) * math.exp(-t / 0.1) * 0.85 + lp * math.exp(-t / 0.05) * 0.5) * 0.8)
          .clamp(-1.0, 1.0);
    }
    return out;
  }
}
