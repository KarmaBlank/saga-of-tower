import '../contracts/rollback_transport.dart';

/// Reparte un transporte en canales con etiqueta (docs/specs/rollback.md
/// §4): `L` para el lobby (saludo, elección, revancha) y `G<n>` para la
/// partida número n. Así un paquete atrasado de la partida anterior nunca
/// se mezcla con la revancha.
class ChannelMux {
  ChannelMux(this.inner);

  final RollbackTransport inner;
  final Map<String, List<String>> _queues = {};

  RollbackTransport channel(String tag) => _MuxChannel(this, tag);

  void _pump() {
    for (final m in inner.drain()) {
      final i = m.indexOf('~');
      if (i <= 0) continue;
      (_queues[m.substring(0, i)] ??= []).add(m.substring(i + 1));
    }
  }

  List<String> _drain(String tag) {
    _pump();
    final q = _queues[tag];
    if (q == null || q.isEmpty) return const [];
    final out = [...q];
    q.clear();
    return out;
  }

  /// Olvida lo pendiente de partidas viejas.
  void dropOthers(Set<String> keep) =>
      _queues.removeWhere((k, _) => !keep.contains(k));
}

class _MuxChannel implements RollbackTransport {
  _MuxChannel(this._mux, this._tag);
  final ChannelMux _mux;
  final String _tag;

  @override
  void sendUnreliable(String message) =>
      _mux.inner.sendUnreliable('$_tag~$message');

  @override
  void sendReliable(String message) =>
      _mux.inner.sendReliable('$_tag~$message');

  @override
  List<String> drain() => _mux._drain(_tag);

  @override
  bool get isOpen => _mux.inner.isOpen;

  @override
  Future<void> close() async {}
}
