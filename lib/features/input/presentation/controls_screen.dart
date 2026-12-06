import 'package:material_ui/material_ui.dart';

import '../../../app/ui/pixel_ui.dart';
import '../../combat/domain/input.dart';
import '../data/input_hub.dart';
import '../domain/bindings.dart';

/// Controles (docs/specs/controles.md §4): qué dispositivo usa cada
/// jugador y reasignar cualquier acción apretando la tecla o el botón.
class ControlsScreen extends StatefulWidget {
  const ControlsScreen({super.key});

  @override
  State<ControlsScreen> createState() => _ControlsScreenState();
}

class _ControlsScreenState extends State<ControlsScreen> {
  final InputHub hub = InputHub.instance;
  final _menu = GlobalKey<MenuListState>();
  int _player = 0;
  int _profileIdx = 0;
  GameAction? _capturing;
  Map<String, (int, List<double>, int)> _base = {};
  int _captureFrames = 0;

  List<String> get _editableDevices => hub.activeDevices(_player);

  String get _editDevice {
    final devs = _editableDevices;
    if (_profileIdx >= devs.length) _profileIdx = 0;
    return devs[_profileIdx];
  }

  void _cycleDevice(int d) {
    final opts = hub.deviceOptions();
    final i = opts.indexWhere((o) => o.$1 == hub.device[_player]);
    hub.device[_player] = opts[(i + d + opts.length) % opts.length].$1;
    _profileIdx = 0;
    hub.save();
  }

  void _startCapture(GameAction a) {
    _capturing = a;
    _base = hub.snapshotPads();
    _captureFrames = 0;
  }

  void _step() {
    hub.poll();
    final a = _capturing;
    if (a != null) {
      _captureFrames++;
      if (_captureFrames > 6) {
        if (hub.keyPressed(Usb.escape) && a != GameAction.pause) {
          _capturing = null;
        } else {
          final src = hub.detect(_editDevice, _base);
          if (src != null) {
            final set = hub.profile(hub.profileKey(_editDevice));
            set.map[a] = [src];
            hub.save();
            _capturing = null;
          } else if (_captureFrames > 60 * 8) {
            _capturing = null;
          }
        }
      }
    } else {
      _menu.currentState?.handle(hub);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final dev = _editDevice;
    final key = hub.profileKey(dev);
    final set = hub.profile(key);
    final items = <MenuItem>[
      MenuItem('Jugador', value: 'P${_player + 1}',
          onLeft: () => setState(() { _player = 1 - _player; _profileIdx = 0; }),
          onRight: () => setState(() { _player = 1 - _player; _profileIdx = 0; })),
      MenuItem('Usa', value: hub.deviceLabel(hub.device[_player]),
          onLeft: () => _cycleDevice(-1), onRight: () => _cycleDevice(1)),
      MenuItem('Editando', value: hub.deviceLabel(dev),
          onLeft: () => _profileIdx = (_profileIdx - 1 + _editableDevices.length) % _editableDevices.length,
          onRight: () => _profileIdx = (_profileIdx + 1) % _editableDevices.length),
      for (final a in GameAction.values)
        MenuItem(a.label,
            value: set.of(a).isEmpty ? '—' : set.of(a).map((s) => s.label).join(' / '),
            onSelect: () => _startCapture(a)),
      MenuItem('Restaurar por defecto', onSelect: () => hub.resetProfile(key)),
      MenuItem('Volver', onSelect: () => Navigator.of(context).pop()),
    ];
    final bits = hub.read(_player);
    return FixedStepLoop(
      onStep: _step,
      child: PixelBackdrop(
        child: Center(
          child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            PixelPanel(
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('CONTROLES', style: Px.t(20, Px.gold)),
                  const SizedBox(height: 12),
                  MenuList(key: _menu, items: items, width: 760, fontSize: 10,
                      onBack: () => Navigator.of(context).pop()),
                ]),
              ),
            ),
            const SizedBox(width: 20),
            SizedBox(
              width: 300,
              child: PixelPanel(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('PRUEBA', style: Px.t(12, Px.gold)),
                  const SizedBox(height: 8),
                  Text('P${_player + 1}: ${Btn.describe(bits)}', style: Px.t(10)),
                  const SizedBox(height: 16),
                  Text('MANDOS CONECTADOS', style: Px.t(10, Px.gold)),
                  const SizedBox(height: 6),
                  if (hub.pads.pads.isEmpty)
                    Text('Ninguno. Conecta uno: se detecta solo.', style: Px.t(8, Px.dim)),
                  for (final p in hub.pads.pads)
                    Text('• ${p.name}', style: Px.t(8)),
                  const SizedBox(height: 16),
                  Text('Adaptador GameCube Mayflash: ponlo en modo PC '
                      '(interruptor). Cada puerto es un mando; asigna los '
                      'botones aquí.',
                      style: Px.t(8, Px.dim)),
                  if (_capturing != null) ...[
                    const SizedBox(height: 16),
                    Text('Aprieta una tecla o botón para:\n${_capturing!.label}\n(Esc cancela)',
                        style: Px.t(10, Px.gold)),
                  ],
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
