import 'dart:math' as math;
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
import '../domain/fighter_state.dart';
import '../domain/match_state.dart';
import '../domain/roster.dart';
import 'match_renderer.dart';

/// Pantalla de partida: dibuja, corre el driver a 60 Hz, HUD, pausa y
/// resultados. Sirve para todos los modos.
class MatchScreen extends StatefulWidget {
  const MatchScreen({super.key, required this.driver, this.onLeave});

  final MatchDriver driver;

  /// Al salir al menú (el lobby en línea cierra la conexión).
  final VoidCallback? onLeave;

  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> {
  final InputHub hub = InputHub.instance;
  final MatchRenderer renderer = MatchRenderer();
  final GlobalKey<MenuListState> _menuKey = GlobalKey();
  ui.Image? _image;
  bool _dirty = true;
  bool _paused = false;
  bool _showFrameTable = false;

  // Contador de FPS (cuadros dibujados por segundo).
  final Stopwatch _fpsClock = Stopwatch()..start();
  int _fpsFrames = 0;
  int _fps = 0;

  MatchDriver get driver => widget.driver;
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
        _dirty = true;
      }
    } else {
      if (hub.pausePressed(0) || hub.pausePressed(1)) {
        setState(() => _paused = true);
        return;
      }
      _trainingKeys();
      driver.tick(hub);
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
    if (_dirty) {
      _dirty = false;
      _image?.dispose();
      renderer.options.showTrajectory = training != null;
      _image = renderer.render(driver.state, driver.sim);
      HitSfx.instance.watch(driver.state);
    }
    _fpsFrames++;
    if (_fpsClock.elapsedMilliseconds >= 1000) {
      _fps = (_fpsFrames * 1000 / _fpsClock.elapsedMilliseconds).round();
      _fpsFrames = 0;
      _fpsClock.reset();
    }
    final s = driver.state;
    return FixedStepLoop(
      onStep: _step,
      child: ColoredBox(
        color: const Color(0xFF000000),
        child: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: _PixelImagePainter(_image))),
          Positioned.fill(child: _Hud(driver: driver)),
          Positioned(left: 16, bottom: 10, child: _MeterBar(driver: driver, i: 0)),
          Positioned(right: 16, bottom: 10, child: _MeterBar(driver: driver, i: 1)),
          if (s.phase == MatchPhase.countdown) _Countdown(frame: s.phaseFrame,
              total: driver.sim.rules.countdownFrames, round: s.round),
          if (s.phase == MatchPhase.roundEnd) _RoundEnd(state: s),
          if (training != null)
            Positioned.fill(child: TrainingOverlay(driver: training!,
                boxes: renderer.options.showBoxes, showTable: _showFrameTable)),
          if (tutorial != null)
            Positioned.fill(child: TutorialOverlay(driver: tutorial!)),
          Positioned(
            bottom: 4,
            right: 8,
            child: Text('$_fps FPS', style: Px.t(10, _fps >= 58 ? Px.green : Px.red)),
          ),
          if (driver.status != null)
            Positioned(
              bottom: 4,
              left: 8,
              child: Text(driver.status!, style: Px.t(9, Px.text)),
            ),
          if (_paused && !_gameOver) _pauseMenu(),
          if (_gameOver) _results(),
        ]),
      ),
    );
  }

  Widget _overlayMenu(String title, List<MenuItem> items) => Positioned.fill(
        child: ColoredBox(
          color: const Color(0xAA000000),
          child: Center(
            child: PixelPanel(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(title, style: Px.t(18, Px.gold)),
                const SizedBox(height: 16),
                MenuList(key: _menuKey, items: items, width: 520,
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
      MenuItem('Revancha', onSelect: () {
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
class _PixelImagePainter extends CustomPainter {
  _PixelImagePainter(this.image);
  final ui.Image? image;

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
    canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        dst,
        Paint()..filterQuality = FilterQuality.none);
  }

  @override
  bool shouldRepaint(_PixelImagePainter old) => true;
}

class _Countdown extends StatelessWidget {
  const _Countdown({required this.frame, required this.total, required this.round});
  final int frame, total, round;

  @override
  Widget build(BuildContext context) {
    final left = total - frame;
    final text = left > 40 ? 'ROUND $round' : '¡PELEA!';
    return Center(child: Text(text, style: Px.t(48, Px.gold).copyWith(
        shadows: const [Shadow(color: Color(0xFF000000), offset: Offset(4, 4))])));
  }
}

/// «K.O.» o «¡TIEMPO!» al terminar un round.
class _RoundEnd extends StatelessWidget {
  const _RoundEnd({required this.state});
  final MatchState state;

  @override
  Widget build(BuildContext context) {
    final ko = state.fighters.any((f) => f.hp <= 0);
    final w = state.roundWinner;
    final sub = w == 2
        ? 'EMPATE'
        : 'GANA EL ROUND P${w + 1}';
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(ko ? 'K.O.' : '¡TIEMPO!', style: Px.t(64, Px.red).copyWith(
            shadows: const [Shadow(color: Color(0xFF000000), offset: Offset(5, 5))])),
        const SizedBox(height: 12),
        if (state.phaseFrame > 30)
          Text(sub, style: Px.t(18, Px.gold).copyWith(
              shadows: const [Shadow(color: Color(0xFF000000), offset: Offset(3, 3))])),
      ]),
    );
  }
}

/// Barras de vida arriba, reloj al centro y rounds ganados (estilo juego
/// de pelea clásico).
class _Hud extends StatelessWidget {
  const _Hud({required this.driver});
  final MatchDriver driver;

  @override
  Widget build(BuildContext context) {
    final s = driver.state;
    final training = (driver is LocalDriver && (driver as LocalDriver).training) ||
        driver is TutorialDriver;
    final secs = (s.clock + 59) ~/ 60;
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _side(s, 0, training)),
          const SizedBox(width: 10),
          // Alto fijo: dentro de la fila el Center se estiraba hasta el
          // fondo de la pantalla y el reloj tapaba el medio.
          Container(
            width: 74,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xCC140C1C),
              border: Border.all(color: Px.gold, width: 3),
            ),
            child: Text(training ? '∞' : '$secs',
                style: Px.t(24, secs <= 10 && !training ? Px.red : Px.gold)),
          ),
          const SizedBox(width: 10),
          Expanded(child: _side(s, 1, training)),
        ]),
      ),
    );
  }

  Widget _side(MatchState s, int i, bool training) {
    final f = s.fighters[i];
    final ch = Roster.all[s.characters[i]];
    final pal = PlayerPalette.of[i];
    final right = i == 1;
    final shake = s.frame - f.lastHitFrame < 8 && f.lastHitDamage > 0
        ? ((s.frame & 1) == 0 ? 2.0 : -2.0)
        : 0.0;
    final pips = [
      for (var k = 0; k < driver.sim.rules.roundsToWin; k++)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: k < f.rounds ? Px.gold : const Color(0xFF2A2036),
              border: Border.all(color: const Color(0xFF000000), width: 2),
            ),
          ),
        ),
    ];
    final name = Text(right ? '${ch.name} P2' : 'P1 ${ch.name}', style: Px.t(10, pal.main));
    // Contador de combo (del lado de quien pega) y aviso de counter.
    final foe = s.fighters[1 - i];
    final sinceHit = s.frame - foe.lastHitFrame;
    final combo = foe.combo >= 2 && sinceHit < 70 && foe.lastHitDamage > 0;
    final sinceCounter = s.frame - foe.counterFrame;
    final counter = sinceCounter < 70;
    final callouts = <Widget>[
      if (combo) _HitsCounter(hits: foe.combo, pop: sinceHit < 4, right: right),
      if (combo)
        Text('${foe.comboDamage ~/ 10} de daño', style: Px.t(9, Px.text)),
      if (counter) _CounterBanner(age: sinceCounter),
    ];
    return Transform.translate(
      offset: Offset(shake, 0),
      child: Column(
        crossAxisAlignment: right ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 22,
            child: CustomPaint(
              size: Size.infinite,
              painter: _HealthBarPainter(
                hp: f.hp,
                lastHit: f.lastHitDamage,
                recent: s.frame - f.lastHitFrame,
                color: pal.main,
                rightToLeft: right,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: right ? MainAxisAlignment.end : MainAxisAlignment.start,
            children: right
                ? [if (!training) ...pips, const SizedBox(width: 8), name]
                : [name, const SizedBox(width: 8), if (!training) ...pips],
          ),
          if (callouts.isNotEmpty) const SizedBox(height: 10),
          ...callouts,
        ],
      ),
    );
  }
}

