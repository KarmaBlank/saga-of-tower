/// Matemática de punto fijo para la simulación (docs/specs/combate.md §2).
///
/// La simulación NUNCA usa `double`: el rollback exige que dos PCs
/// distintas calculen exactamente el mismo estado con las mismas entradas.
/// Toda posición y velocidad es un `int` en milésimas de píxel del mundo
/// ([fx] = 1 píxel). Los ángulos son grados enteros y el seno sale de una
/// tabla fija (no de `dart:math`, cuyo redondeo puede variar por CPU).
library;

/// 1 píxel del mundo en unidades de simulación.
const int fx = 1000;

/// Escala de [isin]/[icos]: 1.0 == 1024.
const int trigOne = 1024;

/// sin(0..90°) * 1024, redondeado. Tabla fija, no generar en runtime.
const List<int> _sinTable = [
  0, 18, 36, 54, 71, 89, 107, 125, 143, 160, 178, 195, 213, 230, 248, 265, //
  282, 299, 316, 333, 350, 367, 384, 400, 416, 433, 449, 465, 481, 496, 512,
  527, 543, 558, 573, 587, 602, 616, 630, 644, 658, 672, 685, 698, 711, 724,
  737, 749, 761, 773, 784, 796, 807, 818, 828, 839, 849, 859, 868, 878, 887,
  896, 904, 912, 920, 928, 935, 943, 949, 956, 962, 968, 974, 979, 984, 989,
  994, 998, 1002, 1005, 1008, 1011, 1014, 1016, 1018, 1020, 1022, 1023, 1023,
  1024, 1024,
];

/// Normaliza grados a 0..359.
int normDeg(int d) {
  final r = d % 360;
  return r < 0 ? r + 360 : r;
}

/// sin(grados) * 1024.
int isin(int deg) {
  final d = normDeg(deg);
  if (d <= 90) return _sinTable[d];
  if (d <= 180) return _sinTable[180 - d];
  if (d <= 270) return -_sinTable[d - 180];
  return -_sinTable[360 - d];
}

/// cos(grados) * 1024.
int icos(int deg) => isin(deg + 90);

/// Ángulo entero (grados) de una dirección digital (dx, dy ∈ -1..1).
/// `null` si no hay dirección.
int? dirAngle(int dx, int dy) {
  if (dx == 0 && dy == 0) return null;
  if (dy == 0) return dx > 0 ? 0 : 180;
  if (dx == 0) return dy > 0 ? 90 : 270;
  if (dx > 0) return dy > 0 ? 45 : 315;
  return dy > 0 ? 135 : 225;
}

/// Acerca [v] a 0 en [amount] sin cruzarlo.
int towardZero(int v, int amount) {
  if (v > 0) return v > amount ? v - amount : 0;
  if (v < 0) return v < -amount ? v + amount : 0;
  return 0;
}

int clampInt(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);
