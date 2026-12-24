import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saga_of_tower/app/ui/pixel_ui.dart';
import 'package:saga_of_tower/core/fixed/fx.dart';
import 'package:saga_of_tower/features/combat/domain/fighter_state.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/presentation/ko_cinematic.dart';
import 'package:saga_of_tower/features/combat/presentation/match_hud.dart';
import 'package:saga_of_tower/features/combat/presentation/match_renderer.dart';
import 'package:saga_of_tower/features/combat/presentation/match_screen.dart';
import 'package:saga_of_tower/features/replay/application/replay_video.dart';
import 'package:saga_of_tower/features/replay/data/replay_codec.dart';

/// PRUEBA «la torre» (rama visual/prueba; no es parte del juego): el K.O.
/// rompe el piso y los dos caen al piso de abajo, donde sigue el round
/// siguiente. La pelea es real (un replay); la rotura, la caída y el
/// aterrizaje son solo vista, armados por esta herramienta.
/// `flutter test tool/tower_clip_test.dart --dart-define=REPLAY=x.sotr
///   --dart-define=FROM=1545 --dart-define=TO=2100 --dart-define=OUT=...
///   --dart-define=FFMPEG=...` (el tramo tiene que tener un K.O. y el
/// comienzo del round siguiente). STILL=n: solo el cuadro n en PNG.
void main() {
  const replayPath = String.fromEnvironment('REPLAY');
  const from = int.fromEnvironment('FROM');
  const to = int.fromEnvironment('TO', defaultValue: 1 << 30);
  const outPath = String.fromEnvironment('OUT', defaultValue: 'build/video/torre.mp4');
  const ffmpeg = String.fromEnvironment('FFMPEG', defaultValue: 'ffmpeg');
  const still = int.fromEnvironment('STILL', defaultValue: -1);
  const W = 180, H = 320; // ×6 = 1080×1920

  testWidgets('torre', (tester) async {
    if (replayPath.isEmpty) {
      markTestSkipped('Falta REPLAY');
      return;
    }
    await tester.runAsync(() async {
      for (final (family, file) in Px.fontFiles) {
        await (FontLoader(family)..addFont(rootBundle.load(file))).load();
      }
    });
    const surface = Size(720, 1280);
    await tester.binding.setSurfaceSize(surface);
    tester.view.physicalSize = surface;
    tester.view.devicePixelRatio = 1;

    // 1) La pelea real: estados y audio de cada cuadro.
    final replay = ReplayCodec.decode(File(replayPath).readAsBytesSync());
    final video = ReplayVideo(replay, from: from, to: to);
    final states = <MatchState>[];
    late dynamic simRef;
    final audio = await video.run((s, sim, visible) async {
      simRef = sim;
      if (visible) states.add(s.copy());
    });
    final sim = simRef;
    final off = <int>[0];
    for (var i = 0; i < states.length; i++) {
      off.add(off.last + ReplayVideo.samplesFor(i));
    }
    final koI = states.indexWhere((s) => s.phase == MatchPhase.roundEnd && s.phaseFrame == 0);
    expect(koI, greaterThan(12), reason: 'el tramo no tiene un K.O.');
    final loser = states[koI].fighters[0].hp <= 0 ? 0 : 1;
    var landI = koI + 25;
    while (landI < states.length - 1 && !states[landI].fighters[loser].grounded) {
      landI++;
    }
    final r0 = states.indexWhere((s) => s.phase == MatchPhase.countdown, koI);
    expect(r0, greaterThan(0), reason: 'el tramo no llega al round siguiente');

    // 2) El plan, tick a tick.
    final shots = <_Shot>[];
    for (var i = 0; i < koI - 12; i++) {
      shots.add(_Shot(_Kind.roof, i, audio: i));
    }
    for (final (a, b, k) in [(-12, -5, 2), (-4, 12, 4), (13, 24, 2)]) {
      for (var d = a; d <= b; d++) {
        for (var j = 0; j < k; j++) {
          shots.add(_Shot(_Kind.roof, koI + d,
              zoom: d >= -4, flash: d == 0 || d == 1 ? 2 : (d == 2 ? 1 : 0),
              audio: j == 0 ? koI + d : -1));
        }
      }
    }
    for (var i = koI + 25; i <= landI; i++) {
      shots.add(_Shot(_Kind.roof, i, audio: i));
    }
    const impact = 34, fall = 84, land = 14;
    final impactAt = shots.length;
    for (var t = 0; t < impact; t++) {
      shots.add(_Shot(_Kind.crack, landI, t: t));
    }
    final fallAt = shots.length;
    for (var t = 0; t < fall; t++) {
      shots.add(_Shot(_Kind.fall, landI, t: t));
    }
    final landAt = shots.length;
    for (var t = 0; t < land; t++) {
      shots.add(_Shot(_Kind.land, r0, t: t));
    }
    for (var i = r0 + land; i < states.length; i++) {
      shots.add(_Shot(_Kind.library, i, audio: i));
    }

    // 3) Video.
    File(outPath).parent.createSync(recursive: true);
    late Process proc;
    late Future<int> done;
    if (still < 0) {
      await tester.runAsync(() async {
        proc = await Process.start(ffmpeg, [
          '-y', '-loglevel', 'error',
          '-f', 'rawvideo', '-pix_fmt', 'rgba', '-s', '1080x1920', '-r', '60', '-i', '-',
          '-c:v', 'libx264', '-preset', 'slow', '-crf', '16', '-pix_fmt', 'yuv420p',
          '-r', '60', '-movflags', '+faststart', '$outPath.video.mp4',
        ]);
        proc.stderr.transform(utf8.decoder).listen(stderr.write);
        done = proc.exitCode;
      });
    }
    final r = MatchRenderer(width: W, height: H);
    r.options.followKo = true;
    var focus = Offset.zero;
    final rnd = math.Random(3);
    final world = _World(rnd);
    final baseL = states[landI];
    final x0 = baseL.fighters[0].x / fx, x1 = baseL.fighters[1].x / fx;
    final hole = (math.min(x0, x1) - 34, math.max(x0, x1) + 34);
    final impactX = baseL.fighters[loser].x / fx;
    final rs = states[r0];
    final camEnd = Offset((rs.fighters[0].x + rs.fighters[1].x) / 2 / fx, 0);
    late Offset cam0;
    const drop = 300.0; // distancia entre pisos (px)

    for (var n = 0; n < shots.length; n++) {
      final sh = shots[n];
      final live = states[sh.i];
      ui.Image img;
      var hudState = live;
      String? label;
      var shake = Offset.zero;
      switch (sh.kind) {
        case _Kind.roof:
          r.options
            ..skin = 0
            ..camera = null
            ..drawStage = true
            ..drawFighters = true;
          img = r.render(live, sim);
          if (sh.zoom) {
            // El que cae, en la pantalla chica.
            final f = live.fighters[loser];
            final p = r.toScreen(f.x, f.y) - const Offset(0, 24);
            focus = n == 0 || !shots[n - 1].zoom ? p : Offset.lerp(focus, p, 0.25)!;
          }
          cam0 = r.cameraPos;
        case _Kind.crack:
          // Golpe contra el piso: grietas, polvo y temblor; se rompe al final.
          r.options
            ..skin = 0
            ..camera = cam0
            ..drawStage = true
            ..drawFighters = true;
          final held = live.copy()..frame = live.frame + sh.t;
          final base = r.render(held, sim);
          if (sh.t == 6) world.burst(impactX, 18);
          world.step();
          final k = sh.t < 6 ? 0.25 : math.min(1.0, 0.4 + (sh.t - 6) / 10);
          shake = sh.t >= 6 && sh.t < 18
              ? Offset((sh.t & 1) == 0 ? 2 : -2, (sh.t & 2) == 0 ? 1 : -1)
              : Offset.zero;
          img = _compose(W, H, (c) {
            c.drawImage(base, Offset.zero, Paint());
            _cracks(c, r, cam0, impactX, hole, k, 7);
            world.draw(c, r, cam0);
            if (sh.t == 6) {
              c.drawRect(Rect.fromLTWH(0, 0, W.toDouble(), H.toDouble()),
                  Paint()..color = const Color(0x88FFFFFF));
            }
          });
          base.dispose();
        case _Kind.fall:
          // Se rompió: escombros y los dos cayendo; la cámara baja con ellos.
          if (sh.t == 0) world.shatter(hole, impactX);
          world.step();
          final p = math.pow(sh.t / (fall - 1), 1.7).toDouble();
          final fake = live.copy()..frame = live.frame + impact + sh.t;
          for (var i = 0; i < 2; i++) {
            final f = fake.fighters[i];
            final lag = i == loser ? 0.0 : 0.06;
            final q = ((p - lag) / (1 - lag)).clamp(0.0, 1.0);
            final tx = rs.fighters[i].x;
            f
              ..grounded = false
              ..act = i == loser ? Act.tumble : Act.air
              ..tumble = i == loser
              ..actFrame = 20 + sh.t
              ..hitlag = 0
              ..vy = -6000
              ..vx = 0
              ..lvx = 0
              ..lvy = 0
              ..facing = rs.fighters[i].facing
              ..x = (live.fighters[i].x + (tx - live.fighters[i].x) * q).round()
              ..y = (live.fighters[i].y * (1 - q) - drop * q * fx).round();
          }
          final bump = math.sin(math.pi * p);
          final camY = cam0.dy * (1 - p) - drop * p - (H - 28 - H * 0.55) * bump;
          final cam = Offset(cam0.dx + (camEnd.dx - cam0.dx) * p, camY);
          r.options
            ..camera = cam
            ..drawFighters = false
            ..drawStage = true
            ..skin = 1;
          final lib = r.render(fake, sim);
          r.options
            ..camera = cam
            ..skin = 0;
          final roof = r.render(fake, sim);
          r.options
            ..drawStage = false
            ..drawFighters = true;
          final figs = r.render(fake, sim);
          r.options
            ..drawStage = true
            ..skin = 0;
          final floorY = (r.groundY + cam.dy).roundToDouble();
          img = _compose(W, H, (c) {
            c.drawRect(Rect.fromLTWH(0, 0, W.toDouble(), H.toDouble()),
                Paint()..color = const Color(0xFF120A08));
            c.drawImage(lib, Offset.zero, Paint());
            c.save();
            c.clipRect(Rect.fromLTRB(0, 0, W.toDouble(), floorY));
            c.drawImage(roof, Offset.zero, Paint());
            c.restore();
            _slab(c, r, cam, floorY, hole);
            world.draw(c, r, cam);
            c.drawImage(figs, Offset.zero, Paint());
          });
          lib.dispose();
          roof.dispose();
          figs.dispose();
          hudState = live;
        case _Kind.land:
          // Caen en el piso de abajo: la biblioteca, donde empieza el round.
          if (sh.t == 0) world.landDust([rs.fighters[0].x / fx, rs.fighters[1].x / fx], -drop);
          world.step();
          final fake = rs.copy()..frame = rs.frame - land + sh.t;
          for (final f in fake.fighters) {
            f
              ..act = Act.land
              ..actFrame = sh.t
              ..grounded = true;
          }
          r.options
            ..skin = 1
            ..camera = camEnd
            ..drawStage = true
            ..drawFighters = true;
          final base = r.render(fake, sim);
          shake = sh.t < 6 ? Offset(0, (sh.t & 1) == 0 ? 2 : -1) : Offset.zero;
          img = _compose(W, H, (c) {
            c.drawImage(base, Offset.zero, Paint());
            world.draw(c, r, camEnd.translate(0, -drop));
          });
          base.dispose();
          hudState = fake;
          label = 'FLOOR 2: THE LIBRARY';
        case _Kind.library:
          r.options
            ..skin = 1
            ..camera = null
            ..drawStage = true
            ..drawFighters = true;
          img = r.render(live, sim);
          if (sh.i - r0 < 60) label = 'FLOOR 2: THE LIBRARY';
      }
      if (still >= 0 && n != still) {
        img.dispose();
        continue;
      }
      final shot = KoShot(hudState, zoom: sh.zoom, flash: sh.flash, replay: sh.kind != _Kind.library);
      await tester.pumpWidget(_frame(img, shot, focus, sim.rules, label: label, shake: shake,
          koBanner: sh.kind == _Kind.crack && sh.t >= 8));
      final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('frame')));
      await tester.runAsync(() async {
        final big = await boundary.toImage(pixelRatio: 1.5);
        if (still >= 0) {
          final png = await big.toByteData(format: ui.ImageByteFormat.png);
          File(outPath).writeAsBytesSync(png!.buffer.asUint8List());
        } else {
          final data = await big.toByteData(format: ui.ImageByteFormat.rawRgba);
          proc.stdin.add(data!.buffer.asUint8List());
          await proc.stdin.flush();
        }
        big.dispose();
      });
      img.dispose();
    }
    if (still >= 0) return;

    // 4) Audio: el del juego donde la pelea es real; rotura, caída y
    // aterrizaje sintetizados.
    const rate = ReplayVideo.rate;
    const tick = rate ~/ 60;
    final mix = Float64List(shots.length * tick + rate * 2);
    for (var n = 0; n < shots.length; n++) {
      final a = shots[n].audio;
      if (a < 0) continue;
      for (var k = 0; k < tick && off[a] + k < audio.length; k++) {
        mix[n * tick + k] += audio[off[a] + k] / 32768;
      }
    }
    void add(int at, Float64List s) {
      for (var k = 0; k < s.length && at + k < mix.length; k++) {
        mix[at + k] += s[k];
      }
    }
    final sfx = math.Random(9);
    add((impactAt + 6) * tick, _crash(rate, sfx));
    add(fallAt * tick, _whoosh(rate, fall / 60 + 0.2, sfx));
    add(landAt * tick, _thump(rate, sfx));
    final pcm = Int16List(shots.length * tick);
    for (var k = 0; k < pcm.length; k++) {
      pcm[k] = (mix[k].clamp(-1.0, 1.0) * 32767).round();
    }
    await tester.runAsync(() async {
      await proc.stdin.close();
      if (await done != 0) throw StateError('ffmpeg');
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
    // ignore: avoid_print
    print('impacto en $impactAt, caída en $fallAt; $outPath: ${shots.length} cuadros (${(shots.length / 60).toStringAsFixed(1)} s)');
  }, timeout: Timeout.none);
}

