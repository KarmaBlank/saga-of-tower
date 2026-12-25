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
    this.hipY = 21,
    this.lean = 0.18,
    this.handF = const Offset(9, 3),
    this.handB = const Offset(5, 1),
    this.footF = const Offset(9, 0),
    this.footB = const Offset(-9, 0),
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

  /// Interpola dos poses. Manos y pies viajan en **arco** alrededor del
  /// hombro y de la cadera (ángulo y largo), no en línea recta: un brazo
  /// que pasa de atrás a adelante barre por arriba en vez de encogerse a
  /// través del cuerpo (docs/specs/animacion.md §3).
  static Pose lerp(Pose a, Pose b, double t) {
    final hipX = lerpDouble(a.hipX, b.hipX, t)!;
    final hipY = lerpDouble(a.hipY, b.hipY, t)!;
    Offset foot(Offset fa, Offset fb) {
      // Pies apoyados en las dos poses: se deslizan por el piso.
      if (fa.dy <= 0.5 && fb.dy <= 0.5) return Offset.lerp(fa, fb, t)!;
      final r = _arc(fa - Offset(a.hipX, a.hipY), fb - Offset(b.hipX, b.hipY), t);
      return r + Offset(hipX, hipY);
    }
    return Pose(
      hipX: hipX,
      hipY: hipY,
      lean: lerpDouble(a.lean, b.lean, t)!,
      handF: _arc(a.handF, b.handF, t),
      handB: _arc(a.handB, b.handB, t),
      footF: foot(a.footF, b.footF),
      footB: foot(a.footB, b.footB),
      spin: lerpDouble(a.spin, b.spin, t)!,
      headTilt: lerpDouble(a.headTilt, b.headTilt, t)!,
    );
  }

  /// Interpolación polar (ángulo por el camino más corto + largo). Cerca
  /// del centro el ángulo no significa nada: ahí, en línea recta.
  static Offset _arc(Offset a, Offset b, double t) {
    final ra = a.distance, rb = b.distance;
    if (ra < 2 || rb < 2) return Offset.lerp(a, b, t)!;
    final d = _wrap(b.direction - a.direction);
    return Offset.fromDirection(
        a.direction + d * t, lerpDouble(ra, rb, t)!);
  }
}

/// Poses clave de un ataque: así se «anima» un ataque nuevo, con dos o
/// tres poses; el resto lo interpolan las fórmulas (docs/specs/
/// animacion.md §3).
class MovePose {
  const MovePose(this.windup, this.strike,
      {this.spinTurns = 0, this.prop = Prop.none});
  final Pose windup;
  final Pose strike;

  /// Vueltas completas durante la fase activa (giros, taladros).
  final double spinTurns;

  /// Utilería que se dibuja en la mano (solo vista).
  final Prop prop;
}

/// Objetos que se dibujan en la mano durante un ataque: hacen que un
/// especial se lea de un vistazo (granada, lanzacohetes, hélice, carga).
enum Prop { none, grenade, tube, rotor, charge }

const _jumpSquatPose = Pose(hipY: 11, lean: 0.5, footF: Offset(9, 0),
    footB: Offset(-8, 0), handF: Offset(-6, 4), handB: Offset(-10, 6));
const _landPose = Pose(hipY: 12, lean: 0.4, footF: Offset(12, 0),
    footB: Offset(-11, 0), handF: Offset(12, 4), handB: Offset(-9, 5));
const _takeoffPose = Pose(hipY: 28, lean: -0.05, footF: Offset(3, -4),
    footB: Offset(-3, -2), handF: Offset(5, 22), handB: Offset(-3, 20),
    headTilt: -0.15);

const _crouch = Pose(hipY: 13, lean: 0.35, footF: Offset(11, 0),
    footB: Offset(-10, 0), handF: Offset(9, 1), handB: Offset(5, -1));

/// Poses de cada ataque (comunes a todos; un personaje puede pisar las
/// suyas en [characterPoses]). Estilo exagerado: anticipación clara
/// (windup que tira hacia atrás) y golpe con el miembro bien extendido y
/// el cuerpo metido en el golpe.
const Map<MoveSlot, MovePose> defaultPoses = {
  MoveSlot.jab: MovePose(
      Pose(lean: 0.0, hipX: -2, handF: Offset(-2, 2), handB: Offset(6, 2)),
      Pose(lean: 0.45, hipX: 5, hipY: 19, handF: Offset(21, 1),
          handB: Offset(-5, -6), footF: Offset(13, 0), footB: Offset(-12, 0))),
  MoveSlot.ftilt: MovePose(
      Pose(lean: -0.1, hipY: 22, footF: Offset(4, 14), handF: Offset(6, 2),
          handB: Offset(-4, 0)),
      Pose(lean: -0.6, hipX: 3, hipY: 23, footF: Offset(27, 15),
          footB: Offset(-6, 0), handF: Offset(-8, -2), handB: Offset(-15, 4))),
  // Tilt arriba: molinete rápido de UN brazo de adelante a atrás por
  // encima de la cabeza; el cuerpo casi no se mueve (golpe corto).
  MoveSlot.utilt: MovePose(
      Pose(hipY: 20, lean: 0.25, handF: Offset(11, -5), handB: Offset(4, -2),
          footF: Offset(9, 0), footB: Offset(-9, 0)),
      Pose(hipY: 19, lean: -0.3, handF: Offset(-9, 17), handB: Offset(-10, -5),
          footF: Offset(10, 0), footB: Offset(-9, 0), headTilt: -0.35)),
  MoveSlot.dtilt: MovePose(
      _crouch,
      Pose(hipY: 12, lean: 0.5, footF: Offset(27, 1), footB: Offset(-8, 0),
          handF: Offset(2, -10), handB: Offset(-6, -8))),
  MoveSlot.dashAttack: MovePose(
      Pose(lean: 0.65, hipY: 24, footF: Offset(3, 6), handF: Offset(-6, -4),
          handB: Offset(-10, -2)),
      Pose(lean: 0.05, hipX: 6, hipY: 26, footF: Offset(26, 14),
          footB: Offset(-8, 8), handF: Offset(-8, 4), handB: Offset(-14, 2))),
  MoveSlot.fstrong: MovePose(
      Pose(lean: -0.5, hipX: -6, handF: Offset(-15, 0), handB: Offset(-14, -3),
          footF: Offset(10, 0), footB: Offset(-13, 0), hipY: 18),
      Pose(lean: 0.8, hipX: 10, handF: Offset(24, 3), handB: Offset(-15, -4),
          footF: Offset(21, 0), footB: Offset(-17, 0), hipY: 15)),
  // Súper: se carga agachado hacia atrás y sale en estocada larga.
  MoveSlot.superArt: MovePose(
      Pose(lean: -0.6, hipX: -7, handF: Offset(-14, -2), handB: Offset(-16, -4),
          footF: Offset(12, 0), footB: Offset(-14, 0), hipY: 15),
      Pose(lean: 1.0, hipX: 12, handF: Offset(26, 4), handB: Offset(22, 0),
          footF: Offset(22, 0), footB: Offset(-20, 2), hipY: 14)),
  // Fuerte arriba: todo el cuerpo. Se hunde en cuclillas con los dos
  // puños abajo y explota hacia arriba en puntas de pie, arqueado, con
  // los DOS brazos juntos al cielo.
  MoveSlot.ustrong: MovePose(
      Pose(hipY: 11, lean: 0.55, handF: Offset(7, -15), handB: Offset(3, -15),
          footF: Offset(11, 0), footB: Offset(-11, 0)),
      Pose(hipY: 30, lean: -0.3, handF: Offset(3, 23), handB: Offset(-2, 23),
          footF: Offset(4, 6), footB: Offset(-5, 3), headTilt: -0.6)),
  MoveSlot.dstrong: MovePose(
      Pose(hipY: 17, handF: Offset(2, 6), handB: Offset(-2, 6),
          footF: Offset(5, 0), footB: Offset(-5, 0)),
      Pose(hipY: 8, lean: 0, handF: Offset(13, 6), handB: Offset(-13, 6),
          footF: Offset(28, 1), footB: Offset(-28, 1))),
  MoveSlot.nair: MovePose(
      Pose(hipY: 25, footF: Offset(4, 16), footB: Offset(-2, 14),
          handF: Offset(4, 6), handB: Offset(-4, 6)),
      Pose(hipY: 25, footF: Offset(19, 16), footB: Offset(-17, 12),
          handF: Offset(13, 8), handB: Offset(-14, 6))),
  MoveSlot.fair: MovePose(
      Pose(handF: Offset(-6, 16), handB: Offset(-10, 14), lean: -0.45,
          footF: Offset(6, 12)),
      Pose(handF: Offset(21, -12), handB: Offset(15, -14), lean: 0.65,
          footF: Offset(4, 12), footB: Offset(-6, 10))),
  MoveSlot.uair: MovePose(
      Pose(footF: Offset(6, 10), footB: Offset(-4, 10), lean: 0.35,
          handF: Offset(6, 4)),
      // Chilena: la pierna de adelante sube por encima de la cabeza.
      Pose(footF: Offset(6, 50), footB: Offset(-5, 12), lean: -0.5,
          handF: Offset(-9, -4), handB: Offset(5, -8), spin: -0.35)),
  MoveSlot.dair: MovePose(
      Pose(footF: Offset(5, 17), footB: Offset(-4, 16), hipY: 23,
          handF: Offset(8, 2), handB: Offset(-8, 2)),
      // Pisotón: una pierna estirada abajo, la otra recogida.
      Pose(footF: Offset(5, -12), footB: Offset(-7, 9), hipY: 26, lean: 0.25,
          handF: Offset(12, 8), handB: Offset(-12, 10))),
  MoveSlot.nspecial: MovePose(
      Pose(hipX: -3, handF: Offset(-9, -2), handB: Offset(-11, 0), lean: -0.35),
      Pose(hipX: 5, hipY: 19, handF: Offset(21, 2), handB: Offset(19, 4),
          lean: 0.5, footF: Offset(14, 0), footB: Offset(-13, 0))),
  MoveSlot.sspecial: MovePose(
      Pose(lean: -0.35, handF: Offset(-11, -4), handB: Offset(-12, -2)),
      Pose(lean: 0.9, hipX: 5, handF: Offset(22, 4), handB: Offset(-13, -4),
          footF: Offset(-4, 4), footB: Offset(-19, 6))),
  MoveSlot.uspecial: MovePose(
      Pose(hipY: 15, handF: Offset(4, -12), lean: 0.3),
      Pose(hipY: 30, handF: Offset(3, 26), handB: Offset(-6, -6),
          footF: Offset(2, 6), footB: Offset(-4, 2)),
      spinTurns: 1),
  MoveSlot.dspecial: MovePose(
      Pose(handF: Offset(6, 14), handB: Offset(-6, 14), footF: Offset(4, 14),
          footB: Offset(-4, 14)),
      Pose(handF: Offset(10, 12), handB: Offset(-10, 12), footF: Offset(3, -8),
          footB: Offset(-3, -8), hipY: 22)),
  MoveSlot.getupAttack: MovePose(
      Pose(hipY: 6, lean: 1.4, footF: Offset(10, 4)),
      Pose(hipY: 8, lean: 1.2, footF: Offset(24, 4), footB: Offset(-24, 4)),
      spinTurns: 1),
  MoveSlot.grab: MovePose(
      Pose(lean: -0.15, handF: Offset(0, -4), handB: Offset(-3, -6)),
      Pose(lean: 0.55, hipX: 5, hipY: 19, handF: Offset(21, 0),
          handB: Offset(19, 2), footF: Offset(14, 0), footB: Offset(-13, 0))),
  MoveSlot.fthrow: MovePose(
      Pose(lean: -0.3, handF: Offset(14, 2), handB: Offset(12, 0)),
      Pose(lean: 0.8, hipX: 6, hipY: 18, handF: Offset(23, 8),
          handB: Offset(19, 6), footF: Offset(16, 0), footB: Offset(-14, 0))),
  MoveSlot.bthrow: MovePose(
      Pose(lean: 0.15, handF: Offset(14, 2), handB: Offset(12, 0)),
      Pose(lean: -0.6, handF: Offset(-21, 10), handB: Offset(-17, 8),
          footF: Offset(9, 0), footB: Offset(-13, 0)),
      spinTurns: 0.5),
  MoveSlot.uthrow: MovePose(
      Pose(hipY: 17, handF: Offset(10, -2), handB: Offset(8, -2)),
      Pose(hipY: 27, lean: -0.25, handF: Offset(4, 26), handB: Offset(-2, 26))),
  MoveSlot.dthrow: MovePose(
      Pose(hipY: 27, handF: Offset(12, 8), handB: Offset(10, 8)),
      Pose(hipY: 15, lean: 0.7, handF: Offset(17, -16), handB: Offset(13, -16))),
  // Remates aéreos (fuerte en el aire): pose propia, no la del aéreo
  // débil (antes se veían iguales). Base = los de Kael.
  MoveSlot.nairStrong: MovePose( // Patada giratoria
      Pose(hipY: 25, lean: 0.2, footF: Offset(2, 18), footB: Offset(-3, 16),
          handF: Offset(4, 4), handB: Offset(-4, 4)),
      Pose(hipY: 26, lean: -0.35, footF: Offset(25, 24), footB: Offset(-6, 10),
          handF: Offset(-8, 2), handB: Offset(-13, -2)),
      spinTurns: 1),
  MoveSlot.fairStrong: MovePose( // Patada voladora con los dos pies
      Pose(hipY: 26, lean: -0.3, footF: Offset(6, 20), footB: Offset(2, 18),
          handF: Offset(-4, 6), handB: Offset(-8, 4)),
      Pose(hipY: 25, lean: -1.1, footF: Offset(27, 22), footB: Offset(24, 15),
          handF: Offset(-10, -6), handB: Offset(-13, -2))),
  MoveSlot.uairStrong: MovePose( // Chilena con las dos piernas
      Pose(hipY: 24, lean: 0.45, footF: Offset(6, 10), footB: Offset(-4, 12),
          handF: Offset(6, 4), handB: Offset(-2, 2)),
      Pose(hipY: 26, lean: -0.9, footF: Offset(8, 52), footB: Offset(1, 46),
          handF: Offset(-10, -8), handB: Offset(6, -10), spin: -0.5)),
  MoveSlot.dairStrong: MovePose( // Hachazo: los dos puños desde arriba
      Pose(hipY: 25, lean: -0.5, footF: Offset(8, 18), footB: Offset(-4, 16),
          handF: Offset(-6, 36), handB: Offset(-9, 34)),
      Pose(hipY: 26, lean: 1.0, footF: Offset(-2, 20), footB: Offset(-10, 18),
          handF: Offset(17, -10), handB: Offset(15, -10))),
};

