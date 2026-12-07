import 'dart:typed_data';

/// Mezclador de software (docs/specs/audio.md §5): suma varios sonidos a
/// la vez en un búfer PCM de 16 bits mono. Dart puro, sin FFI: lo usa el
/// motor de audio en su isolate y se prueba sin tarjeta de sonido.
class Mixer {
  Mixer({this.maxVoices = 12});

  /// Voces a la vez; si llega una más, se corta la más vieja.
  final int maxVoices;

  final Map<int, Float32List> _sounds = {};
  final List<_Voice> _voices = [];

  int get activeVoices => _voices.length;

  /// Guarda un sonido (muestras -1..1) con su número.
  void register(int id, Float32List samples) => _sounds[id] = samples;

  /// Empieza a tocar el sonido [id]. Un número desconocido no hace nada.
  void play(int id, {double gain = 1}) {
    final s = _sounds[id];
    if (s == null || s.isEmpty) return;
    if (_voices.length >= maxVoices) _voices.removeAt(0);
    _voices.add(_Voice(s, gain));
  }

  /// Corta todo lo que suena.
  void stopAll() => _voices.clear();

  /// Llena [out] con la mezcla de lo que suena y avanza las voces. Sin
  /// voces, silencio. Se limita a -1..1 para no dar la vuelta.
  void render(Int16List out) {
    final n = out.length;
    if (_voices.isEmpty) {
      out.fillRange(0, n, 0);
      return;
    }
    final acc = Float32List(n);
    for (final v in _voices) {
      final s = v.samples;
      final take = (s.length - v.pos).clamp(0, n);
      final g = v.gain;
      for (var i = 0; i < take; i++) {
        acc[i] += s[v.pos + i] * g;
      }
      v.pos += take;
    }
    _voices.removeWhere((v) => v.pos >= v.samples.length);
    for (var i = 0; i < n; i++) {
      final x = acc[i];
      out[i] = (x > 1 ? 1.0 : (x < -1 ? -1.0 : x)) * 32767 ~/ 1;
    }
  }
}

class _Voice {
  _Voice(this.samples, this.gain);
  final Float32List samples;
  final double gain;
  int pos = 0;
}