enum _Kind { roof, crack, fall, land, library }

class _Shot {
  _Shot(this.kind, this.i, {this.zoom = false, this.flash = 0, this.audio = -1, this.t = 0});
  final _Kind kind;
  final int i, flash, audio, t;
  final bool zoom;
}

ui.Image _compose(int w, int h, void Function(Canvas c) draw) {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
  draw(c);
  final pic = rec.endRecording();
  final img = pic.toImageSync(w, h);
  pic.dispose();
  return img;
}

Paint _px(Color c) => Paint()
  ..color = c
  ..isAntiAlias = false;

Offset _scr(MatchRenderer r, Offset cam, double wx, double wy) =>
    Offset(r.width / 2 + wx - cam.dx, r.groundY - wy + cam.dy);

/// Grietas en la cara del piso que salen del punto del golpe.
void _cracks(Canvas c, MatchRenderer r, Offset cam, double ix, (double, double) hole, double k,
    int seed) {
  final rnd = math.Random(seed);
  final ink = Paint()
    ..color = const Color(0xFF0A0812)
    ..strokeWidth = 1
    ..isAntiAlias = false
    ..style = PaintingStyle.stroke;
  for (var b = 0; b < 7; b++) {
    final dir = b.isEven ? 1.0 : -1.0;
    final reach = (dir > 0 ? hole.$2 - ix : ix - hole.$1) * k * (0.6 + rnd.nextDouble() * 0.4);
    var p = _scr(r, cam, ix, 0);
    final path = Path()..moveTo(p.dx, p.dy);
    var gone = 0.0;
    while (gone < reach) {
      final step = 3 + rnd.nextDouble() * 5;
      gone += step;
      p = p.translate(dir * step, (rnd.nextDouble() * 4 - 1).roundToDouble());
      if (p.dy < _scr(r, cam, 0, 0).dy) p = Offset(p.dx, _scr(r, cam, 0, 0).dy + 1);
      path.lineTo(p.dx.roundToDouble(), p.dy.roundToDouble());
    }
    c.drawPath(path, ink);
  }
}

