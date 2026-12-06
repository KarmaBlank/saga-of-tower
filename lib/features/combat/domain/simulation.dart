import '../../../core/fixed/fx.dart';
import 'character.dart';
import 'fighter_state.dart';
import 'input.dart';
import 'match_state.dart';
import 'move.dart';
import 'roster.dart';
import 'stage.dart';

/// Un golpe detectado en este cuadro (se aplican todos juntos: trades).
class _Hit {
  _Hit(this.attacker, this.defender, this.hb, this.dir, this.cx, this.cy,
      {this.projectile = false});
  final int attacker;
  final int defender;
  final HitboxDef hb;
  final int dir; // hacia dónde mira el golpe (1 / -1)
  final int cx, cy; // centro de la caja (mundo, milésimas)
  final bool projectile;
}

/// La simulación de combate: `step(estado, entradaP1, entradaP2)` avanza
/// UN cuadro (1/60 s). Determinista: solo enteros y orden fijo. Ver
/// docs/specs/combate.md.
class Simulation {
  Simulation({this.rules = MatchRules.versus, this.stage = StageDef.tower});

  final MatchRules rules;
  final StageDef stage;

  /// Empuje desde el que el golpeado queda en tumble (puede tecnear).
  static const int tumbleKb = 4000;

  /// Desvío máximo del DI, en grados.
  static const int maxDi = 15;
  static const int techWindowFrames = 20;
  static const int techLockFrames = 40;
  static const int parryWindowFrames = 5;
  static const int parryLockFrames = 30;
  static const int normalLandingLag = 3;

  CharacterDef charOf(MatchState s, int i) => Roster.all[s.characters[i]];

  /// Deja la partida lista para empezar.
  void reset(MatchState s, int char0, int char1) {
    s
      ..frame = 0
      ..phase = rules.countdownFrames > 0 ? MatchPhase.countdown : MatchPhase.fight
      ..phaseFrame = 0
      ..winner = -1;
    s.characters[0] = char0;
    s.characters[1] = char1;
    for (var i = 0; i < 2; i++) {
      final f = s.fighters[i]..copyFrom(FighterState());
      f.x = (i == 0 ? -stage.spawnX : stage.spawnX) * fx;
      f.facing = i == 0 ? 1 : -1;
      f.stocks = rules.stocks;
    }
    for (final p in s.projectiles) {
      p.active = false;
    }
  }

  // ==================================================================
  // Cuadro
  // ==================================================================

  void step(MatchState s, int in0, int in1) {
    s.frame++;
    s.phaseFrame++;
    if (s.phase == MatchPhase.gameOver) return;
    final inputs = [in0 & Btn.all, in1 & Btn.all];
    if (s.phase == MatchPhase.countdown) {
      if (s.phaseFrame >= rules.countdownFrames) {
        s.phase = MatchPhase.fight;
        s.phaseFrame = 0;
      }
      // Sin control hasta el «¡YA!», pero sin pulsaciones fantasma luego.
      for (var i = 0; i < 2; i++) {
        s.fighters[i].prevInput = inputs[i];
      }
      return;
    }

    final skip = [false, false];
    for (var i = 0; i < 2; i++) {
      final f = s.fighters[i];
      _buffer(f, inputs[i]);
      if (f.hitlag > 0) {
        f.hitlag--;
        if (f.hitlag == 0 && (f.pendingKb != 0 || f.pendingAutolink)) {
          _launch(f, inputs[i]);
        }
        skip[i] = true;
      }
    }
    for (var i = 0; i < 2; i++) {
      if (skip[i]) continue;
      _timers(s.fighters[i]);
      _update(s, i, inputs[i]);
    }
    for (var i = 0; i < 2; i++) {
      if (skip[i]) continue;
      _physics(s, i, inputs[i]);
    }
    _projectiles(s);
    _hits(s, skip);
    _push(s);
    _blastZones(s);
    for (var i = 0; i < 2; i++) {
      s.fighters[i].prevInput = inputs[i];
    }
  }

  // ==================================================================
  // Entrada
  // ==================================================================

  void _buffer(FighterState f, int input) {
    final presses = input & ~f.prevInput & Btn.buttons;
    if (presses != 0) {
      f.buffer |= presses;
      f.bufferAge = 0;
    } else if (f.buffer != 0 && ++f.bufferAge > FighterState.bufferFrames) {
      f.buffer = 0;
    }
  }

  bool _pressed(FighterState f, int b) => f.buffer & b != 0;
  bool _held(int input, int b) => input & b != 0;
  bool _edge(FighterState f, int input, int b) =>
      input & b != 0 && f.prevInput & b == 0;

  void _timers(FighterState f) {
    if (f.invuln > 0) f.invuln--;
    if (f.dropThrough > 0) f.dropThrough--;
    if (f.parryWindow > 0) f.parryWindow--;
    if (f.parryLock > 0) f.parryLock--;
    if (f.techWindow > 0) f.techWindow--;
    if (f.techLock > 0) f.techLock--;
    if (f.ledgeLock > 0) f.ledgeLock--;
    if (f.tapAge < 99) f.tapAge++;
    if (f.act != Act.shield && f.act != Act.shieldStun &&
        f.shieldHp < FighterState.shieldMax && f.act != Act.shieldBreak) {
      if ((f.actFrame & 1) == 0) f.shieldHp++;
    }
  }

