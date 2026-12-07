import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saga_of_tower/app/ui/pixel_ui.dart';
import 'package:saga_of_tower/features/combat/application/match_driver.dart';
import 'package:saga_of_tower/features/combat/domain/fighter_state.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/presentation/match_screen.dart';
import 'package:saga_of_tower/features/input/presentation/controls_screen.dart';
import 'package:saga_of_tower/features/menu/presentation/character_select.dart';
import 'package:saga_of_tower/features/menu/presentation/main_menu.dart';
import 'package:saga_of_tower/features/online/presentation/online_lobby.dart';
import 'package:saga_of_tower/features/replay/data/replay_store.dart';
import 'package:saga_of_tower/features/replay/presentation/replays_screen.dart';
import 'package:saga_of_tower/features/training/domain/dummy.dart';
import 'package:saga_of_tower/features/tutorial/application/tutorial_driver.dart';

/// Capturas de la interfaz sin abrir el juego (no es una prueba de CI):
/// menús, HUD y carteles a 1280×720 con las fuentes reales, en
/// build/shots/ui_*.png. `flutter test tool/ui_shots_test.dart`
/// (con `--dart-define=SHOT_SUFFIX=_antes` se guardan con sufijo).
void main() {
  const suffix = String.fromEnvironment('SHOT_SUFFIX');
  final out = Directory('build/shots')..createSync(recursive: true);

  Future<void> loadFonts() async {
    for (final (family, file) in Px.fontFiles) {
      final loader = FontLoader(family)..addFont(rootBundle.load(file));
      await loader.load();
    }
  }

  Future<void> shot(WidgetTester tester, String name) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('shot')));
    await tester.runAsync(() async {
      final img = await boundary.toImage(pixelRatio: 1);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      File('${out.path}/ui_$name$suffix.png')
          .writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  Future<void> show(WidgetTester tester, Widget home) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: Px.theme(),
        builder: Px.appBuilder,
        home: home,
      ),
    ));
    await tester.pump();
    await tester.pump();
  }

  /// Avanza la partida sin el InputHub (CPU contra CPU).
  void play(MatchDriver d, int frames) {
    final a = DummyBrain()..stance = DummyStance.cpu;
    final b = DummyBrain()..stance = DummyStance.cpu;
    for (var i = 0; i < frames; i++) {
      d.sim.step(d.state, a.cpuInput(d.state, 0), b.cpuInput(d.state, 1));
    }
  }

  testWidgets('capturas de la interfaz', (tester) async {
    await tester.runAsync(loadFonts);

    await show(tester, const MainMenuScreen());
    await shot(tester, '01_menu');

    await show(tester, const CharacterSelectScreen(mode: PlayMode.versusCpu));
    await shot(tester, '02_eleccion');

    await show(tester, const ControlsScreen());
    await shot(tester, '03_controles');

    final dir = Directory.systemTemp.createTempSync('sot_shots_');
    File('${dir.path}/2026-12-07_ejemplo.sotr').writeAsStringSync('x');
    await show(tester, ReplaysScreen(store: ReplayStore(dir)));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    await shot(tester, '04_replays');

    await show(tester, const OnlineLobbyScreen());
    await shot(tester, '05_en_linea');

    // Cuenta regresiva.
    var d = LocalDriver(training: false, c0: 0, c1: 1, cpu: true);
    play(d, 20);
    await show(tester, MatchScreen(key: UniqueKey(), driver: d));
    await shot(tester, '06_cuenta');

    // Partida en curso: vida perdida, medidor a medias y un combo.
    d = LocalDriver(training: false, c0: 0, c1: 1, cpu: true);
    play(d, 900);
    d.state.fighters[0].meter = FighterState.meterMax * 6 ~/ 10;
    d.state.fighters[1].meter = FighterState.meterMax;
    d.state.fighters[0].rounds = 1;
    d.state.clock = 60 * 8;
    await show(tester, MatchScreen(key: UniqueKey(), driver: d));
    await shot(tester, '07_partida');

    // Fin de round.
    d = LocalDriver(training: false, c0: 0, c1: 1, cpu: true);
    play(d, 400);
    d.state.fighters[1].hp = 0;
    d.state.phase = MatchPhase.roundEnd;
    d.state.phaseFrame = 40;
    d.state.roundWinner = 0;
    await show(tester, MatchScreen(key: UniqueKey(), driver: d));
    await shot(tester, '08_ko');

    // Pausa.
    d = LocalDriver(training: false, c0: 0, c1: 1, cpu: true);
    play(d, 300);
    await show(tester, MatchScreen(key: UniqueKey(), driver: d, startPaused: true));
    await shot(tester, '09_pausa');

    // Fin de la partida.
    d = LocalDriver(training: false, c0: 0, c1: 1, cpu: true);
    play(d, 300);
    d.state.phase = MatchPhase.gameOver;
    d.state.phaseFrame = 120;
    d.state.winner = 0;
    d.state.fighters[0].rounds = 2;
    await show(tester, MatchScreen(key: UniqueKey(), driver: d));
    await shot(tester, '10_resultado');

    // Entrenamiento.
    d = LocalDriver(training: true, c0: 0, c1: 1);
    play(d, 200);
    await show(tester, MatchScreen(key: UniqueKey(), driver: d));
    await shot(tester, '11_entrenamiento');

    // Tutorial.
    final tu = TutorialDriver(c0: 0, c1: 1);
    await show(tester, MatchScreen(key: UniqueKey(), driver: tu));
    await shot(tester, '12_tutorial');

    await tester.pumpWidget(const SizedBox());
    dir.deleteSync(recursive: true);
  });
}
