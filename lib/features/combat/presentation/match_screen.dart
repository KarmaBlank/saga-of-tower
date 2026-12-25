import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../app/ui/pixel_ui.dart';
import '../../audio/data/hit_sfx.dart';
import '../../input/data/input_hub.dart';
import '../../online/application/rollback_drivers.dart';
import '../../replay/application/replay_driver.dart';
import '../../training/domain/dummy.dart';
import '../../training/presentation/training_overlay.dart';
import '../../tutorial/application/tutorial_driver.dart';
import '../../tutorial/presentation/tutorial_overlay.dart';
import '../application/match_driver.dart';
import '../domain/combo_physics.dart';
import '../domain/fighter_state.dart';
import '../domain/match_state.dart';
import '../domain/roster.dart';
import 'match_hud.dart';
import '../../audio/data/floor_sfx.dart';
import 'floor_break.dart';
import 'ko_cinematic.dart';
import 'match_renderer.dart';

/// Pantalla de partida: dibuja, corre el driver a 60 Hz, HUD, pausa y
/// resultados. Sirve para todos los modos.
class MatchScreen extends StatefulWidget {
  const MatchScreen({super.key, required this.driver, this.onLeave,
      this.startPaused = false});

  final MatchDriver driver;

  /// Al salir al menú (el lobby en línea cierra la conexión).
  final VoidCallback? onLeave;

