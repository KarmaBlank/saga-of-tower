import 'dart:math' as math;

import '../../../core/fixed/fx.dart';
import '../../audio/data/floor_sfx.dart';
import '../domain/fighter_state.dart';
import '../domain/match_state.dart';
import 'ko_cinematic.dart';

/// La torre (docs/specs/animacion.md §5.2). Solo vista: cuando un round
/// termina por K.O., el piso se rompe y los dos caen al piso de abajo en
/// el tiempo que ya hay entre rounds (fin de round + cuenta regresiva).
/// Por tiempo, el piso solo se agrieta. Todo sale del estado (el cuadro
/// del K.O. y el round): la simulación y el rollback no cambian.
///
/// En línea solo arranca con el K.O. confirmado (como [KoCinematic]); si
/// la vista vuelve antes del K.O. (replay rebobinado), se deshace.
class FloorBreak {
  /// Distancia entre pisos (px del mundo).
  static const double drop = 270;
  /// El piso se rompe cuando el que pierde (todos los que pierden, en el
  /// doble K.O.) cae al piso tras el K.O.: un solo impacto y un solo
  /// sonido. Si no cayó en [breakDeadline] cuadros del fin de round, se
  /// rompe igual. Grieta [crackTicks] (temblor), caída [fallTicks] y
  /// aterrizaje [landTicks]: 1,4 s. Aterrizan en los lugares de salida
  /// del round siguiente y, si falta para la cuenta, esperan ahí (el que
  /// perdió, tirado).
  static const int crackTicks = 4, fallTicks = 66, landTicks = 14,
      breakDeadline = 110;

  FloorBreak({this.spawnX = 80});

  /// Distancia al centro de los lugares de salida (`StageDef.spawnX`).
  final int spawnX;

  /// Último round: más corto, para que el que pierde se vaya por el hueco
  /// antes de la pantalla de resultados (el fin de round dura 150).
  static const int finalCrackTicks = 4, finalFallTicks = 30;
  int get _crackN => _final ? finalCrackTicks : crackTicks;
  int get _fallN => _final ? finalFallTicks : fallTicks;

  /// Cuántos escenarios distintos hay: azotea y biblioteca, alternados.
  static const int skins = 2;

  /// K.O. que ya rompieron el piso (cuadro del K.O.).
  final List<int> _breaks = [];

  int? _k;
  _Phase _phase = _Phase.idle;
  int _t = 0;
  bool _final = false;
  List<int> _fallers = const [];
  MatchState? _start;
  double _holeL = 0, _holeR = 0, _impactX = 0;
  int _lastFrame = -1;

  /// Pedazos de piso: x, y, vx, vy, ancho, alto, ángulo, giro (mundo de
  /// arriba: y = 0 es el piso que se rompe).
  final List<List<double>> rocks = [];

  /// Polvo: x, y, radio, edad, vida.
  final List<List<double>> dust = [];

  bool get active => _phase != _Phase.idle;

  /// Escenario del round en que va [live] (0 azotea, 1 biblioteca, ...).
  int skinAt(MatchState live, MatchRules rules) {
    var n = 0;
    for (final k in _breaks) {
      if (live.frame >= k + rules.roundEndFrames) n++;
    }
    return n % skins;
  }

