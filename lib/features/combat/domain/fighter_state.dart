import 'move.dart';

/// Qué está haciendo un luchador (docs/specs/combate.md §5).
enum Act {
  idle,
  walk,
  dash,
  run,
  crouch,
  jumpSquat,
  air,
  land,
  attack,
  hitstun,
  tumble,
  shield,
  shieldStun,
  shieldDrop,
  shieldBreak,
  parried,
  roll,
  spotDodge,
  airDodge,
  airDash,
  helpless,
  tech,
  techRoll,
  knockdown,
  getup,
  getupRoll,
  /// Sin vida: queda tirado hasta el siguiente round.
  ko,
  /// Sujeta al rival (elige lanzamiento con la dirección).
  grabbing,
  /// Agarrado: sin control hasta el lanzamiento.
  grabbed,
  /// Wavedash / waveland: desliza agachado por el piso con poca fricción.
  slide,
}

/// Estado completo de un luchador. Solo `int`/`bool`/enums: se copia
/// barato (rollback) y se resume en un checksum idéntico en ambas PCs.
class FighterState {
  int x = 0, y = 0; // milésimas de px, pies
  int vx = 0, vy = 0; // velocidad propia
  int lvx = 0, lvy = 0; // velocidad de lanzamiento (se frena sola)
  int facing = 1;
  Act act = Act.idle;

  /// Cuadros dentro de [act] (1 = primer cuadro).
  int actFrame = 0;

  /// Duración del estado actual cuando no la da un ataque (lag, stun...).
  int timer = 0;

  /// Ataque en curso (`MoveSlot.index`) o -1.
  int move = -1;
  int hitMask = 0;

  /// Protección contra re-agarre (estilo Rivals of Aether 2): cuadros
  /// en que no se lo puede agarrar tras ser lanzado o soltado.
  int regrabGuard = 0;

  /// Agarrando: ya golpeó (pummel) a quien sujeta → al lanzarlo NO le
  /// da protección y se lo puede volver a agarrar (chaingrab).
  bool pummeled = false;

  /// Vida en décimas (la barra). Llega a 0 = KO.
  int hp = maxHp;

  /// Daño recibido en el combo actual (décimas): escala el empuje y el
  /// daño de los golpes siguientes.
  int comboDamage = 0;

  /// Rounds ganados.
  int rounds = 0;

  /// Medidor de súper (0..[meterMax]): se llena pegando (y un poco
  /// recibiendo); lleno, fuerte + especial juntos = súper.
  int meter = 0;

  /// Cadena aérea: bits (por `MoveSlot.index`) de los aéreos y especiales
  /// ya usados en la cadena actual. Cada uno una vez por cadena; se borra
  /// al tocar el suelo o cuando el combo termina.
  int chainUsed = 0;

  /// Golpe que sale fuera del escudo tras su demora (índice de
  /// `MoveSlot`), o -1.
  int oosSlot = -1;

  /// Cuadro del último cancel (cadena o salto) de este luchador: la vista
  /// dibuja la estela azul del combo.
  int cancelFrame = -1000;
  static const int meterMax = 1000;

  /// Último rebote contra la pared (efecto).
  int wallFrame = -1000;
  int shieldHp = shieldMax;
  int jumpsLeft = 1;
  bool grounded = true;

  /// Plataforma en la que está parado (-1 = el piso).
  int platform = -1;

  /// Cuadros seguidos con abajo sostenido (bajar de una plataforma).
  int downFrames = 0;
  bool airDashUsed = false;
  bool sideSpecialUsed = false;
  bool fastFall = false;
  bool shortHop = false;

  /// Luego del hitstun queda en tumble (puede tecnear al caer).
  bool tumble = false;

  /// Congelado por impacto (hitlag/hitstop).
  int hitlag = 0;

  /// Lanzamiento pendiente al terminar el hitlag (se le aplica el DI).
  int pendingKb = 0;
  int pendingAngle = 0;
  bool pendingAutolink = false;

  int hitstunLeft = 0;
  int invuln = 0; // cuadros de intangibilidad por tiempo
  int parryWindow = 0;
  int parryLock = 0;
  int techWindow = 0;
  int techLock = 0;

  /// Entrada del cuadro anterior (para detectar pulsaciones).
  int prevInput = 0;

  /// Búfer de pulsaciones: botones apretados hace <= [bufferFrames].
  int buffer = 0;
  int bufferAge = 0;

  /// Doble toque para correr.
  int tapDir = 0;
  int tapAge = 99;

  /// Para el entrenamiento y los efectos.
  int combo = 0;
  int lastHitFrame = -1000;

  /// Cuadro del último counter recibido (golpe en el arranque).
  int counterFrame = -1000;

  /// Cuadro del último golpe aguantado con armadura (vista).
  int armorFrame = -1000;