  /// Arranca con la pausa abierta (capturas de la interfaz).
  final bool startPaused;

  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> {
  final InputHub hub = InputHub.instance;
  final MatchRenderer renderer = MatchRenderer();
  final KoCinematic _ko = KoCinematic();
  final FloorBreak _tower = FloorBreak();
  KoShot? _shot;
  FloorShot? _floor;
  Offset _focus = Offset.zero;
  MatchDriver? _watched;
  final GlobalKey<MenuListState> _menuKey = GlobalKey();
  ui.Image? _image;
  bool _dirty = true;
  late bool _paused = widget.startPaused;
  bool _showFrameTable = false;

  // Contador de FPS (cuadros dibujados por segundo).
  final Stopwatch _fpsClock = Stopwatch()..start();
  int _fpsFrames = 0;
  int _fps = 0;

  MatchDriver get driver => widget.driver;

  /// Cayendo entre pisos: sin carteles encima.
  bool get _falling => _floor?.mode == FloorMode.fall && _floor!.follow;
  ReplayDriver? get replay {
    final d = driver;
    return d is ReplayDriver ? d : null;
  }
  LocalDriver? get training {
    final d = driver;
    return d is LocalDriver && d.training ? d : null;
  }
  TutorialDriver? get tutorial {
    final d = driver;
    return d is TutorialDriver ? d : null;
  }

  bool get _gameOver =>
      driver.state.phase == MatchPhase.gameOver &&
      driver.state.phaseFrame > 80;

  @override
  void dispose() {
    _image?.dispose();
    driver.dispose();
    super.dispose();
  }

  void _step() {
    hub.poll();
    final menuOpen = _paused || _gameOver;
    final online = driver is OnlineDriver ? driver as OnlineDriver : null;
    online?.menuOpen = menuOpen;
    if (menuOpen) {
      _menuKey.currentState?.handle(hub);
      if (_paused && (hub.pausePressed(0) || hub.pausePressed(1))) {
        setState(() => _paused = false);
      }
      if (!driver.canFreeze) {
        driver.tick(hub);
        _ko.record(driver.state);
        _dirty = true;
      }
    } else {
      if (hub.pausePressed(0) || hub.pausePressed(1)) {
        setState(() => _paused = true);
        return;
      }
      _trainingKeys();
      driver.tick(hub);
      _ko.record(driver.state);
      _dirty = true;
    }
    setState(() {});
  }

  void _trainingKeys() {
    final t = training;
    if (t == null) return;
    bool k(int usb) => hub.keyPressed(usb);
    if (k(0x0007003a)) renderer.options.showBoxes = !renderer.options.showBoxes;
    if (k(0x0007003b)) _cycleStance(t);
    if (k(0x0007003c)) t.dummy.di = DummyDi.values[(t.dummy.di.index + 1) % DummyDi.values.length];
    if (k(0x0007003d)) t.dummy.tech = DummyTech.values[(t.dummy.tech.index + 1) % DummyTech.values.length];
    if (k(0x0007003e)) t.toggleRecording();
    if (k(0x0007003f)) t.frozen = !t.frozen;
    if (k(0x00070040)) t.stepOnce();
    if (k(0x00070042)) t.restart();
    if (k(0x00070043)) _showFrameTable = !_showFrameTable;
    // Retos: 1 / 2 anterior / siguiente, 3 demostración (las F11/F12 de
    // muchas laptops son teclas de volumen o brillo y no llegan).
    if (k(0x0007001e)) t.cycleTrial(-1); // 1
    if (k(0x0007001f) || k(0x00070044)) t.cycleTrial(1); // 2 o F11
    if (k(0x00070020) || k(0x00070045)) t.playDemo(); // 3 o F12
    if (k(0x0007004b)) _dummyHp(t, 100);
    if (k(0x0007004e)) _dummyHp(t, -100);
    if (k(0x00070021)) _cyclePhysics(t, 1); // 4
  }

  /// Física de combo de prueba (docs/specs/combate.md): se cambia en
  /// caliente, también a mitad de un combo.
  void _cyclePhysics(LocalDriver t, int delta) {
    final n = ComboPhysics.all.length;
    t.state.physics = (t.state.physics + delta + n) % n;
  }

  void _cycleStance(LocalDriver t) {
    t.dummy.stance =
        DummyStance.values[(t.dummy.stance.index + 1) % DummyStance.values.length];
    t.dummy.restartPlayback();
  }

  void _dummyHp(LocalDriver t, int delta) {
    t.dummyHp = (t.dummyHp + delta).clamp(100, FighterState.maxHp);
    t.state.fighters[1].hp = t.dummyHp;
  }

  void _toMenu() {
    widget.onLeave?.call();
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  // ------------------------------------------------------------------
  // Vista
  // ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    if (!identical(_watched, driver)) {
      _watched = driver;
      driver.watchFrames(_ko.record);
    }
    if (_dirty) {
      _dirty = false;
      _image?.dispose();
      renderer.options.showTrajectory = training != null;
      // Cámara del K.O. (solo vista): puede mostrar un cuadro guardado.
      final shot = _shot = _ko.next(driver.state, driver.confirmedFrame);
      // La torre (solo vista): el K.O. rompe el piso y caen al de abajo.
      final floor = _floor = training == null && tutorial == null
          ? _tower.next(driver.state, driver.confirmedFrame, driver.sim.rules,
              waiting: shot.replay)
          : null;
      renderer
        ..timeScale = shot.timeScale
        ..sub = shot.sub;
      _image = renderer.render(floor?.state ?? shot.state, driver.sim, floor: floor);
      if (floor != null) FloorSfxPlayer.instance.play(floor.events);
      if (shot.zoom) _focus = _ko.focus(renderer, shot.state);
      // Lo que se ve es lo que suena: en la cámara del K.O. el golpe suena
      // cuando se ve el impacto, no cuando la simulación pasó por él.
      HitSfx.instance.watch(shot.state);
    }
    _fpsFrames++;
    if (_fpsClock.elapsedMilliseconds >= 1000) {
      _fps = (_fpsFrames * 1000 / _fpsClock.elapsedMilliseconds).round();
      _fpsFrames = 0;
      _fpsClock.reset();
    }
    final shot = _shot ?? KoShot(driver.state);
    final s = shot.state;
    return FixedStepLoop(
      onStep: _step,
      child: ColoredBox(
        color: const Color(0xFF000000),
        child: Stack(children: [
          Positioned.fill(child: CustomPaint(
              painter: _PixelImagePainter(_image, shot, _focus))),
          Positioned.fill(
            child: MatchHud(
              state: s,
              roundsToWin: driver.sim.rules.roundsToWin,
              training: training != null || tutorial != null,
              callouts: (i) => matchCallouts(s, i),
            ),
          ),
          if (s.phase == MatchPhase.countdown && !_falling)
            RoundBanner.countdown(frame: s.phaseFrame,
                total: driver.sim.rules.countdownFrames, round: s.round),
          // El cartel entra después de la cámara lenta: no tapa el golpe.
          if (s.phase == MatchPhase.roundEnd && !shot.replay && !_falling)
            RoundBanner.roundEnd(s),
          if (training != null)
            Positioned.fill(child: TrainingOverlay(driver: training!,
                boxes: renderer.options.showBoxes, showTable: _showFrameTable)),
          if (tutorial != null)
            Positioned.fill(child: TutorialOverlay(driver: tutorial!)),
          Positioned(
            bottom: 4,
            right: 8,
            child: Text('$_fps FPS',
                style: Px.label(_fps >= 58 ? Px.green : Px.red)
                    .copyWith(shadows: Px.outline(1))),
          ),
          if (driver.status != null)
            Positioned(
              bottom: 4,
              left: 8,
              child: Text(driver.status!,
                  style: Px.detail(Px.text).copyWith(shadows: Px.outline())),
            ),
          if (_paused && !_gameOver) _pauseMenu(),
          if (_gameOver) _results(),
        ]),
      ),
    );
  }