/// Barra de vida en pixel art. Se vacía hacia el reloj (P1 de derecha a
/// izquierda, P2 al revés). El último golpe se ve un momento en rojo.
class _HealthBarPainter extends CustomPainter {
  _HealthBarPainter({
    required this.hp,
    required this.lastHit,
    required this.recent,
    required this.color,
    required this.rightToLeft,
  });

  final int hp, lastHit, recent;
  final Color color;
  final bool rightToLeft;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..isAntiAlias = false;
    final w = size.width, h = size.height;
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), p..color = const Color(0xFF000000));
    final inner = Rect.fromLTWH(3, 3, w - 6, h - 6);
    canvas.drawRect(inner, p..color = const Color(0xFF2A2036));
    double frac(int v) => (v / FighterState.maxHp).clamp(0.0, 1.0);
    Rect part(double k) => rightToLeft
        ? Rect.fromLTWH(inner.left, inner.top, inner.width * k, inner.height)
        : Rect.fromLTWH(inner.right - inner.width * k, inner.top,
            inner.width * k, inner.height);
    // Daño reciente: se ve en rojo y se vacía en ~40 cuadros.
    if (recent < 40 && lastHit > 0) {
      final ghost = hp + lastHit * (40 - recent) ~/ 40;
      canvas.drawRect(part(frac(ghost)), p..color = const Color(0xFFE02020));
    }
    final k = frac(hp);
    final low = k < 0.25;
    canvas.drawRect(part(k), p..color = low ? const Color(0xFFFFB020) : color);
    // Brillo de pixel art arriba.
    final r = part(k);
    canvas.drawRect(Rect.fromLTWH(r.left, r.top, r.width, 3),
        p..color = const Color(0x55FFFFFF));
  }

  @override
  bool shouldRepaint(_HealthBarPainter old) => true;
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