  void _enter(FighterState f, Act act, [int timer = 0]) {
    f.act = act;
    f.actFrame = 1;
    f.timer = timer;
    if (act != Act.attack) {
      f.move = -1;
      f.hitMask = 0;
    }
  }

  void _startMove(MatchState s, int i, MoveSlot slot) {
    final f = s.fighters[i];
    final m = charOf(s, i).move(slot);
    f.buffer = 0;
    f.act = Act.attack;
    f.actFrame = 1;
    f.move = slot.index;
    f.hitMask = 0;
    if (m.oncePerAir && !f.grounded) f.sideSpecialUsed = true;
    _moveEvents(s, i, m);
  }

  // ==================================================================
  // Máquina de estados
  // ==================================================================

  void _update(MatchState s, int i, int input) {
    final f = s.fighters[i];
    final c = charOf(s, i);
    final st = c.stats;
    final dx = Btn.dx(input), dy = Btn.dy(input);
    f.actFrame++;

    // Doble toque horizontal (correr).
    var doubleTap = false;
    if (dx != 0 && Btn.dx(f.prevInput) != dx) {
      doubleTap = f.tapDir == dx && f.tapAge <= 12;
      f.tapDir = dx;
      f.tapAge = 0;
    }

    // Ventana de tech: escudo en el aire estando en hitstun/tumble.
    if (!f.grounded &&
        (f.act == Act.hitstun || f.act == Act.tumble) &&
        _edge(f, input, Btn.shield) &&
        f.techLock == 0) {
      f.techWindow = techWindowFrames;
      f.techLock = techLockFrames;
    }

    switch (f.act) {
      case Act.idle:
      case Act.walk:
      case Act.run:
      case Act.crouch:
      case Act.dash:
        // El primer cuadro de un estado nuevo ya puede actuar.
        if (f.act == Act.dash && f.actFrame > st.dashFrames) {
          _enter(f, dx == f.facing ? Act.run : Act.idle);
        }
        _groundActions(s, i, input, doubleTap);
      case Act.jumpSquat:
        if (f.actFrame > st.jumpSquat) {
          f.vy = _held(input, Btn.jump) ? st.fullJump : st.shortHop;
          f.shortHop = !_held(input, Btn.jump);
          f.grounded = false;
          f.vx = clampInt(f.vx + dx * st.airAccel * 4, -st.airMax, st.airMax);
          f.jumpsLeft = 1;
          f.fastFall = false;
          _enter(f, Act.air);
        }
      case Act.air:
      case Act.tumble:
        if (!_airActions(s, i, input)) _drift(f, st, input);
      case Act.attack:
        final m = c.move(f.moveSlot!);
        if (f.actFrame > m.total) {
          if (f.grounded) {
            _enter(f, Act.idle);
            _groundActions(s, i, input, false);
          } else {
            _enter(f, m.helplessAfter ? Act.helpless : Act.air);
          }
          return;
        }
        // Jab encadenado: repetir el débil desde el cuadro 10.
        if (m.slot == MoveSlot.jab && f.actFrame >= 10 &&
            _pressed(f, Btn.weak) && Btn.dx(input) == 0 && Btn.dy(input) == 0) {
          _startMove(s, i, MoveSlot.jab);
          return;
        }
        if (f.grounded) {
          f.vx = towardZero(f.vx, st.groundFriction);
        } else if (m.allowDrift) {
          _drift(f, st, input);
        }
        _moveEvents(s, i, m);
      case Act.hitstun:
        if (--f.hitstunLeft <= 0) {
          f.combo = 0;
          if (f.grounded) {
            f.tumble = false;
            _enter(f, Act.idle);
          } else {
            _enter(f, f.tumble ? Act.tumble : Act.air);
          }
        }
      case Act.shield:
        f.vx = towardZero(f.vx, st.groundFriction);
        if (!_held(input, Btn.shield)) {
          _enter(f, Act.shieldDrop, 7);
          break;
        }
        if (--f.shieldHp <= 0) {
          _shieldBreak(f);
          break;
        }
        if (_pressed(f, Btn.jump)) {
          f.buffer = 0;
          _enter(f, Act.jumpSquat);
        } else if (dx != 0 && Btn.dx(f.prevInput) != dx) {
          f.facing = -dx;
          _enter(f, Act.roll);
        } else if (_edge(f, input, Btn.down)) {
          _enter(f, Act.spotDodge);
        }
      case Act.shieldStun:
        f.vx = towardZero(f.vx, st.groundFriction ~/ 2);
        if (f.actFrame > f.timer) {
          _enter(f, _held(input, Btn.shield) ? Act.shield : Act.shieldDrop, 7);
        }
      case Act.shieldDrop:
      case Act.land:
      case Act.parried:
        f.vx = towardZero(f.vx, st.groundFriction);
        if (!f.grounded) _drift(f, st, input);
        if (f.actFrame > f.timer) {
          _enter(f, f.grounded ? Act.idle : Act.air);
          if (f.grounded) _groundActions(s, i, input, false);
        }
      case Act.shieldBreak:
        f.vx = towardZero(f.vx, st.groundFriction);
        if (f.actFrame > f.timer) {
          f.shieldHp = FighterState.shieldMax * 3 ~/ 5;
          _enter(f, f.grounded ? Act.idle : Act.air);
        }
      case Act.roll:
        f.vx = (f.actFrame >= 4 && f.actFrame <= 22) ? -f.facing * 2600 : 0;
        if (f.actFrame > 30) _enter(f, Act.idle);
      case Act.spotDodge:
        f.vx = 0;
        if (f.actFrame > 22) _enter(f, Act.idle);
      case Act.airDodge:
        f.vx = towardZero(f.vx, 280);
        f.vy = f.timer == 1 ? towardZero(f.vy, 280) : f.vy;
        if (f.actFrame > 26) _enter(f, Act.air);
      case Act.airDash:
        if (f.actFrame > st.airDashFrames) {
          f.vx = f.vx ~/ 2;
          f.vy = f.vy ~/ 3;
          _enter(f, Act.air);
        }
      case Act.helpless:
        _drift(f, st, input, accelPct: 60);
      case Act.tech:
        f.vx = 0;
        if (f.actFrame > 26) _enter(f, Act.idle);
      case Act.techRoll:
        f.vx = f.actFrame <= 28 ? -f.facing * 2400 : 0;
        if (f.actFrame > 40) _enter(f, Act.idle);
      case Act.knockdown:
        f.vx = towardZero(f.vx, st.groundFriction);
        if (f.actFrame > 25) {
          if (_pressed(f, Btn.weak | Btn.strong)) {
            _startMove(s, i, MoveSlot.getupAttack);
          } else if (dx != 0) {
            f.facing = -dx;
            _enter(f, Act.getupRoll);
          } else if (dy > 0 || _pressed(f, Btn.jump | Btn.shield) ||
              f.actFrame > 150) {
            f.buffer = 0;
            _enter(f, Act.getup);
          }
        }
      case Act.getup:
        if (f.actFrame > 30) _enter(f, Act.idle);
      case Act.getupRoll:
      case Act.ledgeRoll:
        f.vx = (f.actFrame >= 4 && f.actFrame <= 26) ? -f.facing * 2200 : 0;
        if (f.actFrame > 36) _enter(f, Act.idle);
      case Act.ledgeGetup:
        if (f.actFrame > 28) _enter(f, Act.idle);
      case Act.ledgeHang:
        _ledgeOptions(s, i, input);
      case Act.dead:
        if (f.actFrame > 50 && (f.stocks > 0 || rules.training)) {
          f
            ..x = 0
            ..y = 200 * fx
            ..vx = 0
            ..vy = 0
            ..lvx = 0
            ..lvy = 0
            ..percent = 0
            ..grounded = false
            ..invuln = 150
            ..jumpsLeft = 1
            ..airDashUsed = false
            ..airDodgeUsed = false
            ..sideSpecialUsed = false;
          _enter(f, Act.respawn);
        }
      case Act.respawn:
        if (f.actFrame > 180 || (input != 0 && f.actFrame > 20)) {
          f.grounded = false;
          _enter(f, Act.air);
        }
    }
  }

