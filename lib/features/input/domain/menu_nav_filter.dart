/// Convierte el estado de TODOS los mandos juntos en pulsaciones de menú
/// (docs/specs/controles.md §5). Dart puro y probado.
///
/// - Los mandos se combinan ANTES de detectar la pulsación: un mando de
///   Xbox aparece dos veces en Windows (XInput y DirectInput) y antes
///   cada copia daba su propio «arriba» → se saltaba opciones.
/// - Histéresis: el stick cuenta al pasar de [press] y se suelta al bajar
///   de [release]; cerca del umbral no tiembla.
/// - Solo el eje dominante: subir con el stick un poco ladeado no mueve a
///   los lados (que cambian valores).
/// - Mantener una dirección repite: tras [repeatDelay] cuadros, una vez
///   cada [repeatEvery].
class MenuNavFilter {
  static const double press = 0.6;
  static const double release = 0.35;
  static const int repeatDelay = 24;
  static const int repeatEvery = 7;

  /// Dirección sostenida: 0 nada, 1 arriba, 2 abajo, 3 izquierda,
  /// 4 derecha.
  int _held = 0;
  int _heldFrames = 0;
  bool _confirmPrev = true, _backPrev = true;

  /// Un cuadro. [x] e [y] van de -1 a 1 (y negativo = arriba), ya
  /// combinados (lo más inclinado de todos los mandos; cruceta = ±1).
  /// Devuelve los índices de `MenuNav` (0 arriba, 1 abajo, 2 izquierda,
  /// 3 derecha, 4 aceptar, 5 atrás) que ocurrieron este cuadro.
  List<int> step(double x, double y, bool confirm, bool back) {
    final out = <int>[];
    final ax = x.abs(), ay = y.abs();
    // Qué dirección está activa con histéresis: se mantiene la actual
    // mientras no baje de [release]; una nueva necesita [press] y ser el
    // eje dominante.
    int dir = 0;
    final heldAmount = switch (_held) {
      1 => -y,
      2 => y,
      3 => -x,
      4 => x,
      _ => 0.0,
    };
    if (_held != 0 && heldAmount >= release) {
      dir = _held;
    } else if (ay >= press && ay >= ax) {
      dir = y < 0 ? 1 : 2;
    } else if (ax >= press && ax > ay) {
      dir = x < 0 ? 3 : 4;
    }
    if (dir != _held) {
      _held = dir;
      _heldFrames = 0;
      if (dir != 0) out.add(dir - 1);
    } else if (dir != 0) {
      _heldFrames++;
      if (_heldFrames >= repeatDelay &&
          (_heldFrames - repeatDelay) % repeatEvery == 0) {
        out.add(dir - 1);
      }
    }
    if (confirm && !_confirmPrev) out.add(4);
    if (back && !_backPrev) out.add(5);
    _confirmPrev = confirm;
    _backPrev = back;
    return out;
  }
}
