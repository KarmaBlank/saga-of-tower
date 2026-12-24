import 'dart:typed_data';

import '../contracts/rollback_transport.dart';

/// Lo que el rollback necesita del juego: avanzar un cuadro con las dos
/// entradas, guardar/cargar el estado en ranuras y resumirlo. El juego
/// tiene que ser determinista (docs/specs/rollback.md §1).
abstract interface class RollbackGame {
  void advance(int input0, int input1);
  void saveSlot(int slot);
  void loadSlot(int slot);

  /// Checksum del estado guardado en [slot].
  int slotChecksum(int slot);
}

/// Estadísticas para el HUD y el entrenamiento de red.
class RollbackStats {
  int lastRollback = 0;
  int maxRollback = 0;
  int totalRollbackFrames = 0;
  int stalls = 0;
  int skips = 0;
  int rttMs = 0;
  int remoteFrame = 0;
  int? desyncFrame;
  int checksumsOk = 0;
}

/// Sesión de rollback estilo GGPO para 2 jugadores (docs/specs/
/// rollback.md §3):
///
/// - **Retardo de entrada** ([inputDelay] cuadros): la entrada local se
///   aplica unos cuadros después, lo que esconde parte de la latencia.
/// - **Predicción**: si la entrada remota de un cuadro no llegó, se repite
///   la última confirmada.
/// - **Rollback**: cuando llega una entrada que no coincide con lo
///   predicho, se carga el estado de ese cuadro y se re-simula hasta el
///   presente en el mismo tick (invisible para el jugador).
/// - **Sincronía de tiempo**: si una PC va adelantada, se salta algún tick
///   para que ninguna tenga que hacer rollbacks enormes.
/// - **Checksums** cada [checksumEvery] cuadros confirmados para detectar
///   desincronizaciones.
class RollbackSession {
  RollbackSession({
    required this.game,
    required this.transport,
    required this.localPlayer,
    this.inputDelay = 2,
    this.maxRollback = 8,
    int Function()? nowMs,
  }) : _now = nowMs ?? _defaultNow {
    // Los primeros [inputDelay] cuadros no tienen entrada: 0 en ambos
    // lados, ya confirmados.
    _lastLocal = inputDelay - 1;
    _lastRemote = inputDelay - 1;
    _lastRecvMs = _now();
    for (var i = 0; i < _slots; i++) {
      _slotFrame[i] = -1;
    }
  }

  static final Stopwatch _clock = Stopwatch()..start();
  static int _defaultNow() => _clock.elapsedMilliseconds;

  final RollbackGame game;
  final RollbackTransport transport;

  /// 0 o 1.
  final int localPlayer;
  final int inputDelay;
  final int maxRollback;
  final int Function() _now;

  static const int _ring = 256;
  static const int checksumEvery = 30;
  static const int disconnectMs = 5000;

  int get _remote => 1 - localPlayer;
  int get _slots => maxRollback + 2;

  final List<Int32List> _inputs = [Int32List(_ring), Int32List(_ring)];
  final Int32List _usedRemote = Int32List(_ring);
  late final Int32List _slotFrame = Int32List(_slots);

  /// Próximo cuadro a simular (= cuadros simulados).
  int _frame = 0;
  int _lastLocal = 0;

  /// Último cuadro remoto confirmado (todos los anteriores también).
  int _lastRemote = 0;

  /// Último cuadro nuestro que el otro dijo haber recibido.
  int _remoteAck = -1;
  int _firstMismatch = -1;
  int _skipFrames = 0;
  int _lastRecvMs = 0;
  int _ticks = 0;
  int _aheadSum = 0, _remoteAheadSum = 0, _aheadSamples = 0;
  int _remoteAhead = 0;
  int _lastChecked = 0;
  final Map<int, int> _localChecks = {};
  final Map<int, int> _remoteChecks = {};

  final RollbackStats stats = RollbackStats();