  /// Acciones desde el suelo. `true` si empezó algo nuevo.
  bool _groundActions(MatchState s, int i, int input, bool doubleTap) {
    final f = s.fighters[i];
    final st = charOf(s, i).stats;
    final dx = Btn.dx(input), dy = Btn.dy(input);
    final wasDash = f.act == Act.dash || f.act == Act.run;

    if (_pressed(f, Btn.jump)) {
      f.buffer = 0;
      _enter(f, Act.jumpSquat);
      return true;
    }
    if (_pressed(f, Btn.shield) || _held(input, Btn.shield)) {
      final fresh = _pressed(f, Btn.shield);
      f.buffer = 0;
      _enter(f, Act.shield);
      if (fresh && f.parryLock == 0) {
        f.parryWindow = parryWindowFrames;
        f.parryLock = parryLockFrames;
      }
      return true;
    }
    if (_pressed(f, Btn.special)) {
      if (dy > 0) {
        _startMove(s, i, MoveSlot.uspecial);
      } else if (dy < 0) {
        _startMove(s, i, MoveSlot.dspecial);
      } else if (dx != 0) {
        f.facing = dx;
        _startMove(s, i, MoveSlot.sspecial);
      } else {
        _startMove(s, i, MoveSlot.nspecial);
      }
      return true;
    }
    if (_pressed(f, Btn.strong)) {
      if (dy > 0) {
        _startMove(s, i, MoveSlot.ustrong);
      } else if (dy < 0) {
        _startMove(s, i, MoveSlot.dstrong);
      } else {
        if (dx != 0) f.facing = dx;
        _startMove(s, i, MoveSlot.fstrong);
      }
      return true;
    }
    if (_pressed(f, Btn.weak)) {
      if (wasDash) {
        _startMove(s, i, MoveSlot.dashAttack);
      } else if (dy > 0) {
        _startMove(s, i, MoveSlot.utilt);
      } else if (dy < 0) {
        _startMove(s, i, MoveSlot.dtilt);
      } else if (dx != 0) {
        f.facing = dx;
        _startMove(s, i, MoveSlot.ftilt);
      } else {
        _startMove(s, i, MoveSlot.jab);
      }
      return true;
    }
    // Dash: botón de dash, doble toque o dash dance (invertir un dash).
    final dashDance = f.act == Act.dash && dx == -f.facing &&
        Btn.dx(f.prevInput) != dx;
    if ((_pressed(f, Btn.dash) && dy >= 0) || doubleTap || dashDance) {
      f.buffer &= ~Btn.dash;
      if (dx != 0) f.facing = dx;
      f.vx = f.facing * st.dash;
      _enter(f, Act.dash);
      return true;
    }
    if (f.act == Act.dash) {
      f.vx = f.facing * st.dash;
      return false;
    }
    if (dy < 0) {
      if (_edge(f, input, Btn.down) && f.y > 0) {
        // Bajar de una plataforma atravesable.
        f.grounded = false;
        f.dropThrough = 10;
        f.jumpsLeft = 1;
        _enter(f, Act.air);
        return true;
      }
      if (f.act != Act.crouch) _enter(f, Act.crouch);
      f.vx = towardZero(f.vx, st.groundFriction);
      return false;
    }
    if (dx != 0) {
      if (f.act == Act.run && dx == f.facing) {
        f.vx = f.facing * st.run;
      } else {
        if (f.act != Act.walk) _enter(f, Act.walk);
        f.facing = dx;
        f.vx = dx * st.walk;
      }
      return false;
    }
    if (f.act != Act.idle) _enter(f, Act.idle);
    f.vx = towardZero(f.vx, st.groundFriction);
    return false;
  }

