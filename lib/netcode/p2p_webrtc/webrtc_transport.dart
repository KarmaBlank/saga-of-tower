import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../contracts/rollback_transport.dart';
import 'signaling_service.dart';

/// Error de conexión con un mensaje listo para mostrar.
class NetError implements Exception {
  const NetError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// [RollbackTransport] P2P por WebRTC (docs/specs/rollback.md §6): dos
/// `RTCDataChannel` entre las dos PCs:
///
/// - `inp`: sin orden y sin reintentos (`maxRetransmits: 0`), como UDP.
///   Las entradas viajan aquí; cada paquete repite las no confirmadas.
/// - `ctl`: ordenado y confiable (lobby, inicio, checksums).
///
/// Firestore solo arma la conexión (SDP + ICE, copiado de Ecos del
/// Tiempo); el juego nunca pasa por él.
class WebRtcTransport implements RollbackTransport {
  WebRtcTransport(this._signaling, {math.Random? random})
      : _random = random ?? math.Random();

  final SignalingService _signaling;
  final math.Random _random;

  static const _config = <String, dynamic>{
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
    ],
  };
  static const codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const joinTimeout = Duration(seconds: 25);

  RTCPeerConnection? _pc;
  RTCDataChannel? _inp, _ctl;
  final List<String> _incoming = [];
  final List<StreamSubscription<Object?>> _subs = [];
  final Completer<void> _ready = Completer<void>();
  String? _code;
  String? _peerId;
  bool _host = false;
  bool _closed = false;

  String? get roomCode => _code;
  bool get isHost => _host;

  /// Se completa cuando los dos canales están abiertos.
  Future<void> get ready => _ready.future;

  // ------------------------------------------------------------------
  // Host
  // ------------------------------------------------------------------

  /// Crea la sala y devuelve su código. La conexión llega sola cuando
  /// alguien se une ([ready]).
  Future<String> host() async {
    _host = true;
    String? code;
    try {
      for (var i = 0; i < 8 && code == null; i++) {
        final c = List.generate(
            5, (_) => codeAlphabet[_random.nextInt(codeAlphabet.length)]).join();
        if (await _signaling.createRoom(c, version: 100)) code = c;
      }
    } on SignalingException catch (e) {
      throw NetError('No se pudo crear la sala: ${e.message}');
    } on Object catch (e) {
      throw NetError('Error de red al crear la sala ($e). ¿Tienes internet?');
    }
    if (code == null) throw const NetError('No se pudo crear la sala.');
    final room = code;
    _code = room;
    _subs.add(_signaling.watchOffers(room).listen((offer) {
      if (_pc != null) return; // 1 contra 1: ya hay rival
      unawaited(_accept(room, offer));
    }, onError: (Object _) {}));
    return room;
  }

  Future<void> _accept(String code, PeerOffer offer) async {
    try {
      final pc = _pc = await createPeerConnection(_config);
      _watchState(pc);
      final ice = _IceQueue(pc);
      _peerId = offer.peerId;
      pc.onIceCandidate = (c) {
        if (c.candidate == null) return;
        unawaited(_signaling
            .addCandidate(code, offer.peerId,
                fromHost: true,
                candidate: Map<String, dynamic>.from(c.toMap() as Map))
            .catchError((Object _) {}));
      };
      pc.onDataChannel = (ch) {
        if (ch.label == 'inp') _attach(ch, reliable: false);
        if (ch.label == 'ctl') _attach(ch, reliable: true);
      };
      await pc.setRemoteDescription(RTCSessionDescription(offer.sdp, offer.type));
      ice.remoteReady();
      final answer = await pc.createAnswer();
      await pc.setLocalDescription(answer);
      await _signaling.publishAnswer(
          code, offer.peerId, answer.sdp ?? '', answer.type ?? 'answer');
      _subs.add(_signaling
          .watchCandidates(code, offer.peerId, fromHost: false)
          .listen(ice.add, onError: (Object _) {}));
    } on Object {
      await _pc?.close();
      _pc = null;
    }
  }

  // ------------------------------------------------------------------
  // Cliente
  // ------------------------------------------------------------------

