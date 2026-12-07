import 'package:material_ui/material_ui.dart';

import '../../../app/app_version.dart';
import '../../../app/ui/pixel_ui.dart';
import '../../input/data/input_hub.dart';
import '../../input/presentation/controls_screen.dart';
import '../../online/presentation/online_lobby.dart';
import '../../replay/presentation/replays_screen.dart';
import '../../update/presentation/update_corner.dart';
import 'character_select.dart';

/// Menú principal (docs/specs/menus.md).
class MainMenuScreen extends StatefulWidget {
  const MainMenuScreen({super.key});

  @override
  State<MainMenuScreen> createState() => _MainMenuScreenState();
}

class _MainMenuScreenState extends State<MainMenuScreen> {
  final _menu = GlobalKey<MenuListState>();
  int _frame = 0;

  void _go(Widget page) => Navigator.of(context).push(pixelRoute(page));

  @override
  Widget build(BuildContext context) {
    final items = [
      MenuItem('Tutorial',
          onSelect: () => _go(const CharacterSelectScreen(mode: PlayMode.tutorial))),
      MenuItem('Entrenamiento',
          onSelect: () => _go(const CharacterSelectScreen(mode: PlayMode.training))),
      MenuItem('Versus CPU',
          onSelect: () => _go(const CharacterSelectScreen(mode: PlayMode.versusCpu))),
      MenuItem('Versus local',
          onSelect: () => _go(const CharacterSelectScreen(mode: PlayMode.versus))),
      MenuItem('En línea', onSelect: () => _go(const OnlineLobbyScreen())),
      MenuItem('Simulador de red',
          onSelect: () => _go(const CharacterSelectScreen(mode: PlayMode.netSim))),
      MenuItem('Replays', onSelect: () => _go(const ReplaysScreen())),
      MenuItem('Controles', onSelect: () => _go(const ControlsScreen())),
      MenuItem('Notas del parche', onSelect: () => showPatchNotes(context)),
      MenuItem('Salir', onSelect: exitGame),
    ];
    final bob = (_frame ~/ 20).isEven ? 0.0 : 2.0;
    return FixedStepLoop(
      onStep: () {
        InputHub.instance.poll();
        _menu.currentState?.handle(InputHub.instance);
        if (++_frame % 20 == 0) setState(() {});
      },
      child: PixelBackdrop(
        child: Stack(children: [
          Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Transform.translate(
                offset: Offset(0, bob),
                child: Text('SAGA OF TOWER',
                    style: Px.t(44, Px.gold).copyWith(shadows: const [
                      Shadow(color: Color(0xFF9E3322), offset: Offset(4, 4)),
                      Shadow(color: Color(0xFF000000), offset: Offset(8, 8)),
                    ])),
              ),
              const SizedBox(height: 10),
              Text('Sube la Torre, piso a piso', style: Px.t(10, Px.text)),
              const SizedBox(height: 40),
              PixelPanel(child: MenuList(key: _menu, items: items)),
              const SizedBox(height: 18),
              Text('Teclado: WASD · J débil · K fuerte · L especial · Espacio salto · I escudo · U dash',
                  style: Px.t(8, Px.dim)),
            ]),
          ),
          Positioned(left: 12, bottom: 10,
              child: Text('v$appVersion', style: Px.t(8, Px.dim))),
          const Positioned(right: 12, bottom: 10, child: UpdateCorner()),
        ]),
      ),
    );
  }
}
