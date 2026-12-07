import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/ui/pixel_ui.dart';
import '../../../netcode/loopback/loopback_transport.dart';
import '../../combat/application/match_driver.dart';
import '../../combat/domain/fighter_state.dart';
import '../../combat/domain/roster.dart';
import '../../combat/presentation/match_renderer.dart';
import '../../combat/presentation/match_screen.dart';
import '../../combat/presentation/stick_rig.dart';
import '../../input/data/input_hub.dart';
import '../../online/application/rollback_drivers.dart';
import '../../replay/data/replay_store.dart';
import '../../tutorial/application/tutorial_driver.dart';

enum PlayMode { tutorial, training, versusCpu, versus, netSim }

/// Elegir personajes (y, en el simulador de red, las condiciones).
class CharacterSelectScreen extends StatefulWidget {
  const CharacterSelectScreen({super.key, required this.mode});
  final PlayMode mode;

  @override
  State<CharacterSelectScreen> createState() => _CharacterSelectScreenState();
}

class _CharacterSelectScreenState extends State<CharacterSelectScreen> {
  static int _c0 = 0, _c1 = 1;
  static int _net = 2;
  static int _delay = 2;
  static int _level = 2;
  static const _levels = ['', 'Fácil', 'Normal', 'Difícil'];
  final _menu = GlobalKey<MenuListState>();
  int _frame = 0;

  String get _title => switch (widget.mode) {
        PlayMode.tutorial => 'TUTORIAL',
        PlayMode.training => 'ENTRENAMIENTO',
        PlayMode.versusCpu => 'VERSUS CPU',
        PlayMode.versus => 'VERSUS LOCAL',
        PlayMode.netSim => 'SIMULADOR DE RED',
      };

  void _start() {
    final MatchDriver driver = switch (widget.mode) {
      PlayMode.tutorial => TutorialDriver(c0: _c0, c1: _c1),
      PlayMode.training => LocalDriver(training: true, c0: _c0, c1: _c1),
      PlayMode.versusCpu =>
        LocalDriver(training: false, c0: _c0, c1: _c1, cpu: true,
            replays: ReplayStore.instance)
          ..cpuPlayer.level = _level,
      PlayMode.versus => LocalDriver(
          training: false, c0: _c0, c1: _c1, replays: ReplayStore.instance),
      PlayMode.netSim => NetSimDriver(
          c0: _c0,
          c1: _c1,
          conditions: NetConditions.presets.values.elementAt(_net),
          inputDelay: _delay,
          replays: ReplayStore.instance),
    };
    Navigator.of(context).push(pixelRoute(MatchScreen(driver: driver)));
  }

  int _cycle(int v, int d) =>
      (v + d + Roster.all.length) % Roster.all.length;

