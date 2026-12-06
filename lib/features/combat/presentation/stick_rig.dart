import 'dart:math' as math;
import 'dart:ui';

import '../../../core/fixed/fx.dart';
import '../domain/character.dart';
import '../domain/fighter_state.dart';
import '../domain/move.dart';

/// Una pose del muñeco de palitos, mirando a la derecha, en píxeles de un
/// luchador de 52 px (docs/specs/animacion.md). Las manos son relativas al
/// hombro; los pies, al punto de apoyo (centro entre los pies, en el suelo).
class Pose {
  const Pose({
    this.hipX = 0,
    this.hipY = 25,
    this.lean = 0.08,
    this.handF = const Offset(8, -6),
    this.handB = const Offset(3, -9),
    this.footF = const Offset(6, 0),
    this.footB = const Offset(-6, 0),
    this.spin = 0,
    this.headTilt = 0,
  });

  final double hipX, hipY;

  /// Inclinación del torso (rad, + hacia adelante).
  final double lean;
  final Offset handF, handB, footF, footB;

  /// Giro de todo el cuerpo alrededor de la cadera (rad).
  final double spin;
  final double headTilt;

  static const stance = Pose();

  Pose copyWith({
    double? hipX,
    double? hipY,
    double? lean,
    Offset? handF,
    Offset? handB,
    Offset? footF,
    Offset? footB,
    double? spin,
    double? headTilt,
  }) =>
      Pose(
        hipX: hipX ?? this.hipX,
        hipY: hipY ?? this.hipY,
        lean: lean ?? this.lean,
        handF: handF ?? this.handF,
        handB: handB ?? this.handB,
        footF: footF ?? this.footF,
        footB: footB ?? this.footB,
        spin: spin ?? this.spin,
        headTilt: headTilt ?? this.headTilt,
      );

  static Pose lerp(Pose a, Pose b, double t) => Pose(
        hipX: lerpDouble(a.hipX, b.hipX, t)!,
        hipY: lerpDouble(a.hipY, b.hipY, t)!,
        lean: lerpDouble(a.lean, b.lean, t)!,
        handF: Offset.lerp(a.handF, b.handF, t)!,
        handB: Offset.lerp(a.handB, b.handB, t)!,
        footF: Offset.lerp(a.footF, b.footF, t)!,
        footB: Offset.lerp(a.footB, b.footB, t)!,
        spin: lerpDouble(a.spin, b.spin, t)!,
        headTilt: lerpDouble(a.headTilt, b.headTilt, t)!,
      );
}

/// Poses clave de un ataque: así se «anima» un ataque nuevo, con dos o
/// tres poses; el resto lo interpolan las fórmulas (docs/specs/
/// animacion.md §3).
class MovePose {
  const MovePose(this.windup, this.strike, {this.spinTurns = 0});
  final Pose windup;
  final Pose strike;

  /// Vueltas completas durante la fase activa (giros, taladros).
  final double spinTurns;
}

const _crouch = Pose(hipY: 16, lean: 0.25, footF: Offset(9, 0),
    footB: Offset(-8, 0), handF: Offset(9, -2), handB: Offset(5, -4));

