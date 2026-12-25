import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../domain/match_state.dart';
import 'match_renderer.dart';

/// Cámara del K.O. (docs/specs/animacion.md §Impacto del K.O.). Solo vista:
/// guarda copias de los últimos cuadros y, cuando el K.O. ya es definitivo,
/// los vuelve a mostrar en cámara lenta con acercamiento sobre el que cae y
/// un cuadro de impacto. La simulación sigue a 60 Hz por detrás (el fin de
/// round dura 150 cuadros); al terminar, la vista vuelve al presente.
///
/// En línea solo arranca con el cuadro del K.O. confirmado: un K.O.
/// predicho que el rollback deshace nunca se muestra en cámara lenta.
class KoCinematic {
  // Cubre la cámara lenta entera: el presente va hasta 108 cuadros por
  // delante del cuadro mostrado.
  static const int _ring = 160;
  final List<MatchState?> _saved = List.filled(_ring, null);
  final List<int> _savedFrame = List.filled(_ring, -1);
  final MatchState _mix = MatchState();

  /// Cuadro (s.frame) del K.O. que se está mostrando; null = en vivo.
  int? _ko;

  /// Último K.O. ya mostrado (no se repite).
  int _shown = -1;

  /// Ticks de la vista desde que empezó la cámara lenta.
  int _t = 0;

  /// Quién cae (para el acercamiento).
  int _loser = 0;
  Offset _focus = Offset.zero;

  /// Plan: (desde, hasta, ticks por cuadro), relativo al K.O.
  // La pausa del golpe del K.O. dura 24 cuadros (Simulation): del +6 al
  // +17 el cuerpo ya está todo comprimido y no cambia, así que se salta;
  // del +18 se ve el final de la pausa y la salida volando a ×½.
  static const _newPlan = [(-12, -5, 2), (-4, 5, 4), (18, 40, 2)];

  /// La de antes (la cámara lenta caía dentro de la pausa): solo para los
  /// videos de antes y después.
  static const _oldPlan = [(-12, -5, 2), (-4, 12, 4), (13, 24, 2)];

  KoCinematic({bool legacy = false}) : _plan = legacy ? _oldPlan : _newPlan;
  final List<(int, int, int)> _plan;
  static final int length = [
    for (final (a, b, k) in _newPlan) (b - a + 1) * k,
  ].reduce((x, y) => x + y);

  bool get active => _ko != null;

  /// Copia del estado de cada cuadro simulado (también los que rehace un
  /// rollback: la última copia de cada cuadro es la buena).
  void record(MatchState s) {
    final k = s.frame % _ring;
    (_saved[k] ??= MatchState()).copyFrom(s);
    _savedFrame[k] = s.frame;
  }

  MatchState? _at(int frame) {
    final k = frame % _ring;
    return _savedFrame[k] == frame ? _saved[k] : null;
  }

  /// Cuadro del K.O.: el primero en que alguien quedó sin vida.
  static int? koFrame(MatchState live) {
    if (live.phase != MatchPhase.roundEnd) return null;
    if (live.fighters[0].hp > 0 && live.fighters[1].hp > 0) return null;
    return live.frame - live.phaseFrame;
  }

  /// Qué mostrar este tick: el estado en vivo o uno guardado.
  /// [confirmed]: los estados hasta ese cuadro ya no cambian.
  KoShot next(MatchState live, int confirmed) {
    final ko = _ko;
    if (ko == null) {
      final k = koFrame(live);
      if (k != null && k != _shown && k <= confirmed && _at(k - 12) != null) {
        _ko = k;
        _shown = k;
        _t = 0;
        _loser = live.fighters[0].hp <= 0 ? 0 : 1;
        _focus = Offset.infinite;
        return next(live, confirmed);
      }
      return KoShot(live);
    }
    // El rollback o un nuevo round deshizo el K.O.: volver al presente.
    if (koFrame(live) != ko) {
      _ko = null;
      return KoShot(live);
    }
    var t = _t;
    for (final (a, b, k) in _plan) {
      final n = (b - a + 1) * k;
      if (t < n) {
        final d = a + t ~/ k;
        final s = _at(ko + d);
        _t++;
        if (s == null) break;
        // Entre dos cuadros guardados, las posiciones se interpolan: en la
        // cámara lenta los cuerpos siguen moviéndose, no saltan cada k.
        final sub = (t % k) / k;
        final nx = _at(ko + d + 1);
        var shown = s;
        if (sub > 0 && nx != null) {
          shown = _mix..copyFrom(s);
          for (var i = 0; i < 2; i++) {
            final f = shown.fighters[i], g = nx.fighters[i];
            f.x += ((g.x - f.x) * sub).round();
            f.y += ((g.y - f.y) * sub).round();
          }
        }
        return KoShot(shown,
            zoom: d >= -4,
            flash: d == 0 || d == 1 ? 2 : (d == 2 ? 1 : 0),
            replay: true,
            timeScale: 1 / k,
            sub: sub);
      }
      t -= n;
    }
    _ko = null;
    return KoShot(live);
  }

  /// Centro del acercamiento (pantalla chica): sigue al que cae, suave.
  Offset focus(MatchRenderer r, MatchState s) {
    final f = s.fighters[_loser];
    final p = r.toScreen(f.x, f.y) - const Offset(0, 24);
    _focus = _focus.isInfinite ? p : Offset.lerp(_focus, p, 0.25)!;
    return _focus;
  }

  /// Dibuja la imagen chica escalada a [size] con el acercamiento y el
  /// cuadro de impacto de [shot].
  static void paint(Canvas canvas, Size size, ui.Image img, KoShot shot,
      Offset focus) {
    var src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
    if (shot.zoom) {
      final cw = img.width / 1.5, chh = img.height / 1.5;
      final l = (focus.dx - cw / 2).clamp(0.0, img.width - cw).roundToDouble();
      final t = (focus.dy - chh / 2).clamp(0.0, img.height - chh).roundToDouble();
      src = Rect.fromLTWH(l, t, cw, chh);
    }
    final p = Paint()..filterQuality = FilterQuality.none;
    if (shot.flash == 2) {
      // Cuadro de impacto: negativo en blanco y negro.
      p.colorFilter = const ColorFilter.matrix([
        -0.6, -1.2, -0.2, 0, 255,
        -0.6, -1.2, -0.2, 0, 255,
        -0.6, -1.2, -0.2, 0, 255,
        0, 0, 0, 1, 0,
      ]);
    }
    canvas.drawImageRect(img, src, Offset.zero & size, p);
    if (shot.flash == 1) {
      canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xCCFFFFFF));
    }
  }
}

/// Lo que la vista muestra en un tick.
class KoShot {
  const KoShot(this.state,
      {this.zoom = false,
      this.flash = 0,
      this.replay = false,
      this.timeScale = 1,
      this.sub = 0});

  /// Fracción de cuadro que avanza la vista (1/4 en la cámara lenta) y
  /// posición entre el cuadro mostrado y el siguiente: para que el
  /// renderizador anime entre cuadros.
  final double timeScale, sub;
  final MatchState state;
  final bool zoom;

  /// 0 nada, 1 destello blanco, 2 negativo.
  final int flash;

  /// Es la cámara lenta (sin carteles ni HUD de vida nuevo).
  final bool replay;
}
