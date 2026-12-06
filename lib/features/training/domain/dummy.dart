import '../../../core/fixed/fx.dart';
import '../../combat/domain/fighter_state.dart';
import '../../combat/domain/input.dart';
import '../../combat/domain/match_state.dart';

/// Qué hace el muñeco del entrenamiento (docs/specs/entrenamiento.md §4).
enum DummyStance { stand, crouch, jump, shield, cpu, playback }

enum DummyDi { none, inward, outward, up, down }

enum DummyTech { none, inPlace, left, right, random }

extension DummyStanceText on DummyStance {
  String get label => switch (this) {
        DummyStance.stand => 'Quieto',
        DummyStance.crouch => 'Agachado',
        DummyStance.jump => 'Saltando',
        DummyStance.shield => 'Escudo',
        DummyStance.cpu => 'CPU',
        DummyStance.playback => 'Reproducir grabación',
      };
}

extension DummyDiText on DummyDi {
  String get label => switch (this) {
        DummyDi.none => 'Sin DI',
        DummyDi.inward => 'DI adentro',
        DummyDi.outward => 'DI afuera',
        DummyDi.up => 'DI arriba',
        DummyDi.down => 'DI abajo',
      };
}

extension DummyTechText on DummyTech {
  String get label => switch (this) {
        DummyTech.none => 'Sin tech',
        DummyTech.inPlace => 'Tech en el sitio',
        DummyTech.left => 'Tech a la izquierda',
        DummyTech.right => 'Tech a la derecha',
        DummyTech.random => 'Tech al azar',
      };
}

/// Genera la entrada del muñeco cada cuadro.
class DummyBrain {
  DummyStance stance = DummyStance.stand;
  DummyDi di = DummyDi.none;
  DummyTech tech = DummyTech.none;

  /// Grabación (entradas cuadro a cuadro).
  final List<int> recording = [];
  int _playhead = 0;
  int _lastOut = 0;

  /// Entrada del muñeco [me] contra [foe].
  int input(MatchState s, {int me = 1}) {
    final f = s.fighters[me];
    final foe = s.fighters[1 - me];
    var out = 0;

    final inHit = f.act == Act.hitstun || f.act == Act.tumble;
    if (inHit || f.hitlag > 0) {
      out |= _diBits(f, foe);
      out |= _techBits(s, f);
      return _lastOut = out;
    }
    if (f.act == Act.knockdown) {
      // Sin tech: se queda un rato y se levanta.
      return _lastOut = f.actFrame > 40 ? Btn.up : 0;
    }

    switch (stance) {
      case DummyStance.stand:
        out = 0;
      case DummyStance.crouch:
        out = f.y == 0 ? Btn.down : 0;
      case DummyStance.jump:
        out = (f.grounded && (_lastOut & Btn.jump) == 0) ? Btn.jump : 0;
      case DummyStance.shield:
        out = f.grounded ? Btn.shield : 0;
      case DummyStance.cpu:
        out = cpuInput(s, me);
      case DummyStance.playback:
        if (recording.isEmpty) break;
        out = recording[_playhead % recording.length];
        _playhead++;
    }
    // Recuperarse si quedó fuera del escenario.
    if (!f.grounded && (f.x.abs() > 235 * fx || f.y < -20 * fx) &&
        f.act != Act.ledgeHang) {
      out = _recover(f);
    }
    return _lastOut = out;
  }

  void restartPlayback() => _playhead = 0;

  int _diBits(FighterState f, FighterState foe) {
    final toward = foe.x >= f.x ? Btn.right : Btn.left;
    final away = foe.x >= f.x ? Btn.left : Btn.right;
    return switch (di) {
      DummyDi.none => 0,
      DummyDi.inward => toward,
      DummyDi.outward => away,
      DummyDi.up => Btn.up,
      DummyDi.down => Btn.down,
    };
  }

  int _techBits(MatchState s, FighterState f) {
    if (tech == DummyTech.none || f.grounded) return 0;
    final falling = f.vy + f.lvy < 0;
    final near = f.y < 40 * fx && f.y > -10 * fx;
    if (!falling || !near) return 0;
    final press = (_lastOut & Btn.shield) == 0 ? Btn.shield : 0;
    final which = tech == DummyTech.random
        ? DummyTech.values[1 + (s.frame ~/ 7) % 3]
        : tech;
    final dir = switch (which) {
      DummyTech.left => Btn.left,
      DummyTech.right => Btn.right,
      _ => 0,
    };
    // Mientras dura la ventana se mantiene la dirección; el DI se apaga.
    return press | dir;
  }

  int _recover(FighterState f) {
    final toward = f.x > 0 ? Btn.left : Btn.right;
    if (f.act == Act.helpless || f.act == Act.attack) return toward;
    if (f.jumpsLeft > 0 && f.vy < 0) {
      return toward | ((_lastOut & Btn.jump) == 0 ? Btn.jump : 0);
    }
    if (f.vy < 0 && f.y < -10 * fx) {
      return toward | Btn.up | ((_lastOut & Btn.special) == 0 ? Btn.special : 0);
    }
    return toward;
  }

  /// CPU simple y determinista (depende solo del estado): se acerca,
  /// ataca de cerca, a veces salta o se cubre.
  int cpuInput(MatchState s, int me) {
    final f = s.fighters[me];
    final foe = s.fighters[1 - me];
    final h = _hash(s.frame ~/ 6 + me * 7919);
    final dist = (foe.x - f.x) ~/ fx;
    final toward = dist >= 0 ? Btn.right : Btn.left;
    final adist = dist.abs();
    final edge = (_lastOut & Btn.weak) == 0;
    if (!f.grounded && (f.x.abs() > 235 * fx || f.y < -20 * fx)) {
      return _recover(f);
    }
    if (foe.act == Act.attack && adist < 40 && h % 5 == 0) return Btn.shield;
    if (adist > 60) {
      if (h % 23 == 0) return toward | Btn.jump;
      if (h % 17 == 0 && (_lastOut & Btn.special) == 0) return Btn.special;
      return toward | (h % 3 == 0 ? Btn.dash : 0);
    }
    final dy = (foe.y - f.y) ~/ fx;
    if (!edge) return 0;
    if (dy > 30) return Btn.up | Btn.weak;
    if (h % 4 == 0) return toward | Btn.strong;
    if (h % 4 == 1) return Btn.down | Btn.weak;
    if (h % 7 == 2) return Btn.jump;
    return toward | Btn.weak;
  }

  static int _hash(int x) {
    var v = x & 0xffffffff;
    v = ((v ^ (v >> 16)) * 0x45d9f3b) & 0xffffffff;
    v = ((v ^ (v >> 16)) * 0x45d9f3b) & 0xffffffff;
    return v ^ (v >> 16);
  }
}