/// La losa rota: la cara del piso con un hueco dentado sobre [hole].
void _slab(Canvas c, MatchRenderer r, Offset cam, double floorY, (double, double) hole) {
  final l = _scr(r, cam, hole.$1, 0).dx, rr = _scr(r, cam, hole.$2, 0).dx;
  const t = 18.0;
  for (final (a, b) in [(-1000.0, l), (rr, 2000.0)]) {
    c.drawRect(Rect.fromLTRB(a, floorY, b, floorY + t), _px(const Color(0xFF2A2542)));
    c.drawRect(Rect.fromLTRB(a, floorY, b, floorY + 1), _px(const Color(0xFF8A82A8)));
    c.drawRect(Rect.fromLTRB(a, floorY + t - 3, b, floorY + t), _px(const Color(0xFF15111F)));
  }
  // Bordes dentados del hueco.
  final rnd = math.Random(4);
  for (var y = 0.0; y < t; y += 3) {
    c.drawRect(Rect.fromLTWH(l, floorY + y, 2.0 + rnd.nextInt(5), 3), _px(const Color(0xFF2A2542)));
    final w = 2.0 + rnd.nextInt(5);
    c.drawRect(Rect.fromLTWH(rr - w, floorY + y, w, 3), _px(const Color(0xFF2A2542)));
  }
}