/// Poses de cada ataque (comunes a todos; un personaje puede pisar las
/// suyas en [characterPoses]).
const Map<MoveSlot, MovePose> defaultPoses = {
  MoveSlot.jab: MovePose(
      Pose(handF: Offset(2, -3), lean: 0.05),
      Pose(handF: Offset(19, -1), handB: Offset(-2, -8), lean: 0.2)),
  MoveSlot.ftilt: MovePose(
      Pose(footF: Offset(3, 9), lean: -0.1, hipY: 24),
      Pose(footF: Offset(22, 12), lean: -0.35, handF: Offset(-4, -8),
          handB: Offset(-8, -4), hipY: 24)),
  MoveSlot.utilt: MovePose(
      Pose(handF: Offset(7, -12), hipY: 20, lean: 0.2),
      Pose(handF: Offset(3, 23), handB: Offset(-5, -6), hipY: 27,
          lean: -0.15, headTilt: -0.3)),
  MoveSlot.dtilt: MovePose(
      _crouch,
      Pose(hipY: 13, lean: 0.4, footF: Offset(25, 2), footB: Offset(-8, 0),
          handF: Offset(4, -10), handB: Offset(-4, -10))),
  MoveSlot.dashAttack: MovePose(
      Pose(lean: 0.5, hipY: 26, footF: Offset(2, 6)),
      Pose(lean: -0.2, hipY: 29, footF: Offset(20, 10), footB: Offset(-8, 6),
          handF: Offset(-6, 4), handB: Offset(-10, 0))),
  MoveSlot.fstrong: MovePose(
      Pose(lean: -0.35, handF: Offset(-10, -2), handB: Offset(-12, -4),
          footF: Offset(10, 0), footB: Offset(-12, 0), hipY: 22),
      Pose(lean: 0.45, handF: Offset(25, 0), handB: Offset(-12, -6),
          footF: Offset(14, 0), footB: Offset(-14, 0), hipY: 21)),
  MoveSlot.ustrong: MovePose(
      Pose(hipY: 16, lean: 0.3, handF: Offset(4, -14), handB: Offset(0, -14),
          footF: Offset(9, 0), footB: Offset(-9, 0)),
      Pose(hipY: 29, lean: -0.1, handF: Offset(1, 26), handB: Offset(-3, 24),
          footF: Offset(3, 2), footB: Offset(-3, 2), headTilt: -0.4)),
  MoveSlot.dstrong: MovePose(
      Pose(hipY: 18, handF: Offset(0, 8), handB: Offset(0, 8),
          footF: Offset(5, 0), footB: Offset(-5, 0)),
      Pose(hipY: 11, lean: 0, handF: Offset(10, 4), handB: Offset(-10, 4),
          footF: Offset(26, 1), footB: Offset(-26, 1))),
  MoveSlot.nair: MovePose(
      Pose(hipY: 25, footF: Offset(3, 14), footB: Offset(-3, 12)),
      Pose(hipY: 25, footF: Offset(16, 15), footB: Offset(-12, 10),
          handF: Offset(-6, -2), handB: Offset(6, -2))),
  MoveSlot.fair: MovePose(
      Pose(handF: Offset(-4, 14), handB: Offset(-8, 10), lean: -0.3),
      Pose(handF: Offset(18, -10), handB: Offset(12, -12), lean: 0.5)),
  MoveSlot.bair: MovePose(
      Pose(footB: Offset(-3, 12), lean: 0.2),
      Pose(footB: Offset(-24, 16), footF: Offset(6, 8), lean: 0.55,
          handF: Offset(8, -2))),
  MoveSlot.uair: MovePose(
      Pose(footF: Offset(4, 10), lean: 0.2),
      Pose(footF: Offset(4, 33), footB: Offset(-4, 8), lean: -0.5,
          handF: Offset(-6, -8), handB: Offset(4, -10), spin: -0.5)),
  MoveSlot.dair: MovePose(
      Pose(footF: Offset(4, 14), footB: Offset(-4, 14), hipY: 22),
      Pose(footF: Offset(2, -10), footB: Offset(-2, -10), hipY: 24,
          handF: Offset(8, 10), handB: Offset(-8, 10))),
  MoveSlot.nspecial: MovePose(
      Pose(handF: Offset(-5, -4), handB: Offset(-6, -2), lean: -0.2),
      Pose(handF: Offset(19, 2), handB: Offset(17, 4), lean: 0.3,
          footF: Offset(10, 0), footB: Offset(-10, 0))),
  MoveSlot.sspecial: MovePose(
      Pose(lean: -0.2, handF: Offset(-8, -4)),
      Pose(lean: 0.7, handF: Offset(22, 2), handB: Offset(-10, -4),
          footF: Offset(-2, 4), footB: Offset(-14, 6))),
  MoveSlot.uspecial: MovePose(
      Pose(hipY: 16, handF: Offset(4, -12)),
      Pose(hipY: 30, handF: Offset(3, 26), handB: Offset(-6, -6),
          footF: Offset(2, 6), footB: Offset(-4, 2)),
      spinTurns: 1),
  MoveSlot.dspecial: MovePose(
      Pose(handF: Offset(6, 14), handB: Offset(-6, 14), footF: Offset(4, 12),
          footB: Offset(-4, 12)),
      Pose(handF: Offset(8, 12), handB: Offset(-8, 12), footF: Offset(3, -6),
          footB: Offset(-3, -6), hipY: 22)),
  MoveSlot.getupAttack: MovePose(
      Pose(hipY: 6, lean: 1.4, footF: Offset(10, 4)),
      Pose(hipY: 8, lean: 1.2, footF: Offset(22, 4), footB: Offset(-22, 4)),
      spinTurns: 1),
  MoveSlot.grab: MovePose(
      Pose(lean: -0.1, handF: Offset(2, -4), handB: Offset(-2, -6)),
      Pose(lean: 0.45, handF: Offset(20, 0), handB: Offset(18, 2),
          footF: Offset(10, 0), footB: Offset(-10, 0))),
  MoveSlot.fthrow: MovePose(
      Pose(lean: -0.2, handF: Offset(14, 2), handB: Offset(12, 0)),
      Pose(lean: 0.6, handF: Offset(22, 8), handB: Offset(18, 6),
          footF: Offset(12, 0), footB: Offset(-10, 0))),
  MoveSlot.bthrow: MovePose(
      Pose(lean: 0.1, handF: Offset(14, 2), handB: Offset(12, 0)),
      Pose(lean: -0.5, handF: Offset(-20, 10), handB: Offset(-16, 8),
          footF: Offset(8, 0), footB: Offset(-12, 0)),
      spinTurns: 0.5),
  MoveSlot.uthrow: MovePose(
      Pose(hipY: 18, handF: Offset(10, -2), handB: Offset(8, -2)),
      Pose(hipY: 26, lean: -0.2, handF: Offset(4, 26), handB: Offset(-2, 26))),
  MoveSlot.dthrow: MovePose(
      Pose(hipY: 26, handF: Offset(12, 6), handB: Offset(10, 6)),
      Pose(hipY: 16, lean: 0.6, handF: Offset(16, -16), handB: Offset(12, -16))),
};

