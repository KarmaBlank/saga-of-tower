import 'dart:convert';
import 'dart:io' show ZLibCodec;
import 'dart:typed_data';

import '../../combat/domain/match_state.dart';
import '../domain/replay.dart';

/// Formato binario `.sotr` (docs/specs/replays.md §3):
///
/// ```text
/// "SOTR"  u8 formato(=1)
/// str versión · varint fecha · u8 modo · str id P1 · str id P2
/// varint escenario · varint rounds · varint segundos · varint cuenta
/// varint fin de round · u8 entrenamiento · u8 física (formato 2)
/// varint cuadros · varint checksum final
/// u8 compresión (0 nada, 1 zlib) · varint largo · cuerpo
/// ```
///
/// El cuerpo son las entradas de P1 y luego las de P2, por tramos: cantidad
/// de tramos y, por cada uno, (entrada zigzag, cuadros). Una entrada suele
/// repetirse muchos cuadros seguidos, así que una partida entera ocupa unos
/// pocos KB. Enteros en varint (7 bits por byte).
abstract final class ReplayCodec {
  static const List<int> magic = [0x53, 0x4F, 0x54, 0x52]; // SOTR
  /// 2: suma la física de combo. Los de formato 1 se leen con la de
  /// antes (índice 0).
  static const int format = 2;
  static const String extension = '.sotr';

  /// [asFormat]: 1 escribe el formato de antes (sin física; solo para
  /// probar que se sigue leyendo).
  static Uint8List encode(Replay r, {bool compress = true, int asFormat = format}) {
    final w = _Writer();
    magic.forEach(w.u8);
    w.u8(asFormat);
    w.str(r.gameVersion);
    w.varint(r.recordedAt);
    w.u8(r.mode.index);
    w.str(r.characterIds[0]);
    w.str(r.characterIds[1]);
    w.varint(r.stageIndex);
    w.varint(r.rules.roundsToWin);
    w.varint(r.rules.roundSeconds);
    w.varint(r.rules.countdownFrames);
    w.varint(r.rules.roundEndFrames);
    w.u8(r.rules.training ? 1 : 0);
    if (asFormat >= 2) w.u8(r.rules.physics);
    w.varint(r.frames);
    w.varint(r.finalChecksum);

    final body = _Writer();
    _runs(body, r.inputs0);
    _runs(body, r.inputs1);
    final raw = body.bytes();
    final packed = compress ? ZLibCodec(level: 9).encode(raw) : null;
    if (packed != null && packed.length < raw.length) {
      w.u8(1);
      w.varint(packed.length);
      w.raw(packed);
    } else {
      w.u8(0);
      w.varint(raw.length);
      w.raw(raw);
    }
    return w.bytes();
  }

  /// Lanza [FormatException] si el archivo no es un replay válido.
  static Replay decode(Uint8List data) {
    final r = _Reader(data);
    for (final m in magic) {
      if (r.u8() != m) throw const FormatException('No es un replay de Saga of Tower');
    }
    final fmt = r.u8();
    if (fmt != 1 && fmt != format) {
      throw FormatException('Formato de replay $fmt desconocido (este juego lee el $format)');
    }
    final version = r.str();
    final recordedAt = r.varint();
    final modeIndex = r.u8();
    if (modeIndex >= ReplayMode.values.length) {
      throw const FormatException('Modo de replay desconocido');
    }
    final c0 = r.str(), c1 = r.str();
    final stage = r.varint();
    final rules = MatchRules(
      roundsToWin: r.varint(),
      roundSeconds: r.varint(),
      countdownFrames: r.varint(),
      roundEndFrames: r.varint(),
      training: r.u8() != 0,
      physics: fmt >= 2 ? r.u8() : 0,
    );
    final frames = r.varint();
    final checksum = r.varint();
    final compression = r.u8();
    final bodyLen = r.varint();
    var body = r.take(bodyLen);
    if (compression == 1) {
      try {
        body = Uint8List.fromList(ZLibCodec().decode(body));
      } on Object {
        throw const FormatException('Replay dañado (zlib)');
      }
    } else if (compression != 0) {
      throw const FormatException('Compresión de replay desconocida');
    }
    final br = _Reader(body);
    final in0 = _readRuns(br, frames);
    final in1 = _readRuns(br, frames);
    return Replay(
      gameVersion: version,
      recordedAt: recordedAt,
      mode: ReplayMode.values[modeIndex],
      characterIds: [c0, c1],
      stageIndex: stage,
      rules: rules,
      inputs0: in0,
      inputs1: in1,
      finalChecksum: checksum,
    );
  }

  static void _runs(_Writer w, List<int> inputs) {
    final values = <int>[], lengths = <int>[];
    for (final v in inputs) {
      if (values.isNotEmpty && values.last == v) {
        lengths[lengths.length - 1]++;
      } else {
        values.add(v);
        lengths.add(1);
      }
    }
    w.varint(values.length);
    for (var i = 0; i < values.length; i++) {
      w.varint((values[i] << 1) ^ (values[i] >> 63)); // zigzag
      w.varint(lengths[i]);
    }
  }

  static List<int> _readRuns(_Reader r, int frames) {
    final out = Int32List(frames);
    final runs = r.varint();
    var p = 0;
    for (var i = 0; i < runs; i++) {
      final z = r.varint();
      final v = (z >>> 1) ^ -(z & 1);
      final n = r.varint();
      if (n <= 0 || p + n > frames) {
        throw const FormatException('Replay dañado (tramos)');
      }
      out.fillRange(p, p + n, v);
      p += n;
    }
    if (p != frames) throw const FormatException('Replay dañado (faltan cuadros)');
    return out;
  }
}

class _Writer {
  final BytesBuilder _b = BytesBuilder(copy: false);

  void u8(int v) => _b.addByte(v & 0xff);

  void varint(int v) {
    if (v < 0) throw ArgumentError.value(v, 'v', 'varint negativo');
    while (v >= 0x80) {
      _b.addByte((v & 0x7f) | 0x80);
      v >>= 7;
    }
    _b.addByte(v);
  }

  void str(String s) {
    final u = utf8.encode(s);
    varint(u.length);
    _b.add(u);
  }

  void raw(List<int> d) => _b.add(d);

  Uint8List bytes() => _b.toBytes();
}

class _Reader {
  _Reader(this._d);
  final Uint8List _d;
  int _p = 0;

  int u8() {
    if (_p >= _d.length) throw const FormatException('Replay cortado');
    return _d[_p++];
  }

  int varint() {
    var r = 0, s = 0;
    while (true) {
      final x = u8();
      r |= (x & 0x7f) << s;
      if (x < 0x80) return r;
      s += 7;
      if (s > 56) throw const FormatException('Replay dañado (varint)');
    }
  }

  Uint8List take(int n) {
    if (n < 0 || _p + n > _d.length) throw const FormatException('Replay cortado');
    final out = Uint8List.sublistView(_d, _p, _p + n);
    _p += n;
    return out;
  }

  String str() => utf8.decode(take(varint()), allowMalformed: true);
}
