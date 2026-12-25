import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../core/fixed/fx.dart';
import '../domain/character.dart';
import '../domain/fighter_state.dart';
import '../domain/match_state.dart';
import '../domain/move.dart';
import '../domain/roster.dart';
import '../domain/simulation.dart';
import 'floor_break.dart';
import 'floor_library.dart';
import '../domain/stage.dart';
import 'body_motion.dart';
import 'stick_rig.dart';
import '../../../app/ui/tower_night.dart';

/// Colores de cada jugador (P1 cálido, P2 frío).
class PlayerPalette {
  const PlayerPalette(this.main, this.dark, this.light);
  final Color main, dark, light;

  static const p1 = PlayerPalette(
    Color(0xFFF2603F),
    Color(0xFF9E3322),
    Color(0xFFFFB199),
  );
  static const p2 = PlayerPalette(
    Color(0xFF3F8EF2),
    Color(0xFF22509E),
    Color(0xFF99C8FF),
  );
  static const of = [p1, p2];

  /// Color propio de cada personaje (docs/specs/animacion.md §Identidad).
  /// El color del jugador (P1 naranja, P2 azul) queda en la marca sobre la
  /// cabeza y en el HUD.
  static const byCharacter = {
    'kael': PlayerPalette(Color(0xFFE8443A), Color(0xFF8A1F28), Color(0xFFFFA090)),
    'brisa': PlayerPalette(Color(0xFF2FD8B0), Color(0xFF137A70), Color(0xFFB0FFE8)),
    'pompa': PlayerPalette(Color(0xFFFF7CC6), Color(0xFFA03C7C), Color(0xFFFFC8E8)),
    'bruno': PlayerPalette(Color(0xFFF0982C), Color(0xFF8C4A14), Color(0xFFFFD890)),
    'hollin': PlayerPalette(Color(0xFF9CC43C), Color(0xFF4E6B1E), Color(0xFFDCF4A0)),
    'acero': PlayerPalette(Color(0xFFBCD8F4), Color(0xFF5A7896), Color(0xFFFFFFFF)),
  };

  /// Paleta con que se dibuja al luchador [i]. Espejo (mismo personaje):
  /// el P2 va en el tono claro, para no confundirlos.
  static PlayerPalette fighter(MatchState s, int i) {
    final ch = Roster.all[s.characters[i]];
    final pal = byCharacter[ch.id] ?? of[i];
    if (i == 1 && s.characters[0] == s.characters[1]) {
      return PlayerPalette(pal.light, pal.main, const Color(0xFFFFFFFF));
    }
    return pal;
  }
}

class RenderOptions {
  bool showBoxes = false;

  /// Fondo liso (para revisar animaciones en las tiras).
  bool plain = false;

  /// Trayectoria de lanzamiento (entrenamiento): se ve el efecto del DI.
  bool showTrajectory = false;

  /// Identidad: color por personaje, contorno oscuro, marca de jugador y
  /// estela más fuerte. Apagada = colores de jugador (tiras de animación).
  bool identity = true;

  /// Tras un K.O., la cámara sigue al que cae (clips verticales: en 135 px
  /// de ancho no entran los dos).
  bool followKo = false;

  /// Movimiento secundario (body_motion.dart: inercia, golpe con
  /// dirección, estirón) y destello del golpe chico con dirección.
  /// Apagado = la animación anterior (videos de antes y después).
  bool motion = true;
}

/// Dibuja la partida en una imagen chica (pixel art real: 320×180, sin
/// suavizado) que luego se escala por un entero (×6 = 1920×1080).
/// Cámara de juego de pelea clásico (docs/specs/animacion.md §Cámara):
/// cercana, sigue el punto medio de los luchadores sin pasar las paredes
/// y sube cuando alguien vuela alto.
class MatchRenderer {
  /// [width]×[height] = la imagen chica. Por defecto 320×180 (pantalla
  /// del juego); los clips verticales para redes usan 135×240 (×8 =
  /// 1080×1920).
  MatchRenderer({this.width = 320, this.height = 180})
      : groundY = height - 28.0;

  final int width, height;

  /// Suelo en la pantalla con la cámara abajo del todo.
  final double groundY;

  /// Cuánto se ve detrás de cada pared.
  static const double wallMargin = 30;

  /// Altura máxima que sube la cámara.
  static const double maxRise = 110;

  /// Hasta dónde sube la cámara en un combo aéreo.
  static const double maxRiseCombo = 170;

  final List<StickAnimator> _anim = [StickAnimator(), StickAnimator()];
  final List<BodyMotion> _motion = [BodyMotion(), BodyMotion()];

  /// Fracción de cuadro de vista (cámara lenta del K.O.: 1/4) y posición
  /// entre el estado mostrado y el siguiente (0..1). Los pone quien llama.
  double timeScale = 1, sub = 0;
  double _viewT = 0;

  /// Estela de humo del lanzado (posiciones de pantalla del mundo y cuadro
  /// en que se dejó cada nube). Solo vista: si el rollback salta, se
  /// borra sola al envejecer.
  final List<List<(int, int, int)>> _trail = [[], []];

  /// Cuadro del último destello de pantalla (limita la frecuencia).
  int _lastFlash = -1000;
  ui.Image? _far, _near;
  final RenderOptions options = RenderOptions();
  int _viewFrame = 0;

  double _camX = 0, _camY = 0;
  FloorShot? _floor;

  /// Cámara actual (pantalla chica); la usa la herramienta de video.
  Offset get cameraPos => Offset(_camX, _camY);

  /// Trayectoria prevista de cada luchador lanzado (solo vista): se
  /// calcula una vez por golpe, al terminar el hitlag (con el DI ya
  /// aplicado), simulando una copia del estado sin botones.
  final List<List<Offset>> _path = [[], []];
  final List<int> _pathHit = [-1, -1];

  /// Temblor de cámara de este cuadro (px).
  double _jolt = 0;
  int _camFrame = -1000;

  /// Mundo (punto fijo) → pantalla chica, según la cámara.
  Offset toScreen(int x, int y) =>
      Offset(width / 2 + x / fx - _camX - _jolt, groundY - y / fx + _camY);

  /// Cámara al empezar la caída entre pisos.
  Offset? _fallCam0;

  void _camera(MatchState s, StageDef st, FloorShot? floor) {
    if (floor != null && floor.mode == FloorMode.fall) {
      // La torre: la cámara baja con los que caen (con una panza para que
      // queden a media pantalla) hasta el piso de abajo.
      final c0 = _fallCam0 ??= Offset(_camX, _camY);
      final p = floor.fallP;
      if (floor.follow) {
        final bump = math.sin(math.pi * p);
        _camX = c0.dx + (floor.camEndX - c0.dx) * p;
        _camY = c0.dy * (1 - p) - FloorBreak.drop * p - (groundY - height * 0.55) * bump;
      } else {
        _camX = c0.dx;
        _camY = c0.dy;
      }
      _camFrame = s.frame;
      return;
    }
    _fallCam0 = null;
    if (floor != null && floor.mode == FloorMode.land) {
      _camX = floor.camEndX;
      _camY = 0;
      _camFrame = s.frame;
      return;
    }
    var a = s.fighters[0], b = s.fighters[1];
    if (options.followKo && s.phase == MatchPhase.roundEnd) {
      if (a.hp <= 0 && b.hp > 0) b = a;
      if (b.hp <= 0 && a.hp > 0) a = b;
    }
    final mid = (a.x + b.x) / 2 / fx;
    final lo = st.wallLeft - wallMargin + width / 2;
    final hi = st.wallRight + wallMargin - width / 2;
    final tx = mid.clamp(lo, hi).toDouble();
    // Sube si alguien pasa el tercio superior de la pantalla.
    final topY = math.max(a.y, b.y) / fx + 70;
    var ty = (topY - (groundY - 24)).clamp(0.0, maxRise).toDouble();
    // Combo aéreo (los dos en el aire y uno en hitstun): la cámara sube
    // con ellos hasta centrarlos; el piso puede salir de cuadro.
    final airCombo = !a.grounded && !b.grounded &&
        (a.act == Act.hitstun || b.act == Act.hitstun);
    if (airCombo) {
      final midY = (a.y + b.y) / 2 / fx + 26;
      final center = midY - (groundY - height / 2);
      ty = math.max(ty, center.clamp(0.0, maxRiseCombo).toDouble());
    }
    // Saltos en el tiempo (rollback, nuevo round): sin suavizado.
    final jump = (s.frame - _camFrame).abs() > 20;
    _camFrame = s.frame;
    if (jump) {
      _camX = tx;
      _camY = ty;
    } else {
      _camX += (tx - _camX) * 0.18;
      _camY += (ty - _camY) * (airCombo ? 0.2 : 0.12);
    }
  }

  /// Trazo del cuerpo: grueso y de puntas redondas (estilo *A Few Quick
  /// Matches*: tubos, no líneas).
  Paint _limb(Color c, double w) => Paint()
    ..color = c
    ..isAntiAlias = false
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;

  Paint _px(Color c) => Paint()
    ..color = c
    ..isAntiAlias = false;

  Paint _line(Color c, double w) => Paint()
    ..color = c
    ..isAntiAlias = false
    ..strokeWidth = w
    ..strokeCap = StrokeCap.square
    ..style = PaintingStyle.stroke;