  /// Qué mostrar este tick. [waiting]: la cámara del K.O. todavía está
  /// mostrando la cámara lenta (la rotura viene después).
  FloorShot next(MatchState live, int confirmed, MatchRules rules, {bool waiting = false}) {
    // Rebobinado (replay o reinicio): se olvida lo que quedó adelante.
    if (live.frame < _lastFrame) {
      _breaks.removeWhere((k) => k >= live.frame);
      if (_k != null && _k! >= live.frame) _reset();
    }
    _lastFrame = live.frame;
    final skin = skinAt(live, rules);
    final events = <FloorSfx>[];

    if (_phase == _Phase.idle) {
      final k = KoCinematic.koFrame(live);
      if (k != null && !waiting && k <= confirmed && !_breaks.contains(k) &&
          _landed(live, k)) {
        _begin(live, k, rules);
        events.add(FloorSfx.crash);
      } else {
        // Por tiempo: el piso se agrieta y aguanta.
        if (live.phase == MatchPhase.roundEnd && k == null) {
          final mid = (live.fighters[0].x + live.fighters[1].x) / 2 / fx;
          final g = ((live.phaseFrame - 6) / 30).clamp(0.0, 0.7);
          if (live.phaseFrame == 6) events.add(FloorSfx.crack);
          return FloorShot(skin: skin, crackX: mid, crack: g, crackSeed: live.frame - live.phaseFrame,
              events: events);
        }
        return FloorShot(skin: skin);
      }
    }
    _t++;
    _step();
    final top = _skinBefore(rules);
    switch (_phase) {
      case _Phase.crack:
        if (_t == 1) _burst(_impactX, 6, 0);
        if (_t >= _crackN) {
          _phase = _Phase.fall;
          _t = 0;
          _shatter();
          events.add(FloorSfx.fall);
        }
        return FloorShot(skin: top, mode: FloorMode.crack, crackX: _impactX,
            crack: math.min(1.0, 0.35 + _t / _crackN), crackSeed: _k!,
            shake: _t > _crackN - 5 ? 1 : 0, events: events, owner: this);
      case _Phase.fall:
        final p = math.min(1.0, _t / _fallN);
        final fake = _fallState(live, p, rules);
        if (_t >= _fallN) {
          if (_final) {
            // Último round: el que pierde se fue por el hueco; el ganador
            // queda arriba hasta la pantalla de resultados.
            _phase = _Phase.gone;
          } else {
            _phase = _Phase.land;
            _t = 0;
            _landDust(live);
            events.add(FloorSfx.land);
          }
        }
        return FloorShot(skin: top, bottom: (top + 1) % skins, mode: FloorMode.fall, state: fake,
            fallP: _ease(p), follow: !_final, spinners: _fallers, camEndX: 0, holeL: _holeL, holeR: _holeR,
            crackX: _impactX, crack: 1, crackSeed: _k!, events: events, owner: this);
      case _Phase.gone:
        if (live.phase == MatchPhase.countdown || live.phase == MatchPhase.fight) {
          _reset();
          return FloorShot(skin: skin);
        }
        return FloorShot(skin: top, bottom: (top + 1) % skins, mode: FloorMode.fall,
            state: _fallState(live, 1, rules), fallP: 1, follow: false, camEndX: 0,
            spinners: _fallers,
            holeL: _holeL, holeR: _holeR, crackX: _impactX, crack: 1, crackSeed: _k!, owner: this);
      case _Phase.land:
        // Ya en la cuenta: la simulación los puso en su lugar.
        if (live.phase != MatchPhase.roundEnd && _t >= landTicks) {
          _reset();
          return FloorShot(skin: skin);
        }
        final s = live.copy();
        for (final i in [0, 1]) {
          final f = s.fighters[i];
          final lost = _fallers.contains(i);
          if (live.phase == MatchPhase.roundEnd) {
            // Todavía no empieza la cuenta: esperan en los lugares de
            // salida del piso de abajo (el que perdió, tirado).
            f
              ..x = (i == 0 ? -spawnX : spawnX) * fx
              ..y = 0
              ..vx = 0
              ..vy = 0
              ..lvx = 0
              ..lvy = 0
              ..hitlag = 0
              ..facing = i == 0 ? 1 : -1
              ..grounded = true
              ..act = lost ? Act.ko : (_t < landTicks ? Act.land : Act.idle)
              ..actFrame = lost ? 40 + _t : _t
              ..timer = landTicks;
          } else {
            f
              ..act = Act.land
              ..actFrame = _t
              ..grounded = true;
          }
        }
        return FloorShot(skin: (top + 1) % skins, mode: FloorMode.land, state: s,
            camEndX: 0, shake: _t < 5 ? 1 : 0, events: events, owner: this);
      case _Phase.idle:
        return FloorShot(skin: skin);
    }
  }

  int _skinBefore(MatchRules rules) {
    final i = _breaks.indexOf(_k!);
    return i % skins;
  }

  /// ¿Ya cayó al piso el que pierde? (Salió volando con el golpe: se
  /// espera a que termine la pausa del impacto.)
  bool _landed(MatchState live, int k) {
    if (live.phaseFrame >= breakDeadline) return true;
    if (live.frame < k + 26) return false;
    for (final f in live.fighters) {
      if (f.hp <= 0 && !f.grounded) return false;
    }
    return true;
  }

  void _begin(MatchState live, int k, MatchRules rules) {
    _k = k;
    _breaks.add(k);
    _phase = _Phase.crack;
    _t = 0;
    _fallers = [for (final i in [0, 1]) if (live.fighters[i].hp <= 0) i];
    final w = live.roundWinner;
    _final = w != 2
        ? live.fighters[w].rounds >= rules.roundsToWin
        : live.fighters.any((f) => f.rounds >= rules.roundsToWin);
    final xs = [for (final f in live.fighters) f.x / fx];
    _impactX = xs[_fallers.first];
    // Último round: solo se abre bajo el que pierde (el ganador queda).
    final span = _final ? [for (final i in _fallers) xs[i]] : xs;
    _holeL = span.reduce(math.min) - 30;
    _holeR = span.reduce(math.max) + 30;
    rocks.clear();
    dust.clear();
    _start = null;
  }

  void _reset() {
    _phase = _Phase.idle;
    _k = null;
    _start = null;
    rocks.clear();
    dust.clear();
  }

  static double _ease(double p) => math.pow(p, 1.7).toDouble();


