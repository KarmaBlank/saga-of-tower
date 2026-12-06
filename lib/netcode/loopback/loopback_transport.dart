import 'dart:math' as math;

import '../contracts/rollback_transport.dart';

/// Condiciones de la red simulada.
class NetConditions {
  const NetConditions({this.latencyMs = 0, this.jitterMs = 0, this.lossPct = 0});

  /// Ida (un sentido).
  final int latencyMs;
  final int jitterMs;

  /// % de paquetes no confiables perdidos.
  final int lossPct;

  static const presets = <String, NetConditions>{
    'Perfecta (LAN)': NetConditions(),
    'Buena (40 ms ping)': NetConditions(latencyMs: 20, jitterMs: 4),
    'Media (100 ms ping)': NetConditions(latencyMs: 50, jitterMs: 10, lossPct: 2),
    'Mala (160 ms ping, 5 % pérdida)':
        NetConditions(latencyMs: 80, jitterMs: 25, lossPct: 5),
  };
}

class _Packet {
  _Packet(this.at, this.seq, this.text);
  final int at;
  final int seq;
  final String text;
}

/// Dos extremos conectados en memoria con latencia, jitter y pérdida
/// simulados (docs/specs/rollback.md §5). Sirve para las pruebas y para
/// el «Simulador de red» del menú: probar el rollback sin otra PC.
class LoopbackTransport implements RollbackTransport {
  LoopbackTransport._(this._now, this._random, this.conditions);

  /// Crea los dos extremos conectados.
  static (LoopbackTransport, LoopbackTransport) pair({
    NetConditions conditions = const NetConditions(),
    required int Function() nowMs,
    int seed = 1,
  }) {
    final rnd = math.Random(seed);
    final a = LoopbackTransport._(nowMs, rnd, conditions);
    final b = LoopbackTransport._(nowMs, rnd, conditions);
    a._peer = b;
    b._peer = a;
    return (a, b);
  }

  final int Function() _now;
  final math.Random _random;
  NetConditions conditions;
  late LoopbackTransport _peer;
  final List<_Packet> _queue = [];
  int _seq = 0;
  int _lastReliableAt = 0;
  bool _open = true;

  int _delay() {
    final j = conditions.jitterMs;
    return conditions.latencyMs + (j == 0 ? 0 : _random.nextInt(j * 2 + 1) - j);
  }

  @override
  void sendUnreliable(String message) {
    if (!_open) return;
    if (conditions.lossPct > 0 && _random.nextInt(100) < conditions.lossPct) {
      return;
    }
    _peer._queue.add(_Packet(_now() + _delay(), _seq++, message));
  }

  @override
  void sendReliable(String message) {
    if (!_open) return;
    // En orden: nunca antes que el confiable anterior.
    var at = _now() + _delay();
    if (at < _lastReliableAt) at = _lastReliableAt;
    _lastReliableAt = at;
    _peer._queue.add(_Packet(at, _seq++, message));
  }

  @override
  List<String> drain() {
    final now = _now();
    final ready = _queue.where((p) => p.at <= now).toList()
      ..sort((a, b) => a.at != b.at ? a.at - b.at : a.seq - b.seq);
    _queue.removeWhere((p) => p.at <= now);
    return [for (final p in ready) p.text];
  }

  @override
  bool get isOpen => _open;

  @override
  Future<void> close() async => _open = false;
}
