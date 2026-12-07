import '../../../core/fixed/fx.dart';
import '../../combat/domain/fighter_state.dart';
import '../../combat/domain/input.dart';
import '../../combat/domain/match_state.dart';
import '../../combat/domain/move.dart';

/// Qué hace el muñeco en una lección (docs/specs/tutorial.md §3).
enum TutorDummy {
  /// Quieto.
  idle,

  /// Con el escudo puesto.
  shield,

  /// Se acerca y tira golpes débiles.
  attacker,

  /// Se acerca y te lanza con un fuerte (para tech y DI).
  launcher,
}

/// Lo que mira una lección en cada cuadro.
/// Memoria de la lección en curso (se borra al empezar cada una).
class LessonMemory {
  int kindsMask = 0;
  bool diHeld = false;
  /// Distancia caminada a la derecha y a la izquierda (milésimas de px).
  int walkedRight = 0, walkedLeft = 0;
}

class LessonCtx {
  LessonCtx(this.prev, this.now, this.p1, this.progress, this.startFrame,
      this.mem);
  final MatchState prev, now;
  final LessonMemory mem;

  /// Entrada del jugador este cuadro.
  final int p1;

  /// Avance actual (0..goal).
  final int progress;
  final int startFrame;

  FighterState get me => now.fighters[0];
  FighterState get was => prev.fighters[0];
  FighterState get foe => now.fighters[1];
  FighterState get foeWas => prev.fighters[1];

  /// El jugador acaba de entrar en [a].
  bool entered(Act a) => me.act == a && (was.act != a || me.actFrame == 1);

  /// Golpe nuevo (con daño) del jugador al muñeco: el ataque que lo dio.
  MoveSlot? newHit() {
    if (foe.lastHitFrame == foeWas.lastHitFrame || foe.lastHitDamage == 0) {
      return null;
    }
    return me.moveSlot ?? was.moveSlot;
  }
}

/// Una lección: título, qué hacer (con las teclas), por qué importa (el
/// piedra-papel-tijera), cuántas veces y cómo se comprueba.
class Lesson {
  const Lesson({
    required this.title,
    required this.text,
    required this.why,
    required this.goal,
    required this.check,
    this.dummy = TutorDummy.idle,
    this.fullMeter = false,
  });

  final String title;
  final String text;
  final String why;
  final int goal;
  final TutorDummy dummy;

  /// Medidor lleno todo el rato (lección del súper).
  final bool fullMeter;

  /// Devuelve el avance nuevo (igual a `c.progress` si no pasó nada).
  final int Function(LessonCtx c) check;
}

/// Tipo de ataque, para la lección de los tres botones.
enum HitKind { weak, strong, special }

HitKind? hitKindOf(MoveSlot s) {
  if (s.isStrongAerial) return HitKind.strong;
  return switch (s) {
    MoveSlot.jab || MoveSlot.jab2 || MoveSlot.jab3 || MoveSlot.ftilt ||
    MoveSlot.utilt || MoveSlot.dtilt ||
    MoveSlot.dashAttack || MoveSlot.nair || MoveSlot.fair || MoveSlot.uair ||
    MoveSlot.dair =>
      HitKind.weak,
    MoveSlot.fstrong || MoveSlot.ustrong || MoveSlot.dstrong =>
      HitKind.strong,
    MoveSlot.nspecial || MoveSlot.sspecial || MoveSlot.uspecial ||
    MoveSlot.dspecial || MoveSlot.cmdThrowA || MoveSlot.cmdThrowB ||
    MoveSlot.cmdThrowC || MoveSlot.airThrowF || MoveSlot.airThrowB ||
    MoveSlot.airThrowU || MoveSlot.airThrowD =>
      HitKind.special,
    _ => null,
  };
}

int _inc(LessonCtx c, bool happened) => happened ? c.progress + 1 : c.progress;