  /// Los luchadores cayendo: el que pierde primero y dando vueltas, el
  /// ganador parado. Aterrizan donde empieza el round siguiente.
  MatchState _fallState(MatchState live, double p, MatchRules rules) {
    final start = _start ??= live.copy();
    final s = (live.phase == MatchPhase.roundEnd || live.phase == MatchPhase.gameOver
            ? live
            : start)
        .copy()
      ..frame = live.frame;
    for (final i in [0, 1]) {
      final falls = !_final || _fallers.contains(i);
      final f = s.fighters[i];
      final f0 = start.fighters[i];
      if (!falls) {
        f
          ..x = f0.x
          ..y = 0;
        continue;
      }
      final loser = _fallers.contains(i);
      final lag = loser ? 0.0 : 0.08;
      final q = _ease(((p - lag) / (1 - lag)).clamp(0.0, 1.0));
      final tx = (i == 0 ? -spawnX : spawnX) * fx;
      // El que pierde cae tirado como quedó (el renderizador lo hace girar
      // con [FloorShot.spinners]); el ganador cae parado.
      f
        ..grounded = false
        ..act = loser ? Act.ko : Act.air
        ..tumble = false
        ..actFrame = loser ? 40 + _t : 30 + _t
        ..hitlag = 0
        ..hitstunLeft = 0
        ..vx = 0
        ..vy = -6000
        ..lvx = 0
        ..lvy = 0
        ..facing = i == 0 ? 1 : -1
        ..x = (f0.x + (tx - f0.x) * q).round()
        ..y = (f0.y * (1 - q) - drop * q * fx).round();
    }
    return s;
  }

  // ------------------------------------------------------------ partículas

  void _burst(double x, int n, double y) {
    final r = math.Random(_k! + n);
    for (var k = 0; k < n; k++) {
      dust.add([x + r.nextDouble() * 30 - 15, y + r.nextDouble() * 3, 3 + r.nextDouble() * 3,
          0, 18 + r.nextDouble() * 12]);
    }
  }

  void _shatter() {
    final r = math.Random(_k!);
    // Losas grandes que caen con ellos, y cascotes chicos.
    var x = _holeL;
    while (x < _holeR) {
      final w = 10.0 + r.nextInt(14);
      rocks.add([x + w / 2, -4 - r.nextDouble() * 6, (x + w / 2 - _impactX) * 0.012 + r.nextDouble() * 0.4 - 0.2,
          0.6 + r.nextDouble() * 0.9, w, 7 + r.nextDouble() * 6, 0, r.nextDouble() * 0.08 - 0.04]);
      x += w + 1;
    }
    for (var k = 0; k < 14; k++) {
      final x = _holeL + r.nextDouble() * (_holeR - _holeL);
      rocks.add([x, -2 - r.nextDouble() * 8, r.nextDouble() * 1.6 - 0.8, 1 + r.nextDouble() * 1.6,
          2 + r.nextDouble() * 3, 2 + r.nextDouble() * 2, 0, r.nextDouble() * 0.3 - 0.15]);
    }
    _burst(_holeL + 6, 3, 0);
    _burst(_holeR - 6, 3, 0);
  }

  void _landDust(MatchState live) {
    for (final f in live.fighters) {
      final r = math.Random(f.x);
      for (var k = 0; k < 5; k++) {
        dust.add([f.x / fx + r.nextDouble() * 24 - 12, -drop + r.nextDouble() * 2,
            3 + r.nextDouble() * 2, 0, 16 + r.nextDouble() * 10]);
      }
    }
  }

  void _step() {
    for (final p in rocks) {
      p[0] += p[2];
      p[1] -= p[3];
      p[3] += 0.13; // gravedad (px/tick²): llegan abajo con ellos
      p[6] += p[7];
      if (p[1] < -drop + p[5] / 2) {
        p[1] = -drop + p[5] / 2;
        p[3] = 0;
        p[2] *= 0.6;
        p[7] = 0;
      }
    }
    for (final d in dust) {
      d[3] += 1;
      d[2] += 0.2;
      d[1] += 0.12;
    }
    dust.removeWhere((d) => d[3] > d[4]);
  }
}

enum _Phase { idle, crack, fall, land, gone }

enum FloorMode { none, crack, fall, land }

/// Lo que la vista dibuja de la torre en un tick.
class FloorShot {
  const FloorShot({
    required this.skin,
    this.bottom = 1,
    this.mode = FloorMode.none,
    this.state,
    this.fallP = 0,
    this.follow = true,
    this.camEndX = 0,
    this.holeL = 0,
    this.holeR = 0,
    this.crackX = 0,
    this.crack = 0,
    this.crackSeed = 0,
    this.shake = 0,
    this.events = const [],
    this.owner,
    this.spinners = const [],
  });

  /// Escenario de arriba (o el único, fuera de la caída).
  final int skin;

  /// Escenario de abajo (caída).
  final int bottom;
  final FloorMode mode;

  /// Estado a dibujar en vez del de la partida (caída y aterrizaje).
  final MatchState? state;

  /// Avance de la caída (0..1, con aceleración).
  final double fallP;

  /// La cámara baja con ellos (último round: se queda arriba).
  final bool follow;
  final double camEndX;
  final double holeL, holeR;

  /// Grietas: centro (x del mundo), cuánto crecieron (0..1) y semilla.
  final double crackX, crack;
  final int crackSeed;
  final int shake;
  final List<FloorSfx> events;
  final FloorBreak? owner;

  /// Los que caen girando (los que perdieron), con [fallP].
  final List<int> spinners;

  List<List<double>> get rocks => owner?.rocks ?? const [];
  List<List<double>> get dust => owner?.dust ?? const [];
}
