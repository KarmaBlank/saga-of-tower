// ignore_for_file: avoid_print
// Herramienta: los replays grabados con la versión anterior (formato 1)
// se reproducen igual con esta (física de antes).
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/features/replay/application/replay_driver.dart';
import 'package:saga_of_tower/features/replay/data/replay_codec.dart';
void main() {
  test('compatibilidad', () {
    const dir = String.fromEnvironment('DIR');
    var ok = 0, n = 0;
    for (final f in Directory(dir).listSync().whereType<File>().where((f) => f.path.endsWith('.sotr'))) {
      final r = ReplayCodec.decode(f.readAsBytesSync());
      final d = ReplayDriver(r, currentVersion: r.gameVersion);
      final c = d.runToEnd();
      n++;
      if ((d.matches ?? false)) ok++;
      print('v${r.gameVersion} ${f.uri.pathSegments.last} física ${r.rules.physics} ${(d.matches ?? false) ? 'IGUAL' : 'DISTINTO'} ($c / ${r.finalChecksum})');
    }
    print('$ok de $n iguales');
  });
}
