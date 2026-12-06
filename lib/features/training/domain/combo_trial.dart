import '../../combat/domain/fighter_state.dart';
import '../../combat/domain/input.dart';
import '../../combat/domain/match_state.dart';
import '../../combat/domain/move.dart';

/// Dirección de un paso, relativa a la mirada (docs/specs/entrenamiento.md
/// §5).
enum StepDir {
  neutral(''),
  forward('→ + '),
  back('← + '),
  up('↑ + '),
  down('↓ + ');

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

/// Un paso de un reto de combo: un ataque (botón + dirección), un salto
/// cancelado o un lanzamiento (solo dirección).
class ComboStep {
  const ComboStep(this.slot, this.button, [this.dir = StepDir.neutral]);
  const ComboStep.jump()
      : slot = null,
        button = Btn.jump,
        dir = StepDir.neutral;
  const ComboStep.throwTo(this.slot, this.dir) : button = 0;

  /// `null` = salto cancelado.
  final MoveSlot? slot;
  final int button;
  final StepDir dir;

  bool get isJump => slot == null;

  /// Texto para la lista: «↑ + Fuerte (Y / K)».
  String get label {
    if (isJump) return 'Salto (X / Espacio) para cancelar';
    if (button == 0) return '${dir.prefix.replaceAll(' + ', '')} lanzar';
    return '${dir.prefix}${buttonName(button)}';
  }

  static String buttonName(int b) => switch (b) {
        Btn.weak => 'Débil (A / J)',
        Btn.strong => 'Fuerte (Y / K)',
        Btn.special => 'Especial (B / L)',
        Btn.grab => 'Agarre (RB·Z / O)',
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

/// Retos por personaje (id del roster). Cada uno está probado en
/// test/features/training/combo_trial_test.dart: el bot los completa.
abstract final class ComboTrials {
  static const Map<String, List<ComboTrial>> byCharacter = {
    'kael': [
      ComboTrial('Cadena básica',
          'Apretá el siguiente botón apenas conecta el golpe: débil → fuerte → especial.',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.fstrong, Btn.strong, StepDir.forward),
          ]),
      ComboTrial('Lanzador y combo aéreo',
          'El fuerte arriba lanza: al conectar, saltá y seguí en el aire.',
          [
            ComboStep(MoveSlot.dtilt, Btn.weak, StepDir.down),
            ComboStep(MoveSlot.ustrong, Btn.strong, StepDir.up),
            ComboStep.jump(),
            ComboStep(MoveSlot.nair, Btn.weak),
            ComboStep(MoveSlot.fair, Btn.weak, StepDir.forward),
          ]),
      ComboTrial('Agarre a combo',
          'El agarre pasa el escudo. Lanzá arriba, saltá y golpeá arriba.',
          [
            ComboStep(MoveSlot.grab, Btn.grab),
            ComboStep.throwTo(MoveSlot.uthrow, StepDir.up),
            ComboStep.jump(),
            ComboStep(MoveSlot.uair, Btn.weak, StepDir.up),
          ]),
    ],
    'brisa': [
      ComboTrial('Cadena rápida',
          'Brisa encadena rápido: débil, débil adelante y cancelá en el especial lateral.',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.sspecial, Btn.special, StepDir.forward),
          ]),
      ComboTrial('Arriba y al aire',
          'El débil arriba también lanza: cancelalo en salto y patea adelante.',
          [
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep.jump(),
            ComboStep(MoveSlot.fair, Btn.weak, StepDir.forward),
          ]),
      ComboTrial('Agarre abajo',
          'Lanzá abajo y seguí con débil arriba y fuerte arriba.',
          [
            ComboStep(MoveSlot.grab, Btn.grab),
            ComboStep.throwTo(MoveSlot.dthrow, StepDir.down),
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep(MoveSlot.ustrong, Btn.strong, StepDir.up),
          ]),
    ],
  };

  static List<ComboTrial> of(String characterId) =>
      byCharacter[characterId] ?? const [];
}

/// Sigue el reto del P1 contra el P2: marca cada paso que CONECTA dentro
/// del mismo combo; si el combo se corta, vuelve a empezar.
class TrialTracker {
  TrialTracker(this.trial);
  final ComboTrial trial;

  int done = 0;
  bool get complete => done >= trial.steps.length;

  /// Cuadro en que se completó (para el cartel) o -1.
  int completedFrame = -1;

  /// Mejor avance logrado (para mostrar «casi»).
  int best = 0;

  static bool _inCombo(FighterState d) =>
      d.act == Act.hitstun ||
      d.act == Act.tumble ||
      d.act == Act.grabbed ||
      d.hitlag > 0;

  void reset() {
    done = 0;
    completedFrame = -1;
  }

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
    // Salto cancelado: mientras el rival sigue en el combo.
    if (done < steps.length &&
        steps[done].isJump &&
        done > 0 &&
        (a.act == Act.jumpSquat || (!a.grounded && a.act == Act.air)) &&
        _inCombo(d)) {
      done++;
    }
    // Golpes.
    if (done < steps.length &&
        d.lastHitFrame == s.frame &&
        d.lastHitDamage > 0) {
      final slot = a.moveSlot;
      final afterGrab = done > 0 && steps[done - 1].slot == MoveSlot.grab;
      if (d.combo <= 1 && !afterGrab) done = 0;
      if (done < steps.length && steps[done].slot == slot) done++;
    }
    // Se cortó el combo.
    if (done > 0 && !complete && !_inCombo(d) && a.act != Act.grabbing &&
        a.act != Act.attack && a.act != Act.jumpSquat && a.act != Act.air &&
        d.act != Act.grabbed) {
      done = 0;
    }
    if (done > best) best = done;
    if (complete) completedFrame = s.frame;
  }
}

/// Hace el reto solo (demostración y CPU): mantiene la dirección del paso
/// y aprieta su botón cada 2 cuadros hasta que el ataque sale.
class TrialBot {
  TrialBot(this.trial);
  final ComboTrial trial;
  int step = 0;
  int _age = 0;

  bool get finished => step >= trial.steps.length;

  void restart() {
    step = 0;
    _age = 0;
  }

  int input(MatchState s, int me) {
    if (finished) return 0;
    final f = s.fighters[me];
    final st = trial.steps[step];
    // ¿Ya salió este paso?
    final started = st.isJump
        ? (f.act == Act.jumpSquat || (!f.grounded && f.act == Act.air))
        : (f.act == Act.attack && f.moveSlot == st.slot) ||
            (st.slot == MoveSlot.grab && f.act == Act.grabbing);
    if (started) {
      step++;
      _age = 0;
      if (finished) return 0;
      return input(s, me);
    }
    _age++;
    if (_age > 90) {
      step = trial.steps.length; // no salió: se rinde
      return 0;
    }
    final next = trial.steps[step];
    var bits = next.dir.bits(f.facing);
    if ((_age & 1) == 1) bits |= next.button;
    return bits;
  }
}