  /// Dibuja el cuadro y devuelve la imagen de 640×360.
  ui.Image render(MatchState s, Simulation sim, {FloorShot? floor}) {
    _floor = floor;
    if (_viewFrame == 0 && !options.plain) {
      // La biblioteca se dibuja de antemano: si no, el primer cuadro de la
      // caída tarda lo que tarda armar su arte (un tirón en la rotura).
      FloorLibrary.far();
      FloorLibrary.near(halfW: _nearHalfW, top: _nearTop, floor: _nearFloor,
          wallLeft: sim.stage.wallLeft.toDouble(), wallRight: sim.stage.wallRight.toDouble());
    }
    _viewFrame++;
    _viewT += timeScale;
    _camera(s, sim.stage, floor);
    final rec = ui.PictureRecorder();
    final c = Canvas(
      rec,
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    );
    // Temblor de cámara según el golpe (solo vista): desde los medianos,
    // dura el congelamiento del impacto y unos cuadros más, y en los
    // fuertes también sacude en vertical.
    var shake = 0.0, shakeY = 0.0;
    for (final f in s.fighters) {
      final age = s.frame - f.lastHitFrame;
      final life = Simulation.hitlagFor(f.lastHitDamage) + 6;
      if (age >= 0 && age < life && f.lastHitDamage >= 40) {
        final a = f.lastHitDamage / 28 * (1 - age / life);
        shake = math.max(shake, a);
        if (f.lastHitDamage >= 100) shakeY = math.max(shakeY, a * 0.6);
      }
    }
    final odd = (s.frame & 1) == 0;
    _jolt = (odd ? shake : -shake).roundToDouble();
    final joltY = ((s.frame & 2) == 0 ? shakeY : -shakeY).roundToDouble();
    final cx = (_camX + _jolt).roundToDouble(),
        cy = (_camY + joltY).roundToDouble();
    final fm = floor?.mode ?? FloorMode.none;
    final shakeF = (floor?.shake ?? 0) > 0 ? ((s.frame & 1) == 0 ? 2.0 : -2.0) : 0.0;
    final fcx = cx + shakeF;
    if (options.plain) {
      c.drawRect(
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        _px(const Color(0xFF2A2440)),
      );
      c.drawRect(
        Rect.fromLTWH(0, groundY + cy, width.toDouble(), 40),
        _px(const Color(0xFF5E5266)),
      );
    } else if (fm == FloorMode.fall) {
      // Caída: el piso de abajo entero y, arriba de la línea del piso roto,
      // el de arriba; en medio, la losa con el hueco.
      final floorY = (groundY + cy).roundToDouble();
      _stage(c, sim, floor!.bottom, fcx, cy + FloorBreak.drop, flatFar: true);
      c.save();
      c.clipRect(Rect.fromLTRB(0, 0, width.toDouble(), floorY));
      _stage(c, sim, floor.skin, fcx, cy);
      c.restore();
      _slab(c, floor, floorY, fcx);
    } else {
      _stage(c, sim, floor?.skin ?? 0, fcx, cy);
    }
    if (floor != null && floor.crack > 0 && fm != FloorMode.fall && fm != FloorMode.land) {
      _cracks(c, floor, fcx, cy);
    }
    if (floor != null && fm != FloorMode.none) _debris(c, floor, fcx, cy, front: false);
    _platforms(c, sim.stage);
    _superDarken(c, s);
    if (fm != FloorMode.fall) {
      for (var i = 0; i < 2; i++) {
        _shadow(c, s, i, sim);
      }
    }
    // El que ataca se dibuja encima.
    final order = s.fighters[0].act == Act.attack ? [1, 0] : [0, 1];
    for (final i in order) {
      _fighter(c, s, i, sim);
    }
    _projectiles(c, s);
    _effects(c, s, sim);
    if (floor != null && fm != FloorMode.none) _debris(c, floor, fcx, cy, front: true);
    // Golpe fuerte: destello suave de pantalla (accesibilidad: poco
    // brillo y como mucho uno cada 20 cuadros, menos de 3 por segundo).
    for (final f in s.fighters) {
      final age = s.frame - f.lastHitFrame;
      if (age < 0 || age >= 2 || f.lastHitDamage < 120) continue;
      // Uno nuevo solo si el anterior fue hace 20 cuadros o más.
      if (f.lastHitFrame != _lastFlash) {
        if ((f.lastHitFrame - _lastFlash).abs() < 20) continue;
        _lastFlash = f.lastHitFrame;
      }
      c.drawRect(Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
          _px(Color.fromRGBO(255, 255, 255, age == 0 ? 0.14 : 0.06)));
    }
    if (options.showTrajectory) _trajectories(c, s, sim);
    if (options.showBoxes) _boxes(c, s, sim);
    _offscreen(c, s);
    final pic = rec.endRecording();
    final img = pic.toImageSync(width, height);
    pic.dispose();
    return img;
  }

  // ------------------------------------------------------------------
  // Fondo (se arma una vez)
  // ------------------------------------------------------------------

  static const double _nearTop = 330; // mundo visible sobre el piso
  static const double _nearFloor = 40; // piso bajo la línea del suelo
  static const double _nearHalfW = 340;

  /// Escenario [skin] (0 azotea, 1 biblioteca) con la cámara en (cx, cy).
  /// [flatFar]: el fondo lejano sin paralaje (en la caída, pegado a su
  /// piso: si no, queda una franja vacía entre el fondo y el piso).
  void _stage(Canvas c, Simulation sim, int skin, double cx, double cy, {bool flatFar = false}) {
    final lib = skin == 1;
    c.drawRect(Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        _px(lib ? const Color(0xFF1E120C) : const Color(0xFF0B0E26)));
    final far = lib ? FloorLibrary.far() : (_far ??= _buildFar());
    final fy = flatFar
        ? groundY + cy - (far.height - 28)
        : height - far.height + cy * 0.5;
    c.drawImage(
      far,
      Offset(((width - far.width) / 2 - cx * 0.5).roundToDouble(), fy.roundToDouble()),
      Paint(),
    );
    if (!lib) _clouds(c, cx);
    final near = lib
        ? FloorLibrary.near(halfW: _nearHalfW, top: _nearTop, floor: _nearFloor,
            wallLeft: sim.stage.wallLeft.toDouble(), wallRight: sim.stage.wallRight.toDouble())
        : (_near ??= _buildNear(sim.stage));
    c.drawImage(near, Offset(width / 2 - _nearHalfW - cx, groundY + cy - _nearTop), Paint());
  }

  Offset _world(double wx, double wy, double cx, double cy) =>
      Offset(width / 2 + wx - cx, groundY - wy + cy);

  /// Grietas en el piso que salen del punto del golpe: gruesas (2 px) con
  /// el canto iluminado, y un hundido oscuro en el centro.
  void _cracks(Canvas c, FloorShot f, double cx, double cy) {
    final rnd = math.Random(f.crackSeed);
    final o = _world(f.crackX, 0, cx, cy);
    final ink = _line(const Color(0xFF07050C), 2);
    final lit = _line(const Color(0xFF8A82A8), 1);
    final reach = 26 + 34 * f.crack;
    c.drawOval(Rect.fromCenter(center: o + const Offset(0, 2), width: 10 + 14 * f.crack, height: 4),
        _px(const Color(0xFF07050C)));
    for (var b = 0; b < 6; b++) {
      final dir = b.isEven ? 1.0 : -1.0;
      final len = reach * f.crack * (0.55 + rnd.nextDouble() * 0.45);
      var p = o;
      final path = Path()..moveTo(p.dx, p.dy);
      var gone = 0.0;
      while (gone < len) {
        final step = 4 + rnd.nextDouble() * 5;
        gone += step;
        p = Offset(p.dx + dir * step,
            (p.dy + rnd.nextDouble() * 5 - 1.2).clamp(o.dy + 1, o.dy + 30));
        path.lineTo(p.dx.roundToDouble(), p.dy.roundToDouble());
      }
      c.drawPath(path.shift(const Offset(0, 1)), lit);
      c.drawPath(path, ink);
    }
  }

  /// La losa del piso roto, con el hueco dentado.
  void _slab(Canvas c, FloorShot f, double floorY, double cx) {
    final l = (width / 2 + f.holeL - cx).roundToDouble(),
        r = (width / 2 + f.holeR - cx).roundToDouble();
    const t = 18.0;
    for (final (a, b) in [(-10.0, l), (r, width + 10.0)]) {
      if (b <= a) continue;
      c.drawRect(Rect.fromLTRB(a, floorY, b, floorY + t), _px(const Color(0xFF2A2542)));
      c.drawRect(Rect.fromLTRB(a, floorY, b, floorY + 1), _px(const Color(0xFF8A82A8)));
      c.drawRect(Rect.fromLTRB(a, floorY + 1, b, floorY + 3), _px(const Color(0xFF433C63)));
      c.drawRect(Rect.fromLTRB(a, floorY + t - 3, b, floorY + t), _px(const Color(0xFF15111F)));
    }
    final rnd = math.Random(f.crackSeed);
    for (var y = 0.0; y < t; y += 3) {
      final a = 2.0 + rnd.nextInt(6), b = 2.0 + rnd.nextInt(6);
      c.drawRect(Rect.fromLTWH(l, floorY + y, a, 3), _px(const Color(0xFF2A2542)));
      c.drawRect(Rect.fromLTWH(r - b, floorY + y, b, 3), _px(const Color(0xFF2A2542)));
    }
  }

  /// Pedazos de piso y polvo. Los de índice par van detrás de los
  /// luchadores y los impares delante.
  void _debris(Canvas c, FloorShot f, double cx, double cy, {required bool front}) {
    if (!front) {
      for (final d in f.dust) {
        final p = _world(d[0], d[1], cx, cy);
        final a = (1 - d[3] / d[4]) * 0.4;
        c.drawCircle(p, d[2].roundToDouble(), _px(Color.fromRGBO(150, 140, 170, a)));
      }
    }
    for (var k = front ? 1 : 0; k < f.rocks.length; k += 2) {
      final r = f.rocks[k];
      final p = _world(r[0], r[1], cx, cy);
      c.save();
      c.translate(p.dx.roundToDouble(), p.dy.roundToDouble());
      c.rotate(r[6]);
      final w = r[4], h = r[5];
      c.drawRect(Rect.fromCenter(center: Offset.zero, width: w, height: h), _px(const Color(0xFF2A2542)));
      c.drawRect(Rect.fromLTWH(-w / 2, -h / 2, w, 1), _px(const Color(0xFF8A82A8)));
      c.drawRect(Rect.fromLTWH(-w / 2, -h / 2 + 1, w, 2), _px(const Color(0xFF433C63)));
      c.drawRect(Rect.fromLTWH(-w / 2, h / 2 - 2, w, 2), _px(const Color(0xFF15111F)));
      c.restore();
    }
  }

  /// Cielo de noche, luna y la Torre lejana (paralaje): el mismo arte que
  /// el fondo de los menús (docs/specs/sistema_diseno.md §7).
  ui.Image _buildFar() => TowerNight.far();

