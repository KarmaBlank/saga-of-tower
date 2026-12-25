import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../combat/domain/combo_physics.dart';
import '../../../app/net_config.dart';
import '../../../app/ui/pixel_ui.dart';
import '../../../netcode/contracts/rollback_transport.dart';
import '../../../netcode/mux/channel_mux.dart';
import '../../../netcode/p2p_webrtc/webrtc_transport.dart';
import '../../combat/domain/roster.dart';
import '../../combat/presentation/match_screen.dart';
import '../../input/data/input_hub.dart';
import '../../replay/data/replay_store.dart';
import '../application/rollback_drivers.dart';

enum _Phase { menu, hosting, joining, connected }

/// Lobby en línea (docs/specs/rollback.md §7): crear sala con código o
/// unirse, elegir personaje y empezar. El host decide el retardo.
/// Física de una partida en línea, la elige el anfitrión con lo que el
/// rival dijo en su saludo: la nueva solo si el rival también la tiene;
/// si no (versión anterior), la de antes, con la que las dos versiones
/// simulan igual y no se desincronizan (docs/specs/rollback.md).
int matchPhysics(int rivalPhysics) =>
    rivalPhysics == ComboPhysics.standard ? ComboPhysics.standard : 0;

/// La física que dice tener un saludo `H|personaje|física` (0 si no la
/// trae: versión anterior).
int helloPhysics(String hello) {
  final p = hello.split('|');
  return p.length > 2 ? int.tryParse(p[2]) ?? 0 : 0;
}

class OnlineLobbyScreen extends StatefulWidget {
  const OnlineLobbyScreen({super.key});

  @override
  State<OnlineLobbyScreen> createState() => _OnlineLobbyScreenState();
}

class _OnlineLobbyScreenState extends State<OnlineLobbyScreen> {
  final InputHub hub = InputHub.instance;
  final _menu = GlobalKey<MenuListState>();
  final _code = TextEditingController();
  final _codeFocus = FocusNode();

  _Phase _phase = _Phase.menu;
  WebRtcTransport? _transport;
  ChannelMux? _mux;
  RollbackTransport? _lobby;
  String? _error;
  String? _roomCode;
  int _char = 0;
  int? _rivalChar;

  /// Física que dice tener el rival en su saludo (`H|personaje|física`);
  /// una versión anterior no la manda: 0.
  int _rivalPhysics = 0;
  int _delay = 2;
  int _gen = 0;
  int _ticks = 0;
  bool _inMatch = false;

  bool get _isHost => _transport?.isHost ?? false;