/// Las lecciones, en orden. Teclas por defecto: teclado del P1 y mando
/// XInput (docs/specs/controles.md).
abstract final class Tutorial {
  static final List<Lesson> lessons = [
    Lesson(
      title: 'Caminar',
      text: 'Camina a un lado y luego al otro: A / D (o el stick).',
      why: 'Moverte es tu primera defensa: lejos no te pegan.',
      goal: 2,
      check: (c) {
        // Cuenta lo caminado hacia cada lado (avance = lados cumplidos).
        final dx = c.me.x - c.was.x;
        if (c.me.act == Act.walk) {
          if (dx > 0) c.mem.walkedRight += dx;
          if (dx < 0) c.mem.walkedLeft -= dx;
        }
        return (c.mem.walkedRight >= walkReach * fx ? 1 : 0) +
            (c.mem.walkedLeft >= walkReach * fx ? 1 : 0);
      },
    ),
    Lesson(
      title: 'Correr',
      text: 'Arranca a correr: dirección + U (o LT), o toca dos veces la '
          'dirección.',
      why: 'Correr cierra la distancia rápido para castigar.',
      goal: 3,
      check: (c) => _inc(c, c.entered(Act.dash)),
    ),
    Lesson(
      title: 'Saltar',
      text: 'Salta y vuelve a saltar en el aire: Espacio (o X) dos veces.',
      why: 'El salto doble te saca de apuros en el aire.',
      goal: 2,
      check: (c) => _inc(c, c.me.doubleJumpFrame != c.was.doubleJumpFrame &&
          c.me.doubleJumpFrame == c.now.frame),
    ),
    Lesson(
      title: 'Salto corto',
      text: 'Toca el salto apenas (suéltalo enseguida): sale un salto bajito.',
      why: 'El salto corto es la base de los combos aéreos.',
      goal: 2,
      check: (c) => _inc(c,
          c.me.act == Act.air && c.was.act == Act.jumpSquat && c.me.shortHop),
    ),
    Lesson(
      title: 'Los tres botones',
      text: 'Pégale al muñeco con un DÉBIL (J · A), un FUERTE (K · Y) y un '
          'ESPECIAL (L · B). Con dirección cambian.',
      why: 'Débil es rápido, fuerte lanza lejos, especial es único de cada uno.',
      goal: 3,
      check: (c) {
        // Un especial que agarra (el agarre aéreo de Bruno) cuenta al
        // atraparlo, aunque el daño llegue después con el lanzamiento.
        final grabbedBySpecial = c.me.act == Act.grabbing &&
            c.was.act == Act.attack &&
            (c.was.moveSlot?.isSpecial ?? false);
        final s = grabbedBySpecial ? c.was.moveSlot : c.newHit();
        if (s == null) return c.progress;
        final k = hitKindOf(s);
        if (k == null) return c.progress;
        c.mem.kindsMask |= 1 << k.index;
        return _bits(c.mem.kindsMask);
      },
    ),
    Lesson(
      title: 'Cadena',
      text: 'Jab → tilt → especial: débil, otro débil con dirección y '
          'especial, todo seguido. Sale una estela azul.',
      why: 'Normal → especial se cancela; especial → normal, no.',
      goal: 1,
      check: (c) => _inc(c,
          c.foe.combo >= 3 && c.foeWas.combo < 3 &&
              c.now.frame - c.me.cancelFrame < 60),
    ),
    Lesson(
      title: 'Escudo',
      text: 'El muñeco ataca. Mantén I (o RT) para cubrirte.',
      why: 'El ESCUDO le gana al GOLPE.',
      goal: 3,
      dummy: TutorDummy.attacker,
      check: (c) => _inc(c,
          (c.me.lastHitFrame != c.was.lastHitFrame && c.me.lastHitDamage == 0) ||
              c.me.parryFrame != c.was.parryFrame),
    ),
    Lesson(
      title: 'Agarre',
      text: 'El muñeco se cubre. Agárralo: O (o RB), de cerca.',
      why: 'El AGARRE le gana al ESCUDO.',
      goal: 2,
      dummy: TutorDummy.shield,
      check: (c) => _inc(c,
          c.foe.act == Act.grabbed && c.foeWas.act != Act.grabbed),
    ),
    Lesson(
      title: 'Esquivar',
      text: 'Desde el escudo: dirección = rodar; abajo = esquiva en el sitio. '
          'En el aire, escudo = esquiva aérea.',
      why: 'Esquivar le gana al agarre y deja al otro sin castigo.',
      goal: 3,
      check: (c) => _inc(c,
          c.entered(Act.roll) || c.entered(Act.spotDodge) ||
              c.entered(Act.airDodge)),
    ),
    Lesson(
      title: 'Tech',
      text: 'El muñeco te lanza. Justo antes de tocar el piso, aprieta '
          'escudo: te levantas al instante (con dirección, rodando).',
      why: 'Sin tech quedas tirado y te siguen pegando.',
      goal: 2,
      dummy: TutorDummy.launcher,
      check: (c) => _inc(c, c.me.techFrame != c.was.techFrame),
    ),
    Lesson(
      title: 'DI',
      text: 'Cuando te golpean, mantén una dirección: cambias hacia dónde '
          'sales volando.',
      why: 'Si el atacante no adivina tu DI, te escapas del combo.',
      goal: 2,
      dummy: TutorDummy.launcher,
      check: (c) {
        if (c.me.hitlag > 0 && c.me.pendingKb > 0) {
          if (Btn.dx(c.p1) != 0 || Btn.dy(c.p1) != 0) c.mem.diHeld = true;
          return c.progress;
        }
        final launched = c.me.hitlag == 0 && c.was.hitlag > 0;
        final ok = launched && c.mem.diHeld;
        if (launched) c.mem.diHeld = false;
        return _inc(c, ok);
      },
    ),
    Lesson(
      title: 'Súper',
      text: 'Tu medidor está lleno. Aprieta FUERTE + ESPECIAL juntos '
          '(K+L · Y+B).',
      why: 'El súper gasta toda la barra: úsalo para rematar o castigar.',
      goal: 1,
      fullMeter: true,
      check: (c) => _inc(c,
          c.me.moveSlot == MoveSlot.superArt &&
              c.was.moveSlot != MoveSlot.superArt),
    ),
  ];

  /// Distancia caminada (px) hacia cada lado para cumplir la lección.
  static const int walkReach = 70;
}

int _bits(int v) {
  var n = 0;
  for (var x = v; x != 0; x >>= 1) {
    n += x & 1;
  }
  return n;
}

/// Lleva el avance del tutorial (qué lección, cuánto lleva).
class TutorialProgress {
  int lesson = 0;
  int progress = 0;
  int startFrame = 0;

  /// Cuadro en que se completó la lección actual (cartel), o -1.
  int doneFrame = -1;
  LessonMemory _mem = LessonMemory();

  Lesson get current => Tutorial.lessons[lesson];
  bool get finished => lesson >= Tutorial.lessons.length;
  int get total => Tutorial.lessons.length;

  void start(int index, int frame) {
    lesson = index.clamp(0, Tutorial.lessons.length);
    progress = 0;
    startFrame = frame;
    doneFrame = -1;
    _mem = LessonMemory();
  }

  /// Mira el cuadro. Devuelve `true` el cuadro en que se completa.
  bool record(MatchState prev, MatchState now, int p1) {
    if (finished || doneFrame >= 0) return false;
    final l = current;
    final p = l.check(LessonCtx(prev, now, p1, progress, startFrame, _mem));
    progress = p.clamp(0, l.goal);
    if (progress >= l.goal) {
      doneFrame = now.frame;
      return true;
    }
    return false;
  }
}
