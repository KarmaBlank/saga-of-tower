import 'dart:typed_data';

import '../../audio/data/audio_engine.dart' show AudioEngine;
import '../../audio/data/hit_sfx.dart';
import '../../audio/domain/mixer.dart';
import '../../combat/domain/match_state.dart';
import '../../combat/domain/simulation.dart';
import '../domain/replay.dart';

/// Recorre un tramo de un replay cuadro por cuadro para pasarlo a video
/// (docs/specs/replays.md §8). No dibuja: entrega cada estado y arma el
/// audio de golpes fuera de línea con los mismos sonidos del juego.
class ReplayVideo {
  ReplayVideo(this.replay, {required this.from, required int to})
      : to = to.clamp(0, replay.frames) {
    if (from < 0 || from >= this.to) {
      throw RangeError('Rango de cuadros vacío: $from..$to');
    }
  }

  final Replay replay;

  /// Primer cuadro que sale en el video (0 = antes del primer paso).
  final int from;

  /// Cuadro después del último (exclusivo).
  final int to;

  /// Cuadros que se dibujan sin guardar antes de [from], para que la
  /// cámara y las estelas lleguen ya asentadas.
  static const int warmup = 30;

  static const int rate = AudioEngine.rate;

  int get frames => to - from;

  /// Muestras de audio del cuadro [n] del video: 22 050 / 60 no es entero,
  /// así que se reparte sin perder ninguna (el total da justo).
  static int samplesFor(int n) => (n + 1) * rate ~/ 60 - n * rate ~/ 60;

  /// Juega el replay hasta [to]. [onFrame] recibe cada cuadro desde
  /// `from - warmup` con `visible` en falso para los de calentamiento.
  /// Devuelve el audio (PCM 16 bits mono a [rate] Hz) de los visibles.
  Future<Int16List> run(
      Future<void> Function(MatchState s, Simulation sim, bool visible) onFrame,
      {bool audio = true}) async {
    final sim = replay.newSimulation();
    final s = MatchState();
    replay.resetState(sim, s);
    final mixer = Mixer(maxVoices: 12);
    final cache = <SfxKey, int>{};
    var nextId = 0;
    final seenHit = [-1000, -1000], seenParry = [-1000, -1000], seenWall = [-1000, -1000], seenRound = [-1];
    final pcm = Int16List(frames * rate ~/ 60 + 1);
    var out = 0;
    for (var n = 0; n < to; n++) {
      final visible = n >= from;
      if (visible || n >= from - warmup) {
        HitSfx.detect(s, seenHit, seenParry, seenWall: seenWall, seenRound: seenRound, (k) {
          if (!visible || !audio) return;
          final id = cache[k] ??= () {
            mixer.register(nextId, HitSfx.samples(k));
            return nextId++;
          }();
          mixer.play(id);
        });
        await onFrame(s, sim, visible);
        if (visible) {
          final chunk = Int16List(samplesFor(n - from));
          mixer.render(chunk);
          pcm.setAll(out, chunk);
          out += chunk.length;
        }
      }
      sim.step(s, replay.inputs0[n], replay.inputs1[n]);
    }
    return Int16List.sublistView(pcm, 0, out);
  }

  /// WAV mono de 16 bits.
  static Uint8List wav(Int16List pcm) {
    final d = ByteData(44 + pcm.length * 2);
    void tag(int o, String t) {
      for (var i = 0; i < 4; i++) {
        d.setUint8(o + i, t.codeUnitAt(i));
      }
    }

    tag(0, 'RIFF');
    d.setUint32(4, 36 + pcm.length * 2, Endian.little);
    tag(8, 'WAVE');
    tag(12, 'fmt ');
    d.setUint32(16, 16, Endian.little);
    d.setUint16(20, 1, Endian.little);
    d.setUint16(22, 1, Endian.little);
    d.setUint32(24, rate, Endian.little);
    d.setUint32(28, rate * 2, Endian.little);
    d.setUint16(32, 2, Endian.little);
    d.setUint16(34, 16, Endian.little);
    tag(36, 'data');
    d.setUint32(40, pcm.length * 2, Endian.little);
    for (var i = 0; i < pcm.length; i++) {
      d.setInt16(44 + i * 2, pcm[i], Endian.little);
    }
    return d.buffer.asUint8List();
  }
}