  /// Acciones en el aire. `true` si empezó algo nuevo.
  bool _airActions(MatchState s, int i, int input) {
    final f = s.fighters[i];
    final c = charOf(s, i);
    final st = c.stats;
    final dx = Btn.dx(input), dy = Btn.dy(input);

    if (_pressed(f, Btn.jump) && f.jumpsLeft > 0) {
      f.buffer = 0;
      f.jumpsLeft--;
      f.vy = st.doubleJump;
      f.vx = dx * st.airMax;
      f.fastFall = false;
      f.tumble = false;
      f.doubleJumpFrame = s.frame;
      _enter(f, Act.air);
      return true;
    }
    if (_pressed(f, Btn.special)) {
      if (dy > 0) {
        _startMove(s, i, MoveSlot.uspecial);
      } else if (dy < 0) {
        _startMove(s, i, MoveSlot.dspecial);
      } else if (dx != 0 || f.sideSpecialUsed) {
        if (f.sideSpecialUsed) {
          f.buffer = 0;
          return false;
        }
        f.facing = dx;
        _startMove(s, i, MoveSlot.sspecial);
      } else {
        _startMove(s, i, MoveSlot.nspecial);
      }
      f.tumble = false;
      return true;
    }
    if (_pressed(f, Btn.weak | Btn.strong)) {
      final MoveSlot slot;
      if (dy > 0) {
        slot = MoveSlot.uair;
      } else if (dy < 0) {
        slot = MoveSlot.dair;
      } else if (dx == f.facing) {
        slot = MoveSlot.fair;
      } else if (dx == -f.facing) {
        slot = MoveSlot.bair;
      } else {
        slot = MoveSlot.nair;
      }
      f.tumble = false;
      _startMove(s, i, slot);
      return true;
    }
    // En tumble el escudo es para tecnear, no para esquivar.
    if (_pressed(f, Btn.shield) && f.act != Act.tumble && !f.airDodgeUsed) {
      f.buffer = 0;
      f.airDodgeUsed = true;
      f.fastFall = false;
      final a = dirAngle(dx, dy);
      _enter(f, Act.airDodge, a == null ? 0 : 1);
      if (a != null) {
        f.vx = 5000 * icos(a) ~/ trigOne;
        f.vy = 5000 * isin(a) ~/ trigOne;
      } else {
        f.vy = 0;
      }
      return true;
    }
    if (_pressed(f, Btn.dash) && !f.airDashUsed) {
      f.buffer &= ~Btn.dash;
      f.airDashUsed = true;
      f.fastFall = false;
      f.tumble = false;
      final a = dirAngle(dx, dy) ?? (f.facing > 0 ? 0 : 180);
      if (dx != 0) f.facing = dx;
      f.vx = st.airDash * icos(a) ~/ trigOne;
      f.vy = st.airDash * isin(a) ~/ trigOne;
      _enter(f, Act.airDash);
      return true;
    }
    return false;
  }

  void _drift(FighterState f, FighterStats st, int input,
      {int accelPct = 100}) {
    final dx = Btn.dx(input);
    if (dx != 0) {
      final target = dx * st.airMax;
      if ((dx > 0 && f.vx < target) || (dx < 0 && f.vx > target)) {
        f.vx += dx * st.airAccel * accelPct ~/ 100;
        if ((dx > 0 && f.vx > target) || (dx < 0 && f.vx < target)) {
          f.vx = target;
        }
      }
    } else {
      f.vx = towardZero(f.vx, st.airFriction);
    }
    // Fast fall: tocar abajo en el ápice o cayendo.
    if (!f.fastFall && f.vy <= 0 && _edge(f, input, Btn.down)) {
      f.fastFall = true;
      f.vy = -st.fastFall;
    }
  }

