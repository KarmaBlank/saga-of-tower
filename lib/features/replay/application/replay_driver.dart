import '../../../app/app_version.dart';
import '../../combat/application/match_driver.dart';
import '../../combat/domain/input.dart';
import '../../combat/domain/match_state.dart';
import '../../combat/domain/simulation.dart';
import '../../input/data/input_hub.dart';
import '../domain/replay.dart';

/// Reproduce un replay con la simulación de siempre: la pantalla de
/// partida lo dibuja igual que una partida en vivo
/// (docs/specs/replays.md §5).
///
/// Controles (cualquier mando o teclado):
/// - débil / Espacio: pausa y sigue;
/// - fuerte / flecha derecha: avanza un cuadro (y queda en pausa);
/// - especial / 1 2 3: velocidad ×0,5 / ×1 / ×2;
/// - Start: menú (velocidad, desde el principio, salir).
class ReplayDriver extends MatchDriver {
  ReplayDriver(this.replay, {this.currentVersion = appVersion})
      : sim = replay.newSimulation() {
    restart();
  }

  final Replay replay;
  final String currentVersion;

  @override
  final Simulation sim;
  @override
  final MatchState state = MatchState();

  /// Próximo cuadro a jugar (= cuadros jugados).
  int cursor = 0;
  bool paused = false;

  /// 0 = ×0,5, 1 = ×1, 2 = ×2.
  int speed = 1;
  static const speedLabels = ['x0.5', 'x1', 'x2'];

  /// Al llegar al final: ¿el estado dio el mismo checksum que al grabar?
  bool? matches;
  int _half = 0;
  final List<int> _prevPad = [0, 0];

  bool get ended => cursor >= replay.frames;

  /// El replay es de otra versión: la simulación pudo cambiar.
  bool get versionMismatch => replay.gameVersion != currentVersion;

  @override
  String get modeName => 'REPLAY';

  @override
  String get status {
    String time(int frames) {
      final s = frames ~/ 60;
      return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
    }

    final b = StringBuffer('REPLAY ${paused ? 'PAUSA' : speedLabels[speed]} · '
        '${time(cursor)} / ${time(replay.frames)}');
    if (ended) b.write(' · FIN');
    b.write(' · D pausa · F cuadro · E velocidad');
    if (versionMismatch) {
      b.write(' · ¡Grabado en v${replay.gameVersion}: puede no verse igual!');
    }
    if (matches == false) b.write(' · NO COINCIDE CON LA GRABACIÓN');
    return b.toString();
  }

  void togglePause() => paused = !paused;
  void cycleSpeed(int delta) => speed = (speed + delta + 3) % 3;

  /// Un cuadro adelante (queda en pausa).
  void stepFrame() {
    paused = true;
    _advance();
  }

  @override
  void tick(InputHub hub) {
    _controls(hub);
    if (paused) return;
    switch (speed) {
      case 0:
        if ((_half++).isOdd) _advance();
      case 1:
        _advance();
      default:
        _advance();
        _advance();
    }
  }

  void _controls(InputHub hub) {
    var pressed = 0;
    for (var p = 0; p < 2; p++) {
      final now = hub.read(p);
      pressed |= now & ~_prevPad[p];
      _prevPad[p] = now;
    }
    if (pressed & Btn.weak != 0 || hub.keyPressed(0x0007002c)) togglePause();
    if (pressed & Btn.strong != 0 || hub.keyPressed(0x0007004f)) stepFrame();
    if (pressed & Btn.special != 0) cycleSpeed(1);
    if (hub.keyPressed(0x0007001e)) speed = 0;
    if (hub.keyPressed(0x0007001f)) speed = 1;
    if (hub.keyPressed(0x00070020)) speed = 2;
  }

  void _advance() {
    if (ended) return;
    sim.step(state, replay.inputs0[cursor], replay.inputs1[cursor]);
    cursor++;
    if (ended) matches = state.checksum() == replay.finalChecksum;
  }

  /// Corre el replay entero de una (pruebas): devuelve el checksum final.
  int runToEnd() {
    while (!ended) {
      _advance();
    }
    return state.checksum();
  }

  /// Desde el principio.
  @override
  void restart() {
    replay.resetState(sim, state);
    cursor = 0;
    matches = null;
    _half = 0;
  }
}