  Widget _overlayMenu(String title, List<MenuItem> items) => Positioned.fill(
        child: ColoredBox(
          color: Px.scrim,
          child: Center(
            child: PixelPanel(
              padding: PxSpace.md,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(
                  width: 560,
                  child: Row(children: [
                    Text(Px.caps(title), style: Px.titleStyle()),
                    const SizedBox(width: PxSpace.md),
                    Expanded(child: Container(height: 2, color: Px.border)),
                  ]),
                ),
                const SizedBox(height: PxSpace.md),
                MenuList(key: _menuKey, items: items, width: 560,
                    onBack: () => setState(() => _paused = false)),
              ]),
            ),
          ),
        ),
      );

  /// Menú de pausa del replay: velocidad, cuadro a cuadro y salir.
  Widget _replayMenu(ReplayDriver r, {required bool results}) {
    void speed(int d) => setState(() => r.cycleSpeed(d));
    final items = <MenuItem>[
      if (!results)
        MenuItem('Continuar', onSelect: () => setState(() {
              _paused = false;
              r.paused = false;
            })),
      MenuItem('Velocidad', value: ReplayDriver.speedLabels[r.speed],
          onLeft: () => speed(-1), onRight: () => speed(1)),
      if (!results)
        MenuItem('Avanzar un cuadro', onSelect: () => setState(() {
              r.stepFrame();
              _dirty = true;
            })),
      MenuItem('Ver desde el principio', onSelect: () => setState(() {
            r.restart();
            r.paused = false;
            _paused = false;
            _dirty = true;
          })),
      MenuItem('Cajas de golpe',
          value: renderer.options.showBoxes ? 'Sí' : 'No',
          onLeft: () => renderer.options.showBoxes = !renderer.options.showBoxes,
          onRight: () => renderer.options.showBoxes = !renderer.options.showBoxes),
      MenuItem('Volver a los replays', onSelect: () => Navigator.of(context).pop()),
      MenuItem('Menú principal', onSelect: _toMenu),
    ];
    return _overlayMenu(results ? 'FIN DEL REPLAY' : 'REPLAY', items);
  }

  Widget _pauseMenu() {
    final r = replay;
    if (r != null) return _replayMenu(r, results: false);
    final t = training;
    final tu = tutorial;
    final items = <MenuItem>[
      MenuItem('Continuar', onSelect: () => setState(() => _paused = false)),
      if (tu != null) ...[
        MenuItem('Lección',
            value: tu.finished
                ? 'Completo'
                : '${tu.progress.lesson + 1}/${tu.progress.total} ${tu.progress.current.title}',
            onLeft: tu.prevLesson,
            onRight: tu.nextLesson),
        MenuItem('Saltar lección', onSelect: () {
          tu.nextLesson();
          setState(() => _paused = false);
        }),
      ],
      if (driver is! OnlineDriver)
        MenuItem(tu != null ? 'Repetir lección' : 'Reiniciar', onSelect: () {
          driver.restart();
          setState(() => _paused = false);
        }),
      MenuItem('Cajas de golpe',
          value: renderer.options.showBoxes ? 'Sí' : 'No',
          onLeft: () => renderer.options.showBoxes = !renderer.options.showBoxes,
          onRight: () => renderer.options.showBoxes = !renderer.options.showBoxes),
      if (t != null) ...[
        MenuItem('Muñeco', value: t.dummy.stance.label,
            onLeft: () => t.dummy.stance = DummyStance.values[
                (t.dummy.stance.index - 1 + DummyStance.values.length) %
                    DummyStance.values.length],
            onRight: () => _cycleStance(t)),
        MenuItem('DI del muñeco', value: t.dummy.di.label,
            onLeft: () => t.dummy.di = DummyDi.values[
                (t.dummy.di.index - 1 + DummyDi.values.length) % DummyDi.values.length],
            onRight: () => t.dummy.di =
                DummyDi.values[(t.dummy.di.index + 1) % DummyDi.values.length]),
        MenuItem('Tech del muñeco', value: t.dummy.tech.label,
            onLeft: () => t.dummy.tech = DummyTech.values[
                (t.dummy.tech.index - 1 + DummyTech.values.length) %
                    DummyTech.values.length],
            onRight: () => t.dummy.tech =
                DummyTech.values[(t.dummy.tech.index + 1) % DummyTech.values.length]),
        MenuItem('Física de combo',
            value: ComboPhysics.all[t.state.physics].name,
            onLeft: () => _cyclePhysics(t, -1),
            onRight: () => _cyclePhysics(t, 1)),
        MenuItem('Vida del muñeco', value: '${t.dummyHp}',
            onLeft: () => _dummyHp(t, -100),
            onRight: () => _dummyHp(t, 100)),
        MenuItem(t.recording ? 'Detener grabación' : 'Grabar al muñeco',
            onSelect: () {
          t.toggleRecording();
          setState(() => _paused = false);
        }),
        MenuItem('Reto de combo',
            value: t.trial == null
                ? 'Ninguno'
                : '${t.trialIndex + 1}/${t.trials.length} ${t.trial!.level.label} · ${t.trial!.name}',
            onLeft: () => t.cycleTrial(-1),
            onRight: () => t.cycleTrial(1)),
        MenuItem('Ver demostración del reto', onSelect: () {
          t.playDemo();
          setState(() => _paused = false);
        }),
        MenuItem('Tabla de frames', value: _showFrameTable ? 'Sí' : 'No',
            onRight: () => _showFrameTable = !_showFrameTable,
            onLeft: () => _showFrameTable = !_showFrameTable),
        MenuItem('Congelar (avanzar cuadro a cuadro)',
            value: t.frozen ? 'Sí' : 'No',
            onRight: () => t.frozen = !t.frozen,
            onLeft: () => t.frozen = !t.frozen),
      ],
      MenuItem(driver is OnlineDriver ? 'Salir de la sala' : 'Menú principal',
          onSelect: _toMenu),
      MenuItem('Salir del juego', onSelect: exitGame),
    ];
    return _overlayMenu('PAUSA', items);
  }

  Widget _results() {
    final r = replay;
    if (r != null) return _replayMenu(r, results: true);
    final s = driver.state;
    final w = s.winner;
    final title = w == 2
        ? '¡EMPATE!'
        : '¡GANA P${w + 1}: ${Roster.all[s.characters[w]].name}!';
    return _overlayMenu(title, [
      MenuItem('Revancha', primary: true, onSelect: () {
        driver.restart();
        setState(() {});
      }),
      MenuItem('Elegir personajes', onSelect: () {
        widget.onLeave?.call();
        Navigator.of(context).pop();
      }),
      MenuItem('Menú principal', onSelect: _toMenu),
    ]);
  }
}

