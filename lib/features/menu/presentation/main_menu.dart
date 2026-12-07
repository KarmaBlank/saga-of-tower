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
    return FixedStepLoop(
      onStep: () {
        InputHub.instance.poll();
        _menu.currentState?.handle(InputHub.instance);
      },
      child: PixelBackdrop(
        child: Stack(children: [
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  PxSpace.xl, PxSpace.xl, PxSpace.xl, PxSpace.md),
              child: Column(children: [
                Text('SAGA OF TOWER',
                    style: Px.display().copyWith(shadows: const [
                      Shadow(color: Color(0xFF6E3A2A), offset: Offset(4, 4)),
                      Shadow(color: Px.shadow, offset: Offset(8, 8)),
                    ])),
                const SizedBox(height: PxSpace.sm),
                Text('Sube la Torre, piso a piso', style: Px.detail(Px.subtitle)),
                const Spacer(),
                PixelPanel(
                  padding: PxSpace.sm,
                  child: MenuList(key: _menu, items: items, width: 400),
                ),
                const Spacer(),
                const PixelKeyBar([
                  ('W A S D', 'moverse'),
                  ('J', 'débil'),
                  ('K', 'fuerte'),
                  ('L', 'especial'),
                  ('Espacio', 'salto'),
                  ('I', 'escudo'),
                  ('U', 'dash'),
                ]),
                const SizedBox(height: PxSpace.sm),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('v$appVersion', style: Px.label()),
                ),
              ]),
            ),
          ),
          const Positioned(right: PxSpace.md, bottom: PxSpace.md, child: UpdateCorner()),
        ]),
      ),
    );
  }
}