  /// Agarres seguidos recibidos en el combo actual (tope de chaingrab).
  int grabChain = 0;
  int lastHitX = 0, lastHitY = 0;
  int lastHitDamage = 0;
  int parryFrame = -1000;
  int techFrame = -1000;

  /// Cuadro en que empezó la caída rápida (para la chispa).
  int fastFallFrame = -1000;
  int doubleJumpFrame = -1000;

  static const int shieldMax = 500;
  static const int maxHp = 1600;
  static const int bufferFrames = 5;

  MoveSlot? get moveSlot => move < 0 ? null : MoveSlot.values[move];

  bool get inHitstun => act == Act.hitstun;

  void copyFrom(FighterState o) {
    x = o.x;
    y = o.y;
    vx = o.vx;
    vy = o.vy;
    lvx = o.lvx;
    lvy = o.lvy;
    facing = o.facing;
    act = o.act;
    actFrame = o.actFrame;
    timer = o.timer;
    move = o.move;
    hitMask = o.hitMask;
    regrabGuard = o.regrabGuard;
    pummeled = o.pummeled;
    hp = o.hp;
    comboDamage = o.comboDamage;
    rounds = o.rounds;
    meter = o.meter;
    chainUsed = o.chainUsed;
    oosSlot = o.oosSlot;
    cancelFrame = o.cancelFrame;
    wallFrame = o.wallFrame;
    shieldHp = o.shieldHp;
    jumpsLeft = o.jumpsLeft;
    grounded = o.grounded;
    platform = o.platform;
    downFrames = o.downFrames;
    airDashUsed = o.airDashUsed;
    sideSpecialUsed = o.sideSpecialUsed;
    fastFall = o.fastFall;
    shortHop = o.shortHop;
    tumble = o.tumble;
    hitlag = o.hitlag;
    pendingKb = o.pendingKb;
    pendingAngle = o.pendingAngle;
    pendingAutolink = o.pendingAutolink;
    hitstunLeft = o.hitstunLeft;
    invuln = o.invuln;
    parryWindow = o.parryWindow;
    parryLock = o.parryLock;
    techWindow = o.techWindow;
    techLock = o.techLock;
    prevInput = o.prevInput;
    buffer = o.buffer;
    bufferAge = o.bufferAge;
    tapDir = o.tapDir;
    tapAge = o.tapAge;
    combo = o.combo;
    lastHitFrame = o.lastHitFrame;
    counterFrame = o.counterFrame;
    armorFrame = o.armorFrame;
    grabChain = o.grabChain;
    lastHitX = o.lastHitX;
    lastHitY = o.lastHitY;
    lastHitDamage = o.lastHitDamage;
    parryFrame = o.parryFrame;
    techFrame = o.techFrame;
    fastFallFrame = o.fastFallFrame;
    doubleJumpFrame = o.doubleJumpFrame;
  }

  /// Todos los campos que afectan la simulación, para el checksum.
  List<int> get hashFields => [
        x, y, vx, vy, lvx, lvy, facing, act.index, actFrame, timer, move,
        hitMask, regrabGuard, pummeled ? 1 : 0, hp, comboDamage, rounds, meter, chainUsed, oosSlot, cancelFrame, shieldHp, jumpsLeft, grounded ? 1 : 0,
        airDashUsed ? 1 : 0, sideSpecialUsed ? 1 : 0,
        fastFall ? 1 : 0, shortHop ? 1 : 0, tumble ? 1 : 0, hitlag,
        pendingKb, pendingAngle, pendingAutolink ? 1 : 0, hitstunLeft,
        invuln, counterFrame, armorFrame, fastFallFrame, grabChain, platform, downFrames, parryWindow, parryLock, techWindow, techLock,
        prevInput, buffer, bufferAge, tapDir, tapAge,
      ];
}

/// Un proyectil vivo. Lista de tamaño fijo en el estado de la partida.
class ProjectileState {
  bool active = false;
  int owner = 0;
  int character = 0; // índice en el roster del dueño (para su definición)
  int x = 0, y = 0, vx = 0, vy = 0;
  int life = 0;
  int age = 0;

  /// Ataque que lo disparó (`MoveSlot.index`): de ahí sale su definición.
  int slot = MoveSlot.nspecial.index;

  /// Cuadros de explosión que quedan (0 = vuela).
  int boom = 0;

  /// La explosión ya golpeó (golpea una sola vez).
  bool boomHit = false;

  void copyFrom(ProjectileState o) {
    slot = o.slot;
    boom = o.boom;
    boomHit = o.boomHit;
    active = o.active;
    owner = o.owner;
    character = o.character;
    x = o.x;
    y = o.y;
    vx = o.vx;
    vy = o.vy;
    life = o.life;
    age = o.age;
  }

  List<int> get hashFields =>
      [active ? 1 : 0, owner, character, x, y, vx, vy, life, age, slot,
          boom, boomHit ? 1 : 0];
}