  /// Se llama una vez por cuadro, en orden desde el 0, cuando las entradas
  /// de ambos jugadores de ese cuadro ya son definitivas (las del otro
  /// llegaron): nunca con una predicción. Sirve para grabar el replay
  /// (docs/specs/replays.md §2). Asignarlo antes del primer [tick].
  void Function(int frame, int input0, int input1)? onConfirmed;
  int _confirmedOut = 0;

  int get frame => _frame;

  /// Los estados con `frame <=` este valor ya no cambian: salen solo de
  /// entradas definitivas de los dos (la vista lo usa para no mostrar un
  /// K.O. que el rollback podría deshacer).
  int get confirmedFrame =>
      (_lastRemote < _lastLocal ? _lastRemote : _lastLocal) + 1;
  bool get disconnected => _now() - _lastRecvMs > disconnectMs;

  /// Cuadros que esta PC va por delante de la otra (estimado).
  int get framesAhead => _frame - _estimatedRemoteFrame;

  int get _estimatedRemoteFrame =>
      stats.remoteFrame + (stats.rttMs ~/ 2) * 60 ~/ 1000;

  /// Un tick de 60 Hz. Devuelve `true` si el juego avanzó un cuadro
  /// (`false` = espera por sincronía; se dibuja el mismo estado).
  bool tick(int localInput) {
    _ticks++;
    _receive();
    _emitConfirmed();
    if (_firstMismatch >= 0) _rollback();
    _checksums();
    if (_ticks % 30 == 0) _transportPing();

    if (_skipFrames > 0) {
      _skipFrames--;
      stats.skips++;
      _send();
      return false;
    }
    if (_frame - _lastRemote > maxRollback) {
      // Demasiado adelante: esperar las entradas del otro.
      stats.stalls++;
      _send();
      return false;
    }

    _lastLocal++;
    _inputs[localPlayer][_lastLocal % _ring] = localInput;
    _simulate(_frame);
    _frame++;
    _timeSync();
    _send();
    return true;
  }

  int _inputFor(int player, int f) {
    if (player == localPlayer) return _inputs[player][f % _ring];
    if (f <= _lastRemote) return _inputs[player][f % _ring];
    return _inputs[player][_lastRemote % _ring]; // predicción
  }

  void _simulate(int f) {
    final slot = f % _slots;
    game.saveSlot(slot);
    _slotFrame[slot] = f;
    final r = _inputFor(_remote, f);
    _usedRemote[f % _ring] = r;
    final l = _inputFor(localPlayer, f);
    if (localPlayer == 0) {
      game.advance(l, r);
    } else {
      game.advance(r, l);
    }
  }

  void _emitConfirmed() {
    final cb = onConfirmed;
    if (cb == null) return;
    final last = _lastRemote < _lastLocal ? _lastRemote : _lastLocal;
    for (; _confirmedOut <= last; _confirmedOut++) {
      final f = _confirmedOut;
      final l = _inputs[localPlayer][f % _ring];
      final r = _inputs[_remote][f % _ring];
      if (localPlayer == 0) {
        cb(f, l, r);
      } else {
        cb(f, r, l);
      }
    }
  }

  void _rollback() {
    final m = _firstMismatch;
    _firstMismatch = -1;
    final slot = m % _slots;
    if (_slotFrame[slot] != m) {
      // No debería pasar (el stall lo impide): mejor desincronizar que
      // romper.
      stats.desyncFrame ??= m;
      return;
    }
    game.loadSlot(slot);
    for (var f = m; f < _frame; f++) {
      _simulate(f);
    }
    final n = _frame - m;
    stats.lastRollback = n;
    stats.totalRollbackFrames += n;
    if (n > stats.maxRollback) stats.maxRollback = n;
  }

  // ------------------------------------------------------------------
  // Red
  // ------------------------------------------------------------------

  /// I|primerCuadro|ack|miCuadro|adelanto|in,in,...
  void _send() {
    final from = _remoteAck + 1 > _lastLocal - 60 ? _remoteAck + 1 : _lastLocal - 60;
    final start = from < 0 ? 0 : from;
    final b = StringBuffer('I|$start|$_lastRemote|$_frame|$framesAhead|');
    for (var f = start; f <= _lastLocal; f++) {
      if (f > start) b.write(',');
      b.write(_inputs[localPlayer][f % _ring].toRadixString(36));
    }
    transport.sendUnreliable(b.toString());
  }

