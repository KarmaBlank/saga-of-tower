import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../../combat/domain/match_state.dart';

typedef _PlaySoundC = Int32 Function(Pointer<Void>, IntPtr, Uint32);
typedef _PlaySound = int Function(Pointer<Void>, int, int);

/// Sonidos de golpe sintetizados por código (sin archivos) y tocados con
/// `PlaySoundW` de winmm desde memoria, asíncronos. Solo vista: mira el
/// estado y suena cuando aparece un golpe nuevo (docs/specs/audio.md).
///
/// `PlaySound` toca un sonido a la vez (uno nuevo corta al anterior):
/// alcanza para golpes cortos.
class HitSfx {
  HitSfx._() {
    if (!Platform.isWindows ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }
    try {
      _play = DynamicLibrary.open('winmm.dll')
          .lookupFunction<_PlaySoundC, _PlaySound>('PlaySoundW');
      _light = _load(_hit(0.0));
      _medium = _load(_hit(0.5));
      _heavy = _load(_hit(1.0));
      _block = _load(_tink(1300, 0.06));
      _parry = _load(_chime());
      _counter = _load(_wav(_counterClang(), 0.85));
      for (var w = 0; w < 3; w++) {
        _combo[w] = [
          for (var lvl = 0; lvl < comboLevels; lvl++)
            _load(_wav(_mix(_hitRaw(w / 2), _pim(lvl)), 0.85)),
        ];
      }
    } catch (_) {
      _play = null; // sin audio: el juego sigue igual
    }
  }

  static final HitSfx instance = HitSfx._();

  _PlaySound? _play;
  Pointer<Uint8>? _light, _medium, _heavy, _block, _parry, _counter;

  /// Golpe + «pim» que sube medio tono con cada golpe del combo (como en
  /// Killer Instinct): [peso][nivel].
  final List<List<Pointer<Uint8>>> _combo = [[], [], []];
  static const int comboLevels = 14;
  final List<int> _seenHit = [-1000, -1000];
  final List<int> _seenParry = [-1000, -1000];

  static const int _rate = 22050;
  static const int _sndAsync = 0x0001, _sndNoDefault = 0x0002;
  static const int _sndMemory = 0x0004;

  /// Llamar una vez por cuadro dibujado.
  void watch(MatchState s) {
    if (_play == null) return;
    for (var i = 0; i < 2; i++) {
      final f = s.fighters[i];
      if (f.parryFrame != _seenParry[i] && s.frame - f.parryFrame < 4) {
        _seenParry[i] = f.parryFrame;
        _fire(_parry);
      }
      if (f.lastHitFrame != _seenHit[i] && s.frame - f.lastHitFrame < 4) {
        _seenHit[i] = f.lastHitFrame;
        final d = f.lastHitDamage;
        final w = d >= 120 ? 2 : (d >= 60 ? 1 : 0);
        if (d == 0) {
          _fire(_block);
        } else if (f.counterFrame == f.lastHitFrame) {
          _fire(_counter);
        } else if (f.combo >= 2 && _combo[w].isNotEmpty) {
          _fire(_combo[w][(f.combo - 2).clamp(0, comboLevels - 1)]);
        } else {
          _fire(w == 2 ? _heavy : (w == 1 ? _medium : _light));
        }
      }
    }
  }

  void _fire(Pointer<Uint8>? wav) {
    if (wav == null) return;
    _play!(wav.cast(), 0, _sndAsync | _sndNoDefault | _sndMemory);
  }

  /// Copia el WAV a memoria nativa que vive todo el juego (PlaySound la
  /// lee mientras suena).
  Pointer<Uint8> _load(Uint8List wav) {
    final p = calloc<Uint8>(wav.length);
    p.asTypedList(wav.length).setAll(0, wav);
    return p;
  }

  // ---------------------------------------------------------------- síntesis

  /// Golpe: chasquido de ruido + «thump» grave que baja de tono. [w] de
  /// 0 (flojo, seco y agudo) a 1 (fuerte, largo y grave).
  static Uint8List _hit(double w) => _wav(_hitRaw(w), 0.85);