/// Poses propias por personaje (Brisa gira en sus multi-hits).
const Map<String, Map<MoveSlot, MovePose>> characterPoses = {
  'brisa': {
    MoveSlot.nair: MovePose(
        Pose(footF: Offset(8, 12), footB: Offset(-8, 12), handF: Offset(10, 2),
            handB: Offset(-10, 2)),
        Pose(footF: Offset(16, 14), footB: Offset(-16, 14),
            handF: Offset(12, 4), handB: Offset(-12, 4)),
        spinTurns: 2),
    MoveSlot.uspecial: MovePose(
        Pose(hipY: 18),
        Pose(hipY: 30, handF: Offset(10, 18), handB: Offset(-10, 18),
            footF: Offset(4, 0), footB: Offset(-4, 0)),
        spinTurns: 3),
    MoveSlot.dspecial: MovePose(
        Pose(footF: Offset(2, 12), lean: -0.2),
        Pose(footF: Offset(16, -4), footB: Offset(-6, 10), lean: -0.5,
            handF: Offset(-6, 6))),
  },
  'kael': {
    MoveSlot.dair: MovePose(
        Pose(footF: Offset(4, 14), footB: Offset(-4, 14)),
        Pose(footF: Offset(1, -12), footB: Offset(-1, -12), hipY: 26,
            handF: Offset(2, 16), handB: Offset(-2, 16)),
        spinTurns: 2),
  },
};

/// Esqueleto resuelto en coordenadas de pantalla (px, y hacia abajo).
class Skeleton {
  Skeleton(this.points);

  /// hip, neck, head, elbowF, handF, elbowB, handB, kneeF, footF, kneeB,
  /// footB, shoulder.
  final List<Offset> points;

  static const hip = 0, neck = 1, head = 2, elbowF = 3, handF = 4;
  static const elbowB = 5, handB = 6, kneeF = 7, footF = 8, kneeB = 9;
  static const footB = 10, shoulder = 11;
}