/// Escala la imagen de 640×360 por el mayor entero que entra (pixeles
/// cuadrados y nítidos) y la centra.
/// Bajo el nombre de quien pega: contador de combo y cartel COUNTER
/// (también lo usa el video de replays).
/// [english]: «damage» en vez de «de daño» (video de replays).
List<Widget> matchCallouts(MatchState s, int i, {bool english = false}) {
  final foe = s.fighters[1 - i];
  final sinceHit = s.frame - foe.lastHitFrame;
  final combo = foe.combo >= 2 && sinceHit < 70 && foe.lastHitDamage > 0;
  final sinceCounter = s.frame - foe.counterFrame;
  return [
    if (combo) _HitsCounter(hits: foe.combo, pop: sinceHit < 4, right: i == 1),
    if (combo)
      Text(english ? '${foe.comboDamage ~/ 10} damage' : '${foe.comboDamage ~/ 10} de daño',
          style: Px.detail(Px.text).copyWith(shadows: Px.outline())),
    if (sinceCounter < 70) _CounterBanner(age: sinceCounter),
  ];
}

class _PixelImagePainter extends CustomPainter {
  _PixelImagePainter(this.image, this.shot, this.focus);
  final ui.Image? image;
  final KoShot shot;
  final Offset focus;

  @override
  void paint(Canvas canvas, Size size) {
    final img = image;
    if (img == null) return;
    final k = (size.width / img.width).floorToDouble().clamp(1.0, 16.0);
    final kh = (size.height / img.height).floorToDouble().clamp(1.0, 16.0);
    var scale = k < kh ? k : kh;
    // Si ni el ×1 entra (ventana chica), se encoge sin entero.
    if (img.width * scale > size.width || img.height * scale > size.height) {
      scale = (size.width / img.width).clamp(0.1, size.height / img.height);
    }
    final w = img.width * scale, h = img.height * scale;
    final dst = Rect.fromLTWH(((size.width - w) / 2).floorToDouble(),
        ((size.height - h) / 2).floorToDouble(), w, h);
    canvas.save();
    canvas.translate(dst.left, dst.top);
    canvas.clipRect(Offset.zero & dst.size);
    KoCinematic.paint(canvas, dst.size, img, shot, focus);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PixelImagePainter old) => true;
}

