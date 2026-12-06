import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../app/ui/pixel_ui.dart';
import '../../input/data/input_hub.dart';
import '../../online/application/rollback_drivers.dart';
import '../../training/domain/dummy.dart';
import '../../training/presentation/training_overlay.dart';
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
  LocalDriver? get training {
    final d = driver;
    return d is LocalDriver && d.training ? d : null;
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
    if (k(0x0007004b)) _dummyPercent(t, 100);
    if (k(0x0007004e)) _dummyPercent(t, -100);
  }

  void _cycleStance(LocalDriver t) {
    t.dummy.stance =
        DummyStance.values[(t.dummy.stance.index + 1) % DummyStance.values.length];
    t.dummy.restartPlayback();
  }

  void _dummyPercent(LocalDriver t, int delta) {
    t.dummyPercent = (t.dummyPercent + delta).clamp(0, 9990);
    t.state.fighters[1].percent = t.dummyPercent;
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
      _image = renderer.render(driver.state, driver.sim);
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
          if (s.phase == MatchPhase.countdown) _Countdown(frame: s.phaseFrame,
              total: driver.sim.rules.countdownFrames),
          if (training != null)
            Positioned.fill(child: TrainingOverlay(driver: training!,
                boxes: renderer.options.showBoxes, showTable: _showFrameTable)),
          Positioned(
            top: 6,
            right: 8,
            child: Text('$_fps FPS', style: Px.t(10, _fps >= 58 ? Px.green : Px.red)),
          ),
          if (driver.status != null)
            Positioned(
              top: 6,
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

  Widget _pauseMenu() {
    final t = training;
    final items = <MenuItem>[
      MenuItem('Continuar', onSelect: () => setState(() => _paused = false)),
      if (driver is! OnlineDriver)
        MenuItem('Reiniciar', onSelect: () {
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
        MenuItem('% del muñeco', value: '${t.dummyPercent ~/ 10}%',
            onLeft: () => _dummyPercent(t, -100),
            onRight: () => _dummyPercent(t, 100)),
        MenuItem(t.recording ? 'Detener grabación' : 'Grabar al muñeco',
            onSelect: () {
          t.toggleRecording();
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
  const _Countdown({required this.frame, required this.total});
  final int frame, total;

  @override
  Widget build(BuildContext context) {
    final left = total - frame;
    final text = left > 100 ? '3' : (left > 50 ? '2' : (left > 0 ? '1' : '¡YA!'));
    return Center(child: Text(text, style: Px.t(64, Px.gold).copyWith(
        shadows: const [Shadow(color: Color(0xFF000000), offset: Offset(4, 4))])));
  }
}

/// Porcentajes y vidas abajo (estilo plataformas).
class _Hud extends StatelessWidget {
  const _Hud({required this.driver});
  final MatchDriver driver;

  @override
  Widget build(BuildContext context) {
    final s = driver.state;
    final training = driver is LocalDriver && (driver as LocalDriver).training;
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 2; i++) ...[
            _card(s, i, training),
            if (i == 0) const SizedBox(width: 60),
          ],
        ]),
      ),
    );
  }

  Widget _card(MatchState s, int i, bool training) {
    final f = s.fighters[i];
    final ch = Roster.all[s.characters[i]];
    final pal = PlayerPalette.of[i];
    final pct = f.percent ~/ 10;
    final heat = (pct / 150).clamp(0.0, 1.0);
    final color = Color.lerp(Px.text, const Color(0xFFE02020), heat)!;
    final shake = s.frame - f.lastHitFrame < 8 && f.lastHitDamage > 0
        ? ((s.frame & 1) == 0 ? 2.0 : -2.0)
        : 0.0;
    return Container(
      width: 220,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: const Color(0xCC140C1C),
        border: Border.all(color: pal.main, width: 3),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Text('P${i + 1} ', style: Px.t(10, pal.main)),
          Text(ch.name, style: Px.t(10)),
          const Spacer(),
          if (!training)
            for (var k = 0; k < f.stocks; k++)
              Padding(
                padding: const EdgeInsets.only(left: 3),
                child: Container(width: 10, height: 10, color: pal.main),
              ),
        ]),
        Transform.translate(
          offset: Offset(shake, 0),
          child: Text(f.act == Act.dead ? '—' : '$pct%',
              style: Px.t(28, color).copyWith(shadows: const [
                Shadow(color: Color(0xFF000000), offset: Offset(3, 3))
              ])),
        ),
      ]),
    );
  }
}