  void _moveEvents(MatchState s, int i, MoveDef m) {
    final f = s.fighters[i];
    for (final e in m.events) {
      if (e.frame != f.actFrame) continue;
      switch (e.kind) {
        case MoveEventKind.setVelocity:
          if (e.vx != null) f.vx = e.vx! * f.facing;
          // Impulsos verticales chicos solo en el aire (no despegan del
          // suelo un ataque terrestre); los grandes (recuperación) sí.
          if (e.vy != null && (!f.grounded || e.vy! > 3000 || e.vy! < 0)) {
            f.vy = e.vy!;
            f.fastFall = false;
          }
        case MoveEventKind.addVelocity:
          if (e.vx != null) f.vx += e.vx! * f.facing;
          if (e.vy != null) f.vy += e.vy!;
        case MoveEventKind.stopFastFall:
          f.fastFall = false;
        case MoveEventKind.projectile:
          final def = m.projectile;
          if (def == null) break;
          for (final p in s.projectiles) {
            if (p.active) continue;
            p
              ..active = true
              ..owner = i
              ..character = s.characters[i]
              ..x = f.x + f.facing * def.spawnX * fx
              ..y = f.y + def.spawnY * fx
              ..vx = f.facing * def.vx
              ..vy = def.vy
              ..life = def.life
              ..age = 0;
            break;
          }
      }
    }
  }

  void _ledgeOptions(MatchState s, int i, int input) {
    final f = s.fighters[i];
    final st = charOf(s, i).stats;
    final dx = Btn.dx(input), dy = Btn.dy(input);
    final inward = -f.ledgeSide;
    if (f.actFrame < 8) return;
    void climb() {
      f
        ..x = (f.ledgeSide < 0 ? stage.mainLeft : stage.mainRight) * fx +
            inward * 14 * fx
        ..y = 0
        ..grounded = true
        ..vx = 0
        ..vy = 0
        ..ledgeSide = 0;
    }

    if (_pressed(f, Btn.weak | Btn.strong)) {
      climb();
      _startMove(s, i, MoveSlot.ledgeAttack);
    } else if (_pressed(f, Btn.jump)) {
      f.buffer = 0;
      f
        ..ledgeSide = 0
        ..grounded = false
        ..vy = st.fullJump * 105 ~/ 100
        ..vx = inward * 800
        ..ledgeLock = 30;
      _enter(f, Act.air);
    } else if (_pressed(f, Btn.shield)) {
      f.buffer = 0;
      climb();
      f.facing = -inward;
      _enter(f, Act.ledgeRoll);
    } else if ((dx == inward && Btn.dx(f.prevInput) != dx) ||
        (dy > 0 && Btn.dy(f.prevInput) <= 0)) {
      climb();
      f.facing = inward;
      _enter(f, Act.ledgeGetup);
    } else if ((dx == -inward && Btn.dx(f.prevInput) != dx) ||
        (dy < 0 && Btn.dy(f.prevInput) >= 0) ||
        f.actFrame > 300) {
      f
        ..ledgeSide = 0
        ..grounded = false
        ..ledgeLock = 40;
      _enter(f, Act.air);
    }
  }

  void _shieldBreak(FighterState f) {
    f.shieldHp = 0;
    f.vy = f.grounded ? 3000 : f.vy;
    f.grounded = false;
    _enter(f, Act.shieldBreak, 200);
  }

  // ==================================================================
  // Física
  // ==================================================================

  bool _noGravity(FighterState f) =>
      (f.act == Act.airDodge && f.timer == 1 && f.actFrame <= 18) ||
      f.act == Act.airDash ||
      f.act == Act.ledgeHang ||
      f.act == Act.respawn ||
      f.act == Act.dead;