/// Escombros y polvo (coordenadas del mundo de la azotea).
class _World {
  _World(this.rnd);
  final math.Random rnd;
  final List<List<double>> rocks = []; // x, y, vx, vy, size, color
  final List<List<double>> dust = []; // x, y, r, life, maxLife

  static const _colors = [Color(0xFF433C63), Color(0xFF332D4C), Color(0xFF2A2542), Color(0xFF8A82A8)];

  void burst(double x, int n) {
    for (var k = 0; k < n; k++) {
      dust.add([x + rnd.nextDouble() * 40 - 20, rnd.nextDouble() * 4, 3 + rnd.nextDouble() * 4,
          0, 26 + rnd.nextDouble() * 20]);
    }
  }

  void shatter((double, double) hole, double ix) {
    for (var x = hole.$1; x < hole.$2; x += 3) {
      rocks.add([x, -rnd.nextDouble() * 16, (x - ix) * 0.025 + rnd.nextDouble() - 0.5,
          1.5 + rnd.nextDouble() * 2.2, 2.0 + rnd.nextInt(5), rnd.nextInt(_colors.length).toDouble()]);
    }
    for (var k = 0; k < 24; k++) {
      final x = hole.$1 + rnd.nextDouble() * (hole.$2 - hole.$1);
      dust.add([x, rnd.nextDouble() * 6, 4 + rnd.nextDouble() * 5, 0, 30 + rnd.nextDouble() * 30]);
    }
  }