/// Poses propias por personaje (Brisa gira en sus multi-hits).
const Map<String, Map<MoveSlot, MovePose>> characterPoses = {
  'brisa': {
    MoveSlot.nairStrong: MovePose( // Tornado
        Pose(hipY: 25, footF: Offset(4, 16), footB: Offset(-4, 16),
            handF: Offset(4, 6), handB: Offset(-4, 6)),
        Pose(hipY: 26, lean: 0.1, footF: Offset(16, 14), footB: Offset(-12, 10),
            handF: Offset(15, 6), handB: Offset(-15, 6)),
        spinTurns: 2),
    MoveSlot.fairStrong: MovePose( // Corte de viento: patada en tijera
        Pose(hipY: 26, lean: -0.4, footF: Offset(10, 22), footB: Offset(-4, 12),
            handF: Offset(2, 8), handB: Offset(-6, 6)),
        Pose(hipY: 26, lean: -0.6, footF: Offset(27, 26), footB: Offset(-17, 9),
            handF: Offset(-8, 6), handB: Offset(-13, 2))),
    MoveSlot.uairStrong: MovePose( // Molino al cielo: brazos arriba girando
        Pose(hipY: 22, lean: 0.4, footF: Offset(6, 12), footB: Offset(-4, 12),
            handF: Offset(4, -4), handB: Offset(-2, -4)),
        Pose(hipY: 27, lean: 0,
            handF: Offset(3, 21), handB: Offset(-3, 21), headTilt: -0.4,
            footF: Offset(6, 16), footB: Offset(-6, 12)),
        spinTurns: 1),
    MoveSlot.dairStrong: MovePose( // Picada: patada en diagonal abajo
        Pose(hipY: 26, lean: -0.2, footF: Offset(6, 20), footB: Offset(-4, 16),
            handF: Offset(4, 10), handB: Offset(-6, 10)),
        Pose(hipY: 26, lean: 0.45, footF: Offset(15, -4), footB: Offset(-6, 14),
            handF: Offset(-10, 8), handB: Offset(-13, 6))),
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
  'pompa': {
    MoveSlot.nairStrong: MovePose( // Inflarse: estrella
        Pose(hipY: 24, lean: 0.4, footF: Offset(4, 16), footB: Offset(-2, 16),
            handF: Offset(3, 2), handB: Offset(-3, 2)),
        Pose(hipY: 25, lean: 0, footF: Offset(15, 6), footB: Offset(-15, 6),
            handF: Offset(17, 10), handB: Offset(-17, 10))),
    MoveSlot.fairStrong: MovePose( // Cabezazo globo: el cuerpo horizontal
        Pose(hipY: 25, lean: -0.5, footF: Offset(6, 14), footB: Offset(-4, 12),
            handF: Offset(2, 8), handB: Offset(-4, 8)),
        Pose(hipY: 26, lean: 1.35, footF: Offset(-15, 20), footB: Offset(-19, 15),
            handF: Offset(-14, -2), handB: Offset(-16, 0))),
    MoveSlot.uairStrong: MovePose( // Rebote: la cabeza arriba
        Pose(hipY: 20, lean: 0.55, footF: Offset(8, 10), footB: Offset(-4, 10),
            handF: Offset(6, 2), handB: Offset(0, 2)),
        Pose(hipY: 28, lean: -0.1, headTilt: -0.7, footF: Offset(7, 16),
            footB: Offset(-7, 16), handF: Offset(12, 8), handB: Offset(-12, 8))),
    MoveSlot.dairStrong: MovePose( // Planchazo: de panza
        Pose(hipY: 25, lean: -0.2, footF: Offset(4, 12), footB: Offset(-4, 12),
            handF: Offset(3, 16), handB: Offset(-3, 16)),
        Pose(hipY: 14, lean: 1.5, footF: Offset(-16, 16), footB: Offset(-20, 12),
            handF: Offset(14, 2), handB: Offset(-4, 6))),
    // Descanso: se acuesta a dormir (la pose se sostiene).
    MoveSlot.dspecial: MovePose(
        Pose(hipY: 18, lean: -0.2, handF: Offset(-2, 8), handB: Offset(-4, 6)),
        Pose(hipY: 5, lean: -1.45, handF: Offset(-6, 10), handB: Offset(-9, 6),
            footF: Offset(20, 3), footB: Offset(16, 5), headTilt: 0.4)),
    // Rodada: hecha una pelota que gira.
    MoveSlot.nspecial: MovePose(
        Pose(hipY: 14, lean: 0.9, handF: Offset(4, -8), handB: Offset(2, -8),
            footF: Offset(6, 6), footB: Offset(2, 6)),
        Pose(hipY: 14, lean: 0.9, handF: Offset(4, -8), handB: Offset(2, -8),
            footF: Offset(6, 6), footB: Offset(2, 6)),
        spinTurns: 4),
    // Nana: brazos abiertos, cantando.
    MoveSlot.uspecial: MovePose(
        Pose(lean: -0.1, handF: Offset(6, 6), handB: Offset(-6, 6)),
        Pose(lean: -0.25, handF: Offset(14, 12), handB: Offset(-14, 12),
            headTilt: -0.3, footF: Offset(5, 4), footB: Offset(-5, 4))),
    // Patada en el aire que dura: una pierna estirada adelante.
    MoveSlot.nair: MovePose(
        Pose(footF: Offset(4, 12), footB: Offset(-2, 10), handF: Offset(4, 4)),
        Pose(footF: Offset(24, 10), footB: Offset(-10, 8), lean: -0.35,
            handF: Offset(-6, 8), handB: Offset(-10, 4))),
  },
  // Bruno, el agarrador: todo con el cuerpo entero (hombros, panza,
  // manotazos) y agarres que levantan y azotan.
  'bruno': {
    MoveSlot.nairStrong: MovePose( // Lariat giratorio
        Pose(hipY: 26, lean: 0.1, footF: Offset(6, 14), footB: Offset(-4, 14),
            handF: Offset(2, 4), handB: Offset(4, 3)),
        Pose(hipY: 27, lean: 0.05, footF: Offset(8, 10), footB: Offset(-6, 10),
            handF: Offset(21, 3), handB: Offset(-21, 3)),
        spinTurns: 1),
    MoveSlot.fairStrong: MovePose( // Doble martillo
        Pose(hipY: 27, lean: -0.45, footF: Offset(8, 12), footB: Offset(-6, 12),
            handF: Offset(-6, 17), handB: Offset(-8, 17)),
        Pose(hipY: 27, lean: 0.85, footF: Offset(6, 10), footB: Offset(-10, 14),
            handF: Offset(19, -14), handB: Offset(17, -14))),
    MoveSlot.uairStrong: MovePose( // Cabezazo de toro
        Pose(hipY: 22, lean: 0.65, footF: Offset(8, 12), footB: Offset(-6, 12),
            handF: Offset(6, -4), handB: Offset(2, -4)),
        Pose(hipY: 30, lean: -0.15, headTilt: -0.8, footF: Offset(8, 18),
            footB: Offset(-6, 14), handF: Offset(14, 14), handB: Offset(-12, 12))),
    MoveSlot.dairStrong: MovePose( // Codazo volador
        Pose(hipY: 27, lean: -0.3, footF: Offset(6, 14), footB: Offset(-4, 14),
            handF: Offset(-4, 14), handB: Offset(-2, 10)),
        Pose(hipY: 24, lean: 0.6, footF: Offset(-10, 16), footB: Offset(-15, 12),
            handF: Offset(3, -7), handB: Offset(-8, 4))),
    MoveSlot.jab: MovePose( // Manotazo: palma abierta de arriba
        Pose(lean: -0.2, handF: Offset(-6, 8), handB: Offset(6, 0)),
        Pose(lean: 0.5, hipX: 4, hipY: 18, handF: Offset(20, -2),
            handB: Offset(-6, -4), footF: Offset(13, 0), footB: Offset(-12, 0))),
    MoveSlot.ftilt: MovePose( // Codazo corto
        Pose(lean: -0.3, handF: Offset(-10, 4), handB: Offset(-6, 2)),
        Pose(lean: 0.6, hipX: 6, hipY: 18, handF: Offset(9, 7),
            handB: Offset(-8, -2), footF: Offset(14, 0), footB: Offset(-11, 0))),
    MoveSlot.utilt: MovePose( // Cabezazo arriba
        Pose(hipY: 16, lean: 0.6, headTilt: 0.5, handF: Offset(2, -6),
            handB: Offset(-2, -6)),
        Pose(hipY: 25, lean: -0.5, headTilt: -0.6, handF: Offset(-4, -6),
            handB: Offset(-8, -6), footF: Offset(6, 0), footB: Offset(-6, 0))),
    MoveSlot.dtilt: MovePose( // Pisotón adelante
        Pose(hipY: 22, footF: Offset(8, 14), handF: Offset(6, 4)),
        Pose(hipY: 17, lean: 0.25, footF: Offset(21, 0), footB: Offset(-9, 0),
            handF: Offset(4, 8), handB: Offset(-6, 8))),
    MoveSlot.dashAttack: MovePose( // Embestida de hombro
        Pose(lean: 0.9, hipY: 18, handF: Offset(-2, -4), handB: Offset(-6, -4)),
        Pose(lean: 0.45, hipX: 9, hipY: 19, handF: Offset(2, -7),
            handB: Offset(-2, -7), footF: Offset(12, 0), footB: Offset(-20, 2))),
    MoveSlot.fstrong: MovePose( // Hombrazo con armadura
        Pose(lean: -0.4, hipX: -5, hipY: 19, handF: Offset(2, -5),
            handB: Offset(-2, -5)),
        Pose(lean: 0.75, hipX: 13, hipY: 16, handF: Offset(4, -7),
            handB: Offset(0, -7), footF: Offset(20, 0), footB: Offset(-18, 0))),
    MoveSlot.ustrong: MovePose( // Puños al cielo
        Pose(hipY: 14, lean: 0.3, handF: Offset(6, -10), handB: Offset(4, -10)),
        Pose(hipY: 26, lean: -0.1, headTilt: -0.4, handF: Offset(5, 27),
            handB: Offset(1, 27), footF: Offset(7, 0), footB: Offset(-7, 0))),
    MoveSlot.dstrong: MovePose( // Terremoto: los dos puños al piso
        Pose(hipY: 24, lean: -0.15, handF: Offset(4, 22), handB: Offset(-4, 22)),
        Pose(hipY: 10, lean: 0.55, handF: Offset(15, -22), handB: Offset(-11, -22),
            footF: Offset(12, 0), footB: Offset(-12, 0))),
    MoveSlot.nair: MovePose( // Panzazo: se abre como estrella
        Pose(hipY: 25, footF: Offset(4, 14), footB: Offset(-3, 13),
            handF: Offset(4, 2), handB: Offset(-4, 2)),
        Pose(hipY: 25, lean: 0.05, footF: Offset(15, 8), footB: Offset(-15, 8),
            handF: Offset(15, 6), handB: Offset(-15, 6))),
    MoveSlot.fair: MovePose( // Martillo con las dos manos
        Pose(lean: -0.45, handF: Offset(-4, 20), handB: Offset(-8, 20),
            footF: Offset(6, 12)),
        Pose(lean: 0.75, handF: Offset(20, -10), handB: Offset(16, -12),
            footF: Offset(4, 12), footB: Offset(-6, 10))),
    MoveSlot.dair: MovePose( // Sentón: cae sentado
        Pose(hipY: 24, footF: Offset(8, 14), footB: Offset(-6, 14),
            handF: Offset(6, 10), handB: Offset(-6, 10)),
        Pose(hipY: 22, lean: -0.7, footF: Offset(12, 12), footB: Offset(6, 10),
            handF: Offset(8, 14), handB: Offset(-8, 14))),
    MoveSlot.uair: MovePose( // Cabezazo al aire
        Pose(lean: 0.5, headTilt: 0.4, handF: Offset(4, -4), handB: Offset(-4, -4)),
        Pose(lean: -0.65, headTilt: -0.8, handF: Offset(-6, -8),
            handB: Offset(-10, -6), footF: Offset(5, 10), footB: Offset(-6, 12))),
    MoveSlot.grab: MovePose( // Brazos de oso
        Pose(lean: -0.1, handF: Offset(8, 8), handB: Offset(6, 10)),
        Pose(lean: 0.5, hipX: 5, hipY: 19, handF: Offset(20, 4),
            handB: Offset(18, 0), footF: Offset(14, 0), footB: Offset(-13, 0))),
    MoveSlot.nspecial: MovePose( // Atrapa al vuelo: manos arriba
        Pose(hipY: 16, lean: 0.3, handF: Offset(2, -6), handB: Offset(0, -6)),
        Pose(hipY: 26, lean: -0.35, handF: Offset(10, 24), handB: Offset(6, 26),
            footF: Offset(8, 0), footB: Offset(-8, 0))),
    MoveSlot.sspecial: MovePose( // Abrazo de oso: brazos abiertos que cierran
        Pose(lean: -0.2, handF: Offset(10, 12), handB: Offset(-12, 12)),
        Pose(lean: 0.8, hipX: 8, hipY: 17, handF: Offset(22, 2),
            handB: Offset(20, 6), footF: Offset(16, 0), footB: Offset(-16, 0))),
    MoveSlot.dspecial: MovePose( // Martinete: se agacha a agarrar
        Pose(hipY: 15, lean: 0.5, handF: Offset(8, -4), handB: Offset(6, -6)),
        Pose(hipY: 16, lean: 0.7, handF: Offset(17, 2), handB: Offset(15, 4),
            footF: Offset(12, 0), footB: Offset(-12, 0))),
    MoveSlot.uspecial: MovePose( // Lariat giratorio: brazos en cruz
        Pose(hipY: 18, handF: Offset(14, 6), handB: Offset(-14, 6)),
        Pose(hipY: 24, handF: Offset(21, 4), handB: Offset(-21, 4),
            footF: Offset(5, 0), footB: Offset(-5, 0)),
        spinTurns: 3),
    // Lanzamientos: el cuerpo acompaña el recorrido del agarrado.
    MoveSlot.cmdThrowA: MovePose( // Suplex: lo levanta y se arquea atrás
        Pose(hipY: 19, lean: -0.1, handF: Offset(10, 12), handB: Offset(8, 14)),
        Pose(hipY: 13, lean: -1.25, handF: Offset(-14, 8), handB: Offset(-12, 10),
            footF: Offset(9, 0), footB: Offset(-6, 0), headTilt: -0.4)),
    MoveSlot.cmdThrowB: MovePose( // Martinete: arriba con él y lo clava
        Pose(hipY: 22, handF: Offset(8, 22), handB: Offset(6, 22)),
        Pose(hipY: 9, lean: 0.45, handF: Offset(14, -8), handB: Offset(12, -8),
            footF: Offset(12, 0), footB: Offset(-12, 0))),
    MoveSlot.fthrow: MovePose( // Gigante: gira con él y lo suelta
        Pose(hipY: 19, lean: -0.35, handF: Offset(16, 4), handB: Offset(14, 4)),
        Pose(hipY: 19, lean: -0.35, handF: Offset(18, 4), handB: Offset(16, 4),
            footF: Offset(8, 0), footB: Offset(-8, 0))),
    MoveSlot.uthrow: MovePose( // Press: arriba de la cabeza y para arriba
        Pose(hipY: 17, handF: Offset(8, 10), handB: Offset(6, 10)),
        Pose(hipY: 27, lean: -0.2, handF: Offset(4, 27), handB: Offset(0, 27))),
    MoveSlot.dthrow: MovePose( // Al piso: lo azota adelante
        Pose(hipY: 22, lean: -0.3, handF: Offset(8, 20), handB: Offset(6, 20)),
        Pose(hipY: 12, lean: 0.8, handF: Offset(18, -14), handB: Offset(14, -14),
            footF: Offset(12, 0), footB: Offset(-12, 0))),
    MoveSlot.airThrowU: MovePose( // Catapulta
        Pose(handF: Offset(12, 4), handB: Offset(10, 4)),
        Pose(lean: -0.3, handF: Offset(4, 26), handB: Offset(0, 26),
            footF: Offset(4, 6), footB: Offset(-4, 4))),
    MoveSlot.airThrowD: MovePose( // Bomba: lo clava contra el piso
        Pose(lean: -0.4, handF: Offset(6, 22), handB: Offset(4, 22)),
        Pose(lean: 0.9, handF: Offset(14, -16), handB: Offset(12, -16),
            footF: Offset(-2, 12), footB: Offset(-8, 10))),
    MoveSlot.airThrowF: MovePose( // Lanzamiento a la pared
        Pose(lean: -0.5, handF: Offset(-8, 8), handB: Offset(-10, 6)),
        Pose(lean: 0.8, handF: Offset(22, 2), handB: Offset(18, 0),
            footF: Offset(-4, 10), footB: Offset(-10, 8))),
    MoveSlot.airThrowB: MovePose( // Giro: lo pasa por debajo hacia atrás
        Pose(lean: 0.3, handF: Offset(12, -4), handB: Offset(10, -4)),
        Pose(lean: -0.6, handF: Offset(-20, 6), handB: Offset(-16, 4))),
  },
  // Hollín, el trampero: cada especial con su utilería en la mano.
  'hollin': {
    MoveSlot.nair: MovePose( // Patada de humo: patada lateral sostenida
        Pose(hipY: 25, lean: 0.2, footF: Offset(4, 18), footB: Offset(-4, 14),
            handF: Offset(4, 6), handB: Offset(-6, 4)),
        Pose(hipY: 25, lean: -0.55, footF: Offset(20, 20), footB: Offset(-6, 10),
            handF: Offset(-8, 6), handB: Offset(-12, 2))),
    MoveSlot.fair: MovePose( // Culatazo con el tubo
        Pose(hipY: 25, lean: -0.3, footF: Offset(6, 12), footB: Offset(-4, 12),
            handF: Offset(-6, 6), handB: Offset(-2, 4)),
        Pose(hipY: 25, lean: 0.5, footF: Offset(4, 12), footB: Offset(-8, 10),
            handF: Offset(22, 4), handB: Offset(14, 2)),
        prop: Prop.tube),
    MoveSlot.uair: MovePose( // Chispazo: el tubo arriba
        Pose(hipY: 25, footF: Offset(6, 12), footB: Offset(-4, 12),
            handF: Offset(8, 8), handB: Offset(4, 6)),
        Pose(hipY: 25, lean: -0.15, footF: Offset(6, 14), footB: Offset(-6, 12),
            handF: Offset(3, 22), handB: Offset(0, 16)),
        prop: Prop.tube),
    MoveSlot.dair: MovePose( // Pisotón cohete: las dos botas abajo
        Pose(hipY: 25, footF: Offset(5, 18), footB: Offset(-4, 18),
            handF: Offset(8, 10), handB: Offset(-8, 10)),
        Pose(hipY: 27, lean: 0.1, footF: Offset(4, -10), footB: Offset(-3, -8),
            handF: Offset(12, 14), handB: Offset(-12, 14))),
    MoveSlot.nairStrong: MovePose( // Petardo: bola y revienta
        Pose(hipY: 24, lean: 0.5, footF: Offset(5, 16), footB: Offset(-2, 16),
            handF: Offset(3, 0), handB: Offset(-2, 0)),
        Pose(hipY: 25, lean: -0.1, footF: Offset(15, 5), footB: Offset(-15, 5),
            handF: Offset(16, 12), handB: Offset(-16, 12))),
    MoveSlot.fairStrong: MovePose( // Escopetazo: el lanzacohetes adelante
        Pose(hipY: 25, lean: 0.05, footF: Offset(8, 12), footB: Offset(-6, 12),
            handF: Offset(14, 8), handB: Offset(6, 6)),
        Pose(hipY: 25, lean: -0.45, footF: Offset(10, 14), footB: Offset(-8, 10),
            handF: Offset(10, 12), handB: Offset(3, 10)),
        prop: Prop.tube),
    MoveSlot.uairStrong: MovePose( // Mortero: el tubo apunta arriba
        Pose(hipY: 25, lean: 0.1, footF: Offset(6, 12), footB: Offset(-4, 12),
            handF: Offset(9, 8), handB: Offset(4, 6)),
        Pose(hipY: 24, lean: -0.2, footF: Offset(5, 8), footB: Offset(-5, 8),
            handF: Offset(4, 20), handB: Offset(0, 14)),
        prop: Prop.tube),
    MoveSlot.dairStrong: MovePose( // Granada entre los pies
        Pose(hipY: 26, lean: -0.2, footF: Offset(6, 14), footB: Offset(-4, 14),
            handF: Offset(-4, 14), handB: Offset(-6, 6)),
        Pose(hipY: 26, lean: 0.4, footF: Offset(9, 16), footB: Offset(-7, 16),
            handF: Offset(2, -18), handB: Offset(-8, 4)),
        prop: Prop.grenade),
    MoveSlot.nspecial: MovePose( // Granada: tirada de abajo
        Pose(lean: -0.3, hipY: 19, handF: Offset(-10, -6), handB: Offset(6, 2)),
        Pose(lean: 0.3, hipX: 3, handF: Offset(17, 14), handB: Offset(-6, -2),
            footF: Offset(12, 0), footB: Offset(-11, 0)),
        prop: Prop.grenade),
    MoveSlot.sspecial: MovePose( // Misil: rodilla al piso, tubo al hombro
        Pose(hipY: 12, lean: 0.1, handF: Offset(14, 3), handB: Offset(7, 2),
            footF: Offset(10, 0), footB: Offset(-9, 5)),
        Pose(hipY: 12, hipX: -2, lean: -0.15, handF: Offset(13, 4),
            handB: Offset(6, 3), footF: Offset(10, 0), footB: Offset(-10, 5)),
        prop: Prop.tube),
    MoveSlot.dspecial: MovePose( // Carga: agachado, la pega al piso
        Pose(hipY: 11, lean: 0.9, handF: Offset(9, -13), handB: Offset(-4, -6),
            footF: Offset(10, 0), footB: Offset(-9, 0)),
        Pose(hipY: 12, lean: 0.7, handF: Offset(12, -15), handB: Offset(-6, -4),
            footF: Offset(10, 0), footB: Offset(-9, 0)),
        prop: Prop.charge),
    MoveSlot.uspecial: MovePose( // Hélice: colgado de las aspas
        Pose(hipY: 20, handF: Offset(2, 14), handB: Offset(-2, 14)),
        Pose(hipY: 26, handF: Offset(2, 23), handB: Offset(-2, 23),
            footF: Offset(3, -4), footB: Offset(-3, -6)),
        prop: Prop.rotor),
    MoveSlot.ftilt: MovePose( // Patada de empuje
        Pose(hipY: 22, lean: -0.1, footF: Offset(6, 13), handF: Offset(6, 4)),
        Pose(hipY: 22, lean: -0.45, footF: Offset(26, 13), footB: Offset(-4, 0),
            handF: Offset(-4, 2), handB: Offset(-12, 4))),
    MoveSlot.dtilt: MovePose( // Barrida larga, casi tirado
        Pose(hipY: 12, lean: 0.4, footF: Offset(10, 0), footB: Offset(-8, 0)),
        Pose(hipY: 7, lean: 0.15, footF: Offset(32, 1), footB: Offset(-4, 2),
            handF: Offset(-2, -12), handB: Offset(-8, -10))),
    MoveSlot.dashAttack: MovePose( // Barrida deslizante
        Pose(lean: 0.4, hipY: 16, handF: Offset(-4, 0), handB: Offset(-8, 0)),
        Pose(hipY: 6, lean: -1.1, footF: Offset(24, 2), footB: Offset(12, 4),
            handF: Offset(-6, 6), handB: Offset(-10, 4))),
    MoveSlot.fstrong: MovePose( // Bazucazo a quemarropa
        Pose(hipY: 18, lean: 0.1, handF: Offset(14, 3), handB: Offset(7, 2)),
        Pose(hipY: 18, hipX: -4, lean: -0.25, handF: Offset(13, 5),
            handB: Offset(6, 4), footF: Offset(12, 0), footB: Offset(-14, 0)),
        prop: Prop.tube),
  },
  // Acero, presión en el suelo: boxeo y patadas secas, sin giros.
  'acero': {
    MoveSlot.nair: MovePose( // Codazos
        Pose(hipY: 25, lean: 0.1, footF: Offset(6, 12), footB: Offset(-6, 12),
            handF: Offset(6, 6), handB: Offset(4, 4)),
        Pose(hipY: 25, lean: 0.3, footF: Offset(6, 12), footB: Offset(-6, 12),
            handF: Offset(14, 12), handB: Offset(-12, 10))),
    MoveSlot.fair: MovePose( // Jab aéreo
        Pose(hipY: 25, lean: 0.1, footF: Offset(6, 12), footB: Offset(-6, 14),
            handF: Offset(6, 6), handB: Offset(4, 4)),
        Pose(hipY: 25, lean: 0.45, footF: Offset(4, 12), footB: Offset(-8, 14),
            handF: Offset(23, 8), handB: Offset(4, 5))),
    MoveSlot.uair: MovePose( // Gancho corto
        Pose(hipY: 24, lean: 0.3, footF: Offset(6, 12), footB: Offset(-4, 12),
            handF: Offset(4, -4), handB: Offset(4, 5)),
        Pose(hipY: 26, lean: -0.2, footF: Offset(6, 14), footB: Offset(-4, 10),
            handF: Offset(9, 22), handB: Offset(3, 5))),
    MoveSlot.dair: MovePose( // Rodillazo abajo
        Pose(hipY: 25, footF: Offset(6, 14), footB: Offset(-4, 12),
            handF: Offset(6, 6), handB: Offset(4, 4)),
        Pose(hipY: 27, lean: -0.2, footF: Offset(8, 4), footB: Offset(-6, 16),
            handF: Offset(8, 14), handB: Offset(-6, 12))),
    MoveSlot.nairStrong: MovePose( // Uno-dos
        Pose(hipY: 25, lean: 0.15, footF: Offset(6, 12), footB: Offset(-6, 12),
            handF: Offset(6, 6), handB: Offset(4, 4)),
        Pose(hipY: 25, lean: 0.6, footF: Offset(4, 10), footB: Offset(-8, 14),
            handF: Offset(4, 5), handB: Offset(24, 8))),
    MoveSlot.fairStrong: MovePose( // Superman: horizontal, puño adelante
        Pose(hipY: 25, lean: -0.4, footF: Offset(8, 12), footB: Offset(-6, 12),
            handF: Offset(-10, 0), handB: Offset(4, 5)),
        Pose(hipY: 26, lean: 1.4, footF: Offset(-18, 22), footB: Offset(-22, 18),
            handF: Offset(27, 6), handB: Offset(-14, -2))),
    MoveSlot.uairStrong: MovePose( // Gancho ascendente
        Pose(hipY: 21, lean: 0.4, footF: Offset(6, 10), footB: Offset(-4, 10),
            handF: Offset(4, -8), handB: Offset(4, 5)),
        Pose(hipY: 28, lean: -0.3, headTilt: -0.4, footF: Offset(8, 16),
            footB: Offset(-4, 6), handF: Offset(7, 24), handB: Offset(3, 4))),
    MoveSlot.dairStrong: MovePose( // Martillazo
        Pose(hipY: 25, lean: -0.3, footF: Offset(6, 12), footB: Offset(-4, 12),
            handF: Offset(-2, 16), handB: Offset(4, 4)),
        Pose(hipY: 25, lean: 0.8, footF: Offset(4, 10), footB: Offset(-8, 14),
            handF: Offset(14, -18), handB: Offset(-6, 4))),
    MoveSlot.jab: MovePose( // 1: jab de izquierda
        Pose(lean: 0.1, handF: Offset(6, 6), handB: Offset(4, 4)),
        Pose(lean: 0.4, hipX: 3, hipY: 19, handF: Offset(22, 6),
            handB: Offset(5, 5), footF: Offset(12, 0), footB: Offset(-11, 0))),
    MoveSlot.jab2: MovePose( // 2: directo de derecha
        Pose(lean: 0.2, handF: Offset(6, 6), handB: Offset(2, 4)),
        Pose(lean: 0.6, hipX: 5, hipY: 18, handF: Offset(3, 5),
            handB: Offset(24, 6), footF: Offset(13, 0), footB: Offset(-12, 0))),
    MoveSlot.jab3: MovePose( // 3: gancho al hígado
        Pose(lean: 0.2, hipY: 18, handF: Offset(-2, -2), handB: Offset(4, 5)),
        Pose(lean: 0.75, hipX: 6, hipY: 15, handF: Offset(18, -8),
            handB: Offset(4, 6), footF: Offset(14, 0), footB: Offset(-13, 0))),
    MoveSlot.ftilt: MovePose( // Directo al cuerpo, bajo
        Pose(lean: 0.1, hipY: 19, handF: Offset(4, 2), handB: Offset(4, 5)),
        Pose(lean: 0.85, hipX: 7, hipY: 14, handF: Offset(22, -6),
            handB: Offset(2, 4), footF: Offset(16, 0), footB: Offset(-14, 0))),
    MoveSlot.utilt: MovePose( // Uppercut corto
        Pose(hipY: 16, lean: 0.3, handF: Offset(4, -8), handB: Offset(4, 5)),
        Pose(hipY: 24, lean: -0.2, handF: Offset(10, 20), handB: Offset(2, 4),
            footF: Offset(8, 0), footB: Offset(-8, 0))),
    MoveSlot.dtilt: MovePose( // Patada baja seca
        _crouch,
        Pose(hipY: 14, lean: 0.25, footF: Offset(26, 2), footB: Offset(-8, 0),
            handF: Offset(6, 6), handB: Offset(4, 4))),
    MoveSlot.dashAttack: MovePose( // Rodillazo volador
        Pose(lean: 0.4, hipY: 22, footF: Offset(4, 6), handF: Offset(-4, 2)),
        Pose(lean: -0.2, hipX: 4, hipY: 30, footF: Offset(12, 14),
            footB: Offset(-6, 4), handF: Offset(-6, 6), handB: Offset(-10, 4))),
    MoveSlot.fstrong: MovePose( // Puño taladro
        Pose(lean: -0.5, hipX: -6, hipY: 18, handF: Offset(-14, 2),
            handB: Offset(4, 5), footF: Offset(10, 0), footB: Offset(-13, 0)),
        Pose(lean: 0.95, hipX: 14, hipY: 15, handF: Offset(27, 4),
            handB: Offset(-12, -2), footF: Offset(22, 0), footB: Offset(-20, 0))),
    MoveSlot.nspecial: MovePose( // Puño de piedra: volado de arriba
        Pose(lean: -0.25, hipX: -4, hipY: 17, handF: Offset(-12, 10),
            handB: Offset(6, 4)),
        Pose(lean: 0.65, hipX: 8, hipY: 16, handF: Offset(20, 9),
            handB: Offset(-6, 0), footF: Offset(16, 0), footB: Offset(-15, 0))),
    MoveSlot.sspecial: MovePose( // Directo volador: el cuerpo horizontal
        Pose(lean: -0.3, hipY: 15, handF: Offset(-10, -2), handB: Offset(-12, 0)),
        Pose(lean: 1.45, hipY: 22, handF: Offset(24, 2), handB: Offset(22, 0),
            footF: Offset(-20, 14), footB: Offset(-24, 12))),
    MoveSlot.dspecial: MovePose( // Serpiente: patada que sube desde el piso
        Pose(hipY: 9, lean: 0.6, footF: Offset(8, 0), footB: Offset(-8, 0),
            handF: Offset(4, -8), handB: Offset(-2, -8)),
        Pose(hipY: 16, lean: -0.6, footF: Offset(20, 25), footB: Offset(-6, 0),
            handF: Offset(-8, -2), handB: Offset(-10, 0))),
    MoveSlot.uspecial: MovePose( // Gancho al cielo: recto, sin giro
        Pose(hipY: 14, lean: 0.3, handF: Offset(4, -8), handB: Offset(4, 4)),
        Pose(hipY: 30, lean: -0.15, handF: Offset(4, 28), handB: Offset(-6, -4),
            footF: Offset(2, -4), footB: Offset(-4, -8))),
  },
  'kael': {
    // Taladro: el pisotón girando.
    MoveSlot.dair: MovePose(
        Pose(footF: Offset(5, 17), footB: Offset(-4, 16), hipY: 23),
        Pose(footF: Offset(4, -12), footB: Offset(-6, 6), hipY: 26,
            handF: Offset(10, 12), handB: Offset(-10, 12)),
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

/// Ángulo equivalente en (−π, π].
double _wrap(double a) {
  var x = a % (2 * math.pi);
  if (x > math.pi) x -= 2 * math.pi;
  return x;
}

/// Vuelta a la guardia: arranca enseguida (sin quedarse congelado) y
/// llega suave.
double _easeOutInOut(double t) {
  final x = t.clamp(0.0, 1.0);
  return 0.5 * _ease(x) + 0.5 * _easeInOut(x);
}

/// Cómo se anima un golpe según su peso: el débil es compacto y seco; el
/// fuerte carga, se pasa más, sigue de largo y asienta el peso
/// (docs/specs/animacion.md §3, «Débil y fuerte»).
class _AttackWeight {
  const _AttackWeight({
    required this.coil,
    required this.creep,
    required this.tremble,
    required this.smear,
    required this.hipDrop,
    required this.over,
    required this.follow,
    required this.hold,
    required this.settle,
  });

  /// Cuánto del windup se usa (1 = el de la pose).
  final double coil;

  /// Cuánto más se enrosca mientras sostiene la carga.
  final double creep;

  /// Temblor de la carga (px).
  final double tremble;

  /// Cuánto avanza hacia el golpe el cuadro antes del impacto.
  final double smear;
  final double hipDrop;

  /// Sobre-extensión del primer cuadro activo.
  final double over;

  /// Cuánto sigue de largo después del golpe.
  final double follow;

  /// Cuadros que sostiene el golpe antes de volver.
  final int hold;
  final double settle;

  static const light = _AttackWeight(coil: 0.75, creep: 0.05, tremble: 0,
      smear: 0.35, hipDrop: 0.6, over: 1.1, follow: 0.05, hold: 0,
      settle: 0.8);
  static const medium = _AttackWeight(coil: 1.0, creep: 0.08, tremble: 0,
      smear: 0.4, hipDrop: 1.2, over: 1.15, follow: 0.1, hold: 1,
      settle: 1.6);
  static const heavy = _AttackWeight(coil: 1.2, creep: 0.12, tremble: 0.7,
      smear: 0.45, hipDrop: 3.0, over: 1.25, follow: 0.18, hold: 4,
      settle: 3.2);

  static _AttackWeight of(MoveSlot s) {
    if (s.isStrong || s.isStrongAerial || s == MoveSlot.superArt) {
      return heavy;
    }
    if (s.isJabString ||
        s == MoveSlot.ftilt ||
        s == MoveSlot.utilt ||
        s == MoveSlot.dtilt ||
        s == MoveSlot.nair ||
        s == MoveSlot.fair ||
        s == MoveSlot.uair ||
        s == MoveSlot.dair) {
      return light;
    }
    return medium;
  }
}

double _ease(double t) => 1 - math.pow(1 - t.clamp(0, 1), 3).toDouble();
double _easeInOut(double t) {
  final x = t.clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

/// Calcula la pose de un luchador desde su estado (sin estado propio: el
/// rollback puede saltar en el tiempo y la pose sale igual) y la suaviza
/// con un resorte solo para la vista.
class StickAnimator {
  Pose? _smoothed;

  /// Cuadro en que el golpeado empezó a volar (terminó el congelamiento
  /// del impacto): de ahí sale el giro del tumble, continuo entre el
  /// hitstun y el tumble. Solo vista.
  int _flyStart = 0;

  /// Fracción de cuadro entre dos estados (cámara lenta del K.O.): el
  /// giro del lanzado sigue entre cuadros. Solo vista.
  double sub = 0;

  /// Esqueletos de los últimos cuadros (el 0 es el anterior): para las
  /// estelas de los golpes. Solo vista.
  final List<Skeleton> history = [];
  int _historyFrame = -1;

  void remember(Skeleton sk, int frame) {
    if (frame != _historyFrame + 1) history.clear();
    _historyFrame = frame;
    history.insert(0, sk);
    if (history.length > 3) history.removeLast();
  }

  /// Mirada con la que se dibuja el roll (fija durante todo el roll):
  /// hacia el rival al empezar. 0 = no está rodando. Solo vista.
  int _rollFace = 0;

  /// Lado al que se dibuja mirando. Durante un roll se queda mirando al
  /// rival del principio (en la simulación mira al revés de donde va):
  /// rodar hacia él es voltereta adelante y alejarse, voltereta atrás.
  int displayFacing(FighterState f, FighterState foe) {
    final rolling = f.act == Act.roll ||
        f.act == Act.techRoll ||
        f.act == Act.getupRoll;
    if (!rolling) {
      _rollFace = 0;
      return f.facing;
    }
    if (_rollFace == 0 || f.actFrame <= 1) {
      final d = foe.x - f.x;
      _rollFace = d == 0 ? f.facing : (d > 0 ? 1 : -1);
    }
    return _rollFace;
  }

  /// Roll: se agacha, se hace bola y rueda como una rueda (una vuelta,
  /// el giro va con el avance, sin patinar) y se abre a la guardia.
  Pose _rollPose(FighterState f) {
    final face = _rollFace == 0 ? f.facing : _rollFace;
    // Hacia dónde avanza en el marco del dibujo: +1 adelante, -1 atrás.
    final dir = (-f.facing * face).toDouble();
    final (a0, a1, total) = switch (f.act) {
      Act.techRoll => (1, 29, 40),
      Act.getupRoll => (3, 27, 36),
      _ => (3, 23, 30),
    };
    final t = f.actFrame.toDouble();
    final turn = _easeInOut(((t - a0) / (a1 - a0)).clamp(0.0, 1.0));
    final tuckIn = ((t - (a0 - 3)) / 6).clamp(0.0, 1.0);
    final tuckOut = ((t - (a1 - 2)) / 7).clamp(0.0, 1.0);
    final settle = ((t - (a1 + 4)) / (total - a1 - 4)).clamp(0.0, 1.0);
    // Agachado para arrancar (adelante se tira de cabeza; atrás se sienta).
    final crouch = Pose(
      hipY: 14, lean: dir > 0 ? 0.7 : -0.35, headTilt: 0.3,
      handF: Offset(dir > 0 ? 9 : 5, -9), handB: Offset(dir > 0 ? 6 : -6, -10),
      footF: const Offset(6, 0), footB: const Offset(-5, 0),
    );
    // Bola: rodillas al pecho, brazos abrazándolas, cabeza metida.
    const ball = Pose(
      hipY: 14, lean: 0.45, headTilt: 0.7,
      handF: Offset(5, -7), handB: Offset(3, -8),
      footF: Offset(7, 5), footB: Offset(4, 4),
    );
    final into = Pose.lerp(crouch, ball, _easeInOut(tuckIn));
    final out = Pose.lerp(into, crouch.copyWith(lean: 0.3), _easeInOut(tuckOut));
    final pose = Pose.lerp(out, Pose.stance, _easeInOut(settle));
    // Rueda: avanzar hacia +x del dibujo es girar en sentido horario (−).
    return pose.copyWith(spin: -dir * turn * math.pi * 2);
  }

  /// Media zancada (unidades del muñeco): cuánto se aleja el pie de la
  /// cadera hacia adelante y hacia atrás.
  static const double _walkStride = 9, _runStride = 15;

  /// Caminar: es la guardia que avanza. Siempre un pie en el piso, pasos
  /// cortos y los puños arriba, quietos (no balancea los brazos como al
  /// correr). Hacia atrás se echa un poco para atrás, con la guardia más
  /// alta y cerrada.
  static Pose _walkPose(double phase, {required bool back}) {
    Offset foot(double ph) =>
        Offset(math.sin(ph) * _walkStride, math.max(0, math.cos(ph)) * 4);
    final bob = math.sin(phase * 2).abs();
    return Pose(
      hipY: 20 + bob * 1.4,
      lean: back ? 0.02 : 0.22,
      headTilt: back ? 0.12 : 0,
      footF: foot(phase),
      footB: foot(phase + math.pi),
      handF: Offset(back ? 7 : 9, (back ? 6 : 4) + bob),
      handB: Offset(back ? 5 : 5, (back ? 5 : 2) + bob * 0.6),
    );
  }

  /// Primer cuadro del dash: todo el cuerpo se tira adelante, la pierna de
  /// atrás estirada empujando el piso y los brazos atrás.
  static const _dashPush = Pose(
    hipY: 17,
    hipX: 3,
    lean: 0.9,
    headTilt: -0.5,
    footF: Offset(10, 3),
    footB: Offset(-16, 0),
    handF: Offset(-2, -10),
    handB: Offset(-10, -6),
  );

  /// Backdash (paso atrás): un saltito hacia atrás con la guardia arriba,
  /// mirando al rival; cae flexionado y frena. No corre de espaldas.
  Pose _backdashPose(FighterState f, CharacterDef c) {
    final total = c.stats.dashFrames.toDouble();
    final t = ((f.actFrame - 1) / total).clamp(0.0, 1.0);
    // Despega en el primer 70 % y cae en el resto.
    final air = (t / 0.7).clamp(0.0, 1.0);
    final hop = math.sin(air * math.pi) * 9;
    final landing = ((t - 0.7) / 0.3).clamp(0.0, 1.0);
    final fly = Pose(
      hipY: 22 + hop,
      hipX: -2,
      lean: -0.28,
      headTilt: 0.25,
      footF: Offset(8, 2 + hop * 1.5),
      footB: Offset(-5, 1 + hop * 1.2),
      handF: const Offset(11, 6),
      handB: const Offset(7, 5),
    );
    final squat = _crouch.copyWith(
        lean: 0.05, handF: const Offset(10, 5), handB: const Offset(6, 4));
    return Pose.lerp(fly, squat, math.sin(landing * math.pi));
  }

  /// Wavedash: agachado y con las piernas abiertas, patina de lado con la
  /// pierna del avance estirada, el torso echado contra el deslizamiento y
  /// los brazos abiertos para el equilibrio. Al frenar se levanta.
  Pose _slidePose(FighterState f) {
    final dir = f.vx == 0 ? 1.0 : (f.vx.sign * f.facing).toDouble();
    final speed = (f.vx.abs() / 4500).clamp(0.0, 1.0);
    final slide = Pose(
      hipY: 13,
      hipX: -dir * 2,
      lean: 0.25 - dir * 0.3,
      headTilt: dir * 0.15,
      footF: Offset(dir > 0 ? 15 : 7, 0),
      footB: Offset(dir > 0 ? -7 : -15, 0),
      handF: Offset(13, 2 + dir * 2),
      handB: Offset(-9, 3 - dir * 2),
    );
    // Primeros cuadros: el golpe contra el piso (de la pose agachada).
    final impact = ((f.actFrame - 1) / 3).clamp(0.0, 1.0);
    final p = Pose.lerp(_crouch, slide, _easeInOut(impact));
    return Pose.lerp(_crouch.copyWith(hipY: 18), p, 0.35 + 0.65 * speed);
  }

  /// Correr: cada pie apoya menos de la mitad del ciclo, así que hay un
  /// momento con los dos en el aire (eso es lo que separa correr de
  /// caminar rápido). Al despegar el talón sube hacia atrás, la rodilla
  /// llega alta adelante, la cadera sube en el vuelo y baja al apoyar, el
  /// torso va inclinado y los brazos doblados bombean contra las piernas.
  static Pose _runPose(double phase, {required bool burst}) {
    const a = _runStride;
    Offset foot(double ph) {
      // u: 0..1 dentro del vuelo de la pierna (de atrás hacia adelante).
      final w = (ph + math.pi / 2) % (2 * math.pi);
      if (w < math.pi) {
        final u = w / math.pi;
        // Avanza tarde (el talón queda atrás mientras sube) y se estira al
        // final para recibir el piso adelante.
        final x = -a * math.cos(math.pi * math.pow(u, 1.35));
        final y = 15 * math.sin(math.pi * math.pow(u, 0.8)) + 2;
        return Offset(x, y);
      }
      // Apoyo: de adelante hacia atrás, apenas despegado en los extremos.
      final s = math.sin(ph);
      return Offset(s * a, math.max(0, s.abs() - 0.8) * 10);
    }

    final pump = math.sin(phase);
    return Pose(
      // Baja al apoyar (pie bajo la cadera) y sube en el vuelo.
      hipY: 19.5 - 2.4 * math.cos(phase * 2),
      lean: (burst ? 0.62 : 0.42) + 0.04 * math.cos(phase * 2),
      headTilt: burst ? -0.45 : -0.3,
      footF: foot(phase),
      footB: foot(phase + math.pi),
      // Brazos en ángulo, opuestos a su pierna: el que va adelante sube
      // hasta la cara, el de atrás queda junto a la cadera.
      handF: Offset(-pump * 9 + 4, -4 - pump * 5),
      handB: Offset(pump * 9 + 1, -4 + pump * 5),
    );
  }

  Pose target(FighterState f, CharacterDef c, int frame) {
    final t = frame.toDouble();
    if (f.hitlag > 0 || _flyStart < f.lastHitFrame) _flyStart = frame + 1;
    switch (f.act) {
      case Act.idle:
      case Act.land:
      case Act.shieldDrop:
        final b = math.sin(t * 0.09);
        var p = Pose.stance.copyWith(
            hipY: 21 + b * 1.2,
            lean: 0.18 + b * 0.04,
            handF: Offset(9, 3 + b * 1.2),
            handB: Offset(5, 1 + b * 0.9));
        if (f.act == Act.land) {
          // Aterrizaje: aplasta de golpe y se levanta con suavidad.
          final up = _ease(f.actFrame / (f.timer + 1));
          p = Pose.lerp(_landPose, p, up);
        }
        return p;
      case Act.slide:
        return _slidePose(f);
      case Act.dash when f.timer == 1:
        return _backdashPose(f, c);
      case Act.walk:
      case Act.run:
      case Act.dash:
        final running = f.act != Act.walk;
        // El ciclo sale de la distancia recorrida y va a la medida de la
        // zancada: el pie apoyado retrocede justo lo que avanza el cuerpo
        // (no patina). Hacia atrás el ciclo va al revés.
        final scale = c.stats.height / 52;
        final stride = running ? _runStride : _walkStride;
        final phase = f.x / fx / (stride * scale) * f.facing;
        if (!running) return _walkPose(phase, back: f.vx * f.facing < 0);
        final run = _runPose(phase, burst: f.act == Act.dash);
        if (f.act != Act.dash) return run;
        // Arranque del dash: se tira hacia adelante empujando con la
        // pierna de atrás estirada y recién después corre.
        final push = 1 - ((f.actFrame - 1) / 4).clamp(0.0, 1.0);
        return Pose.lerp(run, _dashPush, _easeInOut(push));
      case Act.crouch:
        return _crouch;
      case Act.jumpSquat:
        // Anticipación: se hunde más que agachado y tira los brazos atrás.
        return _jumpSquatPose;
      case Act.air:
        return _airPose(f, t);
      case Act.tumble:
        return _tumblePose(f, frame);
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
        return _attackPose(f, c, t);
      case Act.hitstun:
        if (f.tumble && !f.grounded) return _tumblePose(f, frame);
        // Golpe flojo: el cuerpo se dobla hacia atrás desde la cadera y los
        // brazos quedan colgando, sin sacudirse (recuperan de a poco).
        final recoil = math.min(1.0, f.hitstunLeft / 14);
        final sway = math.sin(t * 0.25) * (1 - recoil);
        return Pose(
          hipY: f.grounded ? 22 - 2 * recoil : 25,
          hipX: -2 * recoil,
          lean: -0.55 * recoil + 0.05 + sway * 0.05,
          headTilt: 0.45 * recoil,
          handF: Offset(-4 - 6 * recoil, 6 - 8 * recoil),
          handB: Offset(-8 - 4 * recoil, 4 - 6 * recoil),
          footF: Offset(8, f.grounded ? 0 : 8),
          footB: Offset(-7, f.grounded ? 0 : 4),
        );
      case Act.shield:
      case Act.shieldStun:
        return const Pose(hipY: 17, lean: 0.3, handF: Offset(7, 4),
            handB: Offset(8, 1), footF: Offset(9, 0), footB: Offset(-9, 0));
      case Act.shieldBreak:
      case Act.parried:
        final w = math.sin(t * 0.3);
        return Pose(hipY: 24, lean: -0.3 + w * 0.15, headTilt: w * 0.4,
            handF: Offset(-4, -14), handB: Offset(-8, -12),
            footF: const Offset(5, 0), footB: const Offset(-5, 0));
      case Act.roll:
      case Act.techRoll:
      case Act.getupRoll:
        return _rollPose(f);
      case Act.spotDodge:
        return const Pose(hipY: 20, lean: -0.4, handF: Offset(-6, 4),
            handB: Offset(-8, 2), footF: Offset(4, 0), footB: Offset(-8, 0));
      case Act.tech:
        return Pose(hipY: 14, lean: 0.5, spin: f.actFrame * 0.25,
            handF: const Offset(6, -4), footF: const Offset(6, 4));
      case Act.grabbing:
        return Pose.stance.copyWith(hipX: 3, lean: 0.4,
            handF: const Offset(15, 2), handB: const Offset(13, 0));
      case Act.grabbed:
        final w = math.sin(t * 0.5);
        return Pose(hipY: 24, lean: -0.35 + w * 0.08, headTilt: 0.3,
            handF: Offset(-4, -12 + w), handB: Offset(-8, -10 - w),
            footF: const Offset(4, 0), footB: const Offset(-6, 0));
      case Act.knockdown:
      case Act.ko:
        const lying = Pose(hipY: 4, lean: -1.5, handF: Offset(-8, 8),
            handB: Offset(-12, 4), footF: Offset(22, 2), footB: Offset(18, 4),
            headTilt: 0.3);
        // Tech fallado: se aplasta contra el piso (brazos y piernas
        // abiertos), rebota un poco y queda tirado.
        const splat = Pose(hipY: 2, lean: -1.62, headTilt: 0.5,
            handF: Offset(-4, 14), handB: Offset(-14, -2),
            footF: Offset(24, 4), footB: Offset(20, -4));
        final t = f.actFrame.toDouble();
        if (t < 4) return splat;
        if (t < 14) {
          final k = (t - 4) / 10;
          final hop = math.sin(k * math.pi) * 6;
          return Pose.lerp(splat, lying, _easeInOut(k))
              .copyWith(hipY: 2 + hop + k * 2);
        }
        return lying;
      case Act.getup:
        return Pose.lerp(
            const Pose(hipY: 6, lean: -1.3, footF: Offset(16, 2),
                footB: Offset(12, 2)),
            Pose.stance,
            _ease(f.actFrame / 30));
    }
  }

  /// Lanzado: primero sale disparado estirado, con brazos y piernas
  /// arrastrados por la velocidad, y gira hacia atrás rápido; el giro se
  /// frena solo y el cuerpo se va recogiendo en una bola floja (tumble).
  /// El ángulo sale del tiempo de vuelo, así es continuo de hitstun a
  /// tumble.
  Pose _tumblePose(FighterState f, int frame) {
    final tau = math.max(0.0, frame - _flyStart + sub);
    final speed = math.sqrt(f.vx.toDouble() * f.vx + f.vy.toDouble() * f.vy) / fx;
    // Velocidad angular que decae (rad/cuadro): 0,03 + 0,12·e^(−τ/20):
    // en un segundo da ~2/3 de vuelta, calmo como en Smash.
    final spin = 0.03 * tau + 0.12 * 20 * (1 - math.exp(-tau / 20));
    // Cuánto se recoge: 0 = estirado al salir, 1 = bola.
    final tuck = (tau / 30).clamp(0.0, 1.0) * (speed > 6 ? 0.6 : 1.0);
    final flail = math.sin(tau * 0.18);
    // Estirado: el golpe se llevó el pecho; brazos atrás y arriba,
    // piernas adelante (el cuerpo arqueado, como un muñeco de trapo).
    final stretched = Pose(
      hipY: 26, lean: -0.4,
      headTilt: 0.35,
      handF: Offset(-7 + flail, 9), handB: Offset(-11, 5 - flail),
      footF: const Offset(10, 5), footB: const Offset(5, 1),
    );
    // Recogido: rodillas al pecho y brazos sueltos adelante.
    final ball = Pose(
      hipY: 26, lean: 0.3,
      headTilt: 0.3,
      handF: Offset(7 + flail * 1.5, 1), handB: Offset(-4, -3 - flail * 1.5),
      footF: Offset(8, 7 + flail), footB: Offset(-3, 4 - flail),
    );
    return Pose.lerp(stretched, ball, _easeInOut(tuck)).copyWith(spin: spin);
  }

  Pose _airPose(FighterState f, double t) {
    final rising = f.vy > 0;
    final k = (f.vy / 7000).clamp(-1.0, 1.0);
    // Desde el doble salto en cuadros reales (no el del estado: en un
    // aéreo, actFrame es el del ataque y la voltereta empezaba de nuevo).
    final sinceDj = t - f.doubleJumpFrame;
    var spin = 0.0;
    if (f.doubleJumpFrame > 0 && f.jumpsLeft == 0 && sinceDj >= 0 && sinceDj < 20) {
      spin = -_ease(sinceDj / 20) * math.pi * 2; // voltereta del doble salto
    }
    // Despegue: los primeros cuadros del salto desde el piso va estirado,
    // piernas abajo y brazos arriba; después recoge las piernas.
    if (f.vy > 0 && f.actFrame <= 5 && !(f.doubleJumpFrame > 0 &&
        f.jumpsLeft == 0)) {
      final tuck = _ease(f.actFrame / 5);
      return Pose.lerp(_takeoffPose, Pose(
        hipY: 26,
        lean: 0.1 - k * 0.15,
        handF: const Offset(8, 8),
        handB: const Offset(-6, 6),
        footF: Offset(6, 12 * k),
        footB: Offset(-5, 6 * k),
      ), tuck);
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

  /// Cuadros [primero, último] en que el ataque golpea (para la pose y
  /// las estelas).
  /// Poses clave del ataque de este personaje.
  static MovePose posesOf(CharacterDef c, MoveSlot slot) =>
      characterPoses[c.id]?[slot] ??
      // Los remates tienen pose propia: no heredan la del aéreo débil.
      (slot.isStrongAerial ? defaultPoses[slot] : null) ??
      characterPoses[c.id]?[slot.poseBase] ??
      defaultPoses[slot] ??
      defaultPoses[slot.poseBase]!;

  static (int, int) activeWindow(MoveDef m) {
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
    return (first, last);
  }

  Pose _attackPose(FighterState f, CharacterDef c, double now) {
    final slot = f.moveSlot!;
    final m = c.move(slot);
    final mp = posesOf(c, slot);
    final (first, last) = activeWindow(m);
    final base = f.grounded ? Pose.stance : _airPose(f, now);
    final t = f.actFrame;
    final w = _AttackWeight.of(slot);
    // Preparación exagerada según el peso (el fuerte carga más atrás).
    final windup = Pose.lerp(base, mp.windup, w.coil);
    if (t < first) {
      // Llega al windup con salida rápida y lo sostiene cargando: el
      // fuerte sigue enroscándose y tiembla un poco; el último cuadro
      // antes del golpe ya arranca hacia el impacto (cuadro de transición).
      final reach = math.max(1.0, (first - 1) * 0.55);
      final k = _ease(t / reach);
      var p = Pose.lerp(base, windup, k);
      if (t > reach && first - 1 > reach) {
        final hold = ((t - reach) / (first - 1 - reach)).clamp(0.0, 1.0);
        p = Pose.lerp(p, Pose.lerp(base, mp.windup, w.coil + w.creep), hold);
        if (w.tremble > 0) {
          final s = math.sin(t * 1.9) * w.tremble * hold;
          p = p.copyWith(hipX: p.hipX + s, lean: p.lean + s * 0.02);
        }
      }
      if (first >= 4 && t == first - 1) {
        p = Pose.lerp(p, mp.strike, w.smear);
      }
      return f.grounded ? p.copyWith(hipY: p.hipY - w.hipDrop * k) : p;
    }
    if (t <= last) {
      final k = (t - first + 1) / (last - first + 1);
      // Impacto: el primer cuadro se pasa (sobre-extensión) y asienta.
      final over = t == first
          ? w.over
          : (t == first + 1 ? 1 + (w.over - 1) * 0.35 : 1.0);
      final strike = Pose.lerp(windup, mp.strike, over);
      return strike.copyWith(
          spin: strike.spin - mp.spinTurns * math.pi * 2 * k);
    }
    if (m.holdStrike && t < m.total - 14) {
      // Sostiene la pose (dormida: respira).
      final b = math.sin(t * 0.12);
      return mp.strike.copyWith(hipY: mp.strike.hipY + b * 0.6);
    }
    final from = m.holdStrike ? m.total - 14 : last;
    final span = math.max(1, m.total - from);
    final hold = math.min(w.hold, span ~/ 3);
    final since = t - from;
    // Seguimiento: el miembro sigue de largo por inercia (más en el
    // fuerte) y vuelve con salida rápida y llegada suave, sin quedarse
    // congelado.
    final fr = (since / math.max(1, hold + 4)).clamp(0.0, 1.0);
    final follow = math.sin(fr * math.pi * 0.5) * (1 - _ease(
        ((since - hold) / math.max(1, span - hold)).clamp(0.0, 1.0)));
    final past = Pose.lerp(windup, mp.strike, 1 + w.follow * follow);
    final rr = ((since - hold) / math.max(1, span - hold)).clamp(0.0, 1.0);
    final back = _easeOutInOut(rr);
    final p = Pose.lerp(past, base, back);
    if (!f.grounded) return p;
    // El cuerpo «aterriza» el golpe: la cadera baja y sube.
    final settle = math.sin(back * math.pi) * w.settle;
    return p.copyWith(hipY: p.hipY - settle, lean: p.lean + settle * 0.025);
  }

  /// Pose final suavizada (solo vista).
  Pose smooth(Pose target, {bool snappy = false}) {
    final prev = _smoothed;
    final next =
        prev == null ? target : Pose.lerp(prev, target, snappy ? 0.92 : 0.6);
    // Giros: se siguen tal cual mientras giran (el resto de la pose sí se
    // suaviza); si el ángulo salta (termina un tumble y vuelve a 0) se
    // endereza por el camino más corto en unos cuadros, sin desenrollar
    // vueltas. Los ataques (snappy) giran hasta 4 vueltas en pocos cuadros:
    // ahí no se suaviza nada.
    var spin = target.spin;
    if (prev != null && !snappy) {
      spin = target.spin + _wrap(prev.spin - target.spin) * 0.7;
      if ((spin - target.spin).abs() < 0.02) spin = target.spin;
    }
    return _smoothed = next.copyWith(spin: spin);
  }

  /// Resuelve las articulaciones en pantalla. [feet] = punto de apoyo en
  /// pantalla, [scale] = altura del personaje / 52.
  static Skeleton solve(Pose p, Offset feet, int facing, double scale) {
    final dir = facing.toDouble();
    Offset w(Offset local) => Offset(feet.dx + local.dx * dir * scale,
        feet.dy - local.dy * scale);

    final hipL = Offset(p.hipX, p.hipY);
    const torso = 13.0, upper = 10.0, fore = 10.0, thigh = 13.0, shin = 13.0;
    final shoulderL = hipL + Offset(math.sin(p.lean), math.cos(p.lean)) * torso;
    final neckL = hipL + Offset(math.sin(p.lean), math.cos(p.lean)) * (torso + 1);
    final headDir = p.lean + p.headTilt;
    final headL = neckL + Offset(math.sin(headDir), math.cos(headDir)) * 7;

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
