import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/features/input/domain/menu_nav_filter.dart';

void main() {
  const up = 0, down = 1, right = 3, confirm = 4;

  /// Corre [ys] (un valor del stick vertical por cuadro) y junta lo que
  /// sale.
  List<int> run(List<double> ys, {double x = 0}) {
    final f = MenuNavFilter();
    f.step(0, 0, false, false); // primer cuadro: nada apretado
    return [for (final y in ys) ...f.step(x, y, false, false)];
  }

  test('un toque del stick hacia arriba mueve una sola opción', () {
    expect(run([0, -0.3, -0.7, -1, -1, -0.6, -0.2, 0]), [up]);
  });

  test('el stick temblando cerca del umbral no repite', () {
    expect(run([-0.62, -0.55, -0.61, -0.45, -0.63, -0.5, -0.4, 0]), [up]);
  });

  test('soltar de verdad y volver a apretar cuenta dos veces', () {
    expect(run([-0.8, -0.1, -0.8, 0]), [up, up]);
  });

  test('arriba con el stick un poco ladeado no mueve a los lados', () {
    expect(run([-0.9, -0.9, 0], x: 0.55), [up]);
  });

  test('de arriba directo a abajo cuenta abajo', () {
    expect(run([-0.9, 0.9, 0]), [up, down]);
  });

  test('mantener repite despacio', () {
    final out = run(List.filled(1 + MenuNavFilter.repeatDelay +
        MenuNavFilter.repeatEvery * 2, 1.0));
    expect(out, [down, down, down, down]);
  });

  test('a la derecha también, y aceptar solo al apretar', () {
    final f = MenuNavFilter()..step(0, 0, false, false);
    expect(f.step(0.9, 0, true, false), [right, confirm]);
    expect(f.step(0.9, 0, true, false), isEmpty);
  });

  test('un botón ya apretado al abrir el menú no cuenta', () {
    final f = MenuNavFilter();
    expect(f.step(0, 0, true, false), isEmpty);
  });
}
