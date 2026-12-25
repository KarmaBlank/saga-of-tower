import 'dart:math' as math;
import 'dart:ui';

import '../../../core/fixed/fx.dart';
import '../domain/character.dart';
import '../domain/fighter_state.dart';
import 'stick_rig.dart';

/// Movimiento secundario del cuerpo, encima de la pose de [StickAnimator]
/// (docs/specs/animacion.md §6). Solo vista: no toca la simulación ni
/// cambia cuándo pega o termina nada.
///
/// - Inercia: brazos, piernas y cabeza son resortes que se quedan atrás
///   cuando el cuerpo acelera y siguen de largo cuando frena.
/// - Golpe con dirección: el golpeado se dobla según hacia dónde lo
///   mandan (de lado: se pliega; hacia arriba: se arquea; hacia abajo:
///   se cierra) y cuánto daño fue.
/// - Pausa del impacto: el cuerpo absorbe el golpe durante el
///   congelamiento (se aplasta y se va doblando); en el K.O., mucho más.
/// - En el aire golpeado nunca queda quieto: se sacude y gira según cómo
///   va cayendo.
/// - Peso: aterrizajes que se hunden según la velocidad de caída y el
///   cuerpo (pesado y grande: más hondo y más lento).
class BodyMotion {
  // Resortes en el espacio de la pose (x adelante, y arriba, en px).
  final _o = List.filled(5, Offset.zero); // manoF, manoB, pieF, pieB, cabeza
  final _v = List.filled(5, Offset.zero);
  Offset? _lastVel;
  double _fallSpeed = 0, _landSink = 0;
  bool _wasAir = false;
  int _angKey = -1000;
  double _ang = 0;

  /// Ángulo (grados) con que salió el último golpe. La simulación lo
  /// borra al terminar la pausa del impacto: la vista lo recuerda. Si el
  /// rollback salta a otro golpe sin ver su pausa, sale de la velocidad.
  double hitAngle(FighterState f) {
    if (f.lastHitFrame != _angKey) {
      final vx = (f.vx + f.lvx).toDouble(), vy = (f.vy + f.lvy).toDouble();
      _ang = f.hitlag > 0 || (vx == 0 && vy == 0)
          ? f.pendingAngle.toDouble()
          : math.atan2(vy, vx) * 180 / math.pi;
      _angKey = f.lastHitFrame;
    }
    return _ang;
  }

  /// Masa de cada parte (cuánto se queda atrás).
  static const _mass = [1.0, 1.0, 0.6, 0.6, 0.5];

  /// Aplica el movimiento. [dt] = fracción de cuadro (1 normal; 0,25 en la
  /// cámara lenta del K.O.). [t] = tiempo de vista en cuadros.
  Pose apply(Pose p, FighterState f, CharacterDef c, int facing, double t,
      {double dt = 1}) {
    final st = c.stats;
    // Cuerpo: pesado y grande = más lento y más hondo (de -1 a 1).
    final heft = ((st.weight - 100) / 20 + (st.height - 52) / 16).clamp(-1.0, 1.0);
    final vel = Offset((f.vx + f.lvx) / fx * facing, (f.vy + f.lvy) / fx);
    final frozen = f.hitlag > 0;
    final last = _lastVel ?? vel;
    final acc = frozen ? Offset.zero : (vel - last) / math.max(dt, 0.05);
    if (!frozen) _lastVel = vel;

    // --- Golpeado: pliegue según la dirección y el daño.
    var q = p;
    final hurt = f.act == Act.hitstun || f.act == Act.tumble ||
        (f.act == Act.ko && !f.grounded);
    if (hurt && f.lastHitDamage > 0) {
      q = _bend(q, f, facing, t);
    }

    // --- Resortes (inercia y arrastre).
    final k = 0.22 - heft * 0.05, damp = 0.30 + heft * 0.04;
    // En el aire las partes quedan arrastradas por la velocidad.
    final drag = f.grounded ? Offset.zero : -vel * 0.35;
    for (var n = 0; n < 5; n++) {
      if (frozen) break;
      final steps = math.max(1, (dt * 2).ceil());
      final h = dt / steps;
      for (var s = 0; s < steps; s++) {
        final target = drag * _mass[n];
        final force = (target - _o[n]) * k - _v[n] * damp - acc * (0.9 * _mass[n]);
        _v[n] += force * h;
        _o[n] += _v[n] * h;
      }
      _o[n] = _clampLen(_o[n], n < 4 ? 7 : 5);
    }
    q = q.copyWith(
      handF: q.handF + _o[0],
      handB: q.handB + _o[1],
      footF: f.grounded ? q.footF : q.footF + _o[2],
      footB: f.grounded ? q.footB : q.footB + _o[3],
      headTilt: q.headTilt - _o[4].dx * 0.05,
    );

    // --- Aterrizaje con peso.
    final air = !f.grounded;
    if (air) _fallSpeed = math.max(0, -vel.dy);
    if (_wasAir && !air) {
      _landSink = (_fallSpeed / 7).clamp(0.3, 1.6) * (1 + heft * 0.35);
    }
    _wasAir = air;
    if (_landSink > 0.01 && f.grounded) {
      q = q.copyWith(
          hipY: q.hipY - _landSink * 4,
          lean: q.lean + _landSink * 0.12,
          handF: q.handF + Offset(0, -_landSink * 3),
          handB: q.handB + Offset(0, -_landSink * 3));
      // Se recupera más lento el pesado.
      _landSink *= math.pow(0.78 + heft * 0.06, dt).toDouble();
    } else if (air) {
      _landSink = 0;
    }
    return q;
  }

