import '../../combat/domain/fighter_state.dart';
import '../../combat/domain/match_state.dart';
import '../../combat/domain/move.dart';
import '../../combat/domain/simulation.dart';

/// Tipo de cuadro en el medidor (docs/specs/entrenamiento.md §3).
enum FrameKind {
  /// Puede actuar.
  neutral,

  /// Movimiento que no ataca (dash, salto, aterrizaje normal).
  movement,
  startup,
  active,
  recovery,

  /// Lag de aterrizaje de un aéreo / especial.
  landing,
  hitstun,
  blockstun,

  /// Rodadas, esquivas, tech, levantarse.
  dodge,

  /// En el suelo sin tecnear.
  knockdown,

  /// Aturdido por un parry o escudo roto.
  stunned,
}

/// Un cuadro del medidor de un luchador.
class FrameCell {
  const FrameCell(this.kind, {this.intangible = false, this.marker});
  final FrameKind kind;
  final bool intangible;

  /// Algo puntual: 'P' parry, 'T' tech, 'H' golpe recibido.
  final String? marker;
}

/// Medidor de frames estilo juegos de pelea modernos: registra lo que
/// hace cada luchador cuadro a cuadro desde que alguno deja de estar
/// libre, y al volver ambos a neutral calcula la ventaja.
class FrameMeter {
  FrameMeter(this.sim);

  final Simulation sim;
  static const int maxCells = 110;

  final List<List<FrameCell>> rows = [[], []];
  bool _running = false;
  int _neutralStreak = 0;
  final List<int?> _freeAt = [null, null];
  final List<bool> _wasBusy = [false, false];
  int _length = 0;

  /// Ventaja del P1 sobre el P2 en el último intercambio (+ = P1 actúa
  /// antes). `null` si no hubo intercambio.
  int? advantage;

  /// Último ataque del P1 (para la tarjeta de frame data en vivo).
  MoveSlot? lastMoveP1;

  /// Último combo (golpes y daño) que recibió el P2.
  int lastCombo = 0;
  int lastComboDamage = 0;
  int _comboStartPercent = 0;

  static bool _hitlagged(MatchState s) =>
      s.fighters[0].hitlag > 0 || s.fighters[1].hitlag > 0;

  FrameCell classify(MatchState s, int i) {
    final f = s.fighters[i];
    final inv = sim.intangible(s, i) && f.act != Act.dead;
    FrameCell c(FrameKind k, [String? m]) =>
        FrameCell(k, intangible: inv, marker: m);
    if (s.frame - f.parryFrame <= 1) return c(FrameKind.neutral, 'P');
    if (s.frame - f.techFrame <= 1) return c(FrameKind.dodge, 'T');
    switch (f.act) {
      case Act.idle:
      case Act.walk:
      case Act.run:
      case Act.crouch:
      case Act.air:
      case Act.tumble:
      case Act.shield:
      case Act.ledgeHang:
        return c(FrameKind.neutral);
      case Act.dash:
      case Act.jumpSquat:
      case Act.airDash:
      case Act.shieldDrop:
      case Act.helpless:
        return c(FrameKind.movement);
      case Act.land:
        return c(f.timer > Simulation.normalLandingLag
            ? FrameKind.landing
            : FrameKind.movement);
      case Act.attack:
        final m = sim.charOf(s, i).move(f.moveSlot!);
        final t = f.actFrame;
        if (m.hitboxes.any((h) => h.activeAt(t)) ||
            m.events.any(
                (e) => e.kind == MoveEventKind.projectile && e.frame == t)) {
          return c(FrameKind.active);
        }
        final first = m.hitboxes.isEmpty
            ? m.events
                .where((e) => e.kind == MoveEventKind.projectile)
                .fold<int>(m.total, (a, e) => e.frame < a ? e.frame : a)
            : m.hitboxes.fold<int>(m.total, (a, h) => h.start < a ? h.start : a);
        return c(t < first ? FrameKind.startup : FrameKind.recovery);
      case Act.hitstun:
        return c(FrameKind.hitstun,
            s.frame - f.lastHitFrame <= 1 ? 'H' : null);
      case Act.shieldStun:
        return c(FrameKind.blockstun);
      case Act.roll:
      case Act.spotDodge:
      case Act.airDodge:
      case Act.tech:
      case Act.techRoll:
      case Act.getup:
      case Act.getupRoll:
      case Act.ledgeGetup:
      case Act.ledgeRoll:
        return c(FrameKind.dodge);
      case Act.knockdown:
        return c(FrameKind.knockdown);
      case Act.parried:
      case Act.shieldBreak:
        return c(FrameKind.stunned);
      case Act.dead:
      case Act.respawn:
        return c(FrameKind.neutral);
    }
  }

  static bool _free(FrameCell c) => c.kind == FrameKind.neutral;

  /// Llamar después de cada `Simulation.step`.
  void record(MatchState s) {
    if (_hitlagged(s)) return; // el hitstop no cuenta como cuadro
    final cells = [classify(s, 0), classify(s, 1)];
    final busy = !_free(cells[0]) || !_free(cells[1]);
    final p1 = s.fighters[0];
    if (p1.act == Act.attack && p1.actFrame == 1) lastMoveP1 = p1.moveSlot;

    final p2 = s.fighters[1];
    if (p2.combo > 0) {
      if (p2.combo == 1 && s.frame - p2.lastHitFrame <= 1) {
        _comboStartPercent = p2.percent - p2.lastHitDamage;
      }
      lastCombo = p2.combo;
      lastComboDamage = p2.percent - _comboStartPercent;
    }

    if (busy && !_running) {
      _running = true;
      rows[0].clear();
      rows[1].clear();
      _length = 0;
      _freeAt[0] = null;
      _freeAt[1] = null;
      _wasBusy[0] = false;
      _wasBusy[1] = false;
      advantage = null;
    }
    if (!_running) return;

    for (var i = 0; i < 2; i++) {
      if (rows[i].length >= maxCells) rows[i].removeAt(0);
      rows[i].add(cells[i]);
      if (!_free(cells[i])) {
        _wasBusy[i] = true;
        _freeAt[i] = null;
      } else if (_wasBusy[i] && _freeAt[i] == null) {
        _freeAt[i] = _length;
      }
    }
    _length++;

    if (!busy) {
      if (++_neutralStreak >= 20) {
        _running = false;
        _neutralStreak = 0;
        // Quitar la cola neutral para que se lea el intercambio.
        for (final r in rows) {
          if (r.length > 20) r.removeRange(r.length - 19, r.length);
        }
      }
      final a = _freeAt[0], b = _freeAt[1];
      if (a != null && b != null && _wasBusy[0] && _wasBusy[1]) {
        advantage = b - a;
      }
    } else {
      _neutralStreak = 0;
    }
  }
}