/// Barra del medidor de súper, abajo de cada lado (P1 a la izquierda, P2 a
/// la derecha). Llena: «ASSAULT» parpadea (fuerte + especial).
class _MeterBar extends StatelessWidget {
  const _MeterBar({required this.driver, required this.i});
  final MatchDriver driver;
  final int i;

  @override
  Widget build(BuildContext context) {
    final s = driver.state;
    final f = s.fighters[i];
    final k = (f.meter / FighterState.meterMax).clamp(0.0, 1.0);
    final full = f.meter >= FighterState.meterMax;
    // Latido (~1 por segundo) cuando está lleno.
    final beat = full ? (0.5 + 0.5 * math.sin(s.frame * 0.105)) : 0.0;
    const w = 300.0, h = 22.0;
    final right = i == 1;
    final bar = SizedBox(
      width: w,
      height: h,
      child: Stack(children: [
        Container(
          decoration: BoxDecoration(
            color: const Color(0xE00A1030),
            border: Border.all(
                color: full
                    ? Color.lerp(const Color(0xFF5FD0FF), const Color(0xFFFFFFFF), beat)!
                    : const Color(0xFF000000),
                width: 3),
            boxShadow: full
                ? [
                    BoxShadow(
                        color: const Color(0xFF3FA2FF).withValues(alpha: 0.35 + 0.45 * beat),
                        blurRadius: 10 + 10 * beat,
                        spreadRadius: 1 + 3 * beat),
                  ]
                : null,
          ),
        ),
        Align(
          alignment: right ? Alignment.centerRight : Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: k,
            heightFactor: 1,
            child: Container(
              margin: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: full
                    ? [const Color(0xFF2A7BFF), Color.lerp(const Color(0xFF5FD0FF), const Color(0xFFE8FBFF), beat)!]
                    : [const Color(0xFF1E3E9E), const Color(0xFF2A7BFF)]),
              ),
            ),
          ),
        ),
        // Marcas de cuarto.
        for (final q in [0.25, 0.5, 0.75])
          Positioned(
            left: w * q - 1,
            top: 3,
            bottom: 3,
            child: Container(width: 2, color: const Color(0x66000000)),
          ),
        Positioned(
          left: right ? null : 8,
          right: right ? 8 : null,
          top: 0,
          bottom: 0,
          child: Center(
            child: Text(full ? 'SÚPER LISTO' : 'SÚPER  ${(k * 100).floor()}%',
                style: Px.t(10, const Color(0xFFFFFFFF)).copyWith(shadows: const [
                  Shadow(color: Color(0xFF000000), offset: Offset(1, 1)),
                ])),
          ),
        ),
      ]),
    );
    if (!full) return bar;
    // Aviso que late arriba de la barra: qué apretar.
    final scale = 1.0 + 0.06 * beat;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: right ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Transform.scale(
          scale: scale,
          alignment: right ? Alignment.bottomRight : Alignment.bottomLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xF0101838),
              border: Border.all(
                  color: Color.lerp(const Color(0xFF3FA2FF), const Color(0xFFFFFFFF), beat)!,
                  width: 2),
            ),
            child: Text('¡SÚPER!  FUERTE + ESPECIAL  (Y+B · K+L)',
                style: Px.t(9, const Color(0xFFFFFFFF))),
          ),
        ),
        const SizedBox(height: 6),
        bar,
      ],
    );
  }
}