  @override
  Widget build(BuildContext context) {
    final presets = NetConditions.presets.keys.toList();
    final items = [
      MenuItem('P1', value: Roster.all[_c0].name,
          onLeft: () => setState(() => _c0 = _cycle(_c0, -1)),
          onRight: () => setState(() => _c0 = _cycle(_c0, 1))),
      MenuItem(switch (widget.mode) {
        PlayMode.versus => 'P2',
        PlayMode.versusCpu => 'CPU',
        PlayMode.tutorial => 'Muñeco',
        _ => 'Rival',
      },
          value: Roster.all[_c1].name,
          onLeft: () => setState(() => _c1 = _cycle(_c1, -1)),
          onRight: () => setState(() => _c1 = _cycle(_c1, 1))),
      if (widget.mode == PlayMode.versusCpu)
        MenuItem('Dificultad', value: _levels[_level],
            onLeft: () => setState(() => _level = math.max(1, _level - 1)),
            onRight: () => setState(() => _level = math.min(3, _level + 1))),
      if (widget.mode == PlayMode.netSim) ...[
        MenuItem('Red', value: presets[_net],
            onLeft: () => setState(() => _net = (_net - 1 + presets.length) % presets.length),
            onRight: () => setState(() => _net = (_net + 1) % presets.length)),
        MenuItem('Retardo de entrada', value: '$_delay cuadros',
            onLeft: () => setState(() => _delay = math.max(0, _delay - 1)),
            onRight: () => setState(() => _delay = math.min(6, _delay + 1))),
      ],
      MenuItem('¡A PELEAR!', onSelect: _start, primary: true),
      MenuItem('Volver', onSelect: () => Navigator.of(context).pop()),
    ];
    return FixedStepLoop(
      onStep: () {
        InputHub.instance.poll();
        _menu.currentState?.handle(InputHub.instance);
        setState(() => _frame++);
      },
      child: PixelScreen(
        title: _title,
        keys: const [('◀ ▶', 'cambiar'), ('Enter', 'elegir'), ('Esc', 'volver')],
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            _portrait(0, _c0),
            const SizedBox(width: PxSpace.xl),
            _portrait(1, _c1),
          ]),
          const SizedBox(height: PxSpace.lg),
          PixelPanel(
              padding: PxSpace.sm,
              child: MenuList(key: _menu, items: items, width: 600,
                  onBack: () => Navigator.of(context).pop())),
        ]),
      ),
    );
  }

  Widget _portrait(int player, int charIndex) {
    final ch = Roster.all[charIndex];
    final pal = PlayerPalette.of[player];
    final st = ch.stats;
    return PixelPanel(
      borderColor: pal.main,
      child: SizedBox(
        width: 260,
        child: Column(children: [
          SizedBox(
            width: 120,
            height: 90,
            child: CustomPaint(painter: _PortraitPainter(ch.id, pal, _frame,
                player == 0 ? 1 : -1)),
          ),
          const SizedBox(height: PxSpace.sm),
          Text(Px.caps(ch.name), style: Px.sub(pal.light)),
          const SizedBox(height: PxSpace.xs),
          Text(ch.title, style: Px.detail()),
          const SizedBox(height: PxSpace.sm),
          Text(ch.archetype.label, style: Px.detail(Px.gold)),
          Text(ch.archetype.blurb, style: Px.detail(Px.text),
              textAlign: TextAlign.center),
          const SizedBox(height: PxSpace.sm),
          Text('Peso ${st.weight} · Carrera ${st.run ~/ 100 / 10}',
              style: Px.detail(Px.text)),
          Text('Saltos ${st.airJumps + 1} · Dash aéreo 1',
              style: Px.detail(Px.text)),
        ]),
      ),
    );
  }
}

class _PortraitPainter extends CustomPainter {
  _PortraitPainter(this.id, this.pal, this.frame, this.facing);
  final String id;
  final PlayerPalette pal;
  final int frame;
  final int facing;

  @override
  void paint(Canvas canvas, Size size) {
    final f = FighterState()
      ..act = Act.idle
      ..facing = facing;
    final ch = Roster.byId(id);
    final pose = StickAnimator().target(f, ch, frame);
    const k = 2.0;
    final sc = ch.stats.height / 52;
    final sk = StickAnimator.solve(pose, Offset(size.width / 2 / k, (size.height - 6) / k), facing, sc);
    // Proporciones del personaje (más fino que en la partida: retrato).
    final limb = ch.look.limb * 0.42 * sc, torso = ch.look.torso * 0.38 * sc;
    canvas.scale(k);
    Paint line(Color c, double w) => Paint()
      ..color = c
      ..strokeWidth = w
      ..isAntiAlias = false
      ..strokeCap = StrokeCap.square;
    final p = sk.points;
    canvas.drawLine(p[Skeleton.shoulder], p[Skeleton.elbowB], line(pal.dark, limb));
    canvas.drawLine(p[Skeleton.elbowB], p[Skeleton.handB], line(pal.dark, limb));
    canvas.drawLine(p[Skeleton.hip], p[Skeleton.kneeB], line(pal.dark, limb));
    canvas.drawLine(p[Skeleton.kneeB], p[Skeleton.footB], line(pal.dark, limb));
    canvas.drawLine(p[Skeleton.hip], p[Skeleton.neck], line(pal.main, torso));
    canvas.drawLine(p[Skeleton.hip], p[Skeleton.kneeF], line(pal.main, limb));
    canvas.drawLine(p[Skeleton.kneeF], p[Skeleton.footF], line(pal.main, limb));
    canvas.drawLine(p[Skeleton.shoulder], p[Skeleton.elbowF], line(pal.main, limb));
    canvas.drawLine(p[Skeleton.elbowF], p[Skeleton.handF], line(pal.main, limb));
    canvas.drawCircle(p[Skeleton.head], ch.look.headR * 0.72 * sc, Paint()..color = pal.main..isAntiAlias = false);
  }

  @override
  bool shouldRepaint(_PortraitPainter old) => true;
}
