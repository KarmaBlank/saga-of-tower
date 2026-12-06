import '../../../netcode/loopback/loopback_transport.dart';
import '../../../netcode/rollback/rollback_session.dart';
import '../../combat/application/match_driver.dart';
import '../../combat/domain/match_state.dart';
import '../../combat/domain/simulation.dart';
import '../../input/data/input_hub.dart';
import '../../training/domain/dummy.dart';
import '../../../netcode/contracts/rollback_transport.dart';
import '../data/match_rollback_game.dart';

/// Texto de red común.
String netStatus(RollbackSession s) {
  final st = s.stats;
  final b = StringBuffer('PING ${st.rttMs} ms · ROLLBACK ${st.lastRollback} '
      '(máx ${st.maxRollback}) · DELAY ${s.inputDelay}');
  if (st.desyncFrame != null) b.write(' · ¡DESYNC en ${st.desyncFrame}!');
  if (s.disconnected) b.write(' · SIN CONEXIÓN');
  return b.toString();
}

/// «Simulador de red»: tu partida corre por un rollback real contra una
/// segunda PC simulada en memoria (la CPU) con la latencia y pérdida que
/// elijas. Sirve para sentir y probar el netcode sin otra PC.
class NetSimDriver extends MatchDriver {
  NetSimDriver({required int c0, required int c1, required this.conditions,
      this.inputDelay = 2}) {
    _build(c0, c1);
  }

  final NetConditions conditions;
  final int inputDelay;
  int _ms = 0;
  int _ticks = 0;
  late Simulation _simA;
  late MatchState _a;
  late MatchState _b;
  late RollbackSession _sa, _sb;
  final DummyBrain _cpu = DummyBrain()..stance = DummyStance.cpu;

  void _build(int c0, int c1) {
    final (ta, tb) = LoopbackTransport.pair(
        conditions: conditions, nowMs: () => _ms, seed: 99);
    _simA = Simulation();
    final simB = Simulation();
    _a = MatchState();
    _b = MatchState();
    _simA.reset(_a, c0, c1);
    simB.reset(_b, c0, c1);
    _sa = RollbackSession(game: MatchRollbackGame(_simA, _a), transport: ta,
        localPlayer: 0, inputDelay: inputDelay, nowMs: () => _ms);
    _sb = RollbackSession(game: MatchRollbackGame(simB, _b), transport: tb,
        localPlayer: 1, inputDelay: inputDelay, nowMs: () => _ms);
  }

  @override
  Simulation get sim => _simA;
  @override
  MatchState get state => _a;
  @override
  String get modeName => 'SIMULADOR DE RED';
  @override
  bool get canFreeze => false;

  @override
  String get status => netStatus(_sa);

  @override
  void tick(InputHub hub) {
    _ticks++;
    _ms = _ticks * 1000 ~/ 60;
    _sa.tick(hub.read(0));
    _sb.tick(_cpu.cpuInput(_b, 1));
  }

  @override
  void restart() => _build(_a.characters[0], _a.characters[1]);
}

/// Partida en línea real: una sesión de rollback sobre WebRTC.
class OnlineDriver extends MatchDriver {
  OnlineDriver({
    required RollbackTransport channel,
    required this.localPlayer,
    required int c0,
    required int c1,
    required this.inputDelay,
    this.onRematch,
  }) {
    _sim.reset(_state, c0, c1);
    _session = RollbackSession(
        game: MatchRollbackGame(_sim, _state),
        transport: channel,
        localPlayer: localPlayer,
        inputDelay: inputDelay);
  }

  final int localPlayer;
  final int inputDelay;
  final Simulation _sim = Simulation();
  final MatchState _state = MatchState();
  late final RollbackSession _session;

  /// La revancha la arma el lobby (nueva sesión, nuevo canal).
  final void Function()? onRematch;

  /// Pausa abierta: se manda entrada neutra (la partida sigue).
  bool menuOpen = false;

  RollbackSession get session => _session;

  @override
  Simulation get sim => _sim;
  @override
  MatchState get state => _state;
  @override
  String get modeName => 'EN LÍNEA';
  @override
  bool get canFreeze => false;
  @override
  String get status => netStatus(_session);

  @override
  void tick(InputHub hub) {
    // Siempre se lee con el mando del P1 local (la red decide el lado).
    _session.tick(menuOpen ? 0 : hub.read(0));
  }

  @override
  void restart() => onRematch?.call();
}
