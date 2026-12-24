import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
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
import 'package:saga_of_tower/features/replay/domain/replay.dart';

/// PRUEBA VISUAL para redes (rama visual/prueba; no es parte del juego).
/// Un tramo de replay a video vertical 1080×1920.
/// MODE: hoy (el video de siempre con franjas), a (cámara vertical +
/// impacto en el KO), b (identidad: color por personaje y contorno), ab.
/// `flutter test tool/vertical_clip_test.dart --dart-define=REPLAY=x.sotr
///   --dart-define=FROM=600 --dart-define=TO=900 --dart-define=MODE=ab
///   --dart-define=OUT=build/video/v.mp4 --dart-define=FFMPEG=...`
/// STILL=n: en vez de video, guarda el cuadro n (relativo a FROM) en PNG.
void main() {
  const replayPath = String.fromEnvironment('REPLAY');
  const from = int.fromEnvironment('FROM');
  const to = int.fromEnvironment('TO', defaultValue: 1 << 30);
  const mode = String.fromEnvironment('MODE', defaultValue: 'ab');
  const outPath = String.fromEnvironment('OUT', defaultValue: 'build/video/vertical.mp4');
  const ffmpeg = String.fromEnvironment('FFMPEG', defaultValue: 'ffmpeg');
  const still = int.fromEnvironment('STILL', defaultValue: -1);

  testWidgets('clip vertical', (tester) async {
    if (replayPath.isEmpty) {
      markTestSkipped('Falta REPLAY');
      return;
    }
    await tester.runAsync(() async {
      for (final (family, file) in Px.fontFiles) {
        await (FontLoader(family)..addFont(rootBundle.load(file))).load();
      }
    });
    final vertical = mode != 'hoy';
    final impact = mode.contains('a') && mode != 'hoy';
    final surface = vertical ? const Size(720, 1280) : const Size(1280, 720);
    await tester.binding.setSurfaceSize(surface);
    tester.view.physicalSize = surface;
    tester.view.devicePixelRatio = 1;

    final replay = ReplayCodec.decode(File(replayPath).readAsBytesSync());
    final kos = _koFrames(replay);
    final video = ReplayVideo(replay, from: from, to: to);
    File(outPath).parent.createSync(recursive: true);
    final w = vertical ? 1080 : 1920, h = vertical ? 1920 : 1080;
    late Process proc;
    late Future<int> done;
    if (still < 0) {
      await tester.runAsync(() async {
        proc = await Process.start(ffmpeg, [
          '-y', '-loglevel', 'error',
          '-f', 'rawvideo', '-pix_fmt', 'rgba', '-s', '${w}x$h', '-r', '60', '-i', '-',
          '-vf', vertical
              ? 'null'
              : 'scale=1080:608:flags=neighbor,pad=1080:1920:0:656:black',
          '-c:v', 'libx264', '-preset', 'slow', '-crf', '16', '-pix_fmt', 'yuv420p',
          '-r', '60', '-movflags', '+faststart', '$outPath.video.mp4',
        ]);
        proc.stderr.transform(utf8.decoder).listen(stderr.write);
        done = proc.exitCode;
      });
    }
    final r = vertical ? MatchRenderer(width: 135, height: 240) : MatchRenderer();
    r.options.identity = mode.contains('b');
    final repeats = <int>[];
    var n = -1;
    var focus = const Offset(67, 150);
    await video.run((s, sim, visible) async {
      final img = r.render(s, sim);
      if (!visible) {
        img.dispose();
        return;
      }
      n++;
      if (still >= 0 && n != still) {
        img.dispose();
        return;
      }
      // Impacto del KO: cámara lenta, acercamiento y cuadro de impacto.
      var repeat = 1, zoom = false, flash = 0;
      if (impact) {
        for (final k in kos) {
          final d = s.frame - k;
          if (d >= -20 && d <= 40) repeat = d >= -6 && d <= 24 ? 4 : 2;
          if (d >= -6 && d <= 40) zoom = true;
          if (d == 0 || d == 1) flash = 2; // negativo
          if (d == 2) flash = 1; // blanco
        }
        final v = s.fighters[0].hp <= s.fighters[1].hp ? 0 : 1;
        final p = r.toScreen(s.fighters[v].x, s.fighters[v].y) - const Offset(0, 24);
        focus = Offset.lerp(focus, p, 0.25)!;
      }
      await tester.pumpWidget(_frame(img, s, sim.rules,
          zoom: zoom ? focus : null, flash: flash, vertical: vertical));
      final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('frame')));
      await tester.runAsync(() async {
        final big = await boundary.toImage(pixelRatio: 1.5);
        if (still >= 0) {
          final png = await big.toByteData(format: ui.ImageByteFormat.png);
          File(outPath).writeAsBytesSync(png!.buffer.asUint8List());
          big.dispose();
          return;
        }
        final data = await big.toByteData(format: ui.ImageByteFormat.rawRgba);
        big.dispose();
        final bytes = data!.buffer.asUint8List();
        for (var k = 0; k < repeat; k++) {
          proc.stdin.add(bytes);
        }
        await proc.stdin.flush();
      });
      img.dispose();
      repeats.add(repeat);
    }, audio: true).then((audio) async {
      if (still >= 0) return;
      // Audio: el cuadro normal y silencio en sus repeticiones (cámara lenta).
      final outPcm = <int>[];
      var ai = 0;
      for (var f = 0; f < repeats.length; f++) {
        final chunk = ReplayVideo.samplesFor(f);
        final end = (ai + chunk).clamp(0, audio.length);
        outPcm.addAll(audio.sublist(ai.clamp(0, audio.length), end));
        ai += chunk;
        for (var k = 1; k < repeats[f]; k++) {
          outPcm.addAll(List.filled(chunk, 0));
        }
      }
      await tester.runAsync(() async {
        await proc.stdin.close();
        if (await done != 0) throw StateError('ffmpeg');
        final wav = File('$outPath.wav')
          ..writeAsBytesSync(ReplayVideo.wav(Int16List.fromList(outPcm)));
        final mux = await Process.run(ffmpeg, [
          '-y', '-loglevel', 'error', '-i', '$outPath.video.mp4', '-i', wav.path,
          '-c:v', 'copy', '-c:a', 'aac', '-b:a', '192k', '-ar', '48000',
          '-shortest', '-movflags', '+faststart', outPath,
        ]);
        if (mux.exitCode != 0) throw StateError('mux: ${mux.stderr}');
        File('$outPath.video.mp4').deleteSync();
        wav.deleteSync();
      });
    });
    // ignore: avoid_print
    print('$outPath ($mode)');
  }, timeout: Timeout.none);
}