  void _physics(MatchState s, int i, int input) {
    final f = s.fighters[i];
    if (f.act == Act.dead || f.act == Act.ledgeHang || f.act == Act.respawn) {
      return;
    }
    final c = charOf(s, i);
    final st = c.stats;

    if (!f.grounded && !_noGravity(f)) {
      var g = st.gravity;
      if (f.act == Act.attack) {
        g = g * c.move(f.moveSlot!).gravityScale ~/ 100;
      }
      f.vy -= g;
      final maxFall = f.fastFall ? st.fastFall : st.maxFall;
      if (f.vy < -maxFall) f.vy = -maxFall;
    }

    // El lanzamiento se frena solo (proporcional en x/y).
    if (f.lvx != 0 || f.lvy != 0) {
      final ax = f.lvx.abs(), ay = f.lvy.abs();
      final decay = f.grounded ? 220 : 100;
      f.lvx = towardZero(f.lvx, decay * ax ~/ (ax + ay));
      f.lvy = towardZero(f.lvy, decay * ay ~/ (ax + ay));
    }

    final prevX = f.x, prevY = f.y;
    f.x += f.vx + f.lvx;
    f.y += f.vy + f.lvy;
    final halfW = st.width * fx ~/ 2;
    final h = st.height * fx;
    final mainL = stage.mainLeft * fx, mainR = stage.mainRight * fx;
    final depth = stage.mainDepth * fx;

    if (f.grounded) {
      if (f.vy + f.lvy > 0) {
        f.grounded = false;
      } else {
        f.vy = 0;
        if (f.lvy < 0) f.lvy = 0;
        final surface = _surfaceAt(f.x, prevY);
        if (surface == null) {
          const fallOff = {
            Act.idle, Act.walk, Act.run, Act.dash, Act.crouch, Act.hitstun, //
            Act.tumble, Act.shieldBreak, Act.parried,
          };
          if (fallOff.contains(f.act)) {
            f.grounded = false;
            f.jumpsLeft = 1;
            if (f.act != Act.hitstun && f.act != Act.parried &&
                f.act != Act.shieldBreak) {
              _enter(f, Act.air);
            }
          } else {
            // Ataques, rodadas y esquivas no se caen: se frenan en la orilla.
            f.x = prevX;
            f.vx = 0;
            f.lvx = 0;
          }
        } else {
          f.y = surface;
        }
      }
      if (f.grounded) return;
    }

    // --- En el aire: paredes y techo de la plataforma principal.
    final insideX = f.x > mainL - halfW && f.x < mainR + halfW;
    if (insideX && f.y < 0 && f.y + h > -depth && prevY < 0) {
      if (prevX <= mainL - halfW) {
        f.x = mainL - halfW;
        f.lvx = -f.lvx ~/ 2;
        if (f.vx > 0) f.vx = 0;
      } else if (prevX >= mainR + halfW) {
        f.x = mainR + halfW;
        f.lvx = -f.lvx ~/ 2;
        if (f.vx < 0) f.vx = 0;
      } else if (prevY + h <= -depth) {
        f.y = -depth - h;
        if (f.vy > 0) f.vy = 0;
        f.lvy = -f.lvy ~/ 2;
      }
    }

    // --- Aterrizaje.
    final vyt = f.vy + f.lvy;
    if (vyt <= 0) {
      int? landY;
      if (f.x >= mainL && f.x <= mainR && prevY >= 0 && f.y <= 0) {
        landY = 0;
      } else if (f.dropThrough == 0 && !_fallingThroughOnPurpose(f, input)) {
        for (final p in stage.platforms) {
          final py = p.y * fx;
          if (f.x >= p.left * fx && f.x <= p.right * fx &&
              prevY >= py && f.y <= py) {
            landY = py;
            break;
          }
        }
      }
      if (landY != null) {
        f.y = landY;
        _land(s, i, input);
        return;
      }
      _tryLedge(s, i);
    }
  }

  /// Mantener abajo durante un fast fall atraviesa plataformas (no la
  /// principal).
  bool _fallingThroughOnPurpose(FighterState f, int input) =>
      f.fastFall && _held(input, Btn.down) && f.act == Act.air;

  int? _surfaceAt(int x, int y) {
    if (y == 0 && x >= stage.mainLeft * fx && x <= stage.mainRight * fx) {
      return 0;
    }
    for (final p in stage.platforms) {
      if (y == p.y * fx && x >= p.left * fx && x <= p.right * fx) {
        return p.y * fx;
      }
    }
    return null;
  }

  void _land(MatchState s, int i, int input) {
    final f = s.fighters[i];
    final c = charOf(s, i);
    f
      ..grounded = true
      ..vy = 0
      ..lvy = 0
      ..fastFall = false
      ..jumpsLeft = 1
      ..airDashUsed = false
      ..airDodgeUsed = false
      ..sideSpecialUsed = false;
    final dx = Btn.dx(input);

    void techOrKnockdown() {
      f.lvx = 0;
      f.vx = 0;
      f.hitstunLeft = 0;
      f.tumble = false;
      if (f.techWindow > 0) {
        f.techWindow = 0;
        f.techFrame = s.frame;
        if (dx == 0) {
          _enter(f, Act.tech);
        } else {
          f.facing = -dx;
          _enter(f, Act.techRoll);
        }
      } else {
        f.combo = 0;
        _enter(f, Act.knockdown);
      }
    }

    switch (f.act) {
      case Act.hitstun:
        if (f.tumble) {
          techOrKnockdown();
        } else {
          f.lvx = f.lvx ~/ 2;
        }
      case Act.tumble:
        techOrKnockdown();
      case Act.attack:
        final m = c.move(f.moveSlot!);
        if (m.slot == MoveSlot.dspecial && f.actFrame < m.total) {
          // El pisotón sigue en el suelo (su caja golpea al caer).
          break;
        }
        final lag = m.autoCancelsAt(f.actFrame)
            ? normalLandingLag
            : (m.isAerial || f.actFrame < m.total ? m.landingLag : 3);
        _enter(f, Act.land, lag);
      case Act.helpless:
        _enter(f, Act.land, 12);
      case Act.airDodge:
        _enter(f, Act.land, 10);
      case Act.air:
      case Act.airDash:
        _enter(f, Act.land, normalLandingLag);
      case Act.shieldBreak:
      case Act.parried:
        f.vx = 0;
      default:
        break;
    }
  }

