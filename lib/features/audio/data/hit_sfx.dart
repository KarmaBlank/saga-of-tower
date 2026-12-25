import 'dart:math' as math;
import 'dart:typed_data';

import '../../combat/domain/match_state.dart';
import 'audio_engine.dart';

/// Sonidos de golpe sintetizados por código (sin archivos) y tocados con
/// [AudioEngine] (mezclador propio: varios a la vez). Solo vista: mira el
/// estado y suena cuando aparece un golpe nuevo (docs/specs/audio.md).
class HitSfx {
  HitSfx._() {
    _engine = AudioEngine.instance;
    if (_engine == null) return;
    try {
      _light = _load(_hit(0.0));
      _medium = _load(_hit(0.5));
      _heavy = _load(_hit(1.0));
      _block = _load(_tink(1300, 0.06));
      _parry = _load(_chime());
      _counter = _load(_wav(_counterClang(), 0.85));
      _ko = _load(_wav(_koBoom(), 0.9));
      _wall = _load(_wav(_wallSlam(), 0.85));
      _round = _load(_wav(_roundGong(), 0.7));
      _fight = _load(_wav(_fightHit(), 0.8));
      for (var w = 0; w < 3; w++) {
        _combo[w] = [
          for (var lvl = 0; lvl < comboLevels; lvl++)
            _load(_wav(_comboHit(w / 2, lvl), 0.85)),
        ];
      }
    } catch (_) {
      _engine = null; // sin audio: el juego sigue igual
    }
  }

  static final HitSfx instance = HitSfx._();

  AudioEngine? _engine;
  int? _light, _medium, _heavy, _block, _parry, _counter, _ko, _wall;
  final List<int> _seenWall = [-1000, -1000];
  final List<int> _seenRound = [-1];
  int? _round, _fight;

  /// El mismo golpe con una variante por nivel de combo: sube apenas de
  /// tono y suma un segundo chasquido corto («ta-tak»). Nada de notas
  /// agudas aparte, que distraían: [peso][nivel].
  final List<List<int>> _combo = [[], [], []];
  static const int comboLevels = 14;
  final List<int> _seenHit = [-1000, -1000];
  final List<int> _seenParry = [-1000, -1000];

  static const int _rate = AudioEngine.rate;

  /// Llamar una vez por cuadro dibujado.
  void watch(MatchState s) {
    if (_engine == null) return;
    detect(s, _seenHit, _seenParry, seenWall: _seenWall, seenRound: _seenRound,
        (k) => _fire(switch (k.kind) {
          SfxKind.round => _round,
          SfxKind.fight => _fight,
          SfxKind.parry => _parry,
          SfxKind.block => _block,
          SfxKind.counter => _counter,
          SfxKind.ko => _ko,
          SfxKind.wall => _wall,
          SfxKind.combo =>
            _combo[k.weight].isEmpty ? null : _combo[k.weight][k.level],
          SfxKind.hit => k.weight == 2 ? _heavy : (k.weight == 1 ? _medium : _light),
        }));
  }

