import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../core/fixed/fx.dart';
import '../domain/fighter_state.dart';
import '../domain/match_state.dart';
import '../domain/move.dart';
import '../domain/roster.dart';
import '../domain/simulation.dart';
import '../domain/stage.dart';
import 'stick_rig.dart';

/// Colores de cada jugador (P1 cálido, P2 frío).
class PlayerPalette {
  const PlayerPalette(this.main, this.dark, this.light);
  final Color main, dark, light;

  static const p1 = PlayerPalette(
      Color(0xFFF2603F), Color(0xFF9E3322), Color(0xFFFFB199));
  static const p2 = PlayerPalette(
      Color(0xFF3F8EF2), Color(0xFF22509E), Color(0xFF99C8FF));
  static const of = [p1, p2];
}

class RenderOptions {
  bool showBoxes = false;
}

/// Dibuja la partida en una imagen chica (pixel art real: 640×360, sin
/// suavizado) que luego se escala por un entero (docs/specs/arte.md).
class MatchRenderer {
  MatchRenderer();

  static const int width = 640, height = 360;

  /// Suelo principal en la pantalla chica.
  static const double groundY = 262;
  static const double centerX = 320;

  final List<StickAnimator> _anim = [StickAnimator(), StickAnimator()];
  ui.Image? _background;
  final RenderOptions options = RenderOptions();
  int _viewFrame = 0;

  static Offset toScreen(int x, int y) =>
      Offset(centerX + x / fx, groundY - y / fx);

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
  ui.Image render(MatchState s, Simulation sim) {
    _viewFrame++;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec, const Rect.fromLTWH(0, 0, 640, 360));
    c.drawImage(_background ??= _buildBackground(sim.stage), Offset.zero, Paint());
    _clouds(c);
    for (var i = 0; i < 2; i++) {
      _shadow(c, s, i, sim);
    }
    // El que ataca se dibuja encima.
    final order = s.fighters[0].act == Act.attack ? [1, 0] : [0, 1];
    for (final i in order) {
      _fighter(c, s, i, sim);
    }
    _projectiles(c, s);
    _effects(c, s, sim);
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

  ui.Image _buildBackground(StageDef st) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    // Cielo en franjas con tramado (dither) entre cada una.
    const bands = [
      Color(0xFF2B1B4A), Color(0xFF45276A), Color(0xFF6B3480), //
      Color(0xFF9C4589), Color(0xFFCB5F7E), Color(0xFFEA8A6B), Color(0xFFF7B66B),
    ];
    const bandH = 40.0;
    for (var b = 0; b < bands.length; b++) {
      c.drawRect(Rect.fromLTWH(0, b * bandH, 640, bandH), _px(bands[b]));
      if (b + 1 < bands.length) {
        final pts = <Offset>[];
        final y0 = (b + 1) * bandH - 4;
        for (var y = 0; y < 4; y++) {
          for (var x = (y & 1); x < 640; x += y < 2 ? 4 : 2) {
            pts.add(Offset(x + 0.5, y0 + y + 0.5));
          }
        }
        c.drawPoints(ui.PointMode.points, pts,
            _px(bands[b + 1])..strokeWidth = 1);
      }
    }
    final last = bands.last;
    c.drawRect(Rect.fromLTWH(0, bands.length * bandH, 640, 360), _px(last));
    // Sol.
    c.drawCircle(const Offset(470, 236), 34, _px(const Color(0xFFFFD98A)));
    c.drawCircle(const Offset(470, 236), 26, _px(const Color(0xFFFFEDB8)));
    // Torres lejanas (siluetas con ventanas).
    final rnd = math.Random(4);
    for (var i = 0; i < 14; i++) {
      final w = 18.0 + rnd.nextInt(26);
      final x = i * 48.0 + rnd.nextInt(20) - 10;
      final h = 60.0 + rnd.nextInt(120);
      final top = 300 - h;
      c.drawRect(Rect.fromLTWH(x, top, w, h + 60), _px(const Color(0xFF3A2350)));
      c.drawRect(Rect.fromLTWH(x + w / 2 - 3, top - 8, 6, 8),
          _px(const Color(0xFF3A2350)));
      for (var wy = top + 6; wy < 290; wy += 12) {
        if (rnd.nextInt(3) == 0) {
          c.drawRect(Rect.fromLTWH(x + 4, wy, 3, 4),
              _px(const Color(0xFFF7C96B)));
        }
      }
    }
    // Neblina baja.
    c.drawRect(const Rect.fromLTWH(0, 300, 640, 60), _px(const Color(0x664A2A60)));

