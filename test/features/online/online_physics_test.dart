import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/features/combat/domain/combo_physics.dart';
import 'package:saga_of_tower/features/online/application/rollback_drivers.dart';
import 'package:saga_of_tower/features/online/presentation/online_lobby.dart';
import 'package:saga_of_tower/netcode/loopback/loopback_transport.dart';

void main() {
  test('en línea los dos usan la física del anfitrión', () {
    final (ta, tb) = LoopbackTransport.pair(nowMs: () => 0);
    final host = OnlineDriver(
        channel: ta, localPlayer: 0, c0: 0, c1: 1, inputDelay: 2);
    // El otro recibe la del anfitrión en el mensaje de inicio.
    final guest = OnlineDriver(channel: tb, localPlayer: 1, c0: 0, c1: 1,
        inputDelay: 2, physics: host.state.physics);
    expect(host.state.physics, ComboPhysics.standard);
    expect(guest.state.physics, host.state.physics);
    expect(guest.sim.rules.physics, host.sim.rules.physics);
    // Un anfitrión de antes no la manda: se juega con la de antes.
    final (tc, _) = LoopbackTransport.pair(nowMs: () => 0);
    final old = OnlineDriver(
        channel: tc, localPlayer: 1, c0: 0, c1: 1, inputDelay: 2, physics: 0);
    expect(old.state.physics, 0);
  });

  test('con una versión anterior del otro lado se juega con la de antes', () {
    // Saludo nuevo y viejo.
    expect(helloPhysics('H|3|${ComboPhysics.standard}'), ComboPhysics.standard);
    expect(helloPhysics('H|3'), 0);
    // Anfitrión nuevo: elige según el rival.
    expect(matchPhysics(helloPhysics('H|3|${ComboPhysics.standard}')),
        ComboPhysics.standard);
    expect(matchPhysics(helloPhysics('H|3')), 0,
        reason: 'el rival viejo simula con la de antes');
    // Anfitrión viejo (S sin física): el nuevo usa la de antes (lo hace
    // el lobby al leer S|gen|p1|p2|retardo).
  });
}
