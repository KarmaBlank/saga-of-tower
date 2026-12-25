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
import 'package:saga_of_tower/features/audio/data/floor_sfx.dart';
import 'package:saga_of_tower/features/audio/data/hit_sfx.dart';
import 'package:saga_of_tower/features/combat/presentation/floor_break.dart';
import 'package:saga_of_tower/features/combat/presentation/ko_cinematic.dart';
import 'package:saga_of_tower/features/combat/presentation/match_hud.dart';
import 'package:saga_of_tower/features/combat/presentation/match_renderer.dart';
import 'package:saga_of_tower/features/combat/presentation/match_screen.dart';
import 'package:saga_of_tower/features/replay/application/replay_video.dart';
import 'package:saga_of_tower/features/replay/data/replay_codec.dart';

/// Clip vertical para redes (1080×1920, 60 fps): un tramo de replay con la
/// misma vista que el juego (color por personaje, cámara del K.O.), la
/// cámara siguiendo al que cae tras el K.O. y textos en inglés.
/// `flutter test tool/vertical_clip_test.dart --dart-define=REPLAY=x.sotr
///   --dart-define=FROM=600 --dart-define=TO=900
///   --dart-define=OUT=build/video/v.mp4 --dart-define=FFMPEG=...`
/// MODE=hoy: el clip 16:9 de siempre con franjas (para comparar).
/// ES=true: textos en español. STILL=n: guarda solo el cuadro n en PNG.
void main() {
  const replayPath = String.fromEnvironment('REPLAY');
  const from = int.fromEnvironment('FROM');
  const to = int.fromEnvironment('TO', defaultValue: 1 << 30);
  const mode = String.fromEnvironment('MODE', defaultValue: 'vertical');
  const outPath = String.fromEnvironment('OUT', defaultValue: 'build/video/vertical.mp4');
  const ffmpeg = String.fromEnvironment('FFMPEG', defaultValue: 'ffmpeg');
  const still = int.fromEnvironment('STILL', defaultValue: -1);
  const spanish = bool.fromEnvironment('ES');
  // Repetición en cámara lenta (otro tramo, para pegar después): cada
  // cuadro SLOW veces, sin cámara del K.O. y con un rótulo.
  const slow = int.fromEnvironment('SLOW', defaultValue: 1);
  const label = String.fromEnvironment('LABEL');
  // Ancho de la imagen chica en vertical: 135 (×8, muñecos grandes) o 216
  // (×5: entran los dos al empezar el round, a 160 px uno del otro).
  const vw = int.fromEnvironment('VW', defaultValue: 135);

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
    // juego: 16:9 como se ve en el juego (color por personaje y cámara
    // del K.O.), sin franjas.
    final game = mode == 'juego';
    final vertical = mode != 'hoy' && !game;
    final surface = vertical ? const Size(720, 1280) : const Size(1280, 720);
    await tester.binding.setSurfaceSize(surface);
    tester.view.physicalSize = surface;
    tester.view.devicePixelRatio = 1;

    final replay = ReplayCodec.decode(File(replayPath).readAsBytesSync());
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
          '-vf', vertical || game ? 'null' : 'scale=1080:608:flags=neighbor,pad=1080:1920:0:656:black',
          '-c:v', 'libx264', '-preset', 'slow', '-crf', '16', '-pix_fmt', 'yuv420p',
          '-r', '60', '-movflags', '+faststart', '$outPath.video.mp4',
        ]);
        proc.stderr.transform(utf8.decoder).listen(stderr.write);
        done = proc.exitCode;
      });
    }
    final r = vertical ? MatchRenderer(width: vw, height: vw * 16 ~/ 9) : MatchRenderer();
    r.options
      ..identity = vertical || game
      ..followKo = vertical;
    final ko = KoCinematic(legacy: const bool.fromEnvironment('OLD'));
    final tower = FloorBreak();
    final floorSfx = <(int, FloorSfx)>[];
    // Golpes: suenan en el cuadro que se VE (en la cámara del K.O., cuando
    // se ve el impacto), como en el juego.
    final hitSfx = <(int, SfxKey)>[];
    final seenHit = [-1000, -1000], seenParry = [-1000, -1000], seenWall = [-1000, -1000], seenRound = [-1];
    var n = -1;
    var focus = Offset.zero;
    final audio = await video.run(audio: false, (live, sim, visible) async {
      // Física de combo de prueba desde un cuadro (docs/specs/combate.md).
      const phys = int.fromEnvironment('PHYS');
      if (phys != 0 && live.frame >= const int.fromEnvironment('PHYS_FROM')) {
        live.physics = phys;
      }
      ko.record(live);
      final shot = (vertical || game) && slow == 1 ? ko.next(live, live.frame) : KoShot(live);
      final floor = (vertical || game) && slow == 1
          ? tower.next(live, live.frame, sim.rules, waiting: shot.replay)
          : null;
      r
        ..timeScale = shot.timeScale
        ..sub = shot.sub
        ..options.motion = !const bool.fromEnvironment('OLD');
      final img = r.render(floor?.state ?? shot.state, sim, floor: floor);
      // OLD: como sonaba antes (en el cuadro simulado, no en el que se ve).
      HitSfx.detect(const bool.fromEnvironment('OLD') ? live : shot.state,
          seenHit, seenParry, seenWall: seenWall, seenRound: seenRound, (k) {
        if (visible) {
          hitSfx.add((n + 1, k));
          // ignore: avoid_print
          print('SFX ${k.kind.name} en el cuadro ${n + 1}');
        }
      });
      if (visible && shot.flash == 2) {
        // ignore: avoid_print
        print('IMPACTO K.O. en el cuadro ${n + 1}');
      }
      if (visible) {
        for (final e in floor?.events ?? const <FloorSfx>[]) {
          // ignore: avoid_print
          print('TORRE ${e.name} en el cuadro ${n + 1}');
        }
      }
      if (visible && floor != null) {
        for (final e in floor.events) {
          floorSfx.add((n + 1, e));
        }
      }
      if (shot.zoom) focus = ko.focus(r, shot.state);
      if (!visible) {
        img.dispose();
        return;
      }
      n++;
      if (still >= 0 && n != still) {
        img.dispose();
        return;
      }
      final falling = floor != null && floor.mode == FloorMode.fall && floor.follow;
      await tester.pumpWidget(_frame(img, shot, focus, sim.rules,
          english: !spanish, label: label, falling: falling));
      final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('frame')));
      await tester.runAsync(() async {
        final big = await boundary.toImage(pixelRatio: 1.5);
        if (still >= 0) {
          final png = await big.toByteData(format: ui.ImageByteFormat.png);
          File(outPath).writeAsBytesSync(png!.buffer.asUint8List());
        } else {
          final data = await big.toByteData(format: ui.ImageByteFormat.rawRgba);
          for (var k = 0; k < slow; k++) {
            proc.stdin.add(data!.buffer.asUint8List());
          }
          await proc.stdin.flush();
        }
        big.dispose();
      });
      img.dispose();
    });
    if (still < 0) {
      await tester.runAsync(() async {
        await proc.stdin.close();
        if (await done != 0) throw StateError('ffmpeg');
        // Sonidos de la torre, en su cuadro.
        final mix = Int16List.fromList(audio);
        void add(int frame, Float32List smp, double gain) {
          final at = frame * ReplayVideo.rate ~/ 60;
          for (var k = 0; k < smp.length && at + k < mix.length; k++) {
            mix[at + k] = (mix[at + k] + smp[k] * gain).round().clamp(-32768, 32767);
          }
        }
        for (final (frame, k) in hitSfx) {
          add(frame, HitSfx.samples(k), 32767);
        }
        for (final (frame, e) in floorSfx) {
          add(frame, FloorSfxPlayer.samples(e), 26000);
        }
        var pcm = mix;
        // Cámara lenta: cada cuadro de audio seguido de silencio.
        if (slow > 1) {
          final b = BytesBuilder();
          var ai = 0;
          for (var f = 0; ai < audio.length; f++) {
            final c = ReplayVideo.samplesFor(f);
            final end = (ai + c).clamp(0, audio.length);
            b.add(Uint8List.sublistView(audio, ai, end));
            b.add(Uint8List((end - ai) * 2 * (slow - 1)));
            ai = end;
          }
          pcm = Int16List.sublistView(b.toBytes());
        }
        final wav = File('$outPath.wav')..writeAsBytesSync(ReplayVideo.wav(pcm));
        final mux = await Process.run(ffmpeg, [
          '-y', '-loglevel', 'error', '-i', '$outPath.video.mp4', '-i', wav.path,
          '-c:v', 'copy', '-c:a', 'aac', '-b:a', '192k', '-ar', '48000',
          '-shortest', '-movflags', '+faststart', outPath,
        ]);
        if (mux.exitCode != 0) throw StateError('mux: ${mux.stderr}');
        File('$outPath.video.mp4').deleteSync();
        wav.deleteSync();
      });
    }
    // ignore: avoid_print
    print('$outPath ($mode)');
  }, timeout: Timeout.none);
}