  static Float64List _hitRaw(double w) {
    final len = (_rate * (0.09 + 0.16 * w)).round();
    final out = Float64List(len);
    final rnd = math.Random(7);
    var lp = 0.0, phase = 0.0;
    final f0 = 210 - 120 * w, f1 = 55 - 10 * w;
    for (var n = 0; n < len; n++) {
      final t = n / _rate;
      final k = n / len;
      // Ruido filtrado (más oscuro en los fuertes) con caída rápida.
      final white = rnd.nextDouble() * 2 - 1;
      lp += (white - lp) * (0.55 - 0.3 * w);
      final noise = lp * math.exp(-t * (70 - 35 * w));
      // Cuerpo: seno que baja de f0 a f1.
      final f = f1 + (f0 - f1) * math.exp(-t * 28);
      phase += 2 * math.pi * f / _rate;
      final body = math.sin(phase) * math.exp(-t * (30 - 14 * w));
      var v = noise * 0.9 + body * (0.7 + 0.5 * w);
      v = _soft(v * (1.2 + w)); // un poco de saturación: «crunch»
      out[n] = v * (1 - k * k);
    }
    return out;
  }

  /// «Pim» brillante del combo: nota que sube un semitono por nivel.
  static Float64List _pim(int level) {
    final f = 1046.5 * math.pow(2, level / 12); // do6 hacia arriba
    final len = (_rate * 0.16).round();
    final out = Float64List(len);
    for (var n = 0; n < len; n++) {
      final t = n / _rate;
      out[n] = (math.sin(2 * math.pi * f * t) +
              0.35 * math.sin(2 * math.pi * f * 2 * t)) *
          math.exp(-t * 22) *
          0.45;
    }
    return out;
  }

  /// Suma dos sonidos (el largo manda) con un poco de compresión.
  static Float64List _mix(Float64List a, Float64List b) {
    final out = Float64List(math.max(a.length, b.length));
    for (var n = 0; n < out.length; n++) {
      final v = (n < a.length ? a[n] : 0.0) + (n < b.length ? b[n] : 0.0);
      out[n] = _soft(v * 1.1);
    }
    return out;
  }

  /// Counter: golpe pesado + campanazo metálico grave y largo.
  static Float64List _counterClang() {
    final hit = _hitRaw(1);
    final len = (_rate * 0.45).round();
    final bell = Float64List(len);
    for (var n = 0; n < len; n++) {
      final t = n / _rate;
      bell[n] = (math.sin(2 * math.pi * 520 * t) +
              0.6 * math.sin(2 * math.pi * 1310 * t) +
              0.3 * math.sin(2 * math.pi * 2090 * t)) *
          math.exp(-t * 7) *
          0.4;
    }
    return _mix(hit, bell);
  }

  /// Bloqueo en escudo: «tink» metálico corto.
  static Uint8List _tink(double freq, double dur) {
    final len = (_rate * dur * 2).round();
    final out = Float64List(len);
    for (var n = 0; n < len; n++) {
      final t = n / _rate;
      final v = (math.sin(2 * math.pi * freq * t) +
              0.5 * math.sin(2 * math.pi * freq * 2.7 * t)) *
          math.exp(-t * 45);
      out[n] = v * 0.6;
    }
    return _wav(out, 0.6);
  }

  /// Parry: campanazo brillante que sube.
  static Uint8List _chime() {
    final len = (_rate * 0.32).round();
    final out = Float64List(len);
    var phase = 0.0;
    for (var n = 0; n < len; n++) {
      final t = n / _rate;
      final f = 1500 + 900 * (1 - math.exp(-t * 30));
      phase += 2 * math.pi * f / _rate;
      out[n] = (math.sin(phase) + 0.4 * math.sin(phase * 2.01)) *
          math.exp(-t * 9) *
          0.5;
    }
    return _wav(out, 0.7);
  }

  static double _soft(double x) => x / (1 + x.abs());

  /// PCM 16 bits mono a WAV.
  static Uint8List _wav(Float64List s, double gain) {
    final data = ByteData(44 + s.length * 2);
    void str(int o, String v) {
      for (var i = 0; i < v.length; i++) {
        data.setUint8(o + i, v.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    data.setUint32(4, 36 + s.length * 2, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little); // PCM
    data.setUint16(22, 1, Endian.little); // mono
    data.setUint32(24, _rate, Endian.little);
    data.setUint32(28, _rate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    str(36, 'data');
    data.setUint32(40, s.length * 2, Endian.little);
    for (var i = 0; i < s.length; i++) {
      final v = (s[i] * gain).clamp(-1.0, 1.0);
      data.setInt16(44 + i * 2, (v * 32767).round(), Endian.little);
    }
    return data.buffer.asUint8List();
  }
}