/// Cartel de counter estilo Guilty Gear: «COUNTER» enorme en rojo, en
/// cursiva y con borde, que entra grande, se asienta y se desvanece.
class _CounterBanner extends StatelessWidget {
  const _CounterBanner({required this.age});
  final int age;

  static const _outline = [
    Shadow(color: Color(0xFFFFFFFF), offset: Offset(2, 0)),
    Shadow(color: Color(0xFFFFFFFF), offset: Offset(-2, 0)),
    Shadow(color: Color(0xFFFFFFFF), offset: Offset(0, 2)),
    Shadow(color: Color(0xFFFFFFFF), offset: Offset(0, -2)),
    Shadow(color: Color(0xFF3A0008), offset: Offset(4, 4)),
  ];

  /// El cartel se compone UNA vez como imagen (a 2x): escalar y
  /// desvanecer texto con sombras cada cuadro rearmaba el párrafo y
  /// pasaba por una capa de opacidad → bajones de FPS al salir el counter.
  static ui.Image? _img;
  static const double _res = 2;

  static ui.Image _image() => _img ??= _render();

  static ui.Image _render() {
    final tp = TextPainter(
      text: TextSpan(
          text: 'COUNTER',
          style: Px.t(30, const Color(0xFFFF2A3C))
              .copyWith(shadows: _outline, height: 1)),
      textDirection: TextDirection.ltr,
    )..layout();
    const pad = 6.0;
    final w = tp.width + pad * 2, h = tp.height + pad * 2;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..scale(_res);
    tp.paint(c, const Offset(pad, pad));
    tp.dispose();
    return rec
        .endRecording()
        .toImageSync((w * _res).ceil(), (h * _res).ceil());
  }

  @override
  Widget build(BuildContext context) {
    final pop = age < 6 ? 1.6 - age * 0.1 : 1.0;
    final fade = age < 55 ? 1.0 : (1 - (age - 55) / 15).clamp(0.0, 1.0);
    final img = _image();
    return SizedBox(
      width: img.width / _res,
      height: img.height / _res,
      child: CustomPaint(painter: _BannerPainter(img, pop, fade)),
    );
  }
}

class _BannerPainter extends CustomPainter {
  _BannerPainter(this.img, this.pop, this.fade);
  final ui.Image img;
  final double pop, fade;

  @override
  void paint(Canvas canvas, Size size) {
    final ctr = size.center(Offset.zero);
    canvas
      ..save()
      ..translate(ctr.dx, ctr.dy)
      ..transform((Matrix4.skewX(-0.25)..scaleByDouble(pop, pop, 1, 1)).storage);
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromCenter(center: Offset.zero, width: size.width, height: size.height),
      Paint()
        ..color = Color.fromRGBO(255, 255, 255, fade)
        ..filterQuality = FilterQuality.low,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BannerPainter old) => old.pop != pop || old.fade != fade;
}

/// Contador de combo estilo pelea 2D: número grande blanco en cursiva con
/// borde oscuro y «HITS» chico al lado; salta un poco en cada golpe.
class _HitsCounter extends StatelessWidget {
  const _HitsCounter({required this.hits, required this.pop, required this.right});
  final int hits;
  final bool pop;
  final bool right;

  static const _outline = [
    Shadow(color: Color(0xFF10142A), offset: Offset(2, 0)),
    Shadow(color: Color(0xFF10142A), offset: Offset(-2, 0)),
    Shadow(color: Color(0xFF10142A), offset: Offset(0, 2)),
    Shadow(color: Color(0xFF10142A), offset: Offset(0, -2)),
    Shadow(color: Color(0xFF10142A), offset: Offset(3, 3)),
  ];

  @override
  Widget build(BuildContext context) {
    final big = Px.t(pop ? 34 : 30, const Color(0xFFFFFFFF))
        .copyWith(shadows: _outline, height: 1);
    final small = Px.t(11, const Color(0xFFBFF4FF))
        .copyWith(shadows: _outline, height: 1);
    return Transform(
      // Cursiva: la fuente pixel no tiene, así que se inclina.
      transform: Matrix4.skewX(-0.22),
      alignment: Alignment.bottomCenter,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('$hits', style: big),
          const SizedBox(width: 4),
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text('HITS', style: small),
          ),
        ],
      ),
    );
  }
}