/// Cuadros (s.frame) en que la vida de alguien llega a 0.
List<int> _koFrames(Replay r) {
  final sim = r.newSimulation();
  final s = MatchState();
  r.resetState(sim, s);
  final out = <int>[];
  for (var n = 0; n < r.frames; n++) {
    final hp = [s.fighters[0].hp, s.fighters[1].hp];
    sim.step(s, r.inputs0[n], r.inputs1[n]);
    for (var i = 0; i < 2; i++) {
      if (hp[i] > 0 && s.fighters[i].hp == 0) out.add(s.frame);
    }
  }
  return out;
}

Widget _frame(ui.Image img, MatchState s, MatchRules rules,
        {Offset? zoom, int flash = 0, bool vertical = false}) =>
    RepaintBoundary(
      key: const ValueKey('frame'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: Px.theme(),
        home: ColoredBox(
          color: const Color(0xFF000000),
          child: Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _Pixels(img, zoom, flash))),
            if (flash == 0)
              Positioned.fill(
                child: MatchHud(state: s, roundsToWin: rules.roundsToWin, training: false,
                    showMeter: false, callouts: (i) => matchCallouts(s, i)),
              ),
            if (s.phase == MatchPhase.countdown)
              RoundBanner.countdown(frame: s.phaseFrame, total: rules.countdownFrames, round: s.round),
            if (s.phase == MatchPhase.roundEnd && flash == 0) RoundBanner.roundEnd(s),
          ]),
        ),
      ),
    );

class _Pixels extends CustomPainter {
  _Pixels(this.img, this.zoom, this.flash);
  final ui.Image img;
  final Offset? zoom;
  final int flash;

  @override
  void paint(Canvas canvas, Size size) {
    var src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
    if (zoom != null) {
      // Acercamiento ×1,5 (en la salida, ×12 exacto) centrado en el que cae.
      final cw = img.width / 1.5, chh = img.height / 1.5;
      final l = (zoom!.dx - cw / 2).clamp(0.0, img.width - cw).roundToDouble();
      final t = (zoom!.dy - chh / 2).clamp(0.0, img.height - chh).roundToDouble();
      src = Rect.fromLTWH(l, t, cw, chh);
    }
    final paint = Paint()..filterQuality = FilterQuality.none;
    if (flash == 2) {
      // Cuadro de impacto: negativo en blanco y negro.
      paint.colorFilter = const ColorFilter.matrix([
        -0.6, -1.2, -0.2, 0, 255,
        -0.6, -1.2, -0.2, 0, 255,
        -0.6, -1.2, -0.2, 0, 255,
        0, 0, 0, 1, 0,
      ]);
    }
    canvas.drawImageRect(img, src, Offset.zero & size, paint);
    if (flash == 1) {
      canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xCCFFFFFF));
    }
  }

  @override
  bool shouldRepaint(_Pixels old) => true;
}
