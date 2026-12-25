/// Física del golpeado y pausa del impacto, en un solo lugar para probar
/// niveles (docs/specs/combate.md §«Física de combo de prueba»).
///
/// El nivel va en `MatchState.physics` (índice en [all]) y sale de
/// `MatchRules.physics`: [standard] (NIVEL 2) en versus, CPU, en línea,
/// retos y replays nuevos; los replays de antes guardan 0 (la de antes).
/// En entrenamiento se cambia en caliente para comparar.
class ComboPhysics {
  const ComboPhysics({
    required this.name,
    required this.note,
    required this.juggleGravityPct,
    required this.juggleFallPct,
    required this.airComboGravityPct,
    required this.airComboFallPct,
    required this.airComboHop,
    required this.airComboKbPct,
    required this.hitstunPct,
    required this.hitstunExtra,
    required this.uniform,
    required this.hitlagCurve,
  });

  final String name;

  /// Qué se nota (para el menú de entrenamiento).
  final String note;

  /// Gravedad y caída máxima del golpeado en hitstun (% de las suyas, o
  /// de las comunes si [uniform]).
  final int juggleGravityPct, juggleFallPct;

  /// Lo mismo en combo aéreo (el que pega también está en el aire).
  final int airComboGravityPct, airComboFallPct;

  /// Velocidad hacia arriba que recibe el que pega en combo aéreo
  /// («queda colgado»); 0 = cae como siempre.
  final int airComboHop;

  /// Cuánto del empuje se aplica en combo aéreo (%).
  final int airComboKbPct;

  /// Hitstun = (empuje × 6 + 4) × [hitstunPct] / 100 + [hitstunExtra].
  final int hitstunPct, hitstunExtra;

  /// Golpeado con física común: mientras dura el hitstun todos caen con
  /// [commonGravity] y [commonMaxFall], y el empuje usa el peso 100. Lo
  /// fácil que es combear a alguien sale de su tamaño (su caja).
  final bool uniform;

  /// Pausa del impacto: false = 3 + daño/3 (hoy); true = además
  /// + daño²/60, tope 20: el flojo igual que hoy (3 de daño: 4 cuadros),
  /// el fuerte bastante más largo (14 de daño: 10 en vez de 7).
  final bool hitlagCurve;

  static const int commonGravity = 430, commonMaxFall = 6000, commonWeight = 100;

  /// Pausa del impacto en cuadros para un daño en décimas.
  int hitlag(int damage) {
    if (!hitlagCurve) return _clamp(3 + damage ~/ 30, 3, 20);
    final d = damage ~/ 10;
    return _clamp(3 + damage ~/ 30 + d * d ~/ 60, 3, 20);
  }

  int hitstun(int base) => base * hitstunPct ~/ 100 + hitstunExtra;

  static int _clamp(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

  static const hoy = ComboPhysics(
    name: 'HOY',
    note: 'la del juego: el golpeado casi flota en el combo aéreo',
    juggleGravityPct: 75, juggleFallPct: 80,
    airComboGravityPct: 15, airComboFallPct: 35,
    airComboHop: 2400, airComboKbPct: 55,
    hitstunPct: 100, hitstunExtra: 0,
    uniform: false, hitlagCurve: false,
  );

  static const nivel1 = ComboPhysics(
    name: 'NIVEL 1',
    note: 'flota menos, algo más de hitstun',
    juggleGravityPct: 90, juggleFallPct: 90,
    airComboGravityPct: 45, airComboFallPct: 60,
    airComboHop: 1400, airComboKbPct: 60,
    hitstunPct: 115, hitstunExtra: 1,
    uniform: true, hitlagCurve: true,
  );

  static const nivel2 = ComboPhysics(
    name: 'NIVEL 2',
    note: 'cae casi normal, hitstun largo',
    juggleGravityPct: 100, juggleFallPct: 100,
    airComboGravityPct: 70, airComboFallPct: 80,
    airComboHop: 600, airComboKbPct: 70,
    hitstunPct: 130, hitstunExtra: 2,
    uniform: true, hitlagCurve: true,
  );

  static const nivel3 = ComboPhysics(
    name: 'NIVEL 3',
    note: 'cae de verdad: seguir el combo es moverse',
    juggleGravityPct: 100, juggleFallPct: 100,
    airComboGravityPct: 100, airComboFallPct: 100,
    airComboHop: 0, airComboKbPct: 80,
    hitstunPct: 150, hitstunExtra: 3,
    uniform: true, hitlagCurve: true,
  );

  static const all = [hoy, nivel1, nivel2, nivel3];

  /// La que usa el juego (elegida jugando la muestra): NIVEL 2.
  static const int standard = 2;
}