  void _transportPing() => transport.sendUnreliable('P|${_now()}');

  void _receive() {
    for (final msg in transport.drain()) {
      _lastRecvMs = _now();
      final parts = msg.split('|');
      if (parts.isEmpty) continue;
      try {
        switch (parts[0]) {
          case 'I':
            _onInputs(parts);
          case 'P':
            transport.sendUnreliable('Q|${parts[1]}');
          case 'Q':
            final rtt = _now() - int.parse(parts[1]);
            stats.rttMs = stats.rttMs == 0 ? rtt : (stats.rttMs * 3 + rtt) ~/ 4;
          case 'C':
            final f = int.parse(parts[1]), v = int.parse(parts[2]);
            _remoteChecks[f] = v;
            _compare(f);
        }
      } on FormatException {
        // paquete roto: se ignora (el siguiente repite las entradas)
      } on RangeError {
        // idem
      }
    }
  }

  void _onInputs(List<String> p) {
    final start = int.parse(p[1]);
    final ack = int.parse(p[2]);
    final remoteFrame = int.parse(p[3]);
    _remoteAhead = int.parse(p[4]);
    if (ack > _remoteAck) _remoteAck = ack;
    if (remoteFrame > stats.remoteFrame) stats.remoteFrame = remoteFrame;
    if (p.length < 6 || p[5].isEmpty) return;
    final values = p[5].split(',');
    for (var k = 0; k < values.length; k++) {
      final f = start + k;
      if (f <= _lastRemote) continue;
      if (f != _lastRemote + 1) break; // hueco: llegará en otro paquete
      if (f - _frame >= _ring - 8) break;
      final v = int.parse(values[k], radix: 36);
      _inputs[_remote][f % _ring] = v;
      _lastRemote = f;
      if (f < _frame && v != _usedRemote[f % _ring]) {
        if (_firstMismatch < 0 || f < _firstMismatch) _firstMismatch = f;
      }
    }
  }

  void _timeSync() {
    _aheadSum += framesAhead;
    _remoteAheadSum += _remoteAhead;
    _aheadSamples++;
    if (_aheadSamples < 60) return;
    final diff = (_aheadSum - _remoteAheadSum) ~/ _aheadSamples;
    _aheadSum = 0;
    _remoteAheadSum = 0;
    _aheadSamples = 0;
    if (diff >= 2) _skipFrames = diff ~/ 2 > 4 ? 4 : diff ~/ 2;
  }

  void _checksums() {
    // El estado guardado antes del cuadro X es definitivo si todas las
    // entradas remotas < X están confirmadas y ya se re-simuló.
    final confirmed = _lastRemote + 1 < _frame - 1 ? _lastRemote + 1 : _frame - 1;
    var x = (_lastChecked ~/ checksumEvery + 1) * checksumEvery;
    for (; x <= confirmed; x += checksumEvery) {
      final slot = x % _slots;
      if (_slotFrame[slot] != x) continue; // ya se pisó: se salta
      final cs = game.slotChecksum(slot);
      _localChecks[x] = cs;
      transport.sendReliable('C|$x|$cs');
      _compare(x);
      _lastChecked = x;
    }
    if (confirmed > _lastChecked + checksumEvery * 2) {
      _lastChecked = confirmed - confirmed % checksumEvery;
    }
    // Limpieza.
    if (_localChecks.length > 64) {
      final keep = _lastChecked - checksumEvery * 40;
      _localChecks.removeWhere((k, _) => k < keep);
      _remoteChecks.removeWhere((k, _) => k < keep);
    }
  }

  void _compare(int f) {
    final a = _localChecks[f], b = _remoteChecks[f];
    if (a == null || b == null) return;
    if (a == b) {
      stats.checksumsOk++;
    } else {
      stats.desyncFrame ??= f;
    }
  }
}
