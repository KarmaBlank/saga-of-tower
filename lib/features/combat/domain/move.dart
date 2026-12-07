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
  dthrow,

  /// Súper (gasta el medidor entero).
  superArt,

  /// Aéreos fuertes (fuerte en el aire): remates lentos que lanzan lejos.
  nairStrong,
  fairStrong,
  uairStrong,
  dairStrong,

  /// Lanzamientos de los agarres de comando (los dispara el golpe que
  /// agarra, sin elegir dirección).
  cmdThrowA,
  cmdThrowB,
  cmdThrowC,

  /// Ráfaga del débil (como las cadenas de Tekken): débil, débil, débil.
  /// Solo los personajes que las tienen; los demás repiten el jab.
  jab2,
  jab3,

  /// Lanzamientos de un agarre en el aire: se elige la dirección con el
  /// stick mientras se lo sujeta (docs/specs/personajes.md).
  airThrowF,
  airThrowB,
  airThrowU,
  airThrowD;

  /// Aéreo fuerte (remate).
  bool get isStrongAerial =>
      this == nairStrong ||
      this == fairStrong ||
      this == uairStrong ||
      this == dairStrong;

  /// El aéreo débil del que copia la pose (el fuerte se ve igual, más
  /// cargado).
  MoveSlot get poseBase => switch (this) {
        nairStrong => nair,
        fairStrong => fair,
        uairStrong => uair,
        dairStrong => dair,
        cmdThrowA => bthrow,
        cmdThrowB => dthrow,
        cmdThrowC => dthrow,
        jab2 || jab3 => jab,
        airThrowF => fthrow,
        airThrowB => bthrow,
        airThrowU => uthrow,
        airThrowD => dthrow,
        _ => this,
      };

  bool get isThrow =>
      this == fthrow ||
      this == bthrow ||
      this == uthrow ||
      this == dthrow ||
      isCommandThrow ||
      isAirThrow;

  bool get isAirThrow =>
      this == airThrowF ||
      this == airThrowB ||
      this == airThrowU ||
      this == airThrowD;

  /// Golpes de la ráfaga del débil.
  bool get isJabString => this == jab || this == jab2 || this == jab3;

  bool get isCommandThrow =>
      this == cmdThrowA || this == cmdThrowB || this == cmdThrowC;

  bool get isAerial =>
      this == nair ||
      this == fair ||
      this == uair ||
      this == dair ||
      isStrongAerial;

  bool get isSpecial =>
      this == nspecial || this == sspecial || this == uspecial || this == dspecial;

  bool get isStrong => this == fstrong || this == ustrong || this == dstrong;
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
    this.grabAir = false,
    this.throwInto,
    this.fixedDamage = false,
    this.rest = false,
  });

  /// Agarre de comando que también atrapa al rival en el aire (antiaéreo).
  final bool grabAir;

  /// Agarre de comando: al agarrar dispara este lanzamiento enseguida
  /// (no se elige dirección). `null` = agarre normal.
  final MoveSlot? throwInto;

  /// Daño sin escalado de combo (el Descanso de Pompa).
  final bool fixedDamage;

  /// Golpe de «Descanso»: si conecta, el que lo hizo despierta antes.
  final bool rest;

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

/// Cómo se ve un proyectil (solo vista).
enum ProjectileLook { orb, wind, grenade, missile, charge }

/// Proyectil que dispara un ataque (docs/specs/combate.md §7). Todo en
/// enteros: milésimas de px por cuadro.
class ProjectileDef {
  const ProjectileDef({
    required this.vx,
    this.vy = 0,
    required this.life,
    required this.hitbox,
    this.spawnX = 20,
    this.spawnY = 30,
    this.look = ProjectileLook.orb,
    this.gravity = 0,
    this.bouncePct = 0,
    this.accel = 0,
    this.maxSpeed = 0,
    this.homing = 0,
    this.explosion,
    this.explosionFrames = 10,
    this.contactExplodes = true,
    this.remote = false,
    this.maxActive = 3,
  });

  final int vx;
  final int vy;

  /// Cuadros de vida; al terminar explota si tiene [explosion].
  final int life;

  /// Su caja de golpe en vuelo (x/y/start/end se ignoran: va centrada y
  /// siempre activa).
  final HitboxDef hitbox;
  final int spawnX;
  final int spawnY;
  final ProjectileLook look;