double _ease(double t) => 1 - math.pow(1 - t.clamp(0, 1), 3).toDouble();
double _easeIn(double t) => math.pow(t.clamp(0, 1), 2).toDouble();

/// Calcula la pose de un luchador desde su estado (sin estado propio: el
/// rollback puede saltar en el tiempo y la pose sale igual) y la suaviza
/// con un resorte solo para la vista.
class StickAnimator {
  Pose? _smoothed;

  Pose target(FighterState f, CharacterDef c, int frame) {
    final t = frame.toDouble();
    switch (f.act) {
      case Act.idle:
      case Act.land:
      case Act.shieldDrop:
        final b = math.sin(t * 0.07);
        var p = Pose.stance.copyWith(
            hipY: 25 + b * 0.8,
            handF: Offset(8, -6 + b * 0.8),
            handB: Offset(3, -9 + b * 0.6));
        if (f.act == Act.land) {
          p = Pose.lerp(_crouch, p, f.actFrame / (f.timer + 1));
        }
        return p;
      case Act.walk:
      case Act.run:
      case Act.dash:
        final running = f.act != Act.walk;
        final phase = f.x / fx * (running ? 0.16 : 0.22) * f.facing;
        final stride = running ? 11.0 : 7.0;
        final lift = running ? 6.0 : 3.5;
        Offset foot(double ph) => Offset(
            math.sin(ph) * stride, math.max(0, math.cos(ph)) * lift);
        return Pose(
          hipY: 25 - (running ? 2 : 0) + math.sin(phase * 2).abs() * 1.2,
          lean: running ? 0.35 + (f.act == Act.dash ? 0.1 : 0) : 0.12,
          footF: foot(phase),
          footB: foot(phase + math.pi),
          handF: Offset(-math.sin(phase) * 8 + 2, -6),
          handB: Offset(math.sin(phase) * 8 - 2, -7),
        );
      case Act.crouch:
      case Act.jumpSquat:
        return _crouch;
      case Act.air:
        return _airPose(f, t);
      case Act.tumble:
        return Pose(hipY: 26, lean: -0.3, spin: t * 0.25,
            handF: const Offset(10, 6), handB: const Offset(-8, 8),
            footF: const Offset(8, 8), footB: const Offset(-6, 4));
      case Act.airDash:
        return Pose(lean: 0.9, hipY: 26, handF: const Offset(-6, 2),
            handB: const Offset(-10, 0), footF: const Offset(-8, 6),
            footB: const Offset(-14, 8));
      case Act.airDodge:
        return Pose(hipY: 24, lean: 0.4, spin: f.timer == 1 ? f.actFrame * 0.35 : 0,
            handF: const Offset(4, 4), handB: const Offset(2, 2),
            footF: const Offset(4, 12), footB: const Offset(-2, 12));
      case Act.helpless:
        return Pose(lean: -0.2, hipY: 26,
            handF: Offset(6, 14 + math.sin(t * 0.5) * 3),
            handB: Offset(-6, 14 + math.cos(t * 0.5) * 3),
            footF: const Offset(4, 4), footB: const Offset(-4, 2));
      case Act.attack:
        return _attackPose(f, c);
      case Act.hitstun:
        final recoil = math.min(1.0, f.hitstunLeft / 12);
        return Pose(
          hipY: 25,
          lean: -0.6 * recoil - 0.1,
          headTilt: 0.5 * recoil,
          handF: Offset(-6 + math.sin(t * 0.9) * 4, 10),
          handB: Offset(-10, 6 + math.cos(t * 0.9) * 4),
          footF: Offset(8, f.grounded ? 0 : 8),
          footB: Offset(-6, f.grounded ? 0 : 4),
          spin: f.tumble && !f.grounded ? -t * 0.2 : 0,
        );
      case Act.shield:
      case Act.shieldStun:
        return const Pose(hipY: 20, lean: 0.2, handF: Offset(6, 0),
            handB: Offset(7, -2), footF: Offset(7, 0), footB: Offset(-7, 0));
      case Act.shieldBreak:
      case Act.parried:
        final w = math.sin(t * 0.3);
        return Pose(hipY: 24, lean: -0.3 + w * 0.15, headTilt: w * 0.4,
            handF: Offset(-4, -14), handB: Offset(-8, -12),
            footF: const Offset(5, 0), footB: const Offset(-5, 0));
      case Act.roll:
      case Act.techRoll:
      case Act.getupRoll:
        final k = f.actFrame / (f.act == Act.roll ? 30 : 36);
        return Pose(hipY: 12, lean: 0.6, spin: -k * math.pi * 2,
            handF: const Offset(4, -6), handB: const Offset(2, -6),
            footF: const Offset(6, 6), footB: const Offset(2, 6));
      case Act.spotDodge:
        return const Pose(hipY: 20, lean: -0.4, handF: Offset(-6, 4),
            handB: Offset(-8, 2), footF: Offset(4, 0), footB: Offset(-8, 0));
      case Act.tech:
        return Pose(hipY: 14, lean: 0.5, spin: f.actFrame * 0.25,
            handF: const Offset(6, -4), footF: const Offset(6, 4));
      case Act.grabbing:
        return Pose.stance.copyWith(
            handF: const Offset(14, 2), handB: const Offset(12, 0));
      case Act.grabbed:
        final w = math.sin(t * 0.5);
        return Pose(hipY: 24, lean: -0.35 + w * 0.08, headTilt: 0.3,
            handF: Offset(-4, -12 + w), handB: Offset(-8, -10 - w),
            footF: const Offset(4, 0), footB: const Offset(-6, 0));
      case Act.knockdown:
      case Act.ko:
        return const Pose(hipY: 4, lean: -1.5, handF: Offset(-8, 8),
            handB: Offset(-12, 4), footF: Offset(22, 2), footB: Offset(18, 4),
            headTilt: 0.3);
      case Act.getup:
        return Pose.lerp(
            const Pose(hipY: 6, lean: -1.3, footF: Offset(16, 2),
                footB: Offset(12, 2)),
            Pose.stance,
            _ease(f.actFrame / 30));
    }
  }

