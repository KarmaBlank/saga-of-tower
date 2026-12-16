import 'dart:math' as math;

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
          // Cuenta lo que se apriete en cualquier dispositivo del jugador
          // (no solo el que dice «Editando»): con el mando en la mano no
          // hace falta ir a elegirlo con el mouse.
          final devs = _editableDevices;
          _base = hub.relaxBase(_base);
          final order = [_editDevice, ...devs.where((d) => d != _editDevice)];
          InputSource? src;
          String? from;
          for (final d in order) {
            src = hub.detect(d, _base);
            if (src != null) {
              from = d;
              break;
            }
          }
          if (src != null && from != null) {
            final set = hub.profile(hub.profileKey(from));
            set.map[a] = [src];
            hub.save();
            _profileIdx = devs.indexOf(from).clamp(0, devs.length - 1);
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

  static bool _isPad(String dev) => dev != 'kb1' && dev != 'kb2';

  /// Qué jugador lee este mando ahora (« (P1)», « (P1 y P2)» o nada).
  String _who(String id) {
    final ps = [
      for (var p = 0; p < 2; p++)
        if (hub.activeDevices(p).contains(id)) 'P${p + 1}',
    ];
    return ps.isEmpty ? '' : ' (${ps.join(' y ')})';
  }

  /// Ajusta zona muerta / sensibilidad del perfil (pasos de 5 % y 10 %).
  void _tune(BindingSet set, {double dz = 0, double sens = 0}) {
    double snap(double v, double step) => (v / step).round() * step;
    set.deadzone = snap(
      set.deadzone + dz,
      0.05,
    ).clamp(BindingSet.minDeadzone, BindingSet.maxDeadzone);
    set.sensitivity = snap(
      set.sensitivity + sens,
      0.1,
    ).clamp(BindingSet.minSensitivity, BindingSet.maxSensitivity);
    hub.save();
  }

  /// Lectura en vivo del stick horizontal del mando que se edita: cuánto
  /// cuenta la inclinación y qué hace el personaje con ella.
  String? _stickReadout(String dev, BindingSet set) {
    final p = hub.pads.pad(dev);
    if (p == null) return null;
    var best = 0.0;
    for (final a in const [GameAction.left, GameAction.right]) {
      for (final s in set.of(a)) {
        if (s is PadAxis) best = math.max(best, hub.axisTilt(p, s, set));
      }
    }
    final what = best > InputHub.runThreshold
        ? 'corre'
        : best > InputHub.walkThreshold
        ? 'camina'
        : 'quieto';
    return 'Stick ↔: ${(best * 100).round()} % · $what';
  }

  @override
  Widget build(BuildContext context) {
    final dev = _editDevice;
    final key = hub.profileKey(dev);
    final set = hub.profile(key);
    final items = <MenuItem>[
      MenuItem(
        'Jugador',
        value: 'P${_player + 1}',
        onLeft: () => setState(() {
          _player = 1 - _player;
          _profileIdx = 0;
        }),
        onRight: () => setState(() {
          _player = 1 - _player;
          _profileIdx = 0;
        }),
      ),
      MenuItem(
        'Usa',
        value: hub.deviceLabel(hub.device[_player]),
        onLeft: () => _cycleDevice(-1),
        onRight: () => _cycleDevice(1),
      ),
      MenuItem(
        'Editando',
        value: hub.deviceLabel(dev),
        onLeft: () => _profileIdx =
            (_profileIdx - 1 + _editableDevices.length) %
            _editableDevices.length,
        onRight: () =>
            _profileIdx = (_profileIdx + 1) % _editableDevices.length,
      ),
      for (final a in GameAction.values)
        MenuItem(
          a.label,
          value: set.of(a).isEmpty
              ? '—'
              : set.of(a).map((s) => s.label).join(' / '),
          onSelect: () => _startCapture(a),
        ),
      if (_isPad(dev)) ...[
        MenuItem(
          'Zona muerta del stick',
          value: '${(set.deadzone * 100).round()} %',
          onLeft: () => _tune(set, dz: -0.05),
          onRight: () => _tune(set, dz: 0.05),
        ),
        MenuItem(
          'Sensibilidad del stick',
          value: '${(set.sensitivity * 100).round()} %',
          onLeft: () => _tune(set, sens: -0.1),
          onRight: () => _tune(set, sens: 0.1),
        ),
      ],
      MenuItem('Restaurar por defecto', onSelect: () => hub.resetProfile(key)),
      MenuItem('Volver', onSelect: () => Navigator.of(context).pop()),
    ];
    final bits = hub.read(_player);
    return FixedStepLoop(
      onStep: _step,
      child: PixelScreen(
        title: 'CONTROLES',
        keys: const [
          ('◀ ▶', 'cambiar'),
          ('Enter', 'reasignar'),
          ('Esc', 'volver'),
        ],
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: PixelPanel(
                padding: PxSpace.sm,
                child: SingleChildScrollView(
                  child: MenuList(
                    key: _menu,
                    items: items,
                    width: 700,
                    fontSize: 10,
                    onBack: () => Navigator.of(context).pop(),
                  ),
                ),
              ),
            ),
            const SizedBox(width: PxSpace.lg),
            SizedBox(
              width: 320,
              child: PixelPanel(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_capturing != null) ...[
                        Text(
                          'Aprieta una tecla o botón para',
                          style: Px.detail(Px.text),
                        ),
                        Text(_capturing!.label, style: Px.body(Px.gold)),
                        const SizedBox(height: PxSpace.xs),
                        const PixelKeyHint('Esc', 'cancelar'),
                        const SizedBox(height: PxSpace.lg),
                      ],
                      const PixelSectionHeader('PRUEBA'),
                      Text(
                        'P${_player + 1}: ${Btn.describe(bits)}',
                        style: Px.detail(Px.text),
                      ),
                      if (_stickReadout(dev, set) case final r?)
                        Text(r, style: Px.detail(Px.gold)),
                      const SizedBox(height: PxSpace.lg),
                      const PixelSectionHeader('MANDOS'),
                      if (hub.pads.pads.isEmpty)
                        Text(
                          'Ninguno. Conecta uno: se detecta solo.',
                          style: Px.detail(),
                        ),
                      for (final p in hub.pads.pads)
                        Text(
                          '${p.touched ? '▶' : '·'} ${p.label}${_who(p.id)}',
                          style: Px.detail(p.touched ? Px.gold : Px.text),
                        ),
                      if (hub.pads.pads.isNotEmpty)
                        Text('▶ = lo estás tocando ahora', style: Px.detail()),
                      const SizedBox(height: PxSpace.lg),
                      Text(
                        'GameCube (Mayflash): ponlo en modo PC. Cada puerto es '
                        'un mando; asigna los botones aquí.',
                        style: Px.detail(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