    // Plataforma principal: bloque de piedra de la Torre.
    final l = centerX + st.mainLeft, r = centerX + st.mainRight;
    const top = groundY;
    final depth = st.mainDepth.toDouble();
    c.drawRect(Rect.fromLTRB(l, top, r, top + depth), _px(const Color(0xFF5E5266)));
    // Ladrillos.
    final mortar = _px(const Color(0xFF443A4C));
    for (var row = 0; row * 8.0 < depth; row++) {
      final y = top + 4 + row * 8.0;
      c.drawRect(Rect.fromLTRB(l, y, r, y + 1), mortar);
      for (var x = l + (row.isOdd ? 10 : 0); x < r; x += 20) {
        c.drawRect(Rect.fromLTWH(x, y, 1, 8), mortar);
      }
    }
    // Pasto y borde iluminado.
    c.drawRect(Rect.fromLTRB(l - 2, top - 1, r + 2, top + 3),
        _px(const Color(0xFF7BC26B)));
    c.drawRect(Rect.fromLTRB(l - 2, top - 2, r + 2, top - 1),
        _px(const Color(0xFFB8E6A0)));
    // Base afinada.
    c.drawRect(Rect.fromLTRB(l + 8, top + depth, r - 8, top + depth + 6),
        _px(const Color(0xFF443A4C)));
    c.drawRect(Rect.fromLTRB(l + 24, top + depth + 6, r - 24, top + depth + 10),
        _px(const Color(0xFF34293D)));
    // Orillas.
    c.drawRect(Rect.fromLTWH(l - 3, top - 2, 3, 6), _px(const Color(0xFFE8D9A8)));
    c.drawRect(Rect.fromLTWH(r, top - 2, 3, 6), _px(const Color(0xFFE8D9A8)));
    // Plataformas de madera.
    for (final p in st.platforms) {
      final y = groundY - p.y;
      final pl = centerX + p.left, pr = centerX + p.right;
      c.drawRect(Rect.fromLTRB(pl, y, pr, y + 4), _px(const Color(0xFF8A5A3B)));
      c.drawRect(Rect.fromLTRB(pl, y, pr, y + 1), _px(const Color(0xFFD9A066)));
      c.drawRect(Rect.fromLTRB(pl, y + 4, pr, y + 5), _px(const Color(0xFF5A3A28)));
      for (var x = pl + 6; x < pr; x += 14) {
        c.drawRect(Rect.fromLTWH(x, y + 5, 2, 6), _px(const Color(0xFF5A3A28)));
      }
    }
    final pic = rec.endRecording();
    final img = pic.toImageSync(width, height);
    pic.dispose();
    return img;
  }

  void _clouds(Canvas c) {
    final t = _viewFrame * 0.08;
    final paint = _px(const Color(0x55FFE6D0));
    for (var i = 0; i < 5; i++) {
      final x = ((i * 157 + t * (0.5 + i * 0.15)) % 760) - 60;
      final y = 30.0 + i * 23;
      c.drawRect(Rect.fromLTWH(x.floorToDouble(), y, 46, 6), paint);
      c.drawRect(Rect.fromLTWH(x.floorToDouble() + 8, y - 4, 26, 4), paint);
      c.drawRect(Rect.fromLTWH(x.floorToDouble() + 14, y + 6, 20, 3), paint);
    }
  }

  // ------------------------------------------------------------------
  // Luchadores
  // ------------------------------------------------------------------

  void _shadow(Canvas c, MatchState s, int i, Simulation sim) {
    final f = s.fighters[i];
    if (f.act == Act.dead) return;
    final st = sim.stage;
    final x = f.x / fx;
    double? ground;
    if (x >= st.mainLeft && x <= st.mainRight) ground = 0;
    for (final p in st.platforms) {
      if (x >= p.left && x <= p.right && f.y / fx >= p.y) {
        if (ground == null || p.y > ground) ground = p.y.toDouble();
      }
    }
    if (ground == null) return;
    final h = (f.y / fx - ground).clamp(0, 200);
    final w = (14 - h / 12).clamp(4, 14).toDouble();
    c.drawRect(
        Rect.fromCenter(
            center: Offset((centerX + x).roundToDouble(), groundY - ground + 1),
            width: w * 2,
            height: 2),
        _px(const Color(0x66000000)));
  }

  void _fighter(Canvas c, MatchState s, int i, Simulation sim) {
    final f = s.fighters[i];
    if (f.act == Act.dead) return;
    final ch = Roster.all[s.characters[i]];
    final pal = PlayerPalette.of[i];
    final anim = _anim[i];
    final pose = anim.smooth(anim.target(f, ch, s.frame));
    final feet = toScreen(f.x, f.y);
    final scale = ch.stats.height / 52;
    final sk = StickAnimator.solve(pose, feet, f.facing, scale);
    final p = sk.points;

    final intang = sim.intangible(s, i) && f.act != Act.respawn;
    final blink = intang && (s.frame ~/ 3).isEven;
    final hitFlash = s.frame - f.lastHitFrame < 3 && f.lastHitDamage > 0;
    final main = hitFlash ? const Color(0xFFFFFFFF) : pal.main;
    final dark = hitFlash ? const Color(0xFFDDDDDD) : pal.dark;
    final back = _line(dark, 2);
    final front = _line(main, 2);

    if (f.act == Act.respawn) {
      final y = feet.dy + 2;
      c.drawRect(Rect.fromLTWH(feet.dx - 14, y, 28, 3), _px(const Color(0xFFFFF2B0)));
    }

    // Cola del accesorio (bandana de Kael / coleta de Brisa) — física
    // falsa: se va hacia atrás según la velocidad.
    final head = p[Skeleton.head];
    final vel = (f.vx + f.lvx) / fx;
    final sway = math.sin(s.frame * 0.25) * 1.5;
    final tailDir = -f.facing.toDouble();
    final trail = 6 + vel.abs() * 1.6;
    final accent = _line(ch.id == 'brisa' ? pal.light : const Color(0xFFFFE08A), 1);
    if (ch.id == 'brisa') {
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

    // Extremidades de atrás, cuerpo, extremidades de adelante.
    c.drawLine(p[Skeleton.shoulder], p[Skeleton.elbowB], back);
    c.drawLine(p[Skeleton.elbowB], p[Skeleton.handB], back);
    c.drawLine(p[Skeleton.hip], p[Skeleton.kneeB], back);
    c.drawLine(p[Skeleton.kneeB], p[Skeleton.footB], back);
    c.drawLine(p[Skeleton.hip], p[Skeleton.neck], _line(main, 3));
    c.drawLine(p[Skeleton.hip], p[Skeleton.kneeF], front);
    c.drawLine(p[Skeleton.kneeF], p[Skeleton.footF], front);
    c.drawLine(p[Skeleton.shoulder], p[Skeleton.elbowF], front);
    c.drawLine(p[Skeleton.elbowF], p[Skeleton.handF], front);
    // Cabeza: círculo relleno + ojo.
    final hr = 5 * scale;
    c.drawCircle(head, hr, _px(main));
    c.drawCircle(head, hr, _line(dark, 1));
    final eye = head + Offset(f.facing * 2.0 * scale, -1);
    c.drawRect(Rect.fromLTWH(eye.dx.floorToDouble(), eye.dy.floorToDouble(), 1, 2),
        _px(const Color(0xFF1A1020)));
    // Manos y pies como «pixel» más claro.
    for (final k in [Skeleton.handF, Skeleton.footF]) {
      c.drawRect(
          Rect.fromCenter(center: p[k], width: 3, height: 3), _px(pal.light));
    }
    if (blink) {
      c.drawCircle(head, hr + 2, _line(const Color(0xCCFFFFFF), 1));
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
    if (f.act == Act.shieldBreak || f.act == Act.parried) {
      // Estrellitas de mareo.
      for (var k = 0; k < 3; k++) {
        final a = s.frame * 0.15 + k * 2.1;
        final q = head + Offset(math.cos(a) * 8, -8 + math.sin(a) * 2);
        c.drawRect(Rect.fromCenter(center: q, width: 2, height: 2),
            _px(const Color(0xFFFFE066)));
      }
    }
  }

  void _projectiles(Canvas c, MatchState s) {
    for (final pr in s.projectiles) {
      if (!pr.active) continue;
      final pos = toScreen(pr.x, pr.y);
      final pal = PlayerPalette.of[pr.owner];
      final dir = pr.vx >= 0 ? 1.0 : -1.0;
      if (Roster.all[pr.character].id == 'brisa') {
        final path = Path()
          ..moveTo(pos.dx + dir * 6, pos.dy)
          ..quadraticBezierTo(pos.dx - dir * 2, pos.dy - 9, pos.dx - dir * 4, pos.dy - 8)
          ..quadraticBezierTo(pos.dx + dir * 1, pos.dy, pos.dx - dir * 4, pos.dy + 8)
          ..quadraticBezierTo(pos.dx - dir * 2, pos.dy + 9, pos.dx + dir * 6, pos.dy);
        c.drawPath(path, _px(pal.light));
        c.drawPath(path, _line(const Color(0xFFFFFFFF), 1));
      } else {
        for (var k = 1; k <= 3; k++) {
          c.drawRect(
              Rect.fromCenter(
                  center: pos - Offset(dir * k * 5, 0), width: 6.0 - k, height: 6.0 - k),
              _px(pal.light.withValues(alpha: 0.6)));
        }
        final pulse = (pr.age ~/ 4).isEven ? 7.0 : 6.0;
        c.drawCircle(pos, pulse, _px(const Color(0xFFFFD34D)));
        c.drawCircle(pos, 3, _px(const Color(0xFFFFFFFF)));
      }
    }
  }

  void _effects(Canvas c, MatchState s, Simulation sim) {
    for (var i = 0; i < 2; i++) {
      final f = s.fighters[i];
      final age = s.frame - f.lastHitFrame;
      if (age >= 0 && age < 12 && f.act != Act.dead) {
        // Chispa de golpe: rayos que crecen según el daño.
        final center = toScreen(f.lastHitX, f.lastHitY);
        final blocked = f.lastHitDamage == 0;
        final size = blocked ? 8.0 : 6 + f.lastHitDamage / 12;
        final grow = 0.5 + age / 12 * 0.8;
        final col = blocked
            ? const Color(0xFF9AD8FF)
            : (age < 4 ? const Color(0xFFFFFFFF) : const Color(0xFFFFD34D));
        for (var k = 0; k < 8; k++) {
          final a = k * math.pi / 4 + (k.isEven ? 0 : 0.2);
          final len = (k.isEven ? size : size * 0.6) * grow;
          c.drawLine(center + Offset(math.cos(a), math.sin(a)) * (len * 0.4),
              center + Offset(math.cos(a), math.sin(a)) * len, _line(col, age < 4 ? 2 : 1));
        }
      }
      final pAge = s.frame - f.parryFrame;
      if (pAge >= 0 && pAge < 16) {
        final center = toScreen(f.x, f.y + 26 * fx);
        c.drawCircle(center, 10 + pAge * 2.0,
            _line(Color.fromRGBO(255, 255, 255, 1 - pAge / 16), 2));
      }
      final tAge = s.frame - f.techFrame;
      if (tAge >= 0 && tAge < 14) {
        final base = toScreen(f.x, f.y);
        for (final d in [-1.0, 1.0]) {
          c.drawRect(
              Rect.fromCenter(center: base + Offset(d * (6 + tAge * 1.5), -2),
                  width: 4, height: 4),
              _px(Color.fromRGBO(255, 255, 255, 1 - tAge / 14)));
        }
      }
      // Polvo: al hacer dash, aterrizar y saltar (sale del estado: sin
      // partículas que guardar).
      final base = toScreen(f.x, f.y);
      final dust = _px(const Color(0xAAE8D9C0));
      if (f.act == Act.dash && f.actFrame < 10) {
        final k = f.actFrame.toDouble();
        c.drawRect(Rect.fromCenter(center: base + Offset(-f.facing * (6 + k), -2 - k / 3),
            width: 5 - k / 3, height: 4 - k / 4), dust);
      }
      if (f.act == Act.land && f.actFrame < 8) {
        final k = f.actFrame.toDouble();
        for (final d in [-1.0, 1.0]) {
          c.drawRect(Rect.fromCenter(center: base + Offset(d * (8 + k * 1.5), -1),
              width: 4, height: 3), dust);
        }
      }
      if (f.act == Act.knockdown && f.actFrame < 10) {
        c.drawRect(Rect.fromCenter(center: base + Offset(0, -2),
            width: 30.0 - f.actFrame, height: 4), dust);
      }
    }
  }

  void _boxes(Canvas c, MatchState s, Simulation sim) {
    for (var i = 0; i < 2; i++) {
      final f = s.fighters[i];
      if (f.act == Act.dead) continue;
      final hb = sim.hurtbox(s, i);
      final rect = Rect.fromPoints(toScreen(hb.$1, hb.$2), toScreen(hb.$3, hb.$4));
      final intang = sim.intangible(s, i);
      c.drawRect(rect, _px(intang ? const Color(0x553C8CFF) : const Color(0x55FFE14D)));
      c.drawRect(rect, _line(intang ? const Color(0xFF3C8CFF) : const Color(0xFFFFE14D), 1));
      if (f.act == Act.attack) {
        final m = sim.charOf(s, i).move(f.moveSlot!);
        for (final h in m.hitboxes) {
          if (!h.activeAt(f.actFrame)) continue;
          final used = f.hitMask & (1 << h.group) != 0;
          final cpos = toScreen(f.x + h.x * f.facing * fx, f.y + h.y * fx);
          c.drawCircle(cpos, h.r.toDouble(),
              _px(used ? const Color(0x44AA44FF) : const Color(0x66FF2A2A)));
          c.drawCircle(cpos, h.r.toDouble(), _line(const Color(0xFFFF2A2A), 1));
        }
      }
    }
    for (final pr in s.projectiles) {
      if (!pr.active) continue;
      final r = Roster.all[pr.character].move(MoveSlot.nspecial).projectile!.hitbox.r;
      c.drawCircle(toScreen(pr.x, pr.y), r.toDouble(), _line(const Color(0xFFFF2A2A), 1));
    }
  }

  void _offscreen(Canvas c, MatchState s) {
    for (var i = 0; i < 2; i++) {
      final f = s.fighters[i];
      if (f.act == Act.dead) continue;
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