  Pose _airPose(FighterState f, double t) {
    final rising = f.vy > 0;
    final k = (f.vy / 7000).clamp(-1.0, 1.0);
    final sinceDj = f.actFrame;
    var spin = 0.0;
    if (f.doubleJumpFrame > 0 && f.jumpsLeft == 0 && sinceDj < 20) {
      spin = -_ease(sinceDj / 20) * math.pi * 2; // voltereta del doble salto
    }
    if (f.fastFall) {
      return Pose(hipY: 26, lean: 0, spin: spin,
          handF: const Offset(6, 14), handB: const Offset(-6, 14),
          footF: const Offset(3, -2), footB: const Offset(-3, -2));
    }
    return Pose(
      hipY: 26,
      lean: 0.1 - k * 0.15,
      spin: spin,
      handF: Offset(8, rising ? 8 : -2 - k * 4),
      handB: Offset(-6, rising ? 6 : 0),
      footF: Offset(6, rising ? 12 * k : 2 - k * 2),
      footB: Offset(-5, rising ? 6 * k : 0),
    );
  }

  Pose _attackPose(FighterState f, CharacterDef c) {
    final slot = f.moveSlot!;
    final m = c.move(slot);
    final mp = characterPoses[c.id]?[slot] ?? defaultPoses[slot]!;
    int first = m.total, last = 1;
    for (final hb in m.hitboxes) {
      if (hb.start < first) first = hb.start;
      if (hb.end > last) last = hb.end;
    }
    for (final e in m.events) {
      if (e.kind == MoveEventKind.projectile) {
        if (e.frame < first) first = e.frame;
        if (e.frame + 3 > last) last = e.frame + 3;
      }
    }
    if (first > last) {
      first = m.total ~/ 3;
      last = first + 2;
    }
    final base = f.grounded ? Pose.stance : _airPose(f, 0);
    final t = f.actFrame;
    if (t < first) {
      return Pose.lerp(base, mp.windup, _ease(t / first));
    }
    if (t <= last) {
      final k = (t - first + 1) / (last - first + 1);
      final strike = Pose.lerp(mp.windup, mp.strike,
          t == first ? 0.75 : 1.0); // impacto seco
      return strike.copyWith(
          spin: strike.spin - mp.spinTurns * math.pi * 2 * k);
    }
    final r = (t - last) / math.max(1, m.total - last);
    return Pose.lerp(mp.strike, base, _easeIn(r * 1.2));
  }