  void _tryLedge(MatchState s, int i) {
    final f = s.fighters[i];
    if (f.ledgeLock > 0) return;
    if (f.act != Act.air && f.act != Act.helpless && f.act != Act.airDash) {
      return;
    }
    final h = charOf(s, i).stats.height * fx;
    final other = s.fighters[1 - i];
    for (final side in const [-1, 1]) {
      final lx = (side < 0 ? stage.mainLeft : stage.mainRight) * fx;
      if (other.act == Act.ledgeHang && other.ledgeSide == side) continue;
      final out = side * (f.x - lx); // >0 = afuera del escenario
      final top = f.y + h;
      if (out >= -6 * fx && out <= 18 * fx &&
          top >= -6 * fx && top <= 20 * fx) {
        f
          ..ledgeSide = side
          ..x = lx + side * 8 * fx
          ..y = -h + 4 * fx
          ..vx = 0
          ..vy = 0
          ..lvx = 0
          ..lvy = 0
          ..facing = -side
          ..invuln = 40
          ..jumpsLeft = 1
          ..airDashUsed = false
          ..airDodgeUsed = false
          ..sideSpecialUsed = false
          ..fastFall = false
          ..tumble = false;
        _enter(f, Act.ledgeHang);
        return;
      }
    }
  }

  // ==================================================================
  // Proyectiles y golpes
  // ==================================================================

  void _projectiles(MatchState s) {
    for (final p in s.projectiles) {
      if (!p.active) continue;
      p.x += p.vx;
      p.y += p.vy;
      p.age++;
      if (--p.life <= 0 ||
          p.x < stage.blastLeft * fx ||
          p.x > stage.blastRight * fx) {
        p.active = false;
      }
    }
  }

  /// ¿Es intangible (no lo golpea nada) en este cuadro?
  bool intangible(MatchState s, int i) {
    final f = s.fighters[i];
    if (f.invuln > 0) return true;
    final t = f.actFrame;
    switch (f.act) {
      case Act.roll:
        return t >= 4 && t <= 16;
      case Act.spotDodge:
        return t >= 3 && t <= 16;
      case Act.airDodge:
        return t >= 3 && t <= 18;
      case Act.tech:
      case Act.techRoll:
        return t <= 20;
      case Act.getup:
      case Act.getupRoll:
      case Act.ledgeGetup:
      case Act.ledgeRoll:
        return t <= 22;
      case Act.attack:
        final m = charOf(s, i).move(f.moveSlot!);
        return m.intangibleFrom > 0 && t >= m.intangibleFrom &&
            t <= m.intangibleTo;
      case Act.dead:
      case Act.respawn:
        return true;
      default:
        return false;
    }
  }

  /// Caja de daño (mundo, milésimas): izquierda, abajo, derecha, arriba.
  (int, int, int, int) hurtbox(MatchState s, int i) {
    final f = s.fighters[i];
    final st = charOf(s, i).stats;
    var h = st.height * fx;
    if (f.act == Act.crouch) h = h * 65 ~/ 100;
    if (f.act == Act.knockdown) h = h * 30 ~/ 100;
    final hw = st.width * fx ~/ 2;
    return (f.x - hw, f.y, f.x + hw, f.y + h);
  }

  static bool _circleRect(
      int cx, int cy, int r, (int, int, int, int) rect) {
    final nx = clampInt(cx, rect.$1, rect.$3);
    final ny = clampInt(cy, rect.$2, rect.$4);
    final ddx = (cx - nx) ~/ 10, ddy = (cy - ny) ~/ 10; // evita overflow
    final rr = r ~/ 10;
    return ddx * ddx + ddy * ddy <= rr * rr;
  }

  void _hits(MatchState s, List<bool> frozen) {
    final hits = <_Hit>[];
    for (var a = 0; a < 2; a++) {
      final f = s.fighters[a];
      final d = 1 - a;
      if (frozen[a] || f.act != Act.attack) continue;
      if (intangible(s, d)) continue;
      final m = charOf(s, a).move(f.moveSlot!);
      final rect = hurtbox(s, d);
      for (final hb in m.hitboxes) {
        if (!hb.activeAt(f.actFrame)) continue;
        if (f.hitMask & (1 << hb.group) != 0) continue;
        final cx = f.x + hb.x * f.facing * fx;
        final cy = f.y + hb.y * fx;
        if (_circleRect(cx, cy, hb.r * fx, rect)) {
          f.hitMask |= 1 << hb.group;
          hits.add(_Hit(a, d, hb, f.facing, cx, cy));
          break;
        }
      }
    }
    for (final p in s.projectiles) {
      if (!p.active) continue;
      final d = 1 - p.owner;
      if (intangible(s, d)) continue;
      final hb = Roster.all[p.character].move(MoveSlot.nspecial).projectile!
          .hitbox;
      if (_circleRect(p.x, p.y, hb.r * fx, hurtbox(s, d))) {
        p.active = false;
        hits.add(_Hit(p.owner, d, hb, p.vx >= 0 ? 1 : -1, p.x, p.y,
            projectile: true));
      }
    }
    for (final h in hits) {
      _applyHit(s, h);
    }
  }

  static int hitlagFor(int damage) => clampInt(3 + damage ~/ 30, 3, 20);

