import 'dart:math' as math;
import '../../../core/fixed/fx.dart';
import 'character.dart';
import 'combo_physics.dart';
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
      ..round = 1
      ..roundWinner = -1
      ..winner = -1
      ..physics = rules.physics;
    s.characters[0] = char0;
    s.characters[1] = char1;
    for (final f in s.fighters) {
      f.copyFrom(FighterState());
    }
    _startRound(s);
  }

  /// Vuelve a poner a los dos en su lugar con la vida llena (los rounds
  /// ganados se conservan).
  void _startRound(MatchState s) {
    s
      ..phase = rules.countdownFrames > 0 ? MatchPhase.countdown : MatchPhase.fight
      ..phaseFrame = 0
      ..clock = rules.roundFrames;
    for (var i = 0; i < 2; i++) {
      final f = s.fighters[i];
      final rounds = f.rounds, meter = f.meter;
      f
        ..copyFrom(FighterState())
        ..rounds = rounds
        ..meter = meter
        ..x = (i == 0 ? -stage.spawnX : stage.spawnX) * fx
        ..facing = i == 0 ? 1 : -1;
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
    _frame = s.frame;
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
    if (s.phase == MatchPhase.roundEnd) {
      if (s.phaseFrame >= rules.roundEndFrames) {
        _nextRound(s);
        return;
      }
      // Se acabó el round: nadie controla; el KO cae y queda tirado.
      inputs[0] = 0;
      inputs[1] = 0;
    }

    final skip = [false, false];
    for (var i = 0; i < 2; i++) {
      final f = s.fighters[i];
      _buffer(f, inputs[i]);
      if (f.hitlag > 0) {
        _sdi(s, i, inputs[i]);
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
    _roundRules(s);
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
    } else if (f.buffer != 0 &&
        f.hitlag == 0 && // durante el impacto el búfer no envejece
        ++f.bufferAge > FighterState.bufferFrames) {
      f.buffer = 0;
    }
  }

  /// Siempre de frente al rival (como en los juegos de pelea clásicos).
  void _faceFoe(MatchState s, int i) {
    final f = s.fighters[i], foe = s.fighters[1 - i];
    if (foe.x > f.x) {
      f.facing = 1;
    } else if (foe.x < f.x) {
      f.facing = -1;
    }
  }

  bool _pressed(FighterState f, int b) => f.buffer & b != 0;
  bool _held(int input, int b) => input & b != 0;
  bool _edge(FighterState f, int input, int b) =>
      input & b != 0 && f.prevInput & b == 0;

  void _timers(FighterState f) {
    if (f.invuln > 0) f.invuln--;
    if (f.parryWindow > 0) f.parryWindow--;
    if (f.parryLock > 0) f.parryLock--;
    if (f.techWindow > 0) f.techWindow--;
    if (f.techLock > 0) f.techLock--;
    if (f.regrabGuard > 0) f.regrabGuard--;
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
    f.oosSlot = -1;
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
    if (slot == MoveSlot.superArt) {
      // Súper: gasta el medidor y congela al rival mientras dura el
      // destello (pantalla oscura); el que la tira es intangible.
      f.meter = 0;
      final foe = s.fighters[1 - i];
      if (foe.hitlag < superFreeze) foe.hitlag = superFreeze;
    }
    f.oosSlot = -1;
    // Los golpes de suelo dan un paso adelante (como en Tekken): una
    // cadena empuja al rival hacia la pared (carry) y no se pega en el
    // sitio. La fricción del piso lo frena.
    final lunge = groundLunge(slot);
    if (f.grounded && lunge != 0) f.vx = f.facing * lunge;
    _moveEvents(s, i, m);
  }

  /// Paso adelante al empezar un golpe de suelo (milésimas de px/cuadro).
  /// Hasta el último cuadro activo frena con media fricción: el cuerpo
  /// entra con el golpe (jab ~8 px, ráfaga 1-2-3 ~27, tilt adelante ~19,
  /// fuerte adelante ~30).
  static int groundLunge(MoveSlot s) => switch (s) {
        MoveSlot.jab => 1600,
        MoveSlot.jab2 => 1700,
        MoveSlot.jab3 => 2000,
        MoveSlot.ftilt => 2400,
        MoveSlot.dtilt => 1400,
        MoveSlot.utilt => 800,
        MoveSlot.fstrong => 3000,
        MoveSlot.ustrong => 1000,
        MoveSlot.dstrong => 600,
        _ => 0,
      };

  // ==================================================================
  // Máquina de estados
  // ==================================================================

  void _update(MatchState s, int i, int input) {
    final f = s.fighters[i];
    final c = charOf(s, i);
    final st = c.stats;
    final dx = Btn.dx(input), dy = Btn.dy(input);
    f.downFrames = dy < 0 ? (f.downFrames < 99 ? f.downFrames + 1 : 99) : 0;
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
          final forward = f.timer == 0;
          _enter(f, forward && dx == f.facing ? Act.run : Act.idle);
        }
        if (f.act != Act.dash) _faceFoe(s, i);
        _groundActions(s, i, input, doubleTap);
      case Act.jumpSquat:
        if (f.timer == 0 && _pressed(f, Btn.shield)) {
          f.buffer &= ~Btn.shield;
          f.timer = wavedashSquat;
        }
        if (f.actFrame > st.jumpSquat && f.timer == wavedashSquat) {
          // Wavedash: el dash aéreo hacia el piso, resuelto en el suelo.
          // Desliza hacia el lado que apuntás (sin dirección: en el
          // sitio) y es intangible mientras dura el dash.
          f.vx = dx * st.airDash * 90 ~/ 100;
          f.vy = 0;
          _enter(f, Act.slide, slideLag);
          f.invuln = 8;
          break;
        }
        if (f.actFrame > st.jumpSquat) {
          final stomp = f.timer == autoStompSquat;
          f.vy = _held(input, Btn.jump) && !stomp ? st.fullJump : st.shortHop;
          f.shortHop = f.vy == st.shortHop;
          f.grounded = false;
          f.vx = clampInt(f.vx + dx * st.airAccel * 4, -st.airMax, st.airMax);
          f.jumpsLeft = st.airJumps;
          f.fastFall = false;
          _enter(f, Act.air);
          if (stomp) _startMove(s, i, MoveSlot.dspecial);
        }
      case Act.air:
      case Act.tumble:
        // En el aire se mantiene la orientación del salto (como en un
        // juego de pelea clásico): pasar por encima es un cross-up y el
        // aéreo pega por detrás. Se da vuelta al caer o con el doble salto.
        if (!_airActions(s, i, input)) _drift(f, st, input);
      case Act.attack:
        final m = c.move(f.moveSlot!);
        if (f.actFrame > m.total) {
          if (f.grounded) {
            f.chainUsed = 0; // terminó sin cancelar: cadena nueva
            _enter(f, Act.idle);
            _groundActions(s, i, input, false);
          } else {
            _enter(f, m.helplessAfter ? Act.helpless : Act.air);
          }
          return;
        }
        // Súper con margen: si el fuerte (o un aéreo) y el especial no
        // cayeron en el mismo cuadro, el segundo botón en los primeros 3
        // cuadros convierte el ataque en el súper.
        if (f.actFrame <= 3 &&
            m.slot != MoveSlot.superArt &&
            f.meter >= FighterState.meterMax &&
            (((m.slot.isStrong || m.isAerial) && _pressed(f, Btn.special)) ||
                (m.slot.isSpecial && _pressed(f, Btn.strong)))) {
          _startMove(s, i, MoveSlot.superArt);
          return;
        }
        // Jab encadenado: repetir el débil desde el cuadro 10. Quien tiene
        // ráfaga (jab2, jab3) sigue la cadena 1-2-3 apenas termina el
        // golpe; después del tercero sigue con tilt → fuerte → especial.
        if (m.slot.isJabString &&
            _pressed(f, Btn.weak) && Btn.dx(input) == 0 && Btn.dy(input) == 0) {
          final next = switch (m.slot) {
            MoveSlot.jab when c.has(MoveSlot.jab2) => MoveSlot.jab2,
            MoveSlot.jab2 when c.has(MoveSlot.jab3) => MoveSlot.jab3,
            MoveSlot.jab => MoveSlot.jab,
            _ => null,
          };
          final from = next == MoveSlot.jab ? 10 : m.lastActive + 1;
          if (next != null && f.actFrame >= from) {
            f.buffer = 0;
            if (f.hitMask != 0) f.chainUsed |= 1 << m.slot.index;
            _startMove(s, i, next);
            return;
          }
        }
        if (m.carry.isNotEmpty) _carry(s, i, m);
        if (m.slot.isThrow) _throwHits(s, i, m);
        // Cadena aérea (como en los juegos de pelea 2D): en el aire, un
        // aéreo o especial que CONECTÓ se cancela en otro aéreo o especial
        // que no se haya usado en esta cadena.
        // Un aéreo fuerte (remate) solo se cancela en un especial.
        if (!f.grounded &&
            f.hitMask != 0 &&
            _chainable(m) &&
            (!m.slot.isStrongAerial || _pressed(f, Btn.special))) {
          final foe = s.fighters[1 - i];
          // Ventana corta después del golpe: apretar más tarde (p. ej. un
          // tilt que querés al aterrizar) no encadena por accidente.
          if ((foe.act == Act.hitstun || foe.act == Act.tumble) &&
              s.frame - foe.lastHitFrame <= chainWindow) {
            MoveSlot? next;
            if (_pressed(f, Btn.special)) {
              next = _specialSlot(input);
            } else if (_pressed(f, Btn.weak | Btn.strong)) {
              next = _aerialSlot(f, input);
            }
            if (next != null &&
                next != m.slot &&
                f.chainUsed & (1 << next.index) == 0 &&
                _chainable(c.move(next)) &&
                !(next == MoveSlot.sspecial && f.sideSpecialUsed)) {
              f.chainUsed |= 1 << m.slot.index;
              f.cancelFrame = s.frame;
              _startMove(s, i, next);
              return;
            }
          }
        }
        // Cadena en el suelo (como en los juegos de pelea 2D): un golpe
        // que CONECTÓ (golpe o escudo) se cancela en uno de rango mayor:
        // jab → tilt → fuerte → especial (normal → especial, nunca al
        // revés). Cada uno una vez por cadena.
        if (f.grounded && f.hitMask != 0 && _groundRank(m.slot) >= 0) {
          final foe = s.fighters[1 - i];
          if ((foe.act == Act.hitstun ||
                  foe.act == Act.tumble ||
                  foe.act == Act.shieldStun) &&
              s.frame - foe.lastHitFrame <= chainWindow) {
            MoveSlot? next;
            if (_pressed(f, Btn.special)) {
              next = _specialSlot(input);
            } else if (_pressed(f, Btn.strong)) {
              next = _strongSlot(input);
            } else if (_pressed(f, Btn.weak)) {
              next = _weakSlot(input, false);
            }
            if (next != null &&
                _groundRank(next) > _groundRank(m.slot) &&
                f.chainUsed & (1 << next.index) == 0 &&
                !(next == MoveSlot.sspecial && f.sideSpecialUsed)) {
              f.chainUsed |= 1 << m.slot.index;
              f.cancelFrame = s.frame;
              f.buffer = 0;
              if (next == MoveSlot.dspecial && c.move(next).hopFromGround) {
                _enter(f, Act.jumpSquat, autoStompSquat);
              } else {
                _startMove(s, i, next);
              }
              return;
            }
          }
        }
        // Combo aéreo (como en los juegos de pelea 2D): un aéreo o un
        // launcher (tilt / fuerte arriba) que CONECTÓ se cancela en salto
        // para perseguir hacia arriba. En el aire gasta el salto doble.
        if (f.hitMask != 0 && _pressed(f, Btn.jump) && _jumpCancels(m)) {
          final foe = s.fighters[1 - i];
          final hit = foe.act == Act.hitstun || foe.act == Act.tumble;
          if (hit && f.grounded) {
            f.buffer = 0;
            f.cancelFrame = s.frame;
            _enter(f, Act.jumpSquat);
            return;
          }
          if (hit && !f.grounded && f.jumpsLeft > 0) {
            // El primer salto en el aire reinicia la cadena (serie,
            // salto, serie); los siguientes no (Pompa no hace infinitos).
            if (f.jumpsLeft == c.stats.airJumps) f.chainUsed = 0;
            f.cancelFrame = s.frame;
            _doubleJump(s, i, input);
            // Salto corto de persecución: no se pasa de largo del rival.
            if (f.vy > airComboJump) f.vy = airComboJump;
            return;
          }
        }
        if (f.grounded) {
          final stepping =
              groundLunge(m.slot) != 0 && f.actFrame <= m.lastActive;
          f.vx = towardZero(
              f.vx, stepping ? st.groundFriction ~/ 2 : st.groundFriction);
        } else if (m.allowDrift) {
          _drift(f, st, input);
        }
        _moveEvents(s, i, m);
      case Act.hitstun:
        if (--f.hitstunLeft <= 0) {
          f.combo = 0;
          s.fighters[1 - i].chainUsed = 0; // se cortó: cadena nueva
          if (f.grounded) {
            f.tumble = false;
            _enter(f, Act.idle);
          } else {
            _enter(f, f.tumble ? Act.tumble : Act.air);
          }
        }
      case Act.grabbing:
        f.vx = towardZero(f.vx, st.groundFriction);
        _grabOptions(s, i, input);
      case Act.grabbed:
        final g = s.fighters[1 - i];
        final held = g.act == Act.grabbing ||
            (g.act == Act.attack && (g.moveSlot?.isThrow ?? false));
        if (!held) {
          _enter(f, Act.idle);
          _releaseGuard(s, i);
        }
      case Act.shield:
        _faceFoe(s, i);
        f.vx = towardZero(f.vx, st.groundFriction);
        if (!_held(input, Btn.shield)) {
          _enter(f, Act.shieldDrop, 7);
          break;
        }
        if (--f.shieldHp <= 0) {
          _shieldBreak(f);
          break;
        }
        // Opciones fuera del escudo (OoS) sin soltarlo, cada una con su
        // demora (como el «out of block» de los juegos de pelea 2D): saltar
        // (y desde el salto, aéreo o wavedash) y especial arriba salen ya;
        // el agarre tarda [oosGrabDelay] y el fuerte arriba
        // [oosStrongDelay]. Todo lo demás: soltar el escudo (7).
        final dy = Btn.dy(input);
        if (_pressed(f, Btn.jump)) {
          f.buffer = 0;
          _enter(f, Act.jumpSquat);
        } else if (_pressed(f, Btn.grab)) {
          f.buffer = 0;
          _enter(f, Act.shieldDrop, oosGrabDelay);
          f.oosSlot = MoveSlot.grab.index;
        } else if (_pressed(f, Btn.strong) && dy > 0) {
          f.buffer = 0;
          _enter(f, Act.shieldDrop, oosStrongDelay);
          f.oosSlot = MoveSlot.ustrong.index;
        } else if (_pressed(f, Btn.special) && dy > 0) {
          f.buffer = 0;
          _startMove(s, i, MoveSlot.uspecial);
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
        if (f.act == Act.land && f.grounded) _faceFoe(s, i);
        if (f.act == Act.shieldDrop &&
            f.oosSlot >= 0 &&
            f.actFrame > f.timer) {
          _startMove(s, i, MoveSlot.values[f.oosSlot]);
          break;
        }
        f.vx = towardZero(f.vx, st.groundFriction);
        if (!f.grounded) _drift(f, st, input);
        if (f.actFrame > f.timer) {
          _enter(f, f.grounded ? Act.idle : Act.air);
          if (f.grounded) _groundActions(s, i, input, false);
        }
      case Act.slide:
        // Wavedash (como en Rivals): desliza con poca fricción. Pasado el
        // lag se puede actuar sin perder el impulso: atacar, saltar,
        // escudo o dash salen deslizando; sin tocar nada sigue patinando
        // hasta frenar.
        f.vx = towardZero(f.vx, slideFriction);
        if (!f.grounded) {
          _enter(f, Act.air);
          break;
        }
        if (f.actFrame > f.timer) {
          final acting = input & ~Btn.run != 0 || f.buffer != 0;
          if (acting || f.vx.abs() < st.walk ~/ 2) {
            final keep = f.vx;
            _faceFoe(s, i);
            _enter(f, Act.idle);
            if (!_groundActions(s, i, input, false) &&
                (f.act == Act.idle || f.act == Act.walk || f.act == Act.crouch)) {
              // Caminar o agacharse no corta el deslizamiento de golpe.
              f.vx = approach(keep, f.vx, st.groundFriction);
            }
          }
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
          if (_pressed(f, Btn.weak | Btn.strong) || dx != 0 || dy > 0 ||
              _pressed(f, Btn.jump | Btn.shield) || f.actFrame > 150) {
            f.combo = 0;
          }
          if (_pressed(f, Btn.weak | Btn.strong)) {
            _startMove(s, i, MoveSlot.getupAttack);
          } else if (dx != 0) {
            f.facing = -dx;
            _enter(f, Act.getupRoll);
          } else if (dy > 0 || _pressed(f, Btn.jump | Btn.shield) ||
              f.actFrame > 150) {
            f.buffer = 0;
            _faceFoe(s, i);
            _enter(f, Act.getup);
          }
        }
      case Act.getup:
        if (f.actFrame > 30) _enter(f, Act.idle);
      case Act.getupRoll:
        f.vx = (f.actFrame >= 4 && f.actFrame <= 26) ? -f.facing * 2200 : 0;
        if (f.actFrame > 36) _enter(f, Act.idle);
      case Act.ko:
        f.vx = towardZero(f.vx, st.groundFriction);
    }
  }

  /// Acciones desde el suelo. `true` si empezó algo nuevo. El luchador
  /// mira siempre al rival: ninguna dirección lo da vuelta.
  bool _groundActions(MatchState s, int i, int input, bool doubleTap) {
    final f = s.fighters[i];
    final st = charOf(s, i).stats;
    final dx = Btn.dx(input), dy = Btn.dy(input);
    final wasDash = (f.act == Act.dash && f.timer == 0) || f.act == Act.run;

    if (_pressed(f, Btn.jump)) {
      // Salto + escudo a la vez = wavedash directo (no hace falta el
      // cuadro exacto: el escudo durante el jump squat también vale).
      final wave = _pressed(f, Btn.shield);
      f.buffer = 0;
      _enter(f, Act.jumpSquat, wave ? wavedashSquat : 0);
      return true;
    }
    if (_superReady(f)) {
      f.buffer = 0;
      _startMove(s, i, MoveSlot.superArt);
      return true;
    }
    if (_pressed(f, Btn.grab)) {
      f.buffer = 0;
      _startMove(s, i, MoveSlot.grab);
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
      final slot = _specialSlot(input);
      if (slot == MoveSlot.dspecial &&
          charOf(s, i).move(slot).hopFromGround) {
        // El especial abajo es aéreo (pisotón / picada): desde el suelo
        // pasa por el jump squat y sale en un salto corto, como en Melee y
        // Ultimate. Así no se puede tirar pegado al piso.
        f.buffer = 0;
        _enter(f, Act.jumpSquat, autoStompSquat);
        return true;
      }
      _startMove(s, i, slot);
      return true;
    }
    if (_pressed(f, Btn.strong)) {
      _startMove(s, i, _strongSlot(input));
      return true;
    }
    if (_pressed(f, Btn.weak)) {
      _startMove(s, i, _weakSlot(input, wasDash));
      return true;
    }
    if (f.act == Act.dash) {
      // Dash dance (como en Melee): durante el dash, el stick al fondo
      // hacia el otro lado arranca al instante un dash nuevo para ese lado
      // (hacia el rival corre, hacia atrás es el paso atrás).
      final cur = f.timer == 0 ? f.facing : -f.facing;
      if (dx == -cur && (_held(input, Btn.run) || doubleTap)) {
        _enter(f, Act.dash, dx == f.facing ? 0 : 1);
      }
      f.vx = f.timer == 0 ? f.facing * st.dash : -f.facing * st.dash * 85 ~/ 100;
      return false;
    }
    // Dash: stick al fondo (adelante corre, atrás es un paso atrás), botón
    // de dash o doble toque.
    final stickDash = dx != 0 &&
        _held(input, Btn.run) &&
        (f.act == Act.idle || f.act == Act.walk) &&
        (_edge(f, input, Btn.run) || dx == f.facing);
    if ((_pressed(f, Btn.dash) && dy >= 0) || doubleTap || stickDash) {
      f.buffer &= ~Btn.dash;
      final dir = dx == 0 ? f.facing : dx;
      if (dir == f.facing) {
        _enter(f, Act.dash);
        f.vx = f.facing * st.dash;
      } else {
        _enter(f, Act.dash, 1); // timer 1 = paso atrás
        f.vx = -f.facing * st.dash * 85 ~/ 100;
      }
      return true;
    }
    if (dy < 0) {
      if (f.act != Act.crouch) _enter(f, Act.crouch);
      f.vx = towardZero(f.vx, st.groundFriction);
      return false;
    }
    if (dx != 0) {
      // Inercia: la velocidad se acerca de a poco a la de destino (y al
      // revertir corriendo, patina antes de cambiar de lado).
      if (f.act == Act.run && dx == f.facing) {
        f.vx = approach(f.vx, f.facing * st.run, groundAccel);
      } else {
        if (f.act != Act.walk) _enter(f, Act.walk);
        // Caminar hacia atrás es un poco más lento.
        final target = dx * st.walk * (dx == f.facing ? 100 : 80) ~/ 100;
        final reversing = f.vx * dx < 0;
        f.vx = approach(f.vx, target,
            reversing ? st.groundFriction : groundAccel);
      }
      return false;
    }
    if (f.act != Act.idle) _enter(f, Act.idle);
    f.vx = towardZero(f.vx, st.groundFriction);
    return false;
  }

  static MoveSlot _weakSlot(int input, bool wasDash) {
    final dx = Btn.dx(input), dy = Btn.dy(input);
    if (wasDash) return MoveSlot.dashAttack;
    if (dy > 0) return MoveSlot.utilt;
    if (dy < 0) return MoveSlot.dtilt;
    if (dx != 0) return MoveSlot.ftilt;
    return MoveSlot.jab;
  }

  /// Rango en la cadena del suelo: jab 0, tilts y ataque en carrera 1,
  /// fuertes 2, especiales 3; -1 = no encadena (agarres, súper, aéreos).
  static int _groundRank(MoveSlot s) => switch (s) {
        MoveSlot.jab || MoveSlot.jab2 || MoveSlot.jab3 => 0,
        MoveSlot.ftilt ||
        MoveSlot.utilt ||
        MoveSlot.dtilt ||
        MoveSlot.dashAttack =>
          1,
        MoveSlot.fstrong || MoveSlot.ustrong || MoveSlot.dstrong => 2,
        MoveSlot.nspecial ||
        MoveSlot.sspecial ||
        MoveSlot.uspecial ||
        MoveSlot.dspecial =>
          3,
        _ => -1,
      };

  static MoveSlot _strongSlot(int input) {
    final dy = Btn.dy(input);
    if (dy > 0) return MoveSlot.ustrong;
    if (dy < 0) return MoveSlot.dstrong;
    return MoveSlot.fstrong;
  }

  static MoveSlot _specialSlot(int input) {
    final dx = Btn.dx(input), dy = Btn.dy(input);
    if (dy > 0) return MoveSlot.uspecial;
    if (dy < 0) return MoveSlot.dspecial;
    if (dx != 0) return MoveSlot.sspecial;
    return MoveSlot.nspecial;
  }

  static MoveSlot _aerialSlot(FighterState f, int input) {
    final dx = Btn.dx(input), dy = Btn.dy(input);
    // Fuerte en el aire = aéreo fuerte (remate); débil = aéreo normal.
    if (f.buffer & Btn.strong != 0 && f.buffer & Btn.weak == 0) {
      if (dy > 0) return MoveSlot.uairStrong;
      if (dy < 0) return MoveSlot.dairStrong;
      if (dx == f.facing) return MoveSlot.fairStrong;
      return MoveSlot.nairStrong;
    }
    if (dy > 0) return MoveSlot.uair;
    if (dy < 0) return MoveSlot.dair;
    // Sin aéreo atrás: siempre se mira al rival (atrás = neutral).
    if (dx == f.facing) return MoveSlot.fair;
    return MoveSlot.nair;
  }

  /// Fuerte + especial juntos (en el búfer) con el medidor lleno.
  bool _superReady(FighterState f) =>
      f.meter >= FighterState.meterMax &&
      _pressed(f, Btn.strong) &&
      _pressed(f, Btn.special);

  /// Cuadros de destello del súper (el rival queda congelado).
  static const int superFreeze = 24;

  /// Entra en la cadena aérea: aéreos y especiales, salvo los que duermen
  /// (el Descanso hay que ganárselo) y el súper.
  static bool _chainable(MoveDef m) =>
      (m.isAerial || m.slot.isSpecial) &&
      !m.hitboxes.any((h) => h.rest) &&
      m.slot != MoveSlot.superArt;

  static bool _jumpCancels(MoveDef m) =>
      (m.isAerial && !m.slot.isStrongAerial) ||
      m.slot == MoveSlot.utilt ||
      m.slot == MoveSlot.ustrong;

  void _doubleJump(MatchState s, int i, int input) {
    final f = s.fighters[i];
    final st = charOf(s, i).stats;
    _faceFoe(s, i);
    f.buffer = 0;
    f.jumpsLeft--;
    f.vy = st.doubleJump;
    f.vx = Btn.dx(input) * st.airMax;
    f.fastFall = false;
    f.tumble = false;
    f.doubleJumpFrame = s.frame;
    _enter(f, Act.air);
  }

  /// Acciones en el aire. `true` si empezó algo nuevo.
  bool _airActions(MatchState s, int i, int input) {
    final f = s.fighters[i];
    final c = charOf(s, i);
    final st = c.stats;
    final dx = Btn.dx(input), dy = Btn.dy(input);

    if (_pressed(f, Btn.jump) && f.jumpsLeft > 0) {
      _doubleJump(s, i, input);
      return true;
    }
    if (_superReady(f)) {
      f.buffer = 0;
      f.tumble = false;
      _startMove(s, i, MoveSlot.superArt);
      return true;
    }
    if (_pressed(f, Btn.grab)) f.buffer &= ~Btn.grab; // sin agarre aéreo
    if (_pressed(f, Btn.special)) {
      final slot = _specialSlot(input);
      if (slot == MoveSlot.sspecial && f.sideSpecialUsed) {
        f.buffer = 0;
        return false;
      }
      f.tumble = false;
      _startMove(s, i, slot);
      return true;
    }
    if (_pressed(f, Btn.weak | Btn.strong)) {
      f.tumble = false;
      _startMove(s, i, _aerialSlot(f, input));
      return true;
    }
    // Esquiva en el aire = escudo (en el aire no hay escudo). Con dirección
    // es un dash aéreo intangible en esa dirección (hacia el piso en
    // diagonal = wavedash); sin dirección, esquiva en el sitio. Una por
    // salto. En tumble el escudo es para tecnear, no para esquivar.
    final dodge = _pressed(f, Btn.shield) && f.act != Act.tumble;
    final dashBtn = _pressed(f, Btn.dash);
    if ((dodge || dashBtn) && !f.airDashUsed) {
      f.buffer &= ~(Btn.shield | Btn.dash);
      f.airDashUsed = true;
      f.fastFall = false;
      f.tumble = false;
      var a = dirAngle(dx, dy);
      if (a == null && dashBtn) a = f.facing > 0 ? 0 : 180;
      if (a == null) {
        f.vy = 0;
        _enter(f, Act.airDodge);
      } else {
        f.vx = st.airDash * icos(a) ~/ trigOne;
        f.vy = st.airDash * isin(a) ~/ trigOne;
        _enter(f, Act.airDash);
      }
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
        // Cambiar de dirección en el aire acelera x1,5: responde, pero
        // el impulso que traías pesa.
        final turn = f.vx * dx < 0 ? 180 : 100;
        f.vx += dx * st.airAccel * accelPct * turn ~/ 10000;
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
      f.fastFallFrame = _frame;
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
          _spawnProjectile(s, i, m.slot, def);
      }
    }
  }

  /// Dispara el proyectil de [slot] (o detona la carga puesta, si es a
  /// distancia y ya hay una). Respeta el tope [ProjectileDef.maxActive].
  void _spawnProjectile(MatchState s, int i, MoveSlot slot, ProjectileDef def) {
    final f = s.fighters[i];
    var mine = 0;
    for (final p in s.projectiles) {
      if (!p.active || p.owner != i || p.slot != slot.index) continue;
      if (def.remote && p.boom == 0) {
        // Detonar: la carga explota donde esté.
        _explode(p, def);
        return;
      }
      mine++;
    }
    if (mine >= def.maxActive) return;
    for (final p in s.projectiles) {
      if (p.active) continue;
      p
        ..active = true
        ..owner = i
        ..character = s.characters[i]
        ..slot = slot.index
        ..x = f.x + f.facing * def.spawnX * fx
        ..y = f.y + def.spawnY * fx
        ..vx = f.facing * def.vx
        ..vy = def.vy
        ..life = def.life
        ..age = 0
        ..boom = 0
        ..boomHit = false;
      return;
    }
  }

  /// Definición del proyectil (sale del ataque que lo disparó).
  static ProjectileDef projectileDef(ProjectileState p) =>
      Roster.all[p.character].move(MoveSlot.values[p.slot]).projectile!;

  void _explode(ProjectileState p, ProjectileDef def) {
    if (def.explosion == null) {
      p.active = false;
      return;
    }
    p
      ..boom = def.explosionFrames
      ..boomHit = false
      ..vx = 0
      ..vy = 0;
  }

  // ==================================================================
  // Agarre y lanzamientos
  // ==================================================================

  /// Cuadros mínimos sujetando antes de poder lanzar, y máximo (luego
  /// lanza solo hacia adelante).
  static const int grabMinFrames = 6;
  static const int grabMaxFrames = 50;

  /// Agarre en el aire: lo sostiene flotando poco tiempo.
  static const int airGrabMinFrames = 3;
  static const int airGrabMaxFrames = 20;

  /// Lleva al agarrado por el recorrido del lanzamiento ([MoveDef.carry]).
  void _carry(MatchState s, int i, MoveDef m) {
    final f = s.fighters[i];
    final d = s.fighters[1 - i];
    if (d.act != Act.grabbed) return;
    final k = m.carryAt(f.actFrame);
    d.x = f.x + f.facing * k.x * fx;
    d.y = k.ground ? 0 : math.max(0, f.y + (k.y + k.hop) * fx);
    d.grounded = d.y == 0;
    _walls(s, 1 - i);
  }

  void _grab(MatchState s, _Hit h) {
    final a = s.fighters[h.attacker];
    final d = s.fighters[h.defender];
    final wa = charOf(s, h.attacker).stats.width;
    final wd = charOf(s, h.defender).stats.width;
    a.vx = 0;
    if (!a.grounded) a.vy = 0; // en el aire lo sostiene flotando
    a.pummeled = false;
    // Re-agarres dentro del mismo combo (chaingrab): se cuentan.
    final chained = d.act == Act.hitstun || d.act == Act.tumble;
    d.grabChain = chained ? d.grabChain + 1 : 1;
    _enter(a, Act.grabbing);
    d
      ..x = a.x + a.facing * ((wa + wd) ~/ 2 + 2) * fx
      ..y = a.y
      ..platform = a.platform
      ..vx = 0
      ..vy = 0
      ..lvx = 0
      ..lvy = 0
      ..grounded = a.grounded
      ..fastFall = false
      ..parryWindow = 0;
    _enter(d, Act.grabbed);
    _walls(s, h.defender);
  }

  void _grabOptions(MatchState s, int i, int input) {
    final f = s.fighters[i];
    // Pummel en curso (timer = cuadros que faltan).
    if (f.timer > 0) {
      f.timer--;
      return;
    }
    // En el aire (agarre aéreo): se elige rápido hacia dónde tirarlo, sin
    // pummel; si no elige, lo tira adelante.
    final air = !f.grounded && charOf(s, i).has(MoveSlot.airThrowF);
    if (f.actFrame < (air ? airGrabMinFrames : grabMinFrames)) return;
    // Física nueva: pasado el tope del agarre ya no hay pummel, lo lanza.
    final late = s.physics != 0 && f.actFrame >= grabMaxFrames;
    if (!air && !late && _pressed(f, Btn.weak | Btn.strong)) {
      _pummel(s, i);
      return;
    }
    final dx = Btn.dx(input), dy = Btn.dy(input);
    MoveSlot? slot;
    if (dy > 0) {
      slot = air ? MoveSlot.airThrowU : MoveSlot.uthrow;
    } else if (dy < 0) {
      slot = air ? MoveSlot.airThrowD : MoveSlot.dthrow;
    } else if (dx == -f.facing) {
      slot = air ? MoveSlot.airThrowB : MoveSlot.bthrow;
    } else if (dx == f.facing ||
        _pressed(f, Btn.grab | Btn.special) ||
        f.actFrame >= (air ? airGrabMaxFrames : grabMaxFrames)) {
      slot = air ? MoveSlot.airThrowF : MoveSlot.fthrow;
    }
    if (slot == null) return;
    if (slot == MoveSlot.bthrow) {
      // Lo pasa por detrás.
      final d = s.fighters[1 - i];
      d.x = f.x - (d.x - f.x);
      _walls(s, 1 - i);
    }
    f.buffer = 0;
    _startMove(s, i, slot);
  }

  /// Golpe sujetando (pummel): poco daño.
  static const int pummelDamage = 20;
  static const int pummelFrames = 16;
  static const int regrabGuardFrames = 75;

  /// Agarres seguidos en un combo antes de la protección (chaingrab
  /// como en Melee, pero con tope, al estilo de Rivals of Aether 2).
  static const int maxChainGrabs = 3;

  void _pummel(MatchState s, int i) {
    final f = s.fighters[i];
    final d = s.fighters[1 - i];
    f.buffer = 0;
    f.timer = pummelFrames;
    f.pummeled = true;
    // Antes cada pummel volvía a empezar el agarre: apretando sin parar no
    // lo soltaba nunca (infinito). Con la física nueva el reloj del agarre
    // sigue: a los grabMaxFrames lo lanza igual. HOY queda como estaba
    // (los replays de antes se ven igual).
    if (s.physics == 0) f.actFrame = grabMinFrames;
    d.combo++;
    final dmg = scaledDamage(pummelDamage, d.combo);
    d.comboDamage += dmg;
    d.hp -= dmg;
    if (d.hp <= 0) d.hp = rules.training ? FighterState.maxHp : 1; // no mata
    d.lastHitFrame = s.frame;
    d.lastHitDamage = dmg;
    d.lastHitX = d.x;
    d.lastHitY = d.y + 20 * fx;
    f.hitlag = 3;
    d.hitlag = 3;
  }

  /// Tras un lanzamiento o al soltarse: se lo puede re-agarrar mientras
  /// siga aturdido, hasta [maxChainGrabs] agarres en el mismo combo; al
  /// llegar al tope queda protegido (candado).
  void _releaseGuard(MatchState s, int i) {
    final d = s.fighters[i];
    d.regrabGuard = d.grabChain >= maxChainGrabs ? regrabGuardFrames : 0;
  }

  /// Los lanzamientos no chocan: golpean al agarrado en su cuadro.
  void _throwHits(MatchState s, int i, MoveDef m) {
    final f = s.fighters[i];
    final d = s.fighters[1 - i];
    if (d.act != Act.grabbed) return;
    for (final hb in m.hitboxes) {
      if (hb.start != f.actFrame) continue;
      // Ángulos > 90 mandan hacia atrás (el lanzamiento atrás).
      _applyHit(s, _Hit(i, 1 - i, hb, f.facing, d.x, d.y + 20 * fx));
      f.hitMask |= 1 << hb.group;
      _releaseGuard(s, 1 - i);
      return;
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
      f.act == Act.airDash || (f.act == Act.grabbing && !f.grounded);

  /// Rebote contra la pared: desde esta velocidad hacia la pared, quien va
  /// en tumble rebota en vez de pegarse.
  static const int wallBounceSpeed = 2500;

  void _physics(MatchState s, int i, int input) {
    final f = s.fighters[i];
    if (f.act == Act.grabbed) return;
    final c = charOf(s, i);
    final st = c.stats;

    if (!f.grounded && !_noGravity(f)) {
      final ph = physicsOf(s);
      final common = ph.uniform && f.act == Act.hitstun;
      var g = common ? ComboPhysics.commonGravity : st.gravity;
      if (f.act == Act.attack) {
        g = g * c.move(f.moveSlot!).gravityScale ~/ 100;
      }
      // Gravedad de juggle: el golpeado en el aire cae más lento mientras
      // dura el hitstun (como en los juegos de pelea 2D), así los combos
      // de abajo hacia arriba salen aunque el movimiento normal pese.
      // Combo aéreo (el que pega también está en el aire): el golpeado casi
      // flota en el sitio mientras recibe golpe tras golpe.
      final juggled = f.act == Act.hitstun;
      // Solo frena la caída: si sube, sube como siempre (no se escapa).
      // Si el que pega hace caída rápida, el combo aéreo terminó.
      final foe = s.fighters[1 - i];
      final airCombo = juggled && !foe.grounded && !foe.fastFall && f.vy <= 0;
      if (airCombo) {
        g = g * ph.airComboGravityPct ~/ 100;
      } else if (juggled) {
        g = g * ph.juggleGravityPct ~/ 100;
      }
      f.vy -= g;
      var maxFall = common
          ? ComboPhysics.commonMaxFall
          : (f.fastFall ? st.fastFall : st.maxFall);
      if (airCombo) {
        maxFall = maxFall * ph.airComboFallPct ~/ 100;
      } else if (juggled) {
        maxFall = maxFall * ph.juggleFallPct ~/ 100;
      }
      if (f.vy < -maxFall) f.vy = -maxFall;
    }

    // El lanzamiento se frena solo (proporcional en x/y).
    if (f.lvx != 0 || f.lvy != 0) {
      final ax = f.lvx.abs(), ay = f.lvy.abs();
      final decay = f.grounded ? 300 : 100;
      f.lvx = towardZero(f.lvx, decay * ax ~/ (ax + ay));
      f.lvy = towardZero(f.lvy, decay * ay ~/ (ax + ay));
    }

    final prevY = f.y;
    f.x += f.vx + f.lvx;
    f.y += f.vy + f.lvy;
    _walls(s, i);

    if (f.grounded) {
      if (f.vy + f.lvy > 0) {
        f.grounded = false;
        f.platform = -1;
      } else if (f.platform >= 0 && _canDrop(f)) {
        // Abajo sostenido en una plataforma: la atraviesa.
        f
          ..grounded = false
          ..y = stage.platforms[f.platform].y * fx - 1
          ..platform = -1
          ..vy = 0;
        _enter(f, Act.air);
        return;
      } else {
        if (f.platform >= 0) {
          final p = stage.platforms[f.platform];
          final halfW = charOf(s, i).stats.width * fx ~/ 4;
          final l = p.left * fx - halfW, r = p.right * fx + halfW;
          if (f.x < l || f.x > r) {
            if (_walksOff(f)) {
              // Se cae por el borde (caminando, corriendo, dash).
              f
                ..grounded = false
                ..platform = -1;
              _enter(f, Act.air);
              return;
            }
            // Ataques, rodadas, escudo, tirado: frenan en el borde.
            f.x = f.x < l ? l : r;
            f.vx = 0;
            f.lvx = 0;
          }
        }
        f
          ..y = f.platform >= 0 ? stage.platforms[f.platform].y * fx : 0
          ..vy = 0;
        if (f.lvy < 0) f.lvy = 0;
        return;
      }
    }

    // --- Aterrizaje: en una plataforma (cayendo de arriba, sin abajo
    // sostenido) o en el piso.
    if (f.vy + f.lvy <= 0 && f.downFrames == 0) {
      for (var k = 0; k < stage.platforms.length; k++) {
        final p = stage.platforms[k];
        final py = p.y * fx;
        if (prevY >= py && f.y < py &&
            f.x >= p.left * fx && f.x <= p.right * fx) {
          f
            ..y = py
            ..platform = k;
          _land(s, i, input);
          return;
        }
      }
    }
    if (f.y <= 0 && f.vy + f.lvy <= 0) {
      f.y = 0;
      f.platform = -1;
      _land(s, i, input);
    }
  }

  /// Cuadros de abajo sostenido para bajar de una plataforma (menos y
  /// el tilt abajo / agacharse no alcanzan a hacerlo).
  static const int dropFrames = 5;

  bool _canDrop(FighterState f) =>
      f.downFrames >= dropFrames &&
      (f.act == Act.idle || f.act == Act.walk || f.act == Act.crouch ||
          f.act == Act.run || f.act == Act.dash || f.act == Act.land ||
          f.act == Act.slide);

  /// Estados que se caen por el borde de una plataforma.
  static bool _walksOff(FighterState f) =>
      f.act == Act.idle || f.act == Act.walk || f.act == Act.run ||
      f.act == Act.dash || f.act == Act.crouch || f.act == Act.land ||
      f.act == Act.slide || f.act == Act.shieldDrop || f.act == Act.jumpSquat;

  /// Paredes y techo de la arena.
  void _walls(MatchState s, int i) {
    final f = s.fighters[i];
    final st = charOf(s, i).stats;
    final halfW = st.width * fx ~/ 2;
    final minX = stage.wallLeft * fx + halfW;
    final maxX = stage.wallRight * fx - halfW;
    final side = f.x < minX ? -1 : (f.x > maxX ? 1 : 0);
    if (side != 0) {
      f.x = side < 0 ? minX : maxX;
      final launched = f.act == Act.tumble ||
          (f.act == Act.hitstun && f.tumble);
      if (launched && !f.grounded && f.techWindow > 0 && f.hp > 0) {
        // Tech en pared (como en Melee): con el escudo a tiempo se pega a
        // la pared intangible en vez de rebotar; con salto mantenido sale
        // impulsado hacia afuera (wall-jump tech).
        f
          ..techWindow = 0
          ..techFrame = s.frame
          ..wallFrame = s.frame
          ..hitstunLeft = 0
          ..tumble = false
          ..lvx = 0
          ..lvy = 0
          ..vx = 0
          ..vy = 0
          ..invuln = wallTechInvuln;
        _enter(f, Act.air);
        if (f.prevInput & Btn.jump != 0) {
          f
            ..vx = -side * 2600
            ..vy = st.doubleJump * 3 ~/ 4;
        }
      } else if (launched && !f.grounded && side * f.lvx > wallBounceSpeed) {
        f
          ..lvx = -f.lvx * 55 ~/ 100
          ..vx = 0
          ..hitlag = 4
          ..wallFrame = s.frame;
      } else {
        if (side * f.vx > 0) f.vx = 0;
        if (side * f.lvx > 0) f.lvx = 0;
      }
    }
    // Bordes de la cámara: no se alejan más que maxSeparation.
    final o = s.fighters[1 - i];
    final sep = stage.maxSeparation * fx;
    if (f.x - o.x > sep) {
      f.x = o.x + sep;
      if (f.vx > 0) f.vx = 0;
      if (f.lvx > 0) f.lvx = 0;
    } else if (o.x - f.x > sep) {
      f.x = o.x - sep;
      if (f.vx < 0) f.vx = 0;
      if (f.lvx < 0) f.lvx = 0;
    }
    final top = (stage.ceiling - st.height) * fx;
    if (f.y > top) {
      f.y = top;
      if (f.vy > 0) f.vy = 0;
      if (f.lvy > 0) f.lvy = -f.lvy ~/ 2;
    }
  }

  void _land(MatchState s, int i, int input) {
    final f = s.fighters[i];
    final c = charOf(s, i);
    f
      ..grounded = true
      ..vy = 0
      ..lvy = 0
      ..fastFall = false
      ..jumpsLeft = c.stats.airJumps
      ..airDashUsed = false
      ..sideSpecialUsed = false
      ..chainUsed = 0;
    final dx = Btn.dx(input);

    void techOrKnockdown() {
      f.lvx = 0;
      f.vx = 0;
      f.hitstunLeft = 0;
      f.tumble = false;
      if (f.hp <= 0) {
        // KO: queda tirado (no hay tech) hasta el siguiente round.
        f.techWindow = 0;
        _enter(f, Act.ko);
      } else if (f.techWindow > 0) {
        f.techWindow = 0;
        f.techFrame = s.frame;
        if (dx == 0) {
          _faceFoe(s, i);
          _enter(f, Act.tech);
        } else {
          f.facing = -dx;
          _enter(f, Act.techRoll);
        }
      } else {
        // El combo sigue mientras está tirado (jab reset / OTG); se corta
        // cuando se levanta por su cuenta.
        _enter(f, Act.knockdown);
      }
    }

    final wasAir = f.act;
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
        if (m.keepOnLand && f.actFrame < m.total) {
          // Sigue en el suelo (el pisotón golpea al caer; el Descanso
          // sigue durmiendo).
          break;
        }
        final lag = m.autoCancelsAt(f.actFrame)
            ? normalLandingLag
            : (m.isAerial || f.actFrame < m.total ? m.landingLag : 3);
        _enter(f, Act.land, lag);
      case Act.helpless:
        _enter(f, Act.land, 12);
      case Act.airDodge:
      case Act.airDash:
        // Lo que quedaba del dash intangible sigue en el deslizamiento.
        final left = f.act == Act.airDash ? 10 - f.actFrame : 0;
        _enter(f, Act.slide, slideLag);
        if (left > 0) f.invuln = left;
      case Act.air:
        // Caer con el stick: a fondo hacia el rival sigue corriendo (sin
        // quedar «sembrado»), apenas inclinado camina, suelto cae quieto
        // (docs/specs/combate.md, «Aterrizar»).
        _faceFoe(s, i);
        if (dx != 0 && dx == f.facing && _held(input, Btn.run)) {
          _enter(f, Act.run);
        } else if (dx != 0) {
          _enter(f, Act.walk);
        } else {
          _enter(f, Act.land, normalLandingLag);
        }
      case Act.shieldBreak:
      case Act.parried:
        f.vx = 0;
      default:
        break;
    }
    // Cross-up como en los juegos de pelea 2D: en el aire se mantiene la
    // orientación, pero al tocar el suelo se da vuelta hacia el rival.
    if (f.act == Act.land && wasAir != Act.hitstun) _faceFoe(s, i);
  }

  // ==================================================================
  // Proyectiles y golpes
  // ==================================================================

  void _projectiles(MatchState s) {
    for (final p in s.projectiles) {
      if (!p.active) continue;
      final def = projectileDef(p);
      p.age++;
      if (p.boom > 0) {
        // Explotando: no se mueve; se apaga al terminar.
        if (--p.boom == 0) p.active = false;
        continue;
      }
      // Misil: acelera y corrige la altura hacia el rival.
      if (def.accel != 0) {
        final dir = p.vx >= 0 ? 1 : -1;
        final sp = math.min(def.maxSpeed, p.vx.abs() + def.accel);
        p.vx = dir * sp;
      }
      if (def.homing != 0) {
        // Busca la altura del pecho del rival: [homing] es la velocidad
        // vertical máxima; gira de a poco.
        final foe = s.fighters[1 - p.owner];
        final ty = foe.y + charOf(s, 1 - p.owner).stats.height * fx ~/ 2;
        final target = clampInt((ty - p.y) ~/ 16, -def.homing, def.homing);
        p.vy = approach(p.vy, target, def.homing ~/ 8 + 1);
      }
      p.vy -= def.gravity;
      p.x += p.vx;
      p.y += p.vy;
      // Piso: rebota, se queda (carga) o explota (misil).
      if (p.y < 0) {
        p.y = 0;
        if (def.gravity == 0) {
          _explode(p, def);
          continue;
        }
        if (def.bouncePct > 0) {
          p.vy = -p.vy * def.bouncePct ~/ 100;
          p.vx = p.vx * def.bouncePct ~/ 100;
          if (p.vy < 600) p.vy = 0;
        } else {
          p.vx = 0;
          p.vy = 0;
        }
      }
      final wl = stage.wallLeft * fx, wr = stage.wallRight * fx;
      if (p.x < wl || p.x > wr) {
        if (def.bouncePct > 0 && def.gravity > 0) {
          p.x = p.x < wl ? wl : wr;
          p.vx = -p.vx * def.bouncePct ~/ 100;
        } else if (def.explosion != null) {
          p.x = p.x < wl ? wl : wr;
          _explode(p, def);
          continue;
        } else {
          p.active = false;
          continue;
        }
      }
      if (--p.life <= 0) _explode(p, def);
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
      case Act.airDash:
        return t >= 2 && t <= 10;
      case Act.tech:
      case Act.techRoll:
        return t <= 20;
      case Act.getup:
        return f.timer == 0 && t <= 22; // la forzada (jab reset) no
      case Act.getupRoll:
        return t <= 22;
      case Act.attack:
        final m = charOf(s, i).move(f.moveSlot!);
        return m.intangibleFrom > 0 && t >= m.intangibleFrom &&
            t <= m.intangibleTo;
      case Act.ko:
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
    // Tirado en el suelo: caja baja y ancha (el cuerpo acostado).
    final down = f.act == Act.knockdown;
    if (down) h = h * 45 ~/ 100;
    final hw = down ? st.height * fx * 45 ~/ 100 : st.width * fx ~/ 2;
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
      if (m.slot.isThrow) continue;
      final rect = hurtbox(s, d);
      final def = s.fighters[d];
      for (final hb in m.hitboxes) {
        if (!hb.activeAt(f.actFrame)) continue;
        if (hb.grab && !_grabbable(def, air: hb.grabAir)) continue;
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
      final def = projectileDef(p);
      if (p.boom > 0) {
        // Explosión: golpea una vez, empuja hacia afuera del centro.
        final hb = def.explosion!;
        if (p.boomHit) continue;
        if (_circleRect(p.x, p.y + hb.y * fx, hb.r * fx, hurtbox(s, d))) {
          p.boomHit = true;
          final dir = s.fighters[d].x >= p.x ? 1 : -1;
          hits.add(_Hit(p.owner, d, hb, dir, p.x, p.y, projectile: true));
        }
        continue;
      }
      final hb = def.hitbox;
      if (_circleRect(p.x, p.y, hb.r * fx, hurtbox(s, d))) {
        if (def.explosion != null) {
          if (def.contactExplodes) _explode(p, def);
          continue; // la explosión es la que golpea
        }
        p.active = false;
        hits.add(_Hit(p.owner, d, hb, p.vx >= 0 ? 1 : -1, p.x, p.y,
            projectile: true));
      }
    }
    for (final h in hits) {
      _applyHit(s, h);
    }
  }

  /// Empuje (milésimas de px/cuadro) por debajo del cual un golpe al que
  /// está tirado es un jab reset en vez de lanzarlo.
  static const int jabResetKb = 2600;

  /// Cuadro que se está simulando (lo fija [step]; para marcas de tiempo
  /// en funciones que no reciben el estado).
  int _frame = 0;

  /// Cuadros que le quedan dormido a Pompa si el Descanso conecta.
  static const int restWakeOnHit = 70;

  /// Marca del jump squat que termina en el especial abajo.
  static const int autoStompSquat = 7;

  /// Aceleración al caminar/correr (milésimas de px por cuadro²).
  static const int groundAccel = 420;

  /// Acerca [v] a [target] como mucho [step].
  static int approach(int v, int target, int step) => v < target
      ? (v + step > target ? target : v + step)
      : (v - step < target ? target : v - step);

  /// Marca del jump squat que termina en wavedash (salto + escudo).
  static const int wavedashSquat = 8;

  /// Wavedash: cuadros sin poder actuar y fricción del deslizamiento
  /// (menos de la mitad de la del piso: patina largo y parejo).
  static const int slideLag = 7, slideFriction = 170;

  /// Cuadros extra de hitstun de un counter (golpear en el arranque de
  /// un ataque del rival).
  static const int counterHitstun = 10;

  /// Congelamiento extra de un counter (para los dos luchadores).
  static const int counterHitlag = 12;

  /// SDI (Smash DI, como en Melee): durante el congelamiento del golpe,
  /// cada toque NUEVO del stick (dirección distinta a la del cuadro
  /// anterior) corre al golpeado unos píxeles en esa dirección: sirve para
  /// salirse de los multi-golpes o de un combo. Mantener no hace nada.
  static const int sdiDist = 3 * fx;

  void _sdi(MatchState s, int i, int input) {
    final f = s.fighters[i];
    if (f.act != Act.hitstun || f.hp <= 0) return;
    final dx = Btn.dx(input), dy = Btn.dy(input);
    if (dx == 0 && dy == 0) return;
    if (dx == Btn.dx(f.prevInput) && dy == Btn.dy(f.prevInput)) return;
    f.x += dx * sdiDist;
    if (!f.grounded || dy > 0) {
      f.y = math.max(0, f.y + dy * sdiDist);
      if (f.y > 0) f.grounded = false;
    }
    _walls(s, i);
  }


  /// Cuadros después del golpe en que se puede encadenar (incluye el
  /// congelamiento del impacto).
  static const int chainWindow = 12;


  /// Demora fuera del escudo: agarre y fuerte arriba (el salto y el
  /// especial arriba salen ya; lo demás espera a soltar el escudo, 7).
  static const int oosGrabDelay = 4, oosStrongDelay = 3;


  /// Combo aéreo: velocidad de lado con la que el que pega acompaña al
  /// rival, y la del salto de persecución (cancel en salto en el aire).
  static const int airComboCarry = 1200, airComboJump = 4600;


  /// Intangibilidad del tech en pared.
  static const int wallTechInvuln = 20;

  /// Pausa del impacto con la física de hoy (la vista y la tabla de
  /// cuadros la usan sin estado a mano).
  static int hitlagFor(int damage, [ComboPhysics p = ComboPhysics.hoy]) =>
      p.hitlag(damage);

  /// Nivel de física de combo de la partida (0 = hoy).
  static ComboPhysics physicsOf(MatchState s) => ComboPhysics.all[s.physics];

  /// Se agarra a quien está en el suelo (también con escudo o en hitstun,
  /// como en Melee: re-agarres), salvo que tenga protección de re-agarre.
  static bool _grabbable(FighterState d, {bool air = false}) =>
      (d.grounded || air) &&
      d.regrabGuard == 0 &&
      d.act != Act.knockdown &&
      d.act != Act.ko &&
      d.act != Act.grabbed;

  void _applyHit(MatchState s, _Hit h) {
    final a = s.fighters[h.attacker];
    final d = s.fighters[h.defender];
    final hb = h.hb;
    final ph = physicsOf(s);
    final lag = ph.hitlag(hb.damage);

    // --- Agarre: el escudo no lo para.
    if (hb.grab) {
      _grab(s, h);
      // Agarre de comando: el lanzamiento sale solo, enseguida.
      if (hb.throwInto != null) {
        _startMove(s, h.attacker, hb.throwInto!);
        a.vx = 0;
      }
      return;
    }

    // --- Armadura: recibe el daño pero sigue con su ataque (no para
    // agarres ni el súper).
    if (d.act == Act.attack &&
        d.moveSlot != null &&
        charOf(s, h.defender).move(d.moveSlot!).armoredAt(d.actFrame) &&
        (h.projectile || a.moveSlot != MoveSlot.superArt) &&
        (rules.training || d.hp > hb.damage)) {
      // (Si el golpe lo mata, la armadura no lo salva.)
      final dmg = hb.damage;
      d.hp -= dmg;
      if (d.hp <= 0) d.hp = FighterState.maxHp; // solo entrenamiento
      d.lastHitFrame = s.frame;
      d.lastHitX = h.cx;
      d.lastHitY = h.cy;
      d.lastHitDamage = dmg;
      d.armorFrame = s.frame;
      d.meter = math.min(FighterState.meterMax, d.meter + dmg ~/ 2);
      d.hitlag = lag ~/ 2;
      if (!h.projectile) a.hitlag = lag ~/ 2;
      return;
    }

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
    final wasDown = d.act == Act.knockdown;
    final inCombo = d.act == Act.hitstun ||
        d.act == Act.tumble ||
        wasDown ||
        d.act == Act.grabbed ||
        (d.act == Act.getup && d.timer == 1); // tras un jab reset
    final weight = ph.uniform
        ? ComboPhysics.commonWeight
        : charOf(s, h.defender).stats.weight;
    // Counter: le pegás mientras arranca su ataque (antes de que pegue).
    var counter = false;
    if (!inCombo && d.act == Act.attack && d.moveSlot != null) {
      final m = charOf(s, h.defender).move(d.moveSlot!);
      var first = 1 << 30;
      for (final b in m.hitboxes) {
        if (b.start < first) first = b.start;
      }
      counter = d.actFrame < first;
    }
    if (counter) d.counterFrame = s.frame;
    d.combo = inCombo ? d.combo + 1 : 1;
    if (!inCombo) d.comboDamage = 0;
    final dmg = hb.fixedDamage ? hb.damage : scaledDamage(hb.damage, d.combo);
    if (hb.rest && !h.projectile) {
      // Descanso que conecta: duerme mucho menos que si falla.
      final m = charOf(s, h.attacker).move(a.moveSlot!);
      if (a.actFrame < m.total - restWakeOnHit) a.actFrame = m.total - restWakeOnHit;
    }
    d.comboDamage += dmg;
    // Medidor: el que pega gana lo que hizo de daño; el que recibe, la
    // mitad. El súper no carga medidor.
    if (h.projectile || a.moveSlot != MoveSlot.superArt) {
      a.meter = math.min(FighterState.meterMax, a.meter + dmg);
      d.meter = math.min(FighterState.meterMax, d.meter + dmg ~/ 2);
    }
    d.hp -= dmg;
    if (d.hp <= 0) d.hp = rules.training ? FighterState.maxHp : 0;
    d.lastHitFrame = s.frame;
    d.lastHitX = h.cx;
    d.lastHitY = h.cy;
    d.lastHitDamage = dmg;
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
      // Combo aéreo: los dos en el aire, aéreo o especial que no sea
      // meteoro ni el súper. El empuje NO crece con el combo y lanza poco
      // (el rival flota cerca); el hitstun se calcula con el empuje entero
      // y desde el golpe 6 se va acortando (no hay infinitos).
      final slot = h.projectile ? null : a.moveSlot;
      // Solo dentro de una cadena (desde el primer cancel): el primer
      // aéreo suelto empuja como siempre.
      final airCombo = slot != null &&
          (a.chainUsed != 0 || d.combo > 0) &&
          !a.grounded &&
          !d.grounded &&
          (slot.isAerial || slot.isSpecial) &&
          !slot.isStrongAerial &&
          isin(hb.angle) >= 0;
      var kb = hb.fixedKb
          ? hb.baseKb
          : hb.baseKb +
              kbScale(airCombo ? 0 : d.comboDamage) * hb.growth;
      kb = kb * 100 ~/ weight;
      var angle = h.dir > 0 ? hb.angle : 180 - hb.angle;
      if (d.grounded && isin(angle) < 0) angle = -angle; // rebota en el piso
      d.pendingAutolink = false;
      d.pendingKb = kb;
      d.pendingAngle = normDeg(angle);
      d.hitstunLeft = ph.hitstun(kb * 6 ~/ fx + 4) + hb.hitstunBonus +
          (counter ? counterHitstun : 0);
      d.tumble = kb >= tumbleKb;
      if (airCombo) {
        d.pendingKb = kb * ph.airComboKbPct ~/ 100;
        d.tumble = false;
        // El que pega queda colgado en el aire (no se cae del combo).
        if (!a.fastFall && a.vy < ph.airComboHop) a.vy = ph.airComboHop;
        // Y lo acompaña de lado (el rival no se le escapa).
        a.vx = h.dir * airComboCarry;
        if (d.combo > 5) {
          d.hitstunLeft = d.hitstunLeft *
              math.max(50, 100 - 6 * (d.combo - 5)) ~/ 100;
        }
      }
      if (d.hitstunLeft < 4) d.hitstunLeft = 4;
    }
    if (d.hp <= 0) {
      // KO: sale volando hacia atrás y arriba, sin control.
      d
        ..pendingAutolink = false
        ..pendingKb = 7000
        ..pendingAngle = h.dir > 0 ? 55 : 125
        ..hitstunLeft = 90
        ..tumble = true;
    }
    // Jab reset (como en Melee): un golpe flojo al que está tirado en el
    // suelo (no tecneó) lo obliga a levantarse YA, sin intangibilidad ni
    // opciones: el atacante sigue el combo.
    if (wasDown && d.hp > 0 && !d.pendingAutolink &&
        d.pendingKb < jabResetKb) {
      _enter(d, Act.getup, 1); // timer 1 = levantada forzada
      d.hitstunLeft = 0;
      d.tumble = false;
      d.hitlag = lag;
      if (!h.projectile) a.hitlag = lag;
      return;
    }
    _enter(d, Act.hitstun);
    d.hitlag = d.hp <= 0 ? 24 : lag;
    if (!h.projectile) a.hitlag = d.hitlag;
    // Counter (como en Guilty Gear): congelamiento largo para los dos,
    // se nota el golpe que cortó el ataque.
    if (counter) {
      d.hitlag += counterHitlag;
      a.hitlag = d.hitlag;
    }
  }

  /// Daño con escalado de combo: los 3 primeros golpes completos, luego
  /// -10 % por golpe hasta un piso de 30 %. Mínimo 1 décima.
  static int scaledDamage(int damage, int comboHit) {
    final pct = comboHit <= 3 ? 100 : clampInt(130 - comboHit * 10, 30, 100);
    final v = damage * pct ~/ 100;
    return v < 1 ? 1 : v;
  }

  /// «Porcentaje» con que crece el empuje: 40 base + el daño del combo
  /// actual (en unidades), hasta 160. Los combos largos lanzan más lejos y
  /// terminan solos.
  static int kbScale(int comboDamage) =>
      clampInt(40 + comboDamage ~/ 10, 40, 160);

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

  static bool _rolling(FighterState f) =>
      (f.act == Act.roll || f.act == Act.techRoll || f.act == Act.getupRoll) &&
      f.vx != 0;

  void _push(MatchState s) {
    final a = s.fighters[0], b = s.fighters[1];
    if (!a.grounded || !b.grounded || a.y != b.y) return;
    // Rodando (roll, tech rodando, levantarse rodando) se pasa a través
    // del rival: rodar hacia él lo deja a sus espaldas. Al terminar, si
    // quedaron encimados, se separan hacia el lado al que llegó cada uno.
    if (_rolling(a) || _rolling(b)) return;
    final wa = charOf(s, 0).stats.width, wb = charOf(s, 1).stats.width;
    final minDist = (wa + wb) * fx ~/ 2;
    final dist = b.x - a.x;
    if (dist.abs() >= minDist) return;
    final dir = dist >= 0 ? 1 : -1;
    // Cuanto más encimados (al caer uno sobre otro), más rápido se separan.
    final step = math.max(600, (minDist - dist.abs()) ~/ 3);
    a.x -= dir * step;
    b.x += dir * step;
    // Contra la pared: el arrinconado no se mueve; empuja al otro.
    _walls(s, 0);
    _walls(s, 1);
  }

  // ==================================================================
  // Rounds
  // ==================================================================

  void _roundRules(MatchState s) {
    if (rules.training || s.phase != MatchPhase.fight) return;
    if (s.clock > 0) s.clock--;
    final ko0 = s.fighters[0].hp <= 0, ko1 = s.fighters[1].hp <= 0;
    if (ko0 || ko1) {
      _endRound(s, ko0 && ko1 ? 2 : (ko0 ? 1 : 0));
    } else if (s.clock == 0) {
      final h0 = s.fighters[0].hp, h1 = s.fighters[1].hp;
      _endRound(s, h0 == h1 ? 2 : (h0 > h1 ? 0 : 1));
    }
  }

  void _endRound(MatchState s, int winner) {
    s
      ..phase = MatchPhase.roundEnd
      ..phaseFrame = 0
      ..roundWinner = winner;
    for (var i = 0; i < 2; i++) {
      if (winner == i || winner == 2) s.fighters[i].rounds++;
    }
  }

  void _nextRound(MatchState s) {
    final w0 = s.fighters[0].rounds >= rules.roundsToWin;
    final w1 = s.fighters[1].rounds >= rules.roundsToWin;
    if (w0 || w1) {
      s
        ..phase = MatchPhase.gameOver
        ..phaseFrame = 0
        ..winner = w0 && w1 ? 2 : (w0 ? 0 : 1);
      return;
    }
    s.round++;
    _startRound(s);
  }
}