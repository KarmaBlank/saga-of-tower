import '../../../core/fixed/fx.dart';
import '../../combat/domain/fighter_state.dart';
import '../../combat/domain/input.dart';
import '../../combat/domain/match_state.dart';
import '../../combat/domain/roster.dart';
import '../../training/domain/combo_trial.dart';

/// Rival controlado por la PC (docs/specs/cpu.md). Se acerca, se cubre,
/// agarra a quien se cubre, tira proyectiles de lejos y, de cerca, hace
/// los MISMOS combos que enseñan los retos (con `TrialBot`). Determinista
/// para un mismo estado + su memoria: sirve también en pruebas.
class CpuPlayer {
  CpuPlayer(this.me, {this.level = 2});

  /// Índice del luchador que maneja (0 o 1).
  final int me;

  /// 1 fácil · 2 normal · 3 difícil: reacción y frecuencia de defensa.
  int level;

  TrialBot? _combo;
  int _last = 0;
  int _wait = 0;

  int _press(int button) => (_last & button) != 0 ? 0 : button;

  static int _hash(int x) {
    var v = x & 0xffffffff;
    v = ((v ^ (v >> 16)) * 0x45d9f3b) & 0xffffffff;
    v = ((v ^ (v >> 16)) * 0x45d9f3b) & 0xffffffff;
    return v ^ (v >> 16);
  }

  int input(MatchState s) => _last = _decide(s);

  int _decide(MatchState s) {
    if (s.phase != MatchPhase.fight) {
      _combo = null;
      return 0;
    }
    final f = s.fighters[me];
    final foe = s.fighters[1 - me];
    final rnd = _hash(s.frame ~/ (5 - level) + me * 7919);
    final toward = foe.x >= f.x ? Btn.right : Btn.left;
    final away = foe.x >= f.x ? Btn.left : Btn.right;
    final dist = (foe.x - f.x).abs() ~/ fx;

    // Tumble ya sin hitstun (se puede actuar): escapa del juggle con
    // salto, esquiva aérea o un aéreo, tras un tiempo de reacción (antes
    // se quedaba cayendo y se lo podía seguir golpeando gratis).
    if (f.act == Act.tumble && level >= 1 && f.y > 30 * fx &&
        f.actFrame > 14 - level * 4) {
      _combo = null;
      final pick = rnd % 3;
      if (pick == 0 && f.jumpsLeft > 0) return away | _press(Btn.jump);
      if (pick == 1 || dist > 40) return away | _press(Btn.shield);
      return toward | _press(Btn.weak);
    }
    // Golpeado: DI hacia afuera/arriba y tech al caer.
    if (f.act == Act.hitstun || f.act == Act.tumble) {
      _combo = null;
      var out = rnd % 2 == 0 ? Btn.up : away;
      final nearFloor = f.y < 30 * fx && f.vy + f.lvy < 0;
      if (nearFloor && level >= 2) out |= _press(Btn.shield);
      return out;
    }
    if (f.act == Act.knockdown) {
      return f.actFrame > 20 ? (rnd % 3 == 0 ? away : Btn.up) : 0;
    }
    if (f.act == Act.grabbed) return 0;

    // Combo en curso: lo sigue el bot de los retos.
    final combo = _combo;
    if (combo != null) {
      final bits = combo.input(s, me);
      if (!combo.finished) return bits;
      _combo = null;
      _wait = 20 - level * 5;
    }
    if (_wait > 0) {
      _wait--;
      return 0;
    }

    final busy = f.act == Act.attack || f.act == Act.land ||
        f.act == Act.slide ||
        f.act == Act.jumpSquat || f.act == Act.shieldStun;
    if (busy) return 0;

    // Defensa: el rival ataca cerca → escudo (más seguido en difícil).
    if (foe.act == Act.attack && dist < 55 && f.grounded &&
        rnd % (5 - level) == 0) {
      return Btn.shield;
    }
    // El rival se cubre cerca → agarre.
    if (foe.act == Act.shield && dist < 30 && f.grounded) {
      return _press(Btn.grab);
    }
    if (dist > 30) {
      if (rnd % 41 == 0 && f.grounded) return _press(Btn.special);
      if (rnd % 31 == 0 && f.grounded) return toward | _press(Btn.jump);
      // Lejos corre (stick al fondo); cerca camina.
      return toward | (dist > 110 ? Btn.run : 0);
    }
    // De cerca: un combo de los retos (o un golpe suelto en fácil).
    if (f.grounded && (f.act == Act.idle || f.act == Act.walk ||
        f.act == Act.run || f.act == Act.crouch || f.act == Act.dash)) {
      final trials = ComboTrials.of(Roster.all[s.characters[me]].id);
      if (trials.isEmpty || (level == 1 && rnd % 2 == 0)) {
        return _press(Btn.weak) | toward;
      }
      _combo = TrialBot(trials[rnd % trials.length]);
      return _combo!.input(s, me);
    }
    if (!f.grounded && foe.y > f.y && dist < 40) return _press(Btn.weak) | Btn.up;
    return toward;
  }
}