  /// Qué suena en este cuadro (solo vista). [seenHit] y [seenParry] (dos
  /// por jugador, empiezan en -1000) recuerdan lo ya sonado. Lo usan el
  /// juego y el video de replays (docs/specs/replays.md §8).
  /// [seenWall]: si se pasa, también suena el rebote contra la pared.
  static void detect(MatchState s, List<int> seenHit, List<int> seenParry,
      void Function(SfxKey) fire, {List<int>? seenWall, List<int>? seenRound,
      int countdownFrames = 120}) {
    // Carteles de la cuenta: «ROUND N» al empezar y «¡PELEA!» a 40 del
    // final (como RoundBanner.countdown).
    if (seenRound != null && s.phase == MatchPhase.countdown) {
      final fight = s.phaseFrame >= countdownFrames - 40;
      final key = s.round * 2 + (fight ? 1 : 0);
      if (key > seenRound[0] && (fight || s.phaseFrame < 6)) {
        seenRound[0] = key;
        fire(SfxKey(fight ? SfxKind.fight : SfxKind.round));
      }
    } else if (seenRound != null && s.phase == MatchPhase.roundEnd &&
        s.round == 1 && seenRound[0] > 3) {
      seenRound[0] = -1; // partida nueva (revancha)
    }
    for (var i = 0; i < 2; i++) {
      final f = s.fighters[i];
      // Rebote del lanzado contra la pared (no el tech en pared).
      if (seenWall != null && f.wallFrame != seenWall[i] &&
          s.frame - f.wallFrame < 4 && f.techFrame != f.wallFrame) {
        seenWall[i] = f.wallFrame;
        fire(const SfxKey(SfxKind.wall));
      }
      if (f.parryFrame != seenParry[i] && s.frame - f.parryFrame < 4) {
        seenParry[i] = f.parryFrame;
        fire(const SfxKey(SfxKind.parry));
      }
      if (f.lastHitFrame != seenHit[i] && s.frame - f.lastHitFrame < 4) {
        seenHit[i] = f.lastHitFrame;
        final d = f.lastHitDamage;
        final w = d >= 120 ? 2 : (d >= 60 ? 1 : 0);
        if (d == 0) {
          fire(const SfxKey(SfxKind.block));
        } else if (f.hp <= 0) {
          fire(const SfxKey(SfxKind.ko));
        } else if (f.counterFrame == f.lastHitFrame) {
          fire(const SfxKey(SfxKind.counter));
        } else if (f.combo >= 2) {
          fire(SfxKey(SfxKind.combo,
              weight: w, level: (f.combo - 2).clamp(0, comboLevels - 1)));
        } else {
          fire(SfxKey(SfxKind.hit, weight: w));
        }
      }
    }
  }

  /// Muestras (-1..1, mono, [AudioEngine.rate] Hz) de un sonido, sin
  /// motor: para mezclar fuera de línea.
  static Float32List samples(SfxKey k) => _pcm(switch (k.kind) {
        SfxKind.parry => _chime(),
        SfxKind.block => _tink(1300, 0.06),
        SfxKind.counter => _wav(_counterClang(), 0.85),
        SfxKind.ko => _wav(_koBoom(), 0.9),
        SfxKind.wall => _wav(_wallSlam(), 0.85),
        SfxKind.round => _wav(_roundGong(), 0.7),
        SfxKind.fight => _wav(_fightHit(), 0.8),
        SfxKind.combo => _wav(_comboHit(k.weight / 2, k.level), 0.85),
        SfxKind.hit => _hit(k.weight / 2),
      });

  static Float32List _pcm(Uint8List wav) {
    final bd = ByteData.sublistView(wav);
    final n = (wav.length - 44) ~/ 2;
    final s = Float32List(n);
    for (var i = 0; i < n; i++) {
      s[i] = bd.getInt16(44 + i * 2, Endian.little) / 32768;
    }
    return s;
  }

  void _fire(int? id) {
    if (id == null) return;
    _engine?.play(id);
  }

  /// Pasa el WAV (PCM 16 bits, cabecera de 44 bytes) al motor.
  int _load(Uint8List wav) => _engine!.register(_pcm(wav));

  // ---------------------------------------------------------------- síntesis

  /// Golpe: chasquido de ruido + «thump» grave que baja de tono. [w] de
  /// 0 (flojo, seco y agudo) a 1 (fuerte, largo y grave).
  static Uint8List _hit(double w) => _wav(_hitRaw(w), 0.85);

