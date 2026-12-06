import '../../combat/domain/fighter_state.dart';
import '../../combat/domain/input.dart';
import '../../combat/domain/match_state.dart';
import '../../combat/domain/move.dart';

/// DirecciÃ³n de un paso, relativa a la mirada (docs/specs/entrenamiento.md
/// Â§5).
enum StepDir {
  neutral(''),
  forward('â†’ + '),
  back('â† + '),
  up('â†‘ + '),
  down('â†“ + ');

  const StepDir(this.prefix);
  final String prefix;

  int bits(int facing) => switch (this) {
        StepDir.neutral => 0,
        StepDir.forward => facing > 0 ? Btn.right : Btn.left,
        StepDir.back => facing > 0 ? Btn.left : Btn.right,
        StepDir.up => Btn.up,
        StepDir.down => Btn.down,
      };
}

/// QuÃ© es un paso.
enum StepKind {
  /// Un ataque (botÃ³n + direcciÃ³n).
  attack,

  /// Lanzamiento desde el agarre (solo direcciÃ³n).
  throwDir,

  /// Salto corto (tocar salto): para seguir en el aire.
  shortHop,

  /// CaÃ­da rÃ¡pida: tocar abajo en el aire (llega antes al suelo y
  /// aprovecha el autocancel).
  fastFall,

  /// Correr: stick al fondo hacia adelante.
  dash,

  /// Esperar unos cuadros (el rival cae / se acerca).
  wait,
}

/// Un paso de un reto de combo. Los combos salen por posicionamiento:
/// no hay cancels; se encadena con golpes rÃ¡pidos, salto corto, caÃ­da
/// rÃ¡pida y autocancel (docs/specs/entrenamiento.md Â§5).
class ComboStep {
  const ComboStep(this.slot, this.button, [this.dir = StepDir.neutral])
      : kind = StepKind.attack,
        frames = 0;
  const ComboStep.throwTo(this.slot, this.dir)
      : kind = StepKind.throwDir,
        button = 0,
        frames = 0;
  const ComboStep.shortHop()
      : kind = StepKind.shortHop,
        slot = null,
        button = Btn.jump,
        dir = StepDir.neutral,
        frames = 0;
  const ComboStep.fastFall()
      : kind = StepKind.fastFall,
        slot = null,
        button = 0,
        dir = StepDir.down,
        frames = 0;
  const ComboStep.dash()
      : kind = StepKind.dash,
        slot = null,
        button = 0,
        dir = StepDir.forward,
        frames = 0;
  const ComboStep.wait(this.frames)
      : kind = StepKind.wait,
        slot = null,
        button = 0,
        dir = StepDir.neutral;

  final StepKind kind;

  /// Ataque del paso (`null` en los de movimiento).
  final MoveSlot? slot;
  final int button;
  final StepDir dir;

  /// Cuadros de espera (solo [StepKind.wait]).
  final int frames;

  /// Paso de movimiento: no golpea.
  bool get isMovement => slot == null;

  /// Texto para la lista: Â«â†‘ + Fuerte (Y / K)Â».
  String get label => switch (kind) {
        StepKind.attack => '${dir.prefix}${buttonName(button)}',
        StepKind.throwDir => '${dir.prefix.replaceAll(' + ', '')} lanzar',
        StepKind.shortHop => 'Salto corto (tocÃ¡ X / Espacio)',
        StepKind.fastFall => 'â†“ en el aire: caÃ­da rÃ¡pida',
        StepKind.dash => 'â†’ al fondo: correr',
        StepKind.wait => 'EsperÃ¡ un instante',
      };

  static String buttonName(int b) => switch (b) {
        Btn.weak => 'DÃ©bil (A / J)',
        Btn.strong => 'Fuerte (Y / K)',
        Btn.special => 'Especial (B / L)',
        Btn.grab => 'Agarre (RBÂ·Z / O)',
        Btn.jump => 'Salto (X / Espacio)',
        _ => '?',
      };
}

class ComboTrial {
  const ComboTrial(this.name, this.tip, this.steps);
  final String name;

  /// Consejo de timing que se muestra arriba de la lista.
  final String tip;
  final List<ComboStep> steps;
}