  @override
  void dispose() {
    unawaited(_transport?.close());
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  Future<void> _host() async {
    setState(() {
      _phase = _Phase.hosting;
      _error = null;
    });
    final t = _transport = WebRtcTransport(createSignaling());
    try {
      final code = await t.host();
      if (!mounted) return;
      setState(() => _roomCode = code);
      await t.ready;
      _connected(t);
    } on NetError catch (e) {
      _fail(e.message);
    }
  }

  Future<void> _join() async {
    final code = _code.text;
    setState(() {
      _phase = _Phase.joining;
      _error = null;
    });
    final t = _transport = WebRtcTransport(createSignaling());
    try {
      await t.join(code);
      _connected(t);
    } on NetError catch (e) {
      _fail(e.message);
    }
  }

  void _connected(WebRtcTransport t) {
    if (!mounted) return;
    _mux = ChannelMux(t);
    _lobby = _mux!.channel('L');
    setState(() => _phase = _Phase.connected);
    _sendHello();
  }

  void _fail(String msg) {
    unawaited(_transport?.close());
    _transport = null;
    if (!mounted) return;
    setState(() {
      _error = msg;
      _phase = _Phase.menu;
      _roomCode = null;
      _rivalChar = null;
      _rivalPhysics = 0;
    });
  }

  void _sendHello() => _lobby?.sendReliable('H|$_char|${ComboPhysics.standard}');

  /// [physics]: la del anfitrión (un anfitrión de antes no la manda: 0).
  void _startMatch(int gen, int hostChar, int clientChar, int delay,
      [int physics = ComboPhysics.standard]) {
    final mux = _mux;
    if (mux == null) return;
    mux.dropOthers({'L', 'G$gen'});
    _inMatch = true;
    final driver = OnlineDriver(
      channel: mux.channel('G$gen'),
      localPlayer: _isHost ? 0 : 1,
      c0: hostChar,
      c1: clientChar,
      inputDelay: delay,
      physics: physics,
      onRematch: () => Navigator.of(context).pop(),
      replays: ReplayStore.instance,
    );
    Navigator.of(context)
        .push(pixelRoute(MatchScreen(driver: driver, onLeave: _leave)))
        .then((_) {
      _inMatch = false;
      _sendHello();
    });
  }

  void _hostStart() {
    final rival = _rivalChar;
    if (!_isHost || rival == null) return;
    _gen++;
    final physics = matchPhysics(_rivalPhysics);
    _lobby?.sendReliable('S|$_gen|$_char|$rival|$_delay|$physics');
    _startMatch(_gen, _char, rival, _delay, physics);
  }

  void _leave() {
    unawaited(_transport?.close());
    _transport = null;
  }

  void _step() {
    hub.poll();
    _ticks++;
    final lobby = _lobby;
    if (lobby != null && !_inMatch) {
      for (final m in lobby.drain()) {
        final p = m.split('|');
        if (p[0] == 'H' && p.length > 1) {
          setState(() {
            _rivalChar = int.tryParse(p[1])?.clamp(0, Roster.all.length - 1);
            _rivalPhysics = helloPhysics(m);
          });
        } else if (p[0] == 'S' && p.length > 4 && !_isHost) {
          final gen = int.parse(p[1]);
          _gen = gen;
          final physics = p.length > 5 ? int.tryParse(p[5]) ?? 0 : 0;
          _startMatch(gen, int.parse(p[2]), int.parse(p[3]), int.parse(p[4]),
              physics.clamp(0, ComboPhysics.all.length - 1));
          return;
        }
      }
      if (_ticks % 60 == 0) _sendHello();
      if (_phase == _Phase.connected && !(_transport?.isOpen ?? false)) {
        _fail('Se perdió la conexión con el rival.');
      }
    }
    if (!_codeFocus.hasFocus) {
      _menu.currentState?.handle(hub);
    } else if (hub.keyPressed(0x00070028)) {
      _codeFocus.unfocus();
      unawaited(_join());
    }
    setState(() {});
  }

  void _back() {
    if (_phase == _Phase.menu) {
      Navigator.of(context).pop();
    } else {
      _fail('Saliste de la sala.');
      setState(() => _error = null);
    }
  }

  int _cycle(int v, int d) => (v + d + Roster.all.length) % Roster.all.length;

  @override
  Widget build(BuildContext context) {
    final items = <MenuItem>[
      MenuItem('Personaje', value: Roster.all[_char].name,
          onLeft: () {
            _char = _cycle(_char, -1);
            _sendHello();
          },
          onRight: () {
            _char = _cycle(_char, 1);
            _sendHello();
          }),
      if (_phase == _Phase.menu) ...[
        MenuItem('Crear sala', onSelect: () => unawaited(_host())),
        MenuItem('Unirse con el código', onSelect: () {
          if (_code.text.trim().length == 5) {
            unawaited(_join());
          } else {
            _codeFocus.requestFocus();
          }
        }),
      ],
      if (_phase == _Phase.menu || (_phase == _Phase.connected && _isHost))
        MenuItem('Retardo de entrada', value: '$_delay cuadros',
            onLeft: () => setState(() => _delay = (_delay - 1).clamp(0, 6)),
            onRight: () => setState(() => _delay = (_delay + 1).clamp(0, 6))),
      if (_phase == _Phase.connected && _isHost)
        MenuItem('¡Empezar!', enabled: _rivalChar != null, onSelect: _hostStart,
            primary: true),
      MenuItem(_phase == _Phase.menu ? 'Volver' : 'Salir de la sala', onSelect: _back),
    ];

    final status = switch (_phase) {
      _Phase.menu => 'Crea una sala y pásale el código a tu rival, o escribe el suyo.',
      _Phase.hosting => _roomCode == null
          ? 'Creando sala…'
          : 'Sala $_roomCode · esperando rival…',
      _Phase.joining => 'Conectando…',
      _Phase.connected => _isHost
          ? (_rivalChar == null
              ? 'Rival conectado. Esperando su elección…'
              : 'Rival: ${Roster.all[_rivalChar!].name}. ¡Empieza cuando quieras!'
                  '${matchPhysics(_rivalPhysics) == 0 ? ' (tiene otra versión: se juega con la física de antes)' : ''}')
          : 'Conectado. Esperando a que el host empiece…'
              '${_rivalChar == null ? '' : ' (Host: ${Roster.all[_rivalChar!].name})'}',
    };

    return FixedStepLoop(
      onStep: _step,
      child: PixelScreen(
        title: 'EN LÍNEA',
        trailing: Text('Rollback · P2P', style: Px.detail()),
        child: PixelPanel(
          padding: PxSpace.lg,
          child: SizedBox(
            width: 640,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (_roomCode != null && _phase != _Phase.menu)
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(_roomCode!, style: Px.display(Px.text)),
                  const SizedBox(width: PxSpace.md),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => Clipboard.setData(ClipboardData(text: _roomCode!)),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 2),
                        decoration: BoxDecoration(
                            color: Px.raised,
                            border: Border.all(color: Px.control, width: 2)),
                        child: Text('Copiar', style: Px.detail(Px.text)),
                      ),
                    ),
                  ),
                ]),
              if (_phase == _Phase.menu)
                Container(
                  width: 320,
                  color: Px.sunken,
                  padding: const EdgeInsets.symmetric(horizontal: PxSpace.md),
                  child: TextField(
                    controller: _code,
                    focusNode: _codeFocus,
                    maxLength: 5,
                    textAlign: TextAlign.center,
                    textCapitalization: TextCapitalization.characters,
                    style: Px.titleStyle(Px.text),
                    cursorColor: Px.gold,
                    decoration: InputDecoration(
                      hintText: 'Código',
                      hintStyle: Px.body(Px.disabled),
                      counterText: '',
                      enabledBorder: const UnderlineInputBorder(
                          borderSide: BorderSide(color: Px.control, width: 2)),
                      focusedBorder: const UnderlineInputBorder(
                          borderSide: BorderSide(color: Px.gold, width: 2)),
                    ),
                  ),
                ),
              const SizedBox(height: PxSpace.md),
              Text(status, textAlign: TextAlign.center, style: Px.detail(Px.text)),
              if (_error != null) ...[
                const SizedBox(height: PxSpace.sm),
                Text(_error!, textAlign: TextAlign.center, style: Px.detail(Px.red)),
              ],
              const SizedBox(height: PxSpace.md),
              MenuList(key: _menu, items: items, width: 560, onBack: _back),
            ]),
          ),
        ),
      ),
    );
  }
}