  /// Pose final suavizada (solo vista).
  Pose smooth(Pose target) {
    final prev = _smoothed;
    final next = prev == null ? target : Pose.lerp(prev, target, 0.6);
    // Los giros no se suavizan (se verían saltar al cerrar la vuelta).
    return _smoothed = next.copyWith(spin: target.spin);
  }

  /// Resuelve las articulaciones en pantalla. [feet] = punto de apoyo en
  /// pantalla, [scale] = altura del personaje / 52.
  static Skeleton solve(Pose p, Offset feet, int facing, double scale) {
    final dir = facing.toDouble();
    Offset w(Offset local) => Offset(feet.dx + local.dx * dir * scale,
        feet.dy - local.dy * scale);

    final hipL = Offset(p.hipX, p.hipY);
    const torso = 15.0, upper = 10.0, fore = 10.0, thigh = 13.0, shin = 13.0;
    final shoulderL = hipL + Offset(math.sin(p.lean), math.cos(p.lean)) * torso;
    final neckL = hipL + Offset(math.sin(p.lean), math.cos(p.lean)) * (torso + 1);
    final headDir = p.lean + p.headTilt;
    final headL = neckL + Offset(math.sin(headDir), math.cos(headDir)) * 6;

    final handFL = shoulderL + p.handF;
    final handBL = shoulderL + p.handB;
    final elbowFL = _ik(shoulderL, handFL, upper, fore, -1);
    final elbowBL = _ik(shoulderL, handBL, upper, fore, -1);
    final handF2 = _reach(shoulderL, handFL, upper + fore);
    final handB2 = _reach(shoulderL, handBL, upper + fore);
    final footF2 = _reach(hipL, p.footF, thigh + shin);
    final footB2 = _reach(hipL, p.footB, thigh + shin);
    final kneeFL = _ik(hipL, footF2, thigh, shin, 1);
    final kneeBL = _ik(hipL, footB2, thigh, shin, 1);

    var pts = [
      hipL, neckL, headL, elbowFL, handF2, elbowBL, handB2, kneeFL, footF2,
      kneeBL, footB2, shoulderL,
    ];
    if (p.spin != 0) {
      // Girar alrededor del centro del cuerpo.
      final center = hipL + const Offset(0, 4);
      final cs = math.cos(p.spin), sn = math.sin(p.spin);
      pts = [
        for (final q in pts)
          center +
              Offset((q.dx - center.dx) * cs - (q.dy - center.dy) * sn,
                  (q.dx - center.dx) * sn + (q.dy - center.dy) * cs),
      ];
    }
    return Skeleton([for (final q in pts) w(q)]);
  }

  static Offset _reach(Offset root, Offset target, double len) {
    final d = target - root;
    final dist = d.distance;
    if (dist <= len * 0.999) return target;
    return root + d / dist * (len * 0.999);
  }

  /// IK de dos huesos: la articulación media. [bend] elige el lado
  /// (rodillas hacia adelante, codos hacia atrás/abajo).
  static Offset _ik(Offset root, Offset target, double l1, double l2,
      double bend) {
    final d = target - root;
    var dist = d.distance;
    if (dist < 0.001) return root + Offset(0, -l1);
    dist = dist.clamp(0.001, l1 + l2 - 0.001);
    final a = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist);
    final h = math.sqrt(math.max(0, l1 * l1 - a * a));
    final u = d / d.distance;
    final mid = root + u * a;
    final perp = Offset(-u.dy, u.dx);
    return mid + perp * h * bend;
  }
}