/// Retos por personaje (id del roster). Cada uno estÃ¡ probado en
/// test/features/training/combo_trial_test.dart: el bot los completa.
abstract final class ComboTrials {
  static const Map<String, List<ComboTrial>> byCharacter = {
    'kael': [
      ComboTrial('Tilts y carrera',
          'Sin cancels: cada golpe tiene que salir antes de que el rival se recupere. Después del tilt adelante, stick al fondo y débil.',
          [
            ComboStep(MoveSlot.dtilt, Btn.weak, StepDir.down),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep.dash(),
            ComboStep(MoveSlot.dashAttack, Btn.weak, StepDir.forward),
          ]),
      ComboTrial('Salto corto y autocancel',
          'Tocá salto (salto corto), aéreo neutral y abajo para caer rápido: aterrizás sin lag y seguís en el suelo.',
          [
            ComboStep.shortHop(),
            ComboStep(MoveSlot.nair, Btn.weak),
            ComboStep.fastFall(),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep.dash(),
            ComboStep(MoveSlot.dashAttack, Btn.weak, StepDir.forward),
          ]),
      ComboTrial('Juggle',
          'El débil arriba lo levanta: salto corto, aéreo y caída rápida para volver al suelo antes que él.',
          [
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep.shortHop(),
            ComboStep(MoveSlot.nair, Btn.weak),
            ComboStep.fastFall(),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
          ]),
      ComboTrial('Agarre abajo',
          'El agarre pasa el escudo. Lanzá abajo: queda cerca para seguir con tilts y la carrera.',
          [
            ComboStep(MoveSlot.grab, Btn.grab),
            ComboStep.throwTo(MoveSlot.dthrow, StepDir.down),
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep.dash(),
            ComboStep(MoveSlot.dashAttack, Btn.weak, StepDir.forward),
          ]),
    ],
    'brisa': [
      ComboTrial('Golpes rápidos',
          'Brisa es rápida: jab, débil abajo y enseguida stick al fondo y débil.',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.dtilt, Btn.weak, StepDir.down),
            ComboStep.dash(),
            ComboStep(MoveSlot.dashAttack, Btn.weak, StepDir.forward),
          ]),
      ComboTrial('Arriba y abajo',
          'Débil abajo, débil arriba y jab: el rival queda al alcance; cerrá con la carrera.',
          [
            ComboStep(MoveSlot.dtilt, Btn.weak, StepDir.down),
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep.dash(),
            ComboStep(MoveSlot.dashAttack, Btn.weak, StepDir.forward),
          ]),
      ComboTrial('Agarre al aire',
          'Lanzá arriba, débil arriba para levantarlo más, salto corto y aéreo arriba (juggle).',
          [
            ComboStep(MoveSlot.grab, Btn.grab),
            ComboStep.throwTo(MoveSlot.uthrow, StepDir.up),
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep.shortHop(),
            ComboStep(MoveSlot.uair, Btn.weak, StepDir.up),
          ]),
      ComboTrial('Salto corto y autocancel',
          'Desde el lanzamiento arriba: salto corto, aéreo neutral, caída rápida y débil arriba al aterrizar.',
          [
            ComboStep(MoveSlot.grab, Btn.grab),
            ComboStep.throwTo(MoveSlot.uthrow, StepDir.up),
            ComboStep.shortHop(),
            ComboStep(MoveSlot.nair, Btn.weak),
            ComboStep.fastFall(),
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
          ]),
    ],
  };
  static List<ComboTrial> of(String characterId) =>
      byCharacter[characterId] ?? const [];
}

/// Sigue el reto del P1 contra el P2: marca cada paso que CONECTA dentro
/// del mismo combo (los de movimiento, al hacerlos con el rival todavÃ­a
/// en el combo); si el combo se corta, vuelve a empezar.
class TrialTracker {
  TrialTracker(this.trial)
      : _lead = trial.steps.takeWhile((s) => s.isMovement).length;
  final ComboTrial trial;

  /// Pasos de movimiento antes del primer golpe (salto corto inicial...).
  final int _lead;

  int done = 0;
  bool get complete => done >= trial.steps.length;

  /// Cuadro en que se completÃ³ (para el cartel) o -1.
  int completedFrame = -1;

  /// Mejor avance logrado (para mostrar Â«casiÂ»).
  int best = 0;

  int _waitLeft = -1;

  /// Último ataque contado (un multi-golpe cuenta una sola vez).
  MoveSlot? _countedSlot;
  int _countedFrame = 0;

  static bool _inCombo(FighterState d) =>
      d.act == Act.hitstun ||
      d.act == Act.tumble ||
      d.act == Act.grabbed ||
      d.hitlag > 0;

  void reset() {
    done = 0;
    completedFrame = -1;
    _waitLeft = -1;
    _countedSlot = null;
  }