  void landDust(List<double> xs, double y) {
    for (final x in xs) {
      for (var k = 0; k < 8; k++) {
        dust.add([x + rnd.nextDouble() * 30 - 15, y + rnd.nextDouble() * 3, 3 + rnd.nextDouble() * 3,
            0, 20 + rnd.nextDouble() * 14]);
      }
    }
  }

  void step() {
    for (final p in rocks) {
      p[0] += p[2];
      p[1] += p[3];
      p[3] -= 0.16; // gravedad (px por tick²), un poco menos que la caída
    }
    for (final d in dust) {
      d[3] += 1;
      d[2] += 0.25;
      d[1] += 0.15;
    }
    dust.removeWhere((d) => d[3] > d[4]);
  }

  void draw(Canvas c, MatchRenderer r, Offset cam) {
    for (final d in dust) {
      final p = _scr(r, cam, d[0], d[1]);
      final a = (1 - d[3] / d[4]) * 0.55;
      c.drawCircle(p, d[2].roundToDouble(), _px(Color.fromRGBO(150, 140, 170, a)));
    }
    for (final p in rocks) {
      final q = _scr(r, cam, p[0], p[1]);
      c.drawRect(Rect.fromLTWH(q.dx.roundToDouble(), q.dy.roundToDouble(), p[4], p[4] * 0.7),
          _px(_colors[p[5].toInt()]));
    }
  }
}