Widget _frame(ui.Image img, KoShot shot, Offset focus, MatchRules rules,
    {required bool english, String label = '', bool falling = false}) {
  final s = shot.state;
  return RepaintBoundary(
    key: const ValueKey('frame'),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: Px.theme(),
      home: ColoredBox(
        color: const Color(0xFF000000),
        child: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: _Pixels(img, shot, focus))),
          if (shot.flash == 0)
            Positioned.fill(
              child: MatchHud(state: s, roundsToWin: rules.roundsToWin, training: false,
                  showMeter: false, callouts: (i) => matchCallouts(s, i, english: english)),
            ),
          if (s.phase == MatchPhase.countdown && !falling)
            RoundBanner.countdown(frame: s.phaseFrame, total: rules.countdownFrames,
                round: s.round, english: english),
          if (s.phase == MatchPhase.roundEnd && !shot.replay && label.isEmpty && !falling)
            RoundBanner.roundEnd(s, english: english),
          if (label.isNotEmpty)
            Positioned(
              left: 0, right: 0, bottom: 120,
              child: Center(child: Text(label,
                  style: Px.t(48, Px.gold).copyWith(shadows: Px.outline(4)))),
            ),
        ]),
      ),
    ),
  );
}

class _Pixels extends CustomPainter {
  _Pixels(this.img, this.shot, this.focus);
  final ui.Image img;
  final KoShot shot;
  final Offset focus;

  @override
  void paint(Canvas canvas, Size size) => KoCinematic.paint(canvas, size, img, shot, focus);

  @override
  bool shouldRepaint(_Pixels old) => true;
}