  /// Â¿El paso de movimiento `st` se estÃ¡ haciendo ahora?
  static bool _moving(ComboStep st, FighterState a, int frame) =>
      switch (st.kind) {
        StepKind.shortHop => a.act == Act.jumpSquat ||
            a.doubleJumpFrame == frame,
        StepKind.fastFall => a.fastFall && !a.grounded,
        StepKind.dash => a.act == Act.dash || a.act == Act.run,
        _ => false,
      };

  void record(MatchState s) {
    if (complete) return;
    final a = s.fighters[0], d = s.fighters[1];
    final steps = trial.steps;

    // Agarre: cuenta al sujetar.
    if (steps[done].slot == MoveSlot.grab &&
        d.act == Act.grabbed &&
        a.act == Act.grabbing) {
      if (done == 0) done = 1;
    }
    // Movimientos: antes del primer golpe, o con el rival en el combo.
    while (done < steps.length && steps[done].isMovement) {
      final st = steps[done];
      if (done >= _lead && !_inCombo(d) && d.act != Act.knockdown) break;
      if (st.kind == StepKind.wait) {
        if (_waitLeft < 0) _waitLeft = st.frames;
        if (_waitLeft-- > 0) break;
        _waitLeft = -1;
        done++;
        continue;
      }
      if (!_moving(st, a, s.frame)) break;
      done++;
    }
    if (a.act != Act.attack) _countedSlot = null;
    // Golpes.
    if (done < steps.length &&
        d.lastHitFrame == s.frame &&
        d.lastHitDamage > 0) {
      final slot = a.moveSlot;
      final afterGrab = done > 0 && steps[done - 1].slot == MoveSlot.grab;
      if (d.combo <= 1 && !afterGrab) done = done >= _lead ? _lead : 0;
      // ¿Es otra vez el mismo ataque (otro golpe de un multi-golpe)?
      final same = slot == _countedSlot && a.actFrame >= _countedFrame;
      if (done < steps.length && steps[done].slot == slot && !same) {
        done++;
        _countedSlot = slot;
        _countedFrame = a.actFrame;
      }
    }
    // Se cortÃ³ el combo.
    if (done > _lead && !complete && !_inCombo(d) &&
        d.act != Act.knockdown && a.act != Act.grabbing &&
        a.act != Act.attack && d.act != Act.grabbed) {
      done = 0;
    }
    if (done > best) best = done;
    if (complete) completedFrame = s.frame;
  }
}

/// Hace el reto solo (demostraciÃ³n y CPU): hace cada paso apenas puede
/// (mantiene la direcciÃ³n y aprieta el botÃ³n cada 2 cuadros).
class TrialBot {
  TrialBot(this.trial);
  final ComboTrial trial;
  int step = 0;
  int _age = 0;
  int _from = 0;

  /// Cuadros sin poder hacer un paso antes de rendirse.
  static const int giveUp = 90;

  bool get finished => step >= trial.steps.length;

  void restart() {
    step = 0;
    _age = 0;
  }

  bool _started(ComboStep st, FighterState f, int frame) => switch (st.kind) {
        StepKind.attack || StepKind.throwDir =>
          // Un ataque NUEVO (no el anterior del mismo tipo).
          (f.act == Act.attack && f.moveSlot == st.slot && f.actFrame <= _age) ||
              (st.slot == MoveSlot.grab && f.act == Act.grabbing),
        StepKind.shortHop =>
          f.act == Act.jumpSquat || f.doubleJumpFrame > _from,
        StepKind.fastFall => f.fastFall && !f.grounded,
        StepKind.dash => f.act == Act.dash || f.act == Act.run,
        StepKind.wait => _age >= st.frames,
      };

  int input(MatchState s, int me) {
    if (finished) return 0;
    final f = s.fighters[me];
    final st = trial.steps[step];
    if (_age > 0 && _started(st, f, s.frame)) {
      step++;
      _age = 0;
      if (finished) return 0;
      return input(s, me);
    }
    if (_age == 0) _from = s.frame;
    _age++;
    if (_age > giveUp) {
      step = trial.steps.length; // no saliÃ³: se rinde
      return 0;
    }
    final odd = (_age & 1) == 1;
    return switch (st.kind) {
      StepKind.wait => 0,
      StepKind.dash => st.dir.bits(f.facing) | Btn.run,
      StepKind.fastFall => odd && f.vy <= 0 ? Btn.down : 0,
      StepKind.shortHop => odd ? Btn.jump : 0,
      _ => st.dir.bits(f.facing) | (odd ? st.button : 0),
    };
  }
}
