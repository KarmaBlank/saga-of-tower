/// Datos de los ataques (docs/specs/combate.md §6). Todo en enteros:
/// cuadros (1-based, a 60 FPS), píxeles del mundo, daño en décimas de %.
library;

/// Qué ataque sale con qué botón + dirección.
enum MoveSlot {
  jab,
  ftilt,
  utilt,
  dtilt,
  dashAttack,
  fstrong,
  ustrong,
  dstrong,
  nair,
  fair,
  bair,
  uair,
  dair,
  nspecial,
  sspecial,
  uspecial,
  dspecial,
  getupAttack,
  grab,
  fthrow,
  bthrow,
  uthrow,
  dthrow;

  bool get isThrow =>
      this == fthrow || this == bthrow || this == uthrow || this == dthrow;

  bool get isAerial =>
      this == nair || this == fair || this == bair || this == uair || this == dair;

  bool get isSpecial =>
      this == nspecial || this == sspecial || this == uspecial || this == dspecial;

  bool get isStrong => this == fstrong || this == ustrong || this == dstrong;

  /// Escalón de la cadena de cancels (docs/specs/combate.md §7.1): al
  /// conectar, un ataque se cancela en otro de escalón MAYOR (débil →
  /// fuerte → especial). Los aéreos se cancelan entre sí (sin repetir).
  int get chainRank {
    if (isSpecial) return 3;
    if (isStrong) return 2;
    if (this == dthrow) return 1; // lanza bajo: sigue con débil/fuerte/especial
    if (this == grab || isThrow) return 9;
    return 1;
  }

  /// Lanzadores: al conectar se cancelan en salto (combo aéreo).
  bool get isLauncher => this == ustrong || this == utilt || this == uthrow;
}

/// Ángulo especial «autolink»: el golpeado sigue la velocidad del
/// atacante (multi-hits que arrastran: drag-downs).
const int autolinkAngle = 361;

/// Una caja de golpe circular, activa en [start]..[end] (inclusive).
class HitboxDef {
  const HitboxDef({
    required this.start,
    required this.end,
    required this.x,
    required this.y,
    required this.r,
    required this.damage,
    this.angle = 45,
    this.baseKb = 2000,
    this.growth = 30,
    this.fixedKb = false,
    this.group = 0,
    this.hitstunBonus = 0,
    this.meteorOnGroundBounces = false,
    this.grab = false,
  });

  final int start;
  final int end;

  /// Centro relativo a los pies del luchador, mirando a la derecha (px).
  final int x;
  final int y;

  /// Radio (px).
  final int r;

  /// Daño en décimas de % (55 = 5,5 %).
  final int damage;

  /// Grados, 0 = hacia adelante, 90 = arriba. [autolinkAngle] = arrastre.
  final int angle;

  /// Empuje base (milésimas de px/cuadro).
  final int baseKb;

  /// Empuje extra por cada 1 % del golpeado (milésimas de px/cuadro).
  final int growth;

  /// Empuje fijo: ignora el % (golpes intermedios de un multi-hit).
  final bool fixedKb;

  /// Grupo: cada grupo golpea una vez por ataque. Los multi-hits usan
  /// grupos distintos para cada golpe.
  final int group;

  /// Cuadros extra de hitstun.
  final int hitstunBonus;

  final bool meteorOnGroundBounces;

  /// Agarre: no lo para el escudo; solo agarra a quien está en el suelo.
  final bool grab;

  bool activeAt(int frame) => frame >= start && frame <= end;
}

/// Qué hace un evento del ataque en su cuadro.
enum MoveEventKind { setVelocity, addVelocity, projectile, stopFastFall }

/// Algo que pasa en un cuadro exacto del ataque (impulsos, proyectiles).
class MoveEvent {
  const MoveEvent(this.frame, this.kind, {this.vx, this.vy});

  final int frame;
  final MoveEventKind kind;

  /// Velocidades en milésimas (vx relativo a la mirada). `null` = no tocar.
  final int? vx;
  final int? vy;
}

/// Proyectil que dispara un ataque.
class ProjectileDef {
  const ProjectileDef({
    required this.vx,
    this.vy = 0,
    required this.life,
    required this.hitbox,
    this.spawnX = 20,
    this.spawnY = 30,
  });

  final int vx;
  final int vy;
  final int life;

  /// Su caja de golpe (x/y/start/end se ignoran: va centrada y siempre
  /// activa).
  final HitboxDef hitbox;
  final int spawnX;
  final int spawnY;
}

class MoveDef {
  const MoveDef({
    required this.slot,
    required this.name,
    required this.total,
    this.hitboxes = const [],
    this.events = const [],
    this.landingLag = 4,
    this.autoCancelEarly = 0,
    this.autoCancelLate = 0,
    this.helplessAfter = false,
    this.intangibleFrom = 0,
    this.intangibleTo = 0,
    this.projectile,
    this.allowDrift = true,
    this.gravityScale = 100,
    this.oncePerAir = false,
  });

  final MoveSlot slot;

  /// Nombre para el entrenamiento.
  final String name;

  /// Duración total en cuadros.
  final int total;
  final List<HitboxDef> hitboxes;
  final List<MoveEvent> events;

  /// Lag al aterrizar en medio del ataque (aéreos), salvo autocancel.
  final int landingLag;

  /// Autocancel: aterrizar en los cuadros 1..[autoCancelEarly] o desde
  /// [autoCancelLate] en adelante cuenta como aterrizaje normal. 0 = no.
  final int autoCancelEarly;
  final int autoCancelLate;

  /// Termina en caída indefensa (recuperaciones).
  final bool helplessAfter;
  final int intangibleFrom;
  final int intangibleTo;
  final ProjectileDef? projectile;

  /// En el aire, ¿se puede derivar con el stick?
  final bool allowDrift;

  /// % de la gravedad normal durante el ataque.
  final int gravityScale;

  /// Solo una vez por salto (el especial lateral en el aire).
  final bool oncePerAir;

  bool get isAerial => slot.isAerial;

  /// ¿Aterrizar en [frame] autocancela?
  bool autoCancelsAt(int frame) =>
      (autoCancelEarly > 0 && frame <= autoCancelEarly) ||
      (autoCancelLate > 0 && frame >= autoCancelLate);
}