Float64List _crash(int rate, math.Random rnd) {
  final n = (rate * 1.1).round();
  final out = Float64List(n);
  var lp = 0.0;
  for (var k = 0; k < n; k++) {
    final t = k / rate;
    lp += (rnd.nextDouble() * 2 - 1 - lp) * 0.18;
    final thump = math.sin(2 * math.pi * 52 * t) * math.exp(-t / 0.18);
    final rumble = lp * math.exp(-t / 0.4) * 1.6;
    final crackle = rnd.nextDouble() < 0.004 * math.exp(-t / 0.5) ? (rnd.nextDouble() - 0.5) * 1.2 : 0.0;
    out[k] = (thump * 0.75 + rumble * 0.6 + crackle) * 0.8;
  }
  return out;
}

Float64List _whoosh(int rate, double secs, math.Random rnd) {
  final n = (rate * secs).round();
  final out = Float64List(n);
  var a = 0.0, b = 0.0;
  for (var k = 0; k < n; k++) {
    final p = k / n;
    final cut = 0.03 + 0.12 * p;
    a += (rnd.nextDouble() * 2 - 1 - a) * cut;
    b += (a - b) * cut;
    out[k] = (a - b) * math.sin(math.pi * p) * 0.9;
  }
  return out;
}

Float64List _thump(int rate, math.Random rnd) {
  final n = (rate * 0.45).round();
  final out = Float64List(n);
  var lp = 0.0;
  for (var k = 0; k < n; k++) {
    final t = k / rate;
    lp += (rnd.nextDouble() * 2 - 1 - lp) * 0.25;
    out[k] = (math.sin(2 * math.pi * 68 * t) * math.exp(-t / 0.09) * 0.8 +
            lp * math.exp(-t / 0.12) * 0.5) *
        0.85;
  }
  return out;
}

Widget _frame(ui.Image img, KoShot shot, Offset focus, MatchRules rules,
    {String? label, Offset shake = Offset.zero, bool koBanner = false}) {
  final s = shot.state;
  return RepaintBoundary(
    key: const ValueKey('frame'),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: Px.theme(),
      home: ColoredBox(
        color: const Color(0xFF000000),
        child: Stack(children: [
          Positioned.fill(
            child: Transform.translate(
              offset: shake * 4,
              child: CustomPaint(painter: _Pixels(img, shot, focus)),
            ),
          ),
          if (shot.flash == 0)
            Positioned.fill(
              child: MatchHud(state: s, roundsToWin: rules.roundsToWin, training: false,
                  showMeter: false, callouts: (i) => matchCallouts(s, i, english: true)),
            ),
          if (koBanner) RoundBanner.roundEnd(s, english: true),
          if (s.phase == MatchPhase.countdown && !shot.replay)
            RoundBanner.countdown(frame: s.phaseFrame, total: rules.countdownFrames,
                round: s.round, english: true),
          if (label != null)
            Positioned(
              left: 0, right: 0, bottom: 150,
              child: Column(children: [
                Text(label.split(': ').first,
                    style: Px.t(56, Px.gold).copyWith(shadows: Px.outline(4))),
                Text(label.split(': ').last,
                    style: Px.t(28, Px.title).copyWith(shadows: Px.outline(3))),
              ]),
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
