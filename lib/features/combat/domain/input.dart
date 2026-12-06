/// Entrada de un jugador en UN cuadro: una máscara de bits (docs/specs/
/// combate.md §3). Es lo único que viaja por la red en el rollback, así
/// que tiene que ser chica y completa: con las entradas de ambos jugadores
/// la simulación es 100 % reproducible.
abstract final class Btn {
  static const int left = 1 << 0;
  static const int right = 1 << 1;
  static const int up = 1 << 2;
  static const int down = 1 << 3;
  static const int weak = 1 << 4;
  static const int strong = 1 << 5;
  static const int special = 1 << 6;
  static const int jump = 1 << 7;
  static const int shield = 1 << 8;
  static const int dash = 1 << 9;
  static const int grab = 1 << 10;

  /// Stick inclinado al fondo en horizontal (correr). No es un botón: el
  /// stick a medias camina, al fondo corre (como en los juegos de
  /// plataformas).
  static const int run = 1 << 11;

  /// Todos los bits válidos (lo que venga de la red se enmascara con esto).
  static const int all = (1 << 12) - 1;

  static const int dirs = left | right | up | down;
  static const int buttons = all & ~dirs & ~run;

  /// Dirección horizontal (-1, 0, 1). Izquierda+derecha = 0.
  static int dx(int input) =>
      ((input & right) != 0 ? 1 : 0) - ((input & left) != 0 ? 1 : 0);

  /// Dirección vertical (-1 abajo, 0, 1 arriba).
  static int dy(int input) =>
      ((input & up) != 0 ? 1 : 0) - ((input & down) != 0 ? 1 : 0);

  /// Texto corto para el historial de entradas del entrenamiento.
  static String describe(int input) {
    const arrows = {
      (0, 0): '·', (1, 0): '→', (-1, 0): '←', (0, 1): '↑', (0, -1): '↓', //
      (1, 1): '↗', (-1, 1): '↖', (1, -1): '↘', (-1, -1): '↙',
    };
    final b = StringBuffer(arrows[(dx(input), dy(input))] ?? '·');
    if (input & weak != 0) b.write(' D');
    if (input & strong != 0) b.write(' F');
    if (input & special != 0) b.write(' E');
    if (input & jump != 0) b.write(' S');
    if (input & shield != 0) b.write(' Es');
    if (input & dash != 0) b.write(' Da');
    if (input & grab != 0) b.write(' Ag');
    if (input & run != 0) b.write(' »');
    return b.toString();
  }
}
