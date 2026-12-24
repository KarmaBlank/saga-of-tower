import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saga_of_tower/app/ui/pixel_ui.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/presentation/match_hud.dart';
import 'package:saga_of_tower/features/combat/presentation/match_renderer.dart';
import 'package:saga_of_tower/features/combat/presentation/match_screen.dart';
import 'package:saga_of_tower/features/replay/application/replay_video.dart';
import 'package:saga_of_tower/features/replay/data/replay_codec.dart';

/// Replays a video sin abrir el juego (no es una prueba de CI;
/// docs/specs/replays.md §8). 1920×1080 a 60 fps exactos, H.264 yuv420p,
/// con el audio de golpes del juego.
///
/// Un clip:
/// ```
/// flutter test tool/replay_video_test.dart --dart-define=REPLAY=x.sotr
///   --dart-define=FROM=600 --dart-define=TO=900 --dart-define=HUD=1
///   --dart-define=OUT=build/video/clip.mp4
/// ```
/// Varios: `--dart-define=JOBS=trabajos.json` con una lista de
/// `{"replay","from","to","hud","out","en"}`. `EN=true` (o `"en"`): HUD en
/// inglés (damage, FIGHT!, TIME!...).
/// `FFMPEG` cambia el ejecutable (por defecto, `ffmpeg` del PATH).
void main() {
  const jobsPath = String.fromEnvironment('JOBS');
  const ffmpeg = String.fromEnvironment('FFMPEG', defaultValue: 'ffmpeg');
  const english = bool.fromEnvironment('EN');

  testWidgets('replay a video', (tester) async {
    final jobs = <Map<String, dynamic>>[
      if (jobsPath.isNotEmpty)
        ...(jsonDecode(File(jobsPath).readAsStringSync()) as List)
            .cast<Map<String, dynamic>>()
      else
        {
          'replay': const String.fromEnvironment('REPLAY'),
          'from': const int.fromEnvironment('FROM'),
          'to': const int.fromEnvironment('TO', defaultValue: 1 << 30),
          'hud': const bool.fromEnvironment('HUD'),
          'out': const String.fromEnvironment('OUT', defaultValue: 'build/video/replay.mp4'),
        },
    ];
    if ((jobs.first['replay'] as String).isEmpty) {
      markTestSkipped('Falta --dart-define=REPLAY=... o JOBS=...');
      return;
    }
    await tester.runAsync(() async {
      for (final (family, file) in Px.fontFiles) {
        await (FontLoader(family)..addFont(rootBundle.load(file))).load();
      }
    });
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;

    for (final job in jobs) {
      final sw = Stopwatch()..start();
      final replay = ReplayCodec.decode(File(job['replay'] as String).readAsBytesSync());
      final video = ReplayVideo(replay, from: job['from'] as int, to: job['to'] as int);
      final hud = job['hud'] == true;
      final out = File(job['out'] as String)..parent.createSync(recursive: true);
      final wavFile = File('${out.path}.wav');
      final w = hud ? 1920 : 320, h = hud ? 1080 : 180;
      late Process proc;
      late Future<int> done;
      await tester.runAsync(() async {
        proc = await Process.start(ffmpeg, [
          '-y', '-loglevel', 'error',
          '-f', 'rawvideo', '-pix_fmt', 'rgba', '-s', '${w}x$h', '-r', '60', '-i', '-',
          '-vf', 'scale=1920:1080:flags=neighbor',
          '-c:v', 'libx264', '-preset', 'slow', '-crf', '14', '-pix_fmt', 'yuv420p',
          '-r', '60', '-movflags', '+faststart', '${out.path}.video.mp4',
        ]);
        proc.stderr.transform(utf8.decoder).listen(stderr.write);
        done = proc.exitCode;
      });
      final r = MatchRenderer();
      final audio = await video.run((s, sim, visible) async {
        final img = r.render(s, sim);
        if (!visible) {
          img.dispose();
          return;
        }
        if (!hud) {
          await tester.runAsync(() async {
            final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
            proc.stdin.add(data!.buffer.asUint8List());
            await proc.stdin.flush();
          });
          img.dispose();
          return;
        }
        await tester.pumpWidget(_frame(img, s, sim.rules, english: job['en'] == true || english));
        final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('frame')));
        await tester.runAsync(() async {
          final big = await boundary.toImage(pixelRatio: 1.5);
          final data = await big.toByteData(format: ui.ImageByteFormat.rawRgba);
          big.dispose();
          proc.stdin.add(data!.buffer.asUint8List());
          await proc.stdin.flush();
        });
        img.dispose();
      });
      await tester.runAsync(() async {
        await proc.stdin.close();
        final code = await done;
        if (code != 0) throw StateError('ffmpeg salió con $code');
        wavFile.writeAsBytesSync(ReplayVideo.wav(audio));
        final mux = await Process.run(ffmpeg, [
          '-y', '-loglevel', 'error', '-i', '${out.path}.video.mp4', '-i', wavFile.path,
          '-c:v', 'copy', '-c:a', 'aac', '-b:a', '192k', '-ar', '48000',
          '-movflags', '+faststart', out.path,
        ]);
        if (mux.exitCode != 0) throw StateError('ffmpeg (audio): ${mux.stderr}');
        File('${out.path}.video.mp4').deleteSync();
        wavFile.deleteSync();
      });
      // ignore: avoid_print
      print('${out.path}: ${video.frames} cuadros en ${sw.elapsed.inSeconds} s');
    }
  }, timeout: Timeout.none);
}

/// La partida como en pantalla: imagen ×4 (×6 al capturar a 1,5) con el
/// HUD, los carteles de combo y COUNTER y los de round; sin medidor de
/// súper (ni su ayuda), FPS ni línea de estado.
Widget _frame(ui.Image img, MatchState s, MatchRules rules, {bool english = false}) => RepaintBoundary(
      key: const ValueKey('frame'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: Px.theme(),
        home: ColoredBox(
          color: const Color(0xFF000000),
          child: Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _Pixels(img))),
            Positioned.fill(
              child: MatchHud(state: s, roundsToWin: rules.roundsToWin, training: false, showMeter: false,
                  callouts: (i) => matchCallouts(s, i, english: english)),
            ),
            if (s.phase == MatchPhase.countdown)
              RoundBanner.countdown(frame: s.phaseFrame, total: rules.countdownFrames, round: s.round, english: english),
            if (s.phase == MatchPhase.roundEnd) RoundBanner.roundEnd(s, english: english),
          ]),
        ),
      ),
    );

class _Pixels extends CustomPainter {
  _Pixels(this.img);
  final ui.Image img;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.none);

  @override
  bool shouldRepaint(_Pixels old) => true;
}