  void _applyHit(MatchState s, _Hit h) {
    final a = s.fighters[h.attacker];
    final d = s.fighters[h.defender];
    final hb = h.hb;
    final lag = hitlagFor(hb.damage);

    // --- Escudo y parry.
    if (d.act == Act.shield || d.act == Act.shieldStun) {
      if (d.act == Act.shield && d.parryWindow > 0) {
        d.parryWindow = 0;
        d.parryFrame = s.frame;
        d.hitlag = 8;
        if (!h.projectile) {
          a.hitlag = 8;
          a.vx = 0;
          _enter(a, Act.parried, 40);
        }
        return;
      }
      d.shieldHp -= hb.damage;
      d.lastHitFrame = s.frame;
      d.lastHitX = h.cx;
      d.lastHitY = h.cy;
      d.lastHitDamage = 0;
      if (d.shieldHp <= 0) {
        _shieldBreak(d);
        return;
      }
      _enter(d, Act.shieldStun, 2 + hb.damage * 8 ~/ 100);
      d.vx = h.dir * (500 + hb.damage * 12);
      d.hitlag = lag;
      if (!h.projectile) a.hitlag = lag;
      return;
    }

    // --- Golpe.
    final wasInHitstun = d.act == Act.hitstun || d.act == Act.tumble;
    final weight = charOf(s, h.defender).stats.weight;
    d.percent = clampInt(d.percent + hb.damage, 0, 9999);
    d.combo = wasInHitstun ? d.combo + 1 : 1;
    d.lastHitFrame = s.frame;
    d.lastHitX = h.cx;
    d.lastHitY = h.cy;
    d.lastHitDamage = hb.damage;
    d.ledgeSide = 0;
    d.fastFall = false;
    d.vx = 0;
    d.vy = 0;
    d.lvx = 0;
    d.lvy = 0;

    if (hb.angle == autolinkAngle) {
      // Arrastre: sigue al atacante y lo jala hacia el centro del golpe.
      final hdef = charOf(s, h.defender).stats.height * fx;
      d.pendingAutolink = true;
      d.pendingKb = (h.projectile ? 0 : a.vx) + (h.cx - d.x) ~/ 4;
      d.pendingAngle = (h.projectile ? 0 : a.vy) + (h.cy - (d.y + hdef ~/ 2)) ~/ 4;
      d.hitstunLeft = 10 + hb.hitstunBonus;
      d.tumble = false;
    } else {
      var kb = hb.fixedKb
          ? hb.baseKb
          : hb.baseKb + (d.percent ~/ 10) * hb.growth;
      kb = kb * 100 ~/ weight;
      var angle = h.dir > 0 ? hb.angle : 180 - hb.angle;
      if (d.grounded && isin(angle) < 0) angle = -angle; // rebota en el piso
      d.pendingAutolink = false;
      d.pendingKb = kb;
      d.pendingAngle = normDeg(angle);
      d.hitstunLeft = kb * 4 ~/ fx + 3 + hb.hitstunBonus;
      if (d.hitstunLeft < 4) d.hitstunLeft = 4;
      d.tumble = kb >= tumbleKb;
    }
    _enter(d, Act.hitstun);
    d.hitlag = lag;
    if (!h.projectile) a.hitlag = lag;
  }

  /// Termina el hitlag: aplica el lanzamiento con DI.
  void _launch(FighterState f, int input) {
    if (f.pendingAutolink) {
      f.lvx = f.pendingKb;
      f.lvy = f.pendingAngle;
    } else {
      var angle = f.pendingAngle;
      final di = dirAngle(Btn.dx(input), Btn.dy(input));
      if (di != null) {
        angle += maxDi * isin(di - angle) ~/ trigOne;
      }
      f.lvx = f.pendingKb * icos(angle) ~/ trigOne;
      f.lvy = f.pendingKb * isin(angle) ~/ trigOne;
    }
    if (f.lvy > 0) f.grounded = false;
    f.pendingKb = 0;
    f.pendingAngle = 0;
    f.pendingAutolink = false;
  }

  void _push(MatchState s) {
    final a = s.fighters[0], b = s.fighters[1];
    if (!a.grounded || !b.grounded || a.y != b.y) return;
    final wa = charOf(s, 0).stats.width, wb = charOf(s, 1).stats.width;
    final minDist = (wa + wb) * fx ~/ 2;
    final dist = b.x - a.x;
    if (dist.abs() >= minDist) return;
    final dir = dist >= 0 ? 1 : -1;
    a.x -= dir * 600;
    b.x += dir * 600;
  }

  void _blastZones(MatchState s) {
    for (var i = 0; i < 2; i++) {
      final f = s.fighters[i];
      if (f.act == Act.dead || f.act == Act.respawn) continue;
      if (f.x < stage.blastLeft * fx ||
          f.x > stage.blastRight * fx ||
          f.y < stage.blastBottom * fx ||
          f.y > stage.blastTop * fx) {
        if (!rules.training) f.stocks--;
        f
          ..vx = 0
          ..vy = 0
          ..lvx = 0
          ..lvy = 0
          ..hitlag = 0
          ..pendingKb = 0
          ..pendingAutolink = false
          ..combo = 0
          ..ledgeSide = 0
          ..tumble = false;
        _enter(f, Act.dead);
        f.lastHitFrame = s.frame;
      }
    }
    if (rules.training) return;
    final out0 = s.fighters[0].stocks <= 0, out1 = s.fighters[1].stocks <= 0;
    if (out0 || out1) {
      s.phase = MatchPhase.gameOver;
      s.phaseFrame = 0;
      s.winner = out0 && out1 ? 2 : (out0 ? 1 : 0);
    }
  }
}