  Future<void> join(String rawCode) async {
    final code = rawCode.trim().toUpperCase();
    if (code.length != 5) throw const NetError('El código tiene 5 letras.');
    _code = code;
    try {
      if (!await _signaling.roomExists(code)) {
        throw NetError('Sala $code no encontrada. ¿El host sigue esperando?');
      }
    } on NetError {
      rethrow;
    } on Object catch (e) {
      throw NetError('Error de red: $e');
    }
    final pc = _pc = await createPeerConnection(_config);
    _watchState(pc);
    final ice = _IceQueue(pc);
    final pending = <Map<String, dynamic>>[];
    pc.onIceCandidate = (c) {
      if (c.candidate == null) return;
      final m = Map<String, dynamic>.from(c.toMap() as Map);
      final id = _peerId;
      if (id == null) {
        pending.add(m);
      } else {
        unawaited(_signaling
            .addCandidate(code, id, fromHost: false, candidate: m)
            .catchError((Object _) {}));
      }
    };
    _attach(
        await pc.createDataChannel(
            'inp',
            RTCDataChannelInit()
              ..ordered = false
              ..maxRetransmits = 0),
        reliable: false);
    _attach(await pc.createDataChannel('ctl', RTCDataChannelInit()..ordered = true),
        reliable: true);
    try {
      final offer = await pc.createOffer();
      await pc.setLocalDescription(offer);
      final id = _peerId =
          await _signaling.createPeer(code, offer.sdp ?? '', offer.type ?? 'offer');
      for (final m in pending) {
        unawaited(_signaling
            .addCandidate(code, id, fromHost: false, candidate: m)
            .catchError((Object _) {}));
      }
      _subs.add(_signaling.watchAnswer(code, id).listen((a) async {
        if (ice.ready) return;
        await pc.setRemoteDescription(RTCSessionDescription(a.sdp, a.type));
        ice.remoteReady();
      }, onError: (Object _) {}));
      _subs.add(_signaling
          .watchCandidates(code, id, fromHost: true)
          .listen(ice.add, onError: (Object _) {}));
      await ready.timeout(joinTimeout);
    } on Object {
      await close();
      throw NetError('No se pudo conectar a la sala $code (tiempo agotado). '
          'Puede ser la red (NAT estricta) o que el host ya no esté.');
    }
  }

  // ------------------------------------------------------------------
  // Canales
  // ------------------------------------------------------------------

  void _attach(RTCDataChannel ch, {required bool reliable}) {
    if (reliable) {
      _ctl = ch;
    } else {
      _inp = ch;
    }
    ch.onMessage = (m) {
      if (!m.isBinary) _incoming.add(m.text);
    };
    ch.onDataChannelState = (_) => _checkReady();
    _checkReady();
  }

  void _checkReady() {
    final open = RTCDataChannelState.RTCDataChannelOpen;
    if (_inp?.state == open && _ctl?.state == open && !_ready.isCompleted) {
      _ready.complete();
      _stopSignaling();
    }
  }

  void _watchState(RTCPeerConnection pc) {
    pc.onConnectionState = (s) {
      if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          s == RTCPeerConnectionState.RTCPeerConnectionStateClosed ||
          s == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        _closed = true;
      }
    };
  }

  void _stopSignaling() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
    final code = _code, id = _peerId;
    if (code == null) return;
    // Conectados: la sala ya no hace falta.
    unawaited(Future<void>(() async {
      try {
        if (_host) {
          await _signaling.closeRoom(code);
        } else if (id != null) {
          await _signaling.deletePeer(code, id);
        }
      } on Object {
        // lo limpia el TTL
      }
    }));
  }

  @override
  void sendUnreliable(String message) {
    final ch = _inp;
    if (_closed || ch == null) return;
    unawaited(ch.send(RTCDataChannelMessage(message)).catchError((Object _) {}));
  }

  @override
  void sendReliable(String message) {
    final ch = _ctl;
    if (_closed || ch == null) return;
    unawaited(ch.send(RTCDataChannelMessage(message)).catchError((Object _) {}));
  }

  @override
  List<String> drain() {
    if (_incoming.isEmpty) return const [];
    final out = [..._incoming];
    _incoming.clear();
    return out;
  }

  @override
  bool get isOpen => !_closed && _ready.isCompleted;

  @override
  Future<void> close() async {
    if (_closed && _pc == null) return;
    _closed = true;
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    final code = _code;
    try {
      await _inp?.close();
      await _ctl?.close();
      await _pc?.close();
      await _pc?.dispose();
    } on Object {
      // ya cerrado
    }
    _pc = null;
    if (code != null && !_ready.isCompleted) {
      try {
        if (_host) {
          await _signaling.closeRoom(code);
        } else if (_peerId != null) {
          await _signaling.deletePeer(code, _peerId!);
        }
      } on Object {
        // TTL
      }
    }
  }
}

/// Candidatos ICE que llegan antes de la descripción remota.
class _IceQueue {
  _IceQueue(this.pc);
  final RTCPeerConnection pc;
  final _pending = <RTCIceCandidate>[];
  bool ready = false;

  void add(Map<String, dynamic> m) {
    final cand = m['candidate'];
    if (cand is! String) return;
    final idx = m['sdpMLineIndex'];
    final c = RTCIceCandidate(
        cand, m['sdpMid'] as String?, idx is num ? idx.toInt() : null);
    if (ready) {
      unawaited(pc.addCandidate(c).catchError((Object _) {}));
    } else {
      _pending.add(c);
    }
  }

  void remoteReady() {
    ready = true;
    for (final c in _pending) {
      unawaited(pc.addCandidate(c).catchError((Object _) {}));
    }
    _pending.clear();
  }
}