  /// Gravedad por cuadro (granadas). 0 = vuela recto.
  final int gravity;

  /// Rebote contra piso y paredes (% de la velocidad que conserva).
  /// 0 = se queda pegado al piso (cargas) o se apaga en la pared.
  final int bouncePct;

  /// Aceleración hacia adelante por cuadro hasta [maxSpeed] (misiles).
  final int accel, maxSpeed;

  /// Corrección vertical hacia el rival por cuadro (misil que busca).
  final int homing;

  /// Explosión (radio grande, golpea una vez). `null` = no explota.
  final HitboxDef? explosion;
  final int explosionFrames;

  /// ¿Explota al tocar al rival? (las cargas no: se detonan a mano).
  final bool contactExplodes;

  /// Carga a distancia: repetir el ataque con una puesta la detona en vez
  /// de poner otra.
  final bool remote;

  /// Cuántos del mismo tipo puede tener el dueño a la vez.
  final int maxActive;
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
    this.keepOnLand = false,
    this.hopFromGround = false,
    this.holdStrike = false,
    this.armorFrom = 0,
    this.armorTo = 0,
    this.carry = const [],
  });

  /// Recorrido del agarrado durante un lanzamiento (vacío = queda quieto
  /// donde lo agarró). Ver [CarryKey].
  final List<CarryKey> carry;

  /// Dónde va el agarrado en [frame]: (x adelante, y arriba) en px
  /// relativos al que lanza, o `null` si es «al piso» en y; más el alto
  /// del salto del que lanza ([CarryKey.hop]) y el giro del agarrado.
  /// Todo entero (se interpola entre claves).
  ({int x, int y, bool ground, int hop, int spin}) carryAt(int frame) {
    final ks = carry;
    if (frame <= ks.first.frame) return ks.first._v;
    for (var k = 1; k < ks.length; k++) {
      final a = ks[k - 1], b = ks[k];
      if (frame > b.frame) continue;
      final n = frame - a.frame, d = b.frame - a.frame;
      int l(int p, int q) => p + (q - p) * n ~/ d;
      return (
        x: l(a.x, b.x),
        y: l(a.y, b.y),
        ground: b.ground && n * 2 >= d || a.ground && n * 2 < d,
        hop: l(a.hop, b.hop),
        spin: l(a.spin, b.spin),
      );
    }
    return ks.last._v;
  }

  /// Armadura (como el power crush de Tekken): en estos cuadros recibe el
  /// daño pero no se interrumpe. No para agarres. 0 = sin armadura.
  final int armorFrom, armorTo;

  bool armoredAt(int frame) =>
      armorTo > 0 && frame >= armorFrom && frame <= armorTo;

  /// Sigue al tocar el suelo (no se corta con lag de aterrizaje).
  final bool keepOnLand;

  /// Desde el suelo pasa primero por el jump squat y sale en el aire
  /// (pisotones: no se pueden tirar pegados al piso).
  final bool hopFromGround;

  /// La vista sostiene la pose del golpe durante la recuperación
  /// (dormir, quedarse tirado).
  final bool holdStrike;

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

  /// Último cuadro con caja de golpe (0 si no tiene).
  int get lastActive =>
      hitboxes.fold(0, (a, h) => h.end > a ? h.end : a);

  /// ¿Aterrizar en [frame] autocancela?
  bool autoCancelsAt(int frame) =>
      (autoCancelEarly > 0 && frame <= autoCancelEarly) ||
      (autoCancelLate > 0 && frame >= autoCancelLate);
}

/// Una clave del recorrido de un lanzamiento: en el cuadro [frame] el
/// agarrado está a [x] px adelante y [y] px arriba del que lanza (o en el
/// piso si [ground]), girado [spin] grados (solo vista), y el que lanza
/// saltó [hop] px (solo vista: su cuerpo sube, sus pies siguen en el
/// suelo para la simulación). Así un agarre deja de ser «agarra y tira»:
/// lo levanta, lo da vuelta y lo azota.
class CarryKey {
  const CarryKey(this.frame, this.x, this.y,
      {this.spin = 0, this.hop = 0, this.ground = false});
  final int frame, x, y, spin, hop;
  final bool ground;

  ({int x, int y, bool ground, int hop, int spin}) get _v =>
      (x: x, y: y, ground: ground, hop: hop, spin: spin);
}
