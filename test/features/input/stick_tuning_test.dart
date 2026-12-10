import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/features/input/data/input_hub.dart';
import 'package:saga_of_tower/features/input/domain/bindings.dart';

void main() {
  test('por defecto se camina al 28 %, dirección al 50 %, se corre al 82 %',
      () {
    final set = DefaultBindings.xinput();
    expect(set.tilt(0.20), 0);
    expect(set.tilt(0.27), lessThan(InputHub.walkThreshold));
    expect(set.tilt(0.29), greaterThan(InputHub.walkThreshold));
    expect(set.tilt(0.49), lessThan(InputHub.axisThreshold));
    expect(set.tilt(0.51), greaterThan(InputHub.axisThreshold));
    expect(set.tilt(0.81), lessThan(InputHub.runThreshold));
    expect(set.tilt(0.83), greaterThan(InputHub.runThreshold));
    expect(set.tilt(1.0), 1.0);
  });

  test('más sensibilidad corre con menos recorrido; más zona muerta ignora más',
      () {
    final set = DefaultBindings.xinput()..sensitivity = 1.5;
    expect(set.tilt(0.65), greaterThan(InputHub.runThreshold));
    set
      ..sensitivity = 1.0
      ..deadzone = 0.4;
    expect(set.tilt(0.35), 0);
  });

  test('zona muerta y sensibilidad se guardan con el perfil', () {
    final set = DefaultBindings.generic()
      ..deadzone = 0.15
      ..sensitivity = 1.3;
    final back = BindingSet.fromJson(set.toJson(), DefaultBindings.generic());
    expect(back.deadzone, 0.15);
    expect(back.sensitivity, 1.3);
    // Archivos viejos sin estos campos: valores por defecto.
    final old = BindingSet.fromJson({}, DefaultBindings.generic());
    expect(old.deadzone, BindingSet.defaultDeadzone);
    expect(old.sensitivity, BindingSet.defaultSensitivity);
  });
}