  double _flightT0 = 0;

  Pose _bend(Pose p, FighterState f, int facing, double t) {
    if (f.hitlag > 0) _flightT0 = t;
    // Hacia dónde lo mandan, en el espacio de la pose (x adelante).
    final a = hitAngle(f) * math.pi / 180;
    final lx = math.cos(a) * facing, ly = math.sin(a);
    final dmg = f.lastHitDamage;
    final ko = f.hp <= 0;
    final power = ko ? 1.3 : (dmg / 120).clamp(0.25, 1.1);
    // Fuerza que se apaga con el hitstun (en el congelamiento: crece).
    double amt;
    if (f.hitlag > 0) {
      // Absorbe el golpe: en el K.O. el pliegue crece durante toda la
      // pausa (24 cuadros), en los demás llega enseguida.
      final into = ko ? ((24 - f.hitlag) / 8).clamp(0.0, 1.0) : 1.0;
      amt = power * (0.55 + 0.45 * into);
    } else {
      amt = power * (f.hitstunLeft / 16).clamp(0.0, 1.0);
    }
    if (f.hitlag == 0 && (f.act == Act.tumble || (f.tumble && !f.grounded))) {
      amt *= 0.5;
    }
    if (amt <= 0.01) return p;
    final up = ly.clamp(0.0, 1.0), down = (-ly).clamp(0.0, 1.0);
    final side = (1 - up - down).clamp(0.0, 1.0);
    final back = lx < 0 ? 1.0 : -1.0;
    // De lado: la cadera se va con el golpe y el torso, cabeza y miembros
    // quedan atrás (se pliega como una C alrededor del impacto).
    final sideP = Pose(
      hipX: -4 * back, lean: 0.55 * back, headTilt: 0.35 * back,
      handF: Offset(6 * back, -9), handB: Offset(3 * back, -10),
      footF: Offset(7 * back, 6), footB: Offset(2 * back, 4),
    );
    // Hacia arriba: se arquea (pecho al cielo, cabeza atrás, piernas
    // colgando).
    const upP = Pose(
      hipX: 0, lean: -0.75, headTilt: 0.7,
      handF: Offset(-4, 12), handB: Offset(-9, 10),
      footF: Offset(4, -6), footB: Offset(-3, -4),
    );
    // Hacia abajo: se cierra (rodillas al pecho, brazos arriba).
    const downP = Pose(
      hipX: 0, lean: 0.9, headTilt: -0.3,
      handF: Offset(3, 10), handB: Offset(-2, 12),
      footF: Offset(6, 12), footB: Offset(2, 10),
    );
    final shake = f.hitlag > 0 ? math.sin(t * 2.7) * 0.06 * amt : 0.0;
    // En el aire, golpeado y sin girar: nunca queda quieto. Brazos y
    // piernas se sacuden, el torso sigue a la velocidad vertical y el
    // cuerpo va rotando despacio hacia atrás.
    var flail = Offset.zero, tilt = 0.0, roll = 0.0;
    if (!f.grounded && f.hitlag == 0 && f.act == Act.hitstun && !f.tumble) {
      final tau = t - _flightT0;
      final vy = (f.vy + f.lvy) / fx;
      flail = Offset(math.sin(tau * 0.31), math.cos(tau * 0.23)) * 3.0;
      tilt = (vy * 0.05).clamp(-0.35, 0.35);
      roll = -back * math.min(0.55, tau * 0.012);
    }
    double mix(double base, double s, double u, double d) =>
        base + amt * (s * side + u * up + d * down);
    Offset mixO(Offset base, Offset s, Offset u, Offset d) =>
        base + (s * side + u * up + d * down) * amt;
    return p.copyWith(
      hipX: mix(p.hipX, sideP.hipX, upP.hipX, downP.hipX),
      lean: mix(p.lean, sideP.lean, upP.lean, downP.lean) * 0.7 + shake - tilt,
      headTilt: mix(p.headTilt, sideP.headTilt, upP.headTilt, downP.headTilt) * 0.7,
      handF: mixO(p.handF, sideP.handF, upP.handF, downP.handF) + flail,
      handB: mixO(p.handB, sideP.handB, upP.handB, downP.handB) - flail,
      footF: f.grounded ? p.footF : mixO(p.footF, sideP.footF, upP.footF, downP.footF) + flail * 0.6,
      footB: f.grounded ? p.footB : mixO(p.footB, sideP.footB, upP.footB, downP.footB) - flail * 0.6,
      spin: p.spin + roll,
    );
  }