  static Float64List _hitRaw(double w, {double pitch = 1, int seed = 7}) {
    final len = (_rate * (0.09 + 0.16 * w)).round();
    final out = Float64List(len);
    final rnd = math.Random(seed);
    var lp = 0.0, phase = 0.0;
    final f0 = (210 - 120 * w) * pitch, f1 = (55 - 10 * w) * pitch;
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

  /// Golpe de combo: el golpe normal medio semitono más arriba por nivel
  /// (tope de 4 semitonos) más un eco seco a los ~28 ms, más suave.
  static Float64List _comboHit(double w, int level) {
    final pitch = math.pow(2, math.min(level, 8) * 0.5 / 12).toDouble();
    final main = _hitRaw(w, pitch: pitch);
    final echo = _hitRaw(0, pitch: pitch * 1.15, seed: 11 + level);
    final delay = (_rate * 0.028).round();
    final out = Float64List(math.max(main.length, delay + echo.length));
    for (var n = 0; n < out.length; n++) {
      var v = n < main.length ? main[n] : 0.0;
      final e = n - delay;
      if (e >= 0 && e < echo.length) v += echo[e] * 0.35;
      out[n] = _soft(v);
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

  /// Golpe del K.O.: el golpe fuerte más un estampido grave que baja de
  /// tono y una cola de retumbe de 1,8 s: suena en el cuadro del impacto
  /// y cubre la cámara lenta (nunca queda en silencio).
  static Float64List _koBoom() {
    final hit = _hitRaw(1.0, pitch: 0.85, seed: 11);
    final len = (_rate * 1.8).round();
    final out = Float64List(len);
    final rnd = math.Random(23);
    var lp = 0.0, lp2 = 0.0, phase = 0.0;
    for (var n = 0; n < len; n++) {
      final t = n / _rate;
      // Estampido: seno de 75 a 34 Hz con caída larga.
      final f = 34 + 41 * math.exp(-t * 3.5);
      phase += 2 * math.pi * f / _rate;
      final boom = math.sin(phase) * math.exp(-t * 2.2) * 1.1;
      // Retumbe: ruido muy oscuro que crece un poco y se va.
      final white = rnd.nextDouble() * 2 - 1;
      lp += (white - lp) * 0.04;
      lp2 += (lp - lp2) * 0.08;
      final rumble = lp2 * 6 * math.min(1.0, t * 8) * math.exp(-t * 1.6);
      var v = boom + rumble;
      if (n < hit.length) v += hit[n] * 1.1;
      out[n] = _soft(v * 1.3) * (1 - math.pow(n / len, 3));
    }
    return out;
  }

  /// Cartel «ROUND N»: campana grave de torre que queda sonando (1,6 s):
  /// tapa la espera hasta el «¡PELEA!».
  static Float64List _roundGong() {
    final len = (_rate * 1.6).round();
    final out = Float64List(len);
    const parts = [(110.0, 1.0, 1.4), (220.4, 0.5, 2.2), (297.0, 0.35, 3.0), (440.9, 0.2, 4.5)];
    for (var n = 0; n < len; n++) {
      final t = n / _rate;
      var v = 0.0;
      for (final (f, a, d) in parts) {
        v += math.sin(2 * math.pi * f * t) * a * math.exp(-t * d);
      }
      final attack = math.min(1.0, t * 300);
      out[n] = _soft(v * 0.8 * attack) * (1 - math.pow(n / len, 2));
    }
    return out;
  }

  /// Cartel «¡PELEA!»: golpe seco con un barrido que sube.
  static Float64List _fightHit() {
    final hit = _hitRaw(1.0, pitch: 1.1, seed: 53);
    final len = (_rate * 0.7).round();
    final out = Float64List(len);
    var phase = 0.0;
    for (var n = 0; n < len; n++) {
      final t = n / _rate;
      final f = 180 + 520 * (1 - math.exp(-t * 6));
      phase += 2 * math.pi * f / _rate;
      var v = math.sin(phase) * 0.35 * math.exp(-t * 4);
      if (n < hit.length) v += hit[n] * 1.2;
      out[n] = _soft(v * 1.2) * (1 - n / len);
    }
    return out;
  }

  /// Rebote contra la pared: golpe sordo grave y piedra que cruje.
  static Float64List _wallSlam() {
    final hit = _hitRaw(0.9, pitch: 0.6, seed: 31);
    final len = (_rate * 0.6).round();
    final out = Float64List(len);
    final rnd = math.Random(41);
    var lp = 0.0;
    for (var n = 0; n < len; n++) {
      final t = n / _rate;
      final white = rnd.nextDouble() * 2 - 1;
      lp += (white - lp) * 0.25;
      // Crujido: ráfagas de ruido que se apagan.
      final crackle = lp * math.exp(-t * 9) * (rnd.nextDouble() < 0.3 ? 1.6 : 0.4);
      var v = crackle * 0.8;
      if (n < hit.length) v += hit[n] * 1.2;
      out[n] = _soft(v * 1.2) * (1 - n / len);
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

enum SfxKind { hit, combo, counter, block, parry, ko, wall, round, fight }

/// Un sonido de golpe: tipo, peso (0 flojo, 1 mediano, 2 fuerte) y nivel
/// de combo.
class SfxKey {
  const SfxKey(this.kind, {this.weight = 0, this.level = 0});
  final SfxKind kind;
  final int weight, level;

  @override
  bool operator ==(Object other) =>
      other is SfxKey && other.kind == kind && other.weight == weight && other.level == level;

  @override
  int get hashCode => Object.hash(kind, weight, level);
}