  /// Azotea de la Torre en coordenadas del mundo (se mueve con la
  /// cámara): baranda detrás, piso de losas y columnas como paredes.
  /// x de la imagen 0 = mundo −_nearHalfW; y = _nearTop es el suelo.
  /// Todo oscuro y apagado: los luchadores resaltan encima (§7).
  ui.Image _buildNear(StageDef st) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    const w = _nearHalfW * 2, h = _nearTop + _nearFloor;
    const top = _nearTop;
    final wl = _nearHalfW + st.wallLeft, wr = _nearHalfW + st.wallRight;
    // Baranda baja detrás del piso: pasamanos, balaustres y zócalo.
    const railTop = top - 22;
    const railC = Color(0xFF221D38), railLit = Color(0xFF36305A);
    c.drawRect(const Rect.fromLTRB(0, top - 6, w, top), _px(railC));
    for (var x = 4.0; x < w; x += 10) {
      c.drawRect(Rect.fromLTWH(x, railTop + 4, 4, 14), _px(railC));
      c.drawRect(Rect.fromLTWH(x, railTop + 4, 1, 14), _px(railLit));
    }
    c.drawRect(const Rect.fromLTRB(0, railTop, w, railTop + 4), _px(railC));
    c.drawRect(const Rect.fromLTRB(0, railTop, w, railTop + 1), _px(railLit));
    // Postes cada 120 px (más gruesos, con remate).
    for (var x = 20.0; x < w; x += 120) {
      c.drawRect(Rect.fromLTWH(x, railTop - 4, 8, 26), _px(railC));
      c.drawRect(Rect.fromLTWH(x - 1, railTop - 6, 10, 3), _px(railLit));
    }
    // Piso: borde iluminado, cara de losas y sombra hacia abajo.
    c.drawRect(
      const Rect.fromLTRB(0, top, w, h),
      Paint()
        ..shader = ui.Gradient.linear(const Offset(0, top), const Offset(0, h), const [
          Color(0xFF332D4C),
          Color(0xFF1C1830),
        ]),
    );
    c.drawRect(const Rect.fromLTRB(0, top - 1, w, top), _px(const Color(0xFF8A82A8)));
    c.drawRect(const Rect.fromLTRB(0, top, w, top + 3), _px(const Color(0xFF433C63)));
    c.drawRect(const Rect.fromLTRB(0, top + 3, w, top + 4), _px(const Color(0xFF2A2542)));
    final joint = _px(const Color(0xFF221E36));
    final chip = _px(const Color(0x223E3862));
    var row = 0;
    for (var y = top + 4; y < h; y += 12, row++) {
      c.drawRect(Rect.fromLTRB(0, y + 11, w, y + 12), joint);
      for (var x = row.isOdd ? 16.0 : 0.0; x < w; x += 32) {
        c.drawRect(Rect.fromLTWH(x, y, 1, 11), joint);
        // Luz en el canto de arriba de cada losa.
        c.drawRect(Rect.fromLTWH(x + 1, y, 31, 1), chip);
      }
    }
    // Paredes: columnas con capitel, base y estandarte (los límites de la
    // arena).
    for (final (x0, x1, face) in [(0.0, wl, wl - 4), (wr, w, wr)]) {
      const col = Color(0xFF1B1730), flute = Color(0xFF242040);
      c.drawRect(Rect.fromLTRB(x0, 0, x1, top), _px(col));
      for (var x = x0 + 3; x < x1 - 2; x += 6) {
        c.drawRect(Rect.fromLTWH(x, 0, 2, top - 28), _px(flute));
      }
      // Base escalonada y capitel.
      c.drawRect(Rect.fromLTRB(x0, top - 28, x1, top), _px(const Color(0xFF2A2546)));
      c.drawRect(Rect.fromLTRB(x0, top - 28, x1, top - 26), _px(const Color(0xFF3C3664)));
      c.drawRect(Rect.fromLTRB(x0, 40, x1, 52), _px(const Color(0xFF2A2546)));
      c.drawRect(Rect.fromLTRB(x0, 40, x1, 42), _px(const Color(0xFF3C3664)));
      // Cara que mira a la arena, apenas iluminada por la luna.
      c.drawRect(Rect.fromLTWH(face, 0, 4, top), _px(const Color(0xFF3C3664)));
      // Estandarte vino apagado junto a la cara.
      final bx = face == wr ? wr + 8 : wl - 24;
      c.drawRect(Rect.fromLTWH(bx - 2, 150, 20, 3), _px(const Color(0xFF5E5072)));
      final banner = Path()
        ..moveTo(bx, 153)
        ..lineTo(bx + 16, 153)
        ..lineTo(bx + 16, 226)
        ..lineTo(bx + 8, 218)
        ..lineTo(bx, 226)
        ..close();
      c.drawPath(banner, _px(const Color(0xFF3E1E33)));
      c.drawRect(Rect.fromLTWH(bx, 153, 2, 70), _px(const Color(0xFF4E2840)));
      // Emblema: la Torre en tres escalones.
      final em = _px(const Color(0xFF6A5A52));
      c.drawRect(Rect.fromLTWH(bx + 5, 182, 6, 3), em);
      c.drawRect(Rect.fromLTWH(bx + 6, 176, 4, 6), em);
      c.drawRect(Rect.fromLTWH(bx + 7, 170, 2, 6), em);
    }
    final pic = rec.endRecording();
    final img = pic.toImageSync(w.toInt(), h.toInt());
    pic.dispose();
    return img;
  }

  /// Nubes redondeadas que derivan despacio (§6.3: nada que titile).
  void _clouds(Canvas c, double camX) {
    final imgs = TowerNight.clouds();
    final t = _viewFrame * 0.05 - camX * 0.3;
    final paint = Paint()..color = const Color(0x99FFFFFF);
    for (var i = 0; i < imgs.length; i++) {
      final img = imgs[i];
      final x = ((i * 131 + t * (0.4 + i * 0.12)) % 520) - 100;
      final y = 14.0 + i * 17 + _camY * 0.3;
      c.drawImage(img, Offset(x.floorToDouble(), y.roundToDouble()), paint);
    }
  }

  // ------------------------------------------------------------------
  // Luchadores
  // ------------------------------------------------------------------

  /// Plataformas: piedra de la torre con borde claro arriba (se ve bien
  /// por dónde se camina) y sombra abajo.
  void _platforms(Canvas c, StageDef st) {
    for (final p in st.platforms) {
      final a = toScreen(p.left * fx, p.y * fx);
      final b = toScreen(p.right * fx, p.y * fx);
      final x0 = a.dx.roundToDouble(), x1 = b.dx.roundToDouble();
      final y = a.dy.roundToDouble();
      c.drawRect(Rect.fromLTRB(x0 + 2, y + 6, x1 - 2, y + 8),
          _px(const Color(0x55000000)));
      c.drawRect(Rect.fromLTRB(x0, y, x1, y + 6), _px(const Color(0xFF4A3F5C)));
      c.drawRect(Rect.fromLTRB(x0, y, x1, y + 2), _px(const Color(0xFFB8A8C8)));
      for (var x = x0 + 10; x < x1 - 4; x += 14) {
        c.drawRect(Rect.fromLTWH(x, y + 2, 1, 4), _px(const Color(0xFF362D44)));
      }
    }
  }

  /// Altura (px del mundo) de la superficie que hay debajo de [f].
  static int _floorUnder(StageDef st, FighterState f) {
    var best = 0;
    for (final p in st.platforms) {
      if (p.y * fx <= f.y && f.x >= p.left * fx && f.x <= p.right * fx &&
          p.y > best) {
        best = p.y;
      }
    }
    return best;
  }

  void _shadow(Canvas c, MatchState s, int i, Simulation sim) {
    final f = s.fighters[i];
    final floor = _floorUnder(sim.stage, f);
    final h = (f.y / fx - floor).clamp(0, 200);
    final w = (14 - h / 12).clamp(4, 14).toDouble();
    final g = toScreen(f.x, floor * fx);
    c.drawRect(
      Rect.fromCenter(
        center: Offset(g.dx.roundToDouble(), g.dy + 1),
        width: w * 2,
        height: 2,
      ),
      _px(const Color(0x66000000)),
    );
  }

  void _fighter(Canvas c, MatchState s, int i, Simulation sim) {
    final f = s.fighters[i];
    final ch = Roster.all[s.characters[i]];
    var pal = PlayerPalette.of[i];
    if (options.identity) pal = PlayerPalette.fighter(s, i);
    final anim = _anim[i];
    final attacking = f.act == Act.attack;
    final facing = anim.displayFacing(f, s.fighters[1 - i]);
    // El ciclo de piernas va rápido: suavizarlo como el resto le come la
    // zancada (los pies se arrastran), así que sigue casi tal cual.
    final striding =
        f.act == Act.walk || f.act == Act.run || f.act == Act.dash;
    // Salto: la sentadilla, el despegue y la caída duran 3-5 cuadros; con
    // el suavizado normal no llegan a verse (docs/specs/animacion.md).
    final springy = f.act == Act.jumpSquat ||
        (f.act == Act.land && f.actFrame <= 3) ||
        (f.act == Act.air && f.actFrame <= 4 && f.vy > 0);
    var pose = anim.smooth(anim.target(f, ch, s.frame),
        snappy: attacking || striding || springy);
    var feet = toScreen(f.x, f.y);
    // Lanzamientos con recorrido (docs/specs/personajes.md): el que lanza
    // salta (solo vista) y el agarrado gira por el aire.
    if (attacking) {
      final m = ch.move(f.moveSlot!);
      if (m.carry.isNotEmpty) {
        feet -= Offset(0, m.carryAt(f.actFrame).hop.toDouble());
      }
    } else if (f.act == Act.grabbed) {
      final g = s.fighters[1 - i];
      if (g.act == Act.attack) {
        final m = sim.charOf(s, 1 - i).move(g.moveSlot!);
        if (m.carry.isNotEmpty) {
          final turn = m.carryAt(g.actFrame).spin * math.pi / 180 *
              (facing == g.facing ? 1 : -1);
          pose = pose.copyWith(spin: pose.spin + turn);
        }
      }
    }
    // El golpeado tiembla durante el congelamiento del impacto.
    if (f.hitlag > 0 && f.lastHitDamage > 0 && s.frame - f.lastHitFrame < 25) {
      final amp = math.min(2.5, 1 + f.lastHitDamage / 60);
      feet += Offset((s.frame & 1) == 0 ? amp : -amp, 0);
    }
    final scale = ch.stats.height / 52;
    anim.sub = sub;
    // Torre: el que perdió cae tirado y dando vueltas.
    final fl = _floor;
    if (fl != null && fl.mode == FloorMode.fall && fl.spinners.contains(i)) {
      pose = pose.copyWith(spin: pose.spin - fl.fallP * math.pi * 1.6);
    } else if (fl != null && fl.mode == FloorMode.fall && f.act == Act.air) {
      // El ganador también cae: brazos arriba agitándose, piernas
      // encogidas y el cuerpo echado atrás (no en guardia).
      final w = math.sin(_viewT * 0.55 + i * 1.7);
      final k = math.min(1.0, fl.fallP * 5);
      pose = Pose.lerp(pose, Pose(
        hipY: 24,
        lean: -0.25,
        handF: Offset(6 + w * 3, 19 + w * 2),
        handB: Offset(-6 - w * 3, 18 - w * 2),
        footF: Offset(7, 9 + w * 1.5),
        footB: Offset(-6, 5 - w * 1.5),
        headTilt: -0.2,
      ), k);
    } else if (fl != null && fl.mode == FloorMode.land && f.act == Act.land) {
      // Aterrizaje desde el piso de arriba: se hunde hondo y tarda en
      // levantarse (pesa la caída).
      final up = math.pow(math.min(1.0, f.actFrame / FloorBreak.landTicks), 2).toDouble();
      pose = Pose.lerp(const Pose(hipY: 8, lean: 0.55, footF: Offset(13, 0),
          footB: Offset(-12, 0), handF: Offset(13, 2), handB: Offset(-10, 3),
          headTilt: 0.2), pose, up);
    }
    if (options.motion) {
      pose = _motion[i].apply(pose, f, ch, facing, _viewT, dt: timeScale);
    }
    var sk = StickAnimator.solve(pose, feet, facing, scale);
    if (options.motion) {
      // Estirón a lo largo de la velocidad al salir volando.
      final st = BodyMotion.stretch(f, s.frame);
      var dir = Offset((f.vx + f.lvx).toDouble(), -(f.vy + f.lvy).toDouble());
      if (f.hitlag > 0 || dir.distance == 0) {
        final a = _motion[i].hitAngle(f) * math.pi / 180;
        dir = Offset(math.cos(a), -math.sin(a));
      }
      sk = BodyMotion.squash(sk, dir, st);
    }
    final p = sk.points;

    // Estela del golpe: el miembro que más se movió deja un barrido
    // (como un «smear» de animación) durante los cuadros activos.
    // Sin estela en los giros (taladros, vueltas): sería una mancha.
    if (attacking &&
        anim.history.isNotEmpty &&
        StickAnimator.posesOf(ch, f.moveSlot!).spinTurns == 0) {
      final m = ch.move(f.moveSlot!);
      final (first, last) = StickAnimator.activeWindow(m);
      if (f.actFrame >= first - 1 && f.actFrame <= last + 1) {
        _smear(c, sk, anim.history, pal);
      }
    }
    final intang = sim.intangible(s, i) && f.act != Act.ko;
    // Esquiva / intangible: estela de fantasmas del color claro y el
    // cuerpo translúcido (se lee «no me pegan», distinto del parry).
    if (intang) {
      for (var k = anim.history.length - 1; k >= 0; k--) {
        final g = anim.history[k].points;
        final ghost = _limb(
            pal.light.withValues(alpha: 0.38 - k * 0.1), 5 * scale);
        for (final (a, b) in _bones) {
          c.drawLine(g[a], g[b], ghost);
        }
        c.drawCircle(g[Skeleton.head], 7 * scale,
            _px(pal.light.withValues(alpha: 0.38 - k * 0.1)));
      }
    }
    // Cancel (cadena o salto): estela azul mientras dura el golpe
    // cancelado; se lee «estoy en combo».
    final sinceCancel = s.frame - f.cancelFrame;
    final cancelled = !intang &&
        sinceCancel < 40 &&
        sinceCancel <= f.actFrame + 1 &&
        (f.act == Act.attack || f.act == Act.jumpSquat || f.act == Act.air);
    if (cancelled) {
      const blue = Color(0xFF3FA2FF);
      final fade = 1 - sinceCancel / 40;
      for (var k = anim.history.length - 1; k >= 0; k--) {
        final g = anim.history[k].points;
        final a = (0.55 - k * 0.12) * fade;
        if (a <= 0) continue;
        final ghost = _limb(blue.withValues(alpha: a), 7 * scale);
        for (final (p0, p1) in _bones) {
          c.drawLine(g[p0], g[p1], ghost);
        }
        c.drawCircle(g[Skeleton.head], 8 * scale, _px(blue.withValues(alpha: a)));
      }
    }
    anim.remember(sk, _viewFrame);

    final hitFlash = s.frame - f.lastHitFrame < 3 && f.lastHitDamage > 0;
    // Parry: el que lo hizo se pone blanco brillante mientras dura la
    // pausa y después queda con un aura blanca que se apaga (se lee
    // «lo paré yo», distinto del mareo del que lo recibió).
    final parryAge = s.frame - f.parryFrame;
    final parryLit = parryAge >= 0 && parryAge < 10;
    if (parryAge >= 0 && parryAge < 36) {
      final a = parryLit ? 0.9 : 0.75 * (1 - (parryAge - 10) / 26);
      final glow = _limb(Color.fromRGBO(255, 255, 255, a * 0.5), 11 * scale);
      for (final (p0, p1) in _bones) {
        c.drawLine(p[p0], p[p1], glow);
      }
      c.drawCircle(p[Skeleton.head], (ch.look.headR + 3) * scale,
          _px(Color.fromRGBO(255, 255, 255, a * 0.5)));
    }
    final alpha = intang ? 0.6 : 1.0;
    final main = (hitFlash || parryLit ? const Color(0xFFFFFFFF) : pal.main)
        .withValues(alpha: alpha);
    final dark = (hitFlash || parryLit ? const Color(0xFFDDDDDD) : pal.dark)
        .withValues(alpha: alpha);
    // Cuerpo de tubos gruesos de un solo color (lo de atrás apenas más
    // oscuro, para leer las piernas cruzadas).
    final look = ch.look;
    final limbW = look.limb * scale;
    final back = _limb(Color.lerp(main, dark, 0.45)!, limbW);
    final front = _limb(main, limbW);

    // Cola del accesorio (bandana de Kael / coleta de Brisa) — física
    // falsa: se va hacia atrás según la velocidad.
    final head = p[Skeleton.head];
    final vel = (f.vx + f.lvx) / fx;
    final sway = math.sin(s.frame * 0.25) * 1.5;
    final tailDir = -facing.toDouble();
    final trail = 6 + vel.abs() * 1.6;
    final accent = _line(const Color(0xFFFFE08A), 1);
    if (look.accessory == Accessory.curl) {
      // Mechón enrulado arriba de la cabeza (no se mueve con la velocidad).
      final top = head + Offset(facing * 1.0, -9.5);
      c.drawCircle(top, 2.5, _px(main));
      c.drawCircle(top + Offset(facing * 2.0, 1), 1.2, _px(dark));
    } else if (look.accessory == Accessory.mohawk) {
      // Cresta: tres picos que se inclinan con la velocidad.
      for (var k = -1; k <= 1; k++) {
        final b = head + Offset(k * 3.0 * scale, -look.headR * scale + 1);
        c.drawLine(b, b + Offset(tailDir * vel.abs() * 0.4, -4.5 * scale + k.abs() * 1.0),
            _line(dark, 2.5));
      }
    } else if (look.accessory == Accessory.cap) {
      // Gorra con visera hacia adelante.
      final top = head + Offset(0, -look.headR * scale * 0.55);
      c.drawRect(Rect.fromCenter(center: top, width: look.headR * 2 * scale, height: 4 * scale),
          _px(dark));
      c.drawRect(Rect.fromLTWH(top.dx + (facing > 0 ? look.headR * scale - 1 : -look.headR * scale - 5 * scale + 1),
          top.dy + 1 * scale, 5 * scale, 2 * scale), _px(dark));
    } else if (look.accessory == Accessory.cropped) {
      // Pelo al ras: casquete oscuro, sin cola.
      c.drawArc(Rect.fromCircle(center: head, radius: look.headR * scale + 0.5),
          math.pi * 1.05, math.pi * 0.9, false, _line(dark, 2.5));
    } else if (look.accessory == Accessory.ponytail) {
      final a = head + Offset(tailDir * 4, -3);
      final b = a + Offset(tailDir * trail * 0.6, 3 + sway);
      final d = b + Offset(tailDir * trail * 0.5, 4 - sway);
      c.drawLine(a, b, _line(pal.dark, 2));
      c.drawLine(b, d, _line(pal.dark, 2));
    } else {
      final a = head + Offset(tailDir * 4, -1);
      c.drawLine(a, a + Offset(tailDir * trail, 1 + sway), accent);
      c.drawLine(a, a + Offset(tailDir * trail * 0.8, 4 - sway), accent);
    }

    if (options.identity) {
      // Contorno oscuro de 1 px: la silueta se recorta sobre cualquier
      // fondo (en el teléfono se lee de un vistazo).
      const ink = Color(0xFF120A1A);
      final o = _limb(ink, limbW + 2);
      for (final (p0, p1) in _bones) {
        c.drawLine(p[p0], p[p1], o);
      }
      c.drawLine(p[Skeleton.hip], p[Skeleton.neck], _limb(ink, look.torso * scale + 2));
      c.drawCircle(head, look.headR * scale + 1, _px(ink));
      c.drawCircle(p[Skeleton.handF], look.fist * scale + 1, _px(ink));
      // Marca de jugador: triangulito del color del jugador sobre la cabeza.
      final q = head + Offset(0, -look.headR * scale - 7);
      final tri = Path()
        ..moveTo(q.dx - 3, q.dy - 2)
        ..lineTo(q.dx + 3, q.dy - 2)
        ..lineTo(q.dx, q.dy + 1)
        ..close();
      c.drawPath(tri, _px(PlayerPalette.of[i].main));
    }
    // Extremidades de atrás, cuerpo, extremidades de adelante.
    c.drawLine(p[Skeleton.shoulder], p[Skeleton.elbowB], back);
    c.drawLine(p[Skeleton.elbowB], p[Skeleton.handB], back);
    c.drawLine(p[Skeleton.hip], p[Skeleton.kneeB], back);
    c.drawLine(p[Skeleton.kneeB], p[Skeleton.footB], back);
    c.drawLine(p[Skeleton.hip], p[Skeleton.neck], _limb(main, look.torso * scale));
    c.drawLine(p[Skeleton.hip], p[Skeleton.kneeF], front);
    c.drawLine(p[Skeleton.kneeF], p[Skeleton.footF], front);
    c.drawLine(p[Skeleton.shoulder], p[Skeleton.elbowF], front);
    c.drawLine(p[Skeleton.elbowF], p[Skeleton.handF], front);
    // Cabeza: círculo relleno + ojo.
    // Pompa: cabeza-globo (casi todo el personaje es la cabeza).
    final hr = look.headR * scale;
    c.drawCircle(head, hr, _px(main));
    final eye = head + Offset(facing * 3 * scale, -1);
    c.drawRect(
      Rect.fromLTWH(eye.dx.floorToDouble(), eye.dy.floorToDouble(), 2, 2),
      _px(const Color(0xFF1A1020)),
    );
    // Puños: apenas más grandes que el tubo.
    c.drawCircle(p[Skeleton.handF], look.fist * scale, _px(main));
    if (attacking) _prop(c, s, i, ch, sk, facing, scale);
    // Candado: tiene protección de re-agarre (no se lo puede agarrar).
    if (f.regrabGuard > 0 && (f.regrabGuard > 20 || (s.frame ~/ 3).isEven)) {
      final q = head + Offset(0, -hr - 9);
      final lock = _px(const Color(0xFFFFFFFF));
      c.drawRect(Rect.fromCenter(center: q + const Offset(0, 2), width: 7, height: 5), lock);
      c.drawRect(Rect.fromLTWH(q.dx - 3, q.dy - 3, 1, 3), lock);
      c.drawRect(Rect.fromLTWH(q.dx + 2, q.dy - 3, 1, 3), lock);
      c.drawRect(Rect.fromLTWH(q.dx - 3, q.dy - 4, 6, 1), lock);
      c.drawRect(Rect.fromLTWH(q.dx - 0.5, q.dy + 1, 1, 2), _px(const Color(0xFF1A1020)));
    }

    // Escudo.
    if (f.act == Act.shield || f.act == Act.shieldStun) {
      final k = f.shieldHp / FighterState.shieldMax;
      final center = toScreen(f.x, f.y + ch.stats.height * fx ~/ 2);
      final r = (9 + 14 * k).roundToDouble();
      final col = f.parryWindow > 0 ? const Color(0xFFFFFFFF) : pal.light;
      c.drawCircle(center, r, _px(col.withValues(alpha: 0.35)));
      c.drawCircle(center, r, _line(col.withValues(alpha: 0.9), 1));
    }
    // Armadura: contorno naranja mientras aguanta golpes; al recibir uno,
    // un anillo que se abre (se lee «no lo interrumpiste»).
    if (attacking && ch.move(f.moveSlot!).armoredAt(f.actFrame)) {
      final center = toScreen(f.x, f.y + ch.stats.height * fx ~/ 2);
      c.drawCircle(center, ch.stats.height * 0.62,
          _line(const Color(0xAAFFA040), 2));
    }
    final armorAge = s.frame - f.armorFrame;
    if (armorAge >= 0 && armorAge < 14) {
      final center = toScreen(f.x, f.y + ch.stats.height * fx ~/ 2);
      c.drawCircle(center, ch.stats.height * 0.62 + armorAge * 2.0,
          _line(Color.fromRGBO(255, 190, 90, 1 - armorAge / 14), 3));
    }
    if (f.act == Act.shieldBreak || f.act == Act.parried) {
      // Estrellitas de mareo.
      for (var k = 0; k < 3; k++) {
        final a = s.frame * 0.15 + k * 2.1;
        final q = head + Offset(math.cos(a) * 8, -8 + math.sin(a) * 2);
        c.drawRect(
          Rect.fromCenter(center: q, width: 2, height: 2),
          _px(const Color(0xFFFFE066)),
        );
      }
    }
  }

  /// Barrido del miembro más rápido entre los cuadros guardados.
  void _smear(Canvas c, Skeleton now, List<Skeleton> hist, PlayerPalette pal) {
    const limbs = [
      (Skeleton.elbowF, Skeleton.handF),
      (Skeleton.kneeF, Skeleton.footF),
      (Skeleton.elbowB, Skeleton.handB),
      (Skeleton.kneeB, Skeleton.footB),
    ];
    var best = limbs.first;
    var bestD = -1.0;
    for (final l in limbs) {
      final d = (now.points[l.$2] - hist.first.points[l.$2]).distance;
      if (d > bestD) {
        bestD = d;
        best = l;
      }
    }
    if (bestD < 4 || bestD > 26) return; // quieto o salto brusco: sin estela
    var cur = now;
    for (var k = 0; k < hist.length; k++) {
      final prev = hist[k];
      final a = (options.identity ? 0.95 : 0.7) - k * (options.identity ? 0.16 : 0.22);
      if (a <= 0) break;
      final path = Path()
        ..moveTo(cur.points[best.$1].dx, cur.points[best.$1].dy)
        ..lineTo(cur.points[best.$2].dx, cur.points[best.$2].dy)
        ..lineTo(prev.points[best.$2].dx, prev.points[best.$2].dy)
        ..lineTo(prev.points[best.$1].dx, prev.points[best.$1].dy)
        ..close();
      c.drawPath(path, _px(pal.light.withValues(alpha: a)));
      cur = prev;
    }
  }

  /// Utilería en la mano durante un ataque (granada, lanzacohetes, hélice,
  /// carga / detonador): así cada especial se lee distinto aunque el
  /// cuerpo se mueva parecido (docs/specs/animacion.md).
  void _prop(Canvas c, MatchState s, int i, CharacterDef ch, Skeleton sk,
      int facing, double scale) {
    final f = s.fighters[i];
    final mp = StickAnimator.posesOf(ch, f.moveSlot!);
    if (mp.prop == Prop.none) return;
    final m = ch.move(f.moveSlot!);
    final (first, last) = StickAnimator.activeWindow(m);
    final t = f.actFrame;
    final p = sk.points;
    final hand = p[Skeleton.handF];
    final dark = _px(const Color(0xFF2E3B2A));
    switch (mp.prop) {
      case Prop.none:
        break;
      case Prop.grenade:
        // En la mano hasta que sale.
        if (t >= first) return;
        c.drawCircle(hand + Offset(facing * 2.0, -2), 3.5, dark);
        c.drawRect(Rect.fromCenter(center: hand + Offset(facing * 2.0, -6),
            width: 2, height: 2), _px(const Color(0xFFFF4040)));
      case Prop.tube:
        // Lanzacohetes al hombro: del hombro hacia la mano y más allá.
        if (t > m.total - 6) return;
        final sh = p[Skeleton.shoulder];
        final dir = hand - sh;
        final n = dir.distance == 0 ? Offset(facing.toDouble(), 0) : dir / dir.distance;
        final back = sh - n * 8 * scale, front = sh + n * 20 * scale;
        c.drawLine(back, front, _line(const Color(0xFF4E5A44), 5 * scale));
        c.drawLine(front - n * 2, front, _line(const Color(0xFF1C2418), 5 * scale));
        if (t >= first && t <= first + 2) {
          // Fogonazo atrás al disparar.
          c.drawCircle(back - n * 4, 4, _px(const Color(0xFFFFD34D)));
        }
      case Prop.rotor:
        // Hélice sobre la cabeza: aspas que giran (ancho que late).
        if (t < first - 2) return;
        final top = p[Skeleton.head] + Offset(0, -ch.look.headR * scale - 5);
        c.drawLine(top, top + const Offset(0, 4), _line(const Color(0xFF6B6B78), 1.5));
        final w = 14 * scale * math.cos(t * 1.3).abs() + 3;
        c.drawLine(top - Offset(w, 0), top + Offset(w, 0),
            _line(const Color(0xFFB8B8C8), 2));
      case Prop.charge:
        // Con una carga puesta: detonador en alto; si no, la carga en la
        // mano hasta que la deja.
        final armed = s.projectiles.any((q) =>
            q.active && q.owner == i && q.character == s.characters[i] &&
            q.slot == f.moveSlot!.index);
        final placing = t < first && !armed;
        if (placing) {
          c.drawRect(Rect.fromCenter(center: hand, width: 7, height: 5),
              _px(const Color(0xFF6B5A3A)));
        } else if (armed || t >= first) {
          final box = hand + const Offset(0, -2);
          c.drawRect(Rect.fromCenter(center: box, width: 4, height: 6),
              _px(const Color(0xFF3A3A46)));
          c.drawLine(box + const Offset(1, -3), box + const Offset(2, -9),
              _line(const Color(0xFF9A9AA8), 1));
          if ((t ~/ 3).isEven) {
            c.drawRect(Rect.fromCenter(center: box + const Offset(2, -9),
                width: 2, height: 2), _px(const Color(0xFFFF3030)));
          }
        }
    }
  }

  void _projectiles(Canvas c, MatchState s) {
    for (final pr in s.projectiles) {
      if (!pr.active) continue;
      final pos = toScreen(pr.x, pr.y);
      final pal = PlayerPalette.of[pr.owner];
      final dir = pr.vx >= 0 ? 1.0 : -1.0;
      final def = Simulation.projectileDef(pr);
      if (pr.boom > 0) {
        _explosion(c, pos, def, pr);
        continue;
      }
      if (def.look == ProjectileLook.grenade) {
        // Granada: bola oscura con anillo del jugador y luz que parpadea
        // más rápido cuando le falta poco.
        c.drawCircle(pos, 4, _px(const Color(0xFF2E3B2A)));
        c.drawCircle(pos, 4, _line(pal.light, 1));
        final fast = pr.life < 30;
        if (((pr.age ~/ (fast ? 3 : 8)) & 1) == 0) {
          c.drawRect(Rect.fromCenter(center: pos + const Offset(0, -4), width: 2, height: 2),
              _px(const Color(0xFFFF4040)));
        }
        continue;
      }
      if (def.look == ProjectileLook.missile) {
        // Misil: cuerpo largo inclinado según su vuelo + llama atrás.
        final ang = math.atan2(-pr.vy.toDouble(), pr.vx.toDouble());
        c.save();
        c.translate(pos.dx, pos.dy);
        c.rotate(ang);
        c.drawRect(const Rect.fromLTWH(-7, -2, 12, 4), _px(const Color(0xFFD8D8E0)));
        c.drawRect(const Rect.fromLTWH(5, -2, 3, 4), _px(pal.main));
        final flick = (pr.age & 1) == 0 ? 6.0 : 4.0;
        c.drawRect(Rect.fromLTWH(-7 - flick, -1.5, flick, 3), _px(const Color(0xFFFFB030)));
        c.drawRect(Rect.fromLTWH(-7 - flick * 0.5, -1, flick * 0.5, 2), _px(const Color(0xFFFFF2B0)));
        c.restore();
        continue;
      }
      if (def.look == ProjectileLook.charge) {
        // Carga: bloque con luz roja; parpadea siempre (está armada).
        c.drawRect(Rect.fromCenter(center: pos + const Offset(0, -3), width: 10, height: 6),
            _px(const Color(0xFF6B5A3A)));
        c.drawRect(Rect.fromCenter(center: pos + const Offset(0, -3), width: 10, height: 6),
            _line(pal.light, 1));
        if (((pr.age ~/ 15) & 1) == 0) {
          c.drawRect(Rect.fromCenter(center: pos + const Offset(2, -5), width: 2, height: 2),
              _px(const Color(0xFFFF3030)));
        }
        continue;
      }
      if (def.look == ProjectileLook.wind) {
        final path = Path()
          ..moveTo(pos.dx + dir * 6, pos.dy)
          ..quadraticBezierTo(
            pos.dx - dir * 2,
            pos.dy - 9,
            pos.dx - dir * 4,
            pos.dy - 8,
          )
          ..quadraticBezierTo(
            pos.dx + dir * 1,
            pos.dy,
            pos.dx - dir * 4,
            pos.dy + 8,
          )
          ..quadraticBezierTo(
            pos.dx - dir * 2,
            pos.dy + 9,
            pos.dx + dir * 6,
            pos.dy,
          );
        c.drawPath(path, _px(pal.light));
        c.drawPath(path, _line(const Color(0xFFFFFFFF), 1));
      } else {
        for (var k = 1; k <= 3; k++) {
          c.drawRect(
            Rect.fromCenter(
              center: pos - Offset(dir * k * 5, 0),
              width: 6.0 - k,
              height: 6.0 - k,
            ),
            _px(pal.light.withValues(alpha: 0.6)),
          );
        }
        final pulse = (pr.age ~/ 4).isEven ? 7.0 : 6.0;
        c.drawCircle(pos, pulse, _px(const Color(0xFFFFD34D)));
        c.drawCircle(pos, 3, _px(const Color(0xFFFFFFFF)));
      }
    }
  }

  /// Explosión de granada, misil o carga: bola que se abre y se apaga,
  /// anillo y chispas (sin destellos de pantalla completa).
  void _explosion(Canvas c, Offset pos, ProjectileDef def, ProjectileState pr) {
    final hb = def.explosion!;
    final k = 1 - pr.boom / def.explosionFrames; // 0 → 1
    final r = hb.r * (0.45 + 0.65 * k);
    final center = pos + Offset(0, -hb.y.toDouble());
    final a = (1 - k).clamp(0.0, 1.0);
    c.drawCircle(center, r, _px(Color.fromRGBO(255, 150, 40, 0.55 * a + 0.2)));
    c.drawCircle(center, r * 0.6, _px(Color.fromRGBO(255, 236, 160, a)));
    c.drawCircle(center, r * 1.15, _line(Color.fromRGBO(255, 255, 255, a), 2));
    for (var j = 0; j < 8; j++) {
      final ang = j * math.pi / 4 + pr.x % 7 * 0.1;
      final d = r * (0.9 + 0.6 * k);
      c.drawRect(
          Rect.fromCenter(
              center: center + Offset(math.cos(ang) * d, math.sin(ang) * d),
              width: 3,
              height: 3),
          _px(Color.fromRGBO(60, 40, 40, a)));
    }
  }

  /// Chispa de golpe estilo pelea 2D (docs/specs/animacion.md §4): brillo
  /// enorme durante el congelamiento, anillos que se abren del color del
  /// que pega, rayos blancos largos y, en los fuertes, fuego que se
  /// dispersa y cuchillas blancas al piso si lo levantó desde el suelo.
  /// Todo sale del último golpe (solo vista).
  void _hitBurst(Canvas c, MatchState s, int i) {
    final f = s.fighters[i];
    final age = s.frame - f.lastHitFrame;
    if (age >= 28) return;
    final center = toScreen(f.lastHitX, f.lastHitY);
    final dmg = f.lastHitDamage;
    final pal = PlayerPalette.of[1 - i];
    Paint stroke(Color col, double w) => Paint()
      ..color = col
      ..strokeWidth = w
      ..style = PaintingStyle.stroke;
    if (dmg == 0) {
      // Bloqueo: anillo celeste chico y rayos cortos.
      if (age >= 12) return;
      final k = age / 12;
      c.drawCircle(center, 6 + age * 1.2,
          stroke(Color.fromRGBO(154, 216, 255, 1 - k), 2));
      for (var n = 0; n < 6; n++) {
        final a = n * math.pi / 3 + 0.3;
        final d = Offset(math.cos(a), math.sin(a));
        c.drawLine(center + d * (4 + age * 1.0), center + d * (8 + age * 1.6),
            _line(Color.fromRGBO(220, 240, 255, 1 - k), 1));
      }
      return;
    }
    final lag = Simulation.hitlagFor(dmg);
    final heavy = dmg >= 100;
    final big = 9 + dmg / 7; // 70 → 19 px, 150 → 30 px
    // Ruido determinista por golpe (sin Random: sale igual tras rollback).
    double h(int k) =>
        (((f.lastHitFrame + 31) * 2654435761 + k * 40503) >> 7 & 1023) / 1023;
    final inLag = age <= lag;
    final after = (age - lag).clamp(0, 99).toDouble();
    if (options.motion) {
      _burstAimed(c, f, _motion[i], center, age, lag, big, heavy, pal.light, h);
      return;
    }

    // 1) Brillo: gradiente blanco → dorado → nada, grande en el impacto.
    final glowLife = 12.0;
    final glow = inLag ? 1.0 : 1 - after / glowLife;
    if (glow > 0) {
      final r = big * (age < 2 ? 1.9 : 1.6) * (1 + after * 0.04);
      c.drawCircle(
          center,
          r,
          Paint()
            ..shader = ui.Gradient.radial(center, r, [
              Color.fromRGBO(255, 255, 255, 0.95 * glow),
              Color.fromRGBO(255, 226, 120, 0.7 * glow),
              const Color(0x00FFC040),
            ], [0, 0.42, 1]));
      c.drawCircle(center, big * 0.5 * glow,
          _px(Color.fromRGBO(255, 255, 255, glow)));
    }

    // 2) Anillos que se abren: uno del color claro del que pega y otro
    // blanco, desfasados.
    for (var k = 0; k < (heavy ? 3 : 2); k++) {
      final t = age - k * 3;
      if (t < 0 || t >= 16) continue;
      final kk = t / 16;
      final col = k == 1 ? const Color(0xFFFFFFFF) : pal.light;
      c.drawCircle(
          center,
          big * (0.7 + kk * 1.4),
          stroke(col.withValues(alpha: (1 - kk) * 0.9), (1 - kk) * 4 + 1));
    }

    // 3) Rayos blancos largos (más y más largos en los fuertes).
    if (age < lag + 6) {
      final n = heavy ? 10 : 7;
      final k = inLag ? 1.0 : 1 - after / 6;
      for (var m = 0; m < n; m++) {
        final a = m * 2 * math.pi / n + h(m) * 0.6;
        final len = big * (1.3 + h(m + 20) * (heavy ? 1.6 : 0.9));
        final d = Offset(math.cos(a), math.sin(a));
        final w = (heavy ? 4.0 : 3.0) * k;
        if (w < 0.5) continue;
        final tip = center + d * len;
        final side = Offset(-d.dy, d.dx) * w;
        final ray = Path()
          ..moveTo(center.dx + side.dx, center.dy + side.dy)
          ..lineTo(tip.dx, tip.dy)
          ..lineTo(center.dx - side.dx, center.dy - side.dy)
          ..close();
        c.drawPath(ray, _px(Color.fromRGBO(255, 255, 255, 0.9 * k)));
      }
    }

    // 4) Fuego en los fuertes: bolas naranjas y amarillas que se abren y
    // suben, superpuestas, unos 16 cuadros después del impacto.
    if (heavy && !inLag && after < 16) {
      final k = after / 16;
      for (var m = 0; m < 7; m++) {
        final a = h(m + 40) * 2 * math.pi;
        final dist = big * (0.3 + h(m + 50) * 0.9) * (0.4 + k);
        final pos = center +
            Offset(math.cos(a) * dist, math.sin(a) * dist - k * 10);
        final r = big * (0.35 + h(m + 60) * 0.3) * (1 - k * 0.6);
        c.drawCircle(pos, r,
            _px(Color.fromRGBO(255, 150, 40, 0.75 * (1 - k))));
        c.drawCircle(pos, r * 0.55,
            _px(Color.fromRGBO(255, 236, 150, 0.85 * (1 - k))));
      }
    }

    // 5) Launcher desde el suelo: cuchillas blancas hacia arriba en los
    // pies del golpeado cuando sale disparado para arriba.
    final launchedUp = f.vy + f.lvy > 4000 && f.lastHitY < 40 * fx;
    if (heavy && launchedUp && age < lag + 10) {
      final k = inLag ? 0.0 : after / 10;
      final feet = toScreen(f.lastHitX, 0);
      for (var m = -3; m <= 3; m++) {
        final x = feet.dx + m * 5.0;
        final hgt = (18 + (3 - m.abs()) * 7) * (1 - k * 0.5);
        final blade = Path()
          ..moveTo(x - 2.5, feet.dy)
          ..lineTo(x + m * 1.5, feet.dy - hgt)
          ..lineTo(x + 2.5, feet.dy)
          ..close();
        c.drawPath(blade, _px(Color.fromRGBO(255, 255, 255, 0.9 * (1 - k))));
      }
      c.drawOval(
          Rect.fromCenter(center: feet, width: 50 * (1 + k), height: 8),
          _px(Color.fromRGBO(220, 255, 200, 0.6 * (1 - k))));
    }
  }

  /// Chispa con dirección (docs/specs/animacion.md §6): chica, hueca en
  /// el medio (se ven las siluetas), con rayas hacia donde sale el
  /// golpeado, una onda en arco que se abre hacia ese lado y, en los
  /// fuertes, un poco de fuego corrido en esa dirección.
  void _burstAimed(Canvas c, FighterState f, BodyMotion motion, Offset center, int age, int lag,
      double big, bool heavy, Color light, double Function(int) h) {
    final a = motion.hitAngle(f) * math.pi / 180;
    final u = Offset(math.cos(a), -math.sin(a));
    final n = Offset(-u.dy, u.dx);
    final inLag = age <= lag;
    final after = (age - lag).clamp(0, 99).toDouble();
    final r0 = big * 0.62;
    // 1) Chispazo del contacto: 2 cuadros, chico.
    if (age < 2) {
      c.drawCircle(center, r0,
          Paint()
            ..shader = ui.Gradient.radial(center, r0, [
              const Color(0xCCFFFFFF),
              const Color(0x66FFE278),
              const Color(0x00FFC040),
            ], [0, 0.5, 1]));
    }
    // 2) Estrella de 4 puntas finas, cruzada con la dirección (marca el
    // punto de contacto sin taparlo).
    if (inLag || after < 4) {
      final k = inLag ? 1.0 : 1 - after / 4;
      for (final d in [u, -u, n, -n]) {
        final len = (d == u ? 1.5 : (d == -u ? 0.7 : 0.9)) * big * k;
        final side = Offset(-d.dy, d.dx) * 1.6;
        final tip = center + d * len;
        final from = center + d * 3;
        c.drawPath(
            Path()
              ..moveTo(from.dx + side.dx, from.dy + side.dy)
              ..lineTo(tip.dx, tip.dy)
              ..lineTo(from.dx - side.dx, from.dy - side.dy)
              ..close(),
            _px(Color.fromRGBO(255, 255, 255, 0.95 * k)));
      }
    }
    // 3) Rayas de velocidad hacia donde sale (se corren con el tiempo).
    if (age < lag + 8) {
      final k = inLag ? 1.0 : 1 - after / 8;
      final cnt = heavy ? 6 : 4;
      for (var m = 0; m < cnt; m++) {
        final off = (h(m) - 0.5) * big * 1.1;
        final start = big * (0.5 + h(m + 9) * 0.5) + after * 2.5;
        final len = big * (0.6 + h(m + 20) * (heavy ? 1.1 : 0.6));
        final p0 = center + n * off + u * start;
        c.drawLine(p0, p0 + u * len * k,
            _line(Color.fromRGBO(255, 255, 255, 0.85 * k), heavy ? 2 : 1));
      }
    }
    // 4) Onda en arco que se abre hacia donde sale, del color del que pega.
    final ang = math.atan2(u.dy, u.dx);
    for (var k = 0; k < (heavy ? 2 : 1); k++) {
      final t = age - k * 3;
      if (t < 0 || t >= 14) continue;
      final kk = t / 14;
      final r = big * (0.5 + kk * 1.3);
      c.drawArc(Rect.fromCircle(center: center + u * (kk * big * 0.6), radius: r),
          ang - 1.0, 2.0, false,
          Paint()
            ..color = (k == 0 ? light : const Color(0xFFFFFFFF))
                .withValues(alpha: (1 - kk) * 0.9)
            ..strokeWidth = (1 - kk) * 3 + 1
            ..style = PaintingStyle.stroke);
    }
    // 5) Fuego corto en los fuertes, corrido hacia donde sale.
    if (heavy && !inLag && after < 12) {
      final k = after / 12;
      for (var m = 0; m < 4; m++) {
        final dist = big * (0.4 + h(m + 50) * 0.6) * (0.5 + k);
        final pos = center + u * dist + n * ((h(m + 40) - 0.5) * big * 0.8);
        final r = big * (0.22 + h(m + 60) * 0.15) * (1 - k * 0.6);
        c.drawCircle(pos, r, _px(Color.fromRGBO(255, 150, 40, 0.7 * (1 - k))));
        c.drawCircle(pos, r * 0.5, _px(Color.fromRGBO(255, 236, 150, 0.8 * (1 - k))));
      }
    }
  }

  /// Destello del súper: la pantalla se oscurece casi a negro (los
  /// luchadores se dibujan encima, brillantes) mientras el rival está
  /// congelado; aparece en 3 cuadros y se va en 6.
  void _superDarken(Canvas c, MatchState s) {
    for (final f in s.fighters) {
      if (f.act != Act.attack || f.moveSlot != MoveSlot.superArt) continue;
      final t = f.actFrame;
      const freeze = Simulation.superFreeze;
      if (t > freeze + 6) continue;
      final k = t <= 3 ? t / 3 : (t <= freeze ? 1.0 : 1 - (t - freeze) / 6);
      c.drawRect(Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
          _px(Color.fromRGBO(6, 6, 20, 0.82 * k)));
    }
  }

  /// Anillo del súper que se cierra sobre el rival durante el destello,
  /// con rayos que convergen.
  void _superRing(Canvas c, MatchState s, int i) {
    final f = s.fighters[i];
    if (f.act != Act.attack || f.moveSlot != MoveSlot.superArt) return;
    final t = f.actFrame;
    const freeze = Simulation.superFreeze;
    if (t > freeze + 2) return;
    final foe = s.fighters[1 - i];
    final center = toScreen(foe.x, foe.y + 26 * fx);
    final k = (t / freeze).clamp(0.0, 1.0);
    final r = 70 - 52 * k;
    final light = PlayerPalette.of[i].light;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..color = const Color(0xFFFFFFFF);
    // Anillo partido en 4 arcos que giran mientras se cierra.
    for (var q = 0; q < 4; q++) {
      final start = q * math.pi / 2 + k * 2.4;
      c.drawArc(Rect.fromCircle(center: center, radius: r), start, 1.2,
          false, ring);
    }
    c.drawCircle(
        center,
        r - 6,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = light.withValues(alpha: 0.9));
    c.drawCircle(
        center,
        r - 6,
        Paint()
          ..shader = ui.Gradient.radial(center, r - 6, [
            light.withValues(alpha: 0.05),
            light.withValues(alpha: 0.35 * k),
          ]));
    for (var n = 0; n < 12; n++) {
      final a = n * math.pi / 6 + 0.2;
      final d = Offset(math.cos(a), math.sin(a));
      c.drawLine(center + d * (r + 30 - 20 * k), center + d * (r + 4),
          _line(light.withValues(alpha: 0.8), 1));
    }
  }

  void _effects(Canvas c, MatchState s, Simulation sim) {
    for (var i = 0; i < 2; i++) {
      final f = s.fighters[i];
      final age = s.frame - f.lastHitFrame;
      if (age >= 0) _hitBurst(c, s, i);
      _superRing(c, s, i);
      // Estela de humo del lanzado: una nube cada 3 cuadros mientras vuela
      // rápido después de un golpe; se desvanecen en 24 cuadros.
      final trail = _trail[i];
      trail.removeWhere((e) => s.frame - e.$3 >= 24 || s.frame < e.$3);
      final fly = math.sqrt(f.vx.toDouble() * f.vx + f.vy.toDouble() * f.vy);
      final falling = _floor != null && _floor!.mode != FloorMode.none &&
          _floor!.mode != FloorMode.crack;
      if (falling) trail.clear();
      if (!falling &&
          (f.act == Act.hitstun || f.act == Act.tumble) &&
          f.hitlag == 0 &&
          fly > 3800 &&
          s.frame % 3 == 0 &&
          (trail.isEmpty || trail.last.$3 != s.frame)) {
        trail.add((f.x, f.y + 22 * fx, s.frame));
      }
      for (final (x, y, born) in trail) {
        final k = (s.frame - born) / 24;
        c.drawCircle(toScreen(x, y) + Offset(0, -k * 4), 3 + k * 5,
            _px(Color.fromRGBO(220, 220, 236, 0.55 * (1 - k))));
      }
      final pAge = s.frame - f.parryFrame;
      if (pAge >= 0 && pAge < 20) {
        // Dos anillos que se abren y destellos en estrella desde el cuerpo.
        final center = toScreen(f.x, f.y + 26 * fx);
        final k = pAge / 20;
        c.drawCircle(center, 10 + pAge * 2.6,
            _line(Color.fromRGBO(255, 255, 255, 1 - k), 3));
        if (pAge >= 3) {
          c.drawCircle(center, 6 + (pAge - 3) * 1.8,
              _line(Color.fromRGBO(200, 235, 255, 1 - k), 1.5));
        }
        if (pAge < 12) {
          final ray = _line(Color.fromRGBO(255, 255, 255, 1 - pAge / 12), 2);
          for (var r = 0; r < 8; r++) {
            final ang = r * math.pi / 4 + math.pi / 8;
            final dir = Offset(math.cos(ang), math.sin(ang));
            c.drawLine(center + dir * (12 + pAge * 3.0),
                center + dir * (18 + pAge * 4.5), ray);
          }
        }
      }
      final tAge = s.frame - f.techFrame;
      if (tAge >= 0 && tAge < 14) {
        final base = toScreen(f.x, f.y);
        for (final d in [-1.0, 1.0]) {
          c.drawRect(
            Rect.fromCenter(
              center: base + Offset(d * (6 + tAge * 1.5), -2),
              width: 4,
              height: 4,
            ),
            _px(Color.fromRGBO(255, 255, 255, 1 - tAge / 14)),
          );
        }
      }
      // Polvo: nubes redondas que crecen y se desvanecen al hacer dash,
      // aterrizar, frenar, saltar y deslizar (sale del estado: sin
      // partículas que guardar; el rollback no las rompe).
      final base = toScreen(f.x, f.y);
      void puff(Offset at, double age, double life, double size) {
        if (age < 0 || age >= life) return;
        final k = age / life;
        c.drawCircle(at + Offset(0, -size * k * 0.8), size * (0.5 + k * 0.7),
            _px(Color.fromRGBO(196, 200, 228, 0.75 * (1 - k))));
      }
      if (f.act == Act.dash) {
        final k = f.actFrame.toDouble();
        puff(base + Offset(-f.facing * (5 + k * 0.6), -2), k, 14, 5);
        puff(base + Offset(-f.facing * (10 + k * 0.9), -3), k - 2, 14, 4);
      }
      if (f.act == Act.run && f.actFrame % 8 < 6) {
        final k = (f.actFrame % 8).toDouble();
        puff(base + Offset(-f.facing * (4 + k), -1), k, 6, 3);
      }
      final speed = f.vx.abs() / fx;
      if (f.grounded && speed > 1.4 &&
          (f.act == Act.idle || f.act == Act.land || f.act == Act.walk ||
              f.act == Act.slide)) {
        // Frenada o deslizamiento (wavedash): estela de polvo en los pies.
        final k = (s.frame % 4).toDouble();
        final back = f.vx > 0 ? -1.0 : 1.0;
        puff(base + Offset(back * (3 + k * 2), -1), k, 4, 3 + speed * 0.6);
      }
      if (f.act == Act.slide) {
        // Wavedash: el golpe contra el piso levanta polvo a los dos lados
        // y una raya de roce queda detrás de los pies.
        final k = f.actFrame.toDouble();
        for (final d in [-1.0, 1.0]) {
          puff(base + Offset(d * (5 + k * 1.4), -1), k, 12, 4);
        }
        if (speed > 1) {
          final back = f.vx > 0 ? -1.0 : 1.0;
          c.drawLine(base + Offset(back * 4, 0),
              base + Offset(back * (4 + speed * 5), 0),
              _line(Color.fromRGBO(230, 232, 250, 0.5 * (speed / 4.5).clamp(0.0, 1.0)), 1.5));
        }
      }
      if (f.act == Act.dash && f.timer == 1) {
        // Backdash: impulso con los pies de adelante y polvo al caer.
        final k = f.actFrame.toDouble();
        puff(base + Offset(f.facing * (4 + k * 0.5), -1), k, 10, 4);
        final land = k - Roster.all[s.characters[i]].stats.dashFrames * 0.7;
        for (final d in [-1.0, 1.0]) {
          puff(base + Offset(d * (4 + land * 1.2), -1), land, 10, 3);
        }
      }
      if (f.act == Act.land) {
        final k = f.actFrame.toDouble();
        final big = 4 + f.timer * 0.35;
        for (final d in [-1.0, 1.0]) {
          puff(base + Offset(d * (6 + k * 1.6), -1), k, 14, big);
        }
      }
      if (f.act == Act.air && f.actFrame < 12 && f.y < 30 * fx && f.vy > 0) {
        puff(base + const Offset(0, -1), f.actFrame.toDouble(), 12, 5);
      }
      // Dormida (Descanso): «z» que suben desde la cabeza.
      if (f.act == Act.attack && f.moveSlot == MoveSlot.dspecial) {
        final m = Roster.all[s.characters[i]].move(MoveSlot.dspecial);
        if (m.holdStrike && f.actFrame > 4 && f.actFrame < m.total - 14) {
          for (var k = 0; k < 3; k++) {
            final age = (f.actFrame + k * 16) % 48;
            final q = toScreen(f.x, f.y + 14 * fx) +
                Offset(f.facing * (6 + age * 0.3) + math.sin(age * 0.2) * 2,
                    -age * 0.6);
            final sz = 2 + age / 16;
            final col = _line(
                Color.fromRGBO(220, 230, 255, 1 - age / 48), 1);
            c.drawLine(q + Offset(-sz, -sz), q + Offset(sz, -sz), col);
            c.drawLine(q + Offset(sz, -sz), q + Offset(-sz, sz), col);
            c.drawLine(q + Offset(-sz, sz), q + Offset(sz, sz), col);
          }
        }
      }
      // Caída rápida: destello en el cuerpo (como en Melee).
      final ffAge = s.frame - f.fastFallFrame;
      if (ffAge >= 0 && ffAge < 8 && !f.grounded) {
        final q = toScreen(f.x, f.y + 30 * fx);
        final r = 3 + ffAge * 1.5;
        final col = _line(Color.fromRGBO(255, 255, 255, 1 - ffAge / 8), 1);
        c.drawLine(q + Offset(-r, 0), q + Offset(r, 0), col);
        c.drawLine(q + Offset(0, -r * 1.4), q + Offset(0, r * 1.4), col);
        c.drawLine(q + Offset(-r * 0.5, -r * 0.5), q + Offset(r * 0.5, r * 0.5), col);
        c.drawLine(q + Offset(-r * 0.5, r * 0.5), q + Offset(r * 0.5, -r * 0.5), col);
      }
      if (f.fastFall && !f.grounded) {
        // Rayas de velocidad arriba del cuerpo mientras cae rápido.
        final q = toScreen(f.x, f.y + 56 * fx);
        for (final dx in [-5.0, 0.0, 5.0]) {
          final len = 6 + ((s.frame + dx.toInt()) % 3) * 2.0;
          c.drawLine(q + Offset(dx, 0), q + Offset(dx, -len),
              _line(const Color(0x88FFFFFF), 1));
        }
      }
      // Rebote contra la pared: polvo y grietas de luz en la pared.
      final wAge = s.frame - f.wallFrame;
      final techOk = s.frame - f.techFrame < 30;
      if (wAge >= 0 && wAge < 24 && !techOk) {
        // Golpe contra la pared (sin tech): onda aplastada sobre la
        // pared, grietas, cascotes y polvo.
        final st = sim.stage;
        final wx = toScreen((f.x > 0 ? st.wallRight : st.wallLeft) * fx, 0).dx;
        final cy = toScreen(f.x, f.y + 24 * fx).dy;
        final dir = f.x > 0 ? -1.0 : 1.0;
        final k = wAge / 24;
        final a = 1 - k;
        c.drawOval(
            Rect.fromCenter(
                center: Offset(wx + dir * 2, cy),
                width: 10 + k * 18,
                height: 26 + k * 60),
            _line(Color.fromRGBO(255, 240, 200, a), 3));
        for (var j = -3; j <= 3; j++) {
          final len = 10 + wAge * 1.6 - j.abs() * 3;
          c.drawLine(Offset(wx, cy + j * 7),
              Offset(wx + dir * len, cy + j * 11), _line(Color.fromRGBO(255, 250, 230, a), 2));
        }
        _splash(c, Offset(wx, cy), Offset(dir, 0), wAge.toDouble(), f.wallFrame);
        // Grietas en la pared (zigzag fijo por golpe).
        final seed = f.wallFrame * 7;
        for (var j = 0; j < 4; j++) {
          var p = Offset(wx, cy);
          for (var q = 0; q < 4; q++) {
            final n = Offset(-dir * 0.0, (j - 1.5) * 9 + ((seed + j * 5 + q * 3) % 7 - 3) * 2.0);
            final np = p + n * 0.5 + Offset(0, (j - 1.5) * 4);
            c.drawLine(p, np, _line(Color.fromRGBO(30, 20, 40, a), 2));
            p = np;
          }
        }
        for (var j = 0; j < 6; j++) {
          final ang = (j / 6 - 0.5) * 2.2;
          final sp = 1.5 + (seed + j) % 3;
          final pos = Offset(wx + dir * (wAge * sp * math.cos(ang)),
              cy + wAge * sp * math.sin(ang) + 0.08 * wAge * wAge);
          c.drawRect(Rect.fromCenter(center: pos, width: 3, height: 3),
              _px(Color.fromRGBO(200, 196, 220, a)));
        }
      }
      if ((f.act == Act.knockdown || f.act == Act.ko) && f.actFrame < 30) {
        // Tech fallado: cae aplastado. Onda en el piso, polvo a los dos
        // lados, cascotes y el cartel «SIN TECH».
        final t = f.actFrame.toDouble();
        final k = t / 30;
        final a = 1 - k;
        c.drawOval(
            Rect.fromCenter(
                center: base + const Offset(0, -1),
                width: 24 + t * 4,
                height: 5 + t * 0.6),
            _line(Color.fromRGBO(255, 244, 214, a), 3));
        for (final side in [-1.0, 1.0]) {
          for (var j = 0; j < 3; j++) {
            final d = 8 + t * (1.6 + j * 0.5);
            c.drawCircle(base + Offset(side * d, -3 - j * 2 - t * 0.2),
                3 + t * 0.35 + j, _px(Color.fromRGBO(196, 200, 228, 0.7 * a)));
          }
          for (var j = 0; j < 3; j++) {
            final vx = side * (1.2 + j * 0.8), vy = -3.0 - j;
            c.drawRect(
                Rect.fromCenter(
                    center: base + Offset(vx * t, vy * t + 0.22 * t * t),
                    width: 3,
                    height: 3),
                _px(Color.fromRGBO(150, 140, 170, a)));
          }
        }
        _splash(c, base, const Offset(0, -1), t, f.actFrame + f.x ~/ fx);
      }
    }
  }

  /// Splash de «no hizo tech» (reemplaza al cartel «SIN TECH»): una
  /// corona de gotas que salta desde el impacto hacia [out] (arriba en el
  /// suelo, hacia el centro en la pared) y cae con gravedad, más una
  /// mancha aplastada que se encoge. [t] en cuadros desde el golpe.
  void _splash(Canvas c, Offset at, Offset out, double t, int seed) {
    if (t >= 26) return;
    final a = 1 - t / 26;
    final ground = out.dy != 0;
    // Dirección «afuera» (perpendicular a la superficie) y «a lo largo».
    final n = ground ? const Offset(0, -1) : Offset(out.dx, 0);
    final along = ground ? const Offset(1, 0) : const Offset(0, 1);
    // Mancha aplastada sobre la superficie.
    final splat = (1 - t / 26) * 22 + 8;
    c.drawOval(
        Rect.fromCenter(
            center: at + n * 1.5,
            width: ground ? splat * 2 : 5,
            height: ground ? 5 : splat * 2),
        _px(Color.fromRGBO(255, 246, 225, 0.55 * a)));
    // Corona: 11 gotas en abanico, rápidas al centro y bajas a los lados.
    for (var j = 0; j < 11; j++) {
      final u = j / 10 * 2 - 1; // -1..1 a lo largo de la superficie
      final jitter = ((seed * 31 + j * 17) % 7 - 3) * 0.12;
      final spOut = 3.4 - 1.9 * u.abs() + jitter;
      final spAlong = u * 2.6;
      // Gravedad: en el suelo tira hacia abajo (contra «afuera»); en la
      // pared las gotas caen hacia el piso.
      final g = 0.2 * t * t;
      final p = at +
          n * (spOut * t) +
          along * (spAlong * t) +
          (ground ? Offset(0, g) : Offset(0, g * 0.8));
      if (ground && p.dy > at.dy) continue; // ya volvió al piso
      final size = 4.0 - 2.5 * (t / 26) - u.abs();
      c.drawRect(
          Rect.fromCenter(center: p, width: size.clamp(1.5, 4), height: (size * 1.6).clamp(2, 6)),
          _px(Color.fromRGBO(255, 255, 255, a)));
    }
    // Destello corto del impacto (primeros 5 cuadros).
    if (t < 5) {
      final r = 10 + t * 5;
      final col = _line(Color.fromRGBO(255, 255, 255, 1 - t / 5), 2);
      c.drawLine(at - along * r, at + along * r, col);
      c.drawLine(at, at + n * (r * 0.8), col);
    }
  }

  /// Pares de huesos del esqueleto (para dibujar fantasmas).
  static const List<(int, int)> _bones = [
    (Skeleton.hip, Skeleton.neck),
    (Skeleton.shoulder, Skeleton.elbowF), (Skeleton.elbowF, Skeleton.handF),
    (Skeleton.shoulder, Skeleton.elbowB), (Skeleton.elbowB, Skeleton.handB),
    (Skeleton.hip, Skeleton.kneeF), (Skeleton.kneeF, Skeleton.footF),
    (Skeleton.hip, Skeleton.kneeB), (Skeleton.kneeB, Skeleton.footB),
  ];

  /// Trayectoria del lanzado (entrenamiento, como en *A Few Quick
  /// Matches*): puntos amarillos de por dónde va a volar, ya con el DI.
  void _trajectories(Canvas c, MatchState s, Simulation sim) {
    for (var i = 0; i < 2; i++) {
      final f = s.fighters[i];
      final flying = f.act == Act.hitstun || f.act == Act.tumble;
      if (!flying) {
        _path[i].clear();
        continue;
      }
      if (f.hitlag == 0 && _pathHit[i] != f.lastHitFrame) {
        _pathHit[i] = f.lastHitFrame;
        _path[i].clear();
        final copy = s.copy();
        for (var k = 0; k < 70; k++) {
          sim.step(copy, 0, 0);
          final g = copy.fighters[i];
          _path[i].add(Offset(g.x.toDouble(), g.y.toDouble()));
          if (g.grounded && k > 2) break;
          if (g.act != Act.hitstun && g.act != Act.tumble) break;
        }
      }
      final hdef = Roster.all[s.characters[i]].stats.height * fx ~/ 2;
      for (var k = 1; k < _path[i].length; k += 2) {
        final q = toScreen(_path[i][k].dx.round(), _path[i][k].dy.round() + hdef);
        c.drawRect(Rect.fromCenter(center: q, width: 2, height: 2),
            _px(const Color(0xDDFFE14D)));
      }
    }
  }

  void _boxes(Canvas c, MatchState s, Simulation sim) {
    for (var i = 0; i < 2; i++) {
      final f = s.fighters[i];
      final hb = sim.hurtbox(s, i);
      final rect = Rect.fromPoints(
        toScreen(hb.$1, hb.$2),
        toScreen(hb.$3, hb.$4),
      );
      final intang = sim.intangible(s, i);
      c.drawRect(
        rect,
        _px(intang ? const Color(0x553C8CFF) : const Color(0x55FFE14D)),
      );
      c.drawRect(
        rect,
        _line(intang ? const Color(0xFF3C8CFF) : const Color(0xFFFFE14D), 1),
      );
      if (f.act == Act.attack) {
        final m = sim.charOf(s, i).move(f.moveSlot!);
        for (final h in m.hitboxes) {
          if (!h.activeAt(f.actFrame)) continue;
          final used = f.hitMask & (1 << h.group) != 0;
          final cpos = toScreen(f.x + h.x * f.facing * fx, f.y + h.y * fx);
          c.drawCircle(
            cpos,
            h.r.toDouble(),
            _px(used ? const Color(0x44AA44FF) : const Color(0x66FF2A2A)),
          );
          c.drawCircle(cpos, h.r.toDouble(), _line(const Color(0xFFFF2A2A), 1));
        }
      }
    }
    for (final pr in s.projectiles) {
      if (!pr.active) continue;
      final def = Simulation.projectileDef(pr);
      final r = pr.boom > 0 ? def.explosion!.r : def.hitbox.r;
      c.drawCircle(
        toScreen(pr.x, pr.y),
        r.toDouble(),
        _line(const Color(0xFFFF2A2A), 1),
      );
    }
  }

  void _offscreen(Canvas c, MatchState s) {
    for (var i = 0; i < 2; i++) {
      final f = s.fighters[i];
      final p = toScreen(f.x, f.y + 26 * fx);
      if (p.dx >= 0 && p.dx < width && p.dy >= 0 && p.dy < height) continue;
      final q = Offset(p.dx.clamp(10, width - 10), p.dy.clamp(10, height - 10));
      final pal = PlayerPalette.of[i];
      c.drawCircle(q, 8, _px(const Color(0xCC1A1020)));
      c.drawCircle(q, 8, _line(pal.main, 1));
      final dir = (p - q);
      final n = dir / math.max(1, dir.distance);
      final tip = q + n * 11;
      c.drawLine(q + n * 8, tip, _line(pal.main, 2));
      c.drawCircle(q, 3, _px(pal.main));
    }
  }
}