  static Offset _clampLen(Offset o, double max) {
    final d = o.distance;
    return d > max ? o * (max / d) : o;
  }

  /// Estirón al salir volando: factor a lo largo de la velocidad (1 =
  /// nada) los primeros cuadros después de la pausa del impacto.
  static double stretch(FighterState f, int frame) {
    if (f.act != Act.hitstun && f.act != Act.tumble && f.act != Act.ko) return 1;
    if (f.hitlag > 0) {
      // Durante la pausa se comprime a lo largo del golpe: en el K.O. se
      // va aplastando los primeros 8 cuadros; en los fuertes, un poco.
      if (f.lastHitDamage <= 0) return 1;
      if (f.hp <= 0) return 1 - 0.24 * ((24 - f.hitlag) / 8).clamp(0.0, 1.0);
      return 1 - 0.12 * (f.lastHitDamage / 140).clamp(0.0, 1.0);
    }
    final since = frame - f.lastHitFrame;
    final speed = math.sqrt(math.pow(f.vx + f.lvx, 2) + math.pow(f.vy + f.lvy, 2)) / fx;
    if (speed < 3.5) return 1;
    // Se estira y vuelve en unos 14 cuadros contados desde el fin de la
    // pausa.
    final lag = f.hp <= 0 ? 24 : 0;
    final k = ((since - lag) / 14).clamp(0.0, 1.0);
    final amt = ((speed - 3.5) / 6).clamp(0.0, 1.0) * 0.28;
    return 1 + amt * (1 - k);
  }

  /// Aplasta y estira el esqueleto ya resuelto alrededor de la cadera, a
  /// lo largo de [dir] (pantalla). Conserva más o menos el área.
  static Skeleton squash(Skeleton sk, Offset dir, double s) {
    if ((s - 1).abs() < 0.01 || dir.distance < 0.01) return sk;
    final u = dir / dir.distance, n = Offset(-u.dy, u.dx);
    final hip = sk.points[Skeleton.hip];
    final inv = 1 / math.sqrt(s);
    return Skeleton([
      for (final pt in sk.points)
        () {
          final d = pt - hip;
          final a = d.dx * u.dx + d.dy * u.dy, b = d.dx * n.dx + d.dy * n.dy;
          return hip + u * (a * s) + n * (b * inv);
        }(),
    ]);
  }
}
