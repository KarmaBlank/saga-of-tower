import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import 'direct_input.dart';

/// Estado crudo de un mando en un instante.
class PadState {
  PadState(this.id, this.name, this.axisCount, this.buttonCount);

  /// Estable mientras siga conectado: `xi0`..`xi3` (XInput) o `dj0`..
  /// (DirectInput: Mayflash GameCube en modo PC, mandos genéricos).
  final String id;
  final String name;
  final int axisCount;
  final int buttonCount;

  /// Ejes normalizados a -1..1 (gatillos 0..1).
  final List<double> axes = List.filled(8, 0);
  int buttons = 0;

  /// Cruceta POV: -1 suelta, si no grados*100 (0 = arriba).
  int pov = -1;
}

typedef _RawListC = Uint32 Function(Pointer<Void>, Pointer<Uint32>, Uint32);
typedef _RawList = int Function(Pointer<Void>, Pointer<Uint32>, int);
typedef _XInputGetStateC = Uint32 Function(Uint32, Pointer<Uint8>);
typedef _XInputGetState = int Function(int, Pointer<Uint8>);

/// Lee TODOS los mandos de Windows sin plugins (docs/specs/controles.md
/// §3), por FFI y consultando una vez por cuadro:
///
/// - **XInput** (`xinput1_4.dll`): mandos de Xbox y compatibles.
/// - **DirectInput 8** ([DirectInput]): cualquier HID de juego, incluido
///   el adaptador Mayflash de GameCube en modo «PC» (cada puerto aparece
///   como un mando), mandos de PlayStation por USB, arcade sticks, etc.
///   Antes era winmm (`joyGetPosEx`), que cerraba el juego al conectar un
///   mando con el juego abierto (corrompe el heap en su hilo de avisos).
///
/// Un mando de Xbox puede salir en las dos listas; el jugador elige cuál
/// usar al asignar controles, así que no molesta.
class WindowsGamepads {
  WindowsGamepads() {
    if (!Platform.isWindows) return;
    _di = DirectInput.open();
    try {
      _rawList = DynamicLibrary.open('user32.dll')
          .lookupFunction<_RawListC, _RawList>('GetRawInputDeviceList');
    } on Object {
      _rawList = null;
    }
    for (final dll in ['xinput1_4.dll', 'xinput9_1_0.dll']) {
      try {
        _xinput = DynamicLibrary.open(dll)
            .lookupFunction<_XInputGetStateC, _XInputGetState>(
                'XInputGetState');
        break;
      } on Object {
        continue;
      }
    }
    _xstate = calloc<Uint8>(16);
    _count = calloc<Uint32>();
    rescan();
  }

  DirectInput? _di;
  _RawList? _rawList;
  _XInputGetState? _xinput;
  Pointer<Uint8>? _xstate;
  Pointer<Uint32>? _count;

  final Map<String, PadState> _pads = {};

  /// Mandos DirectInput abiertos, por id (`djN`).
  final Map<String, DiDevice> _dev = {};
  final DiState _diState = DiState();

  /// Cantidad de dispositivos de entrada la última vez (para no enumerar
  /// DirectInput si no se conectó ni desconectó nada).
  int _lastRawCount = -1;
  int _frames = 0;

  /// Mandos conectados ahora.
  Iterable<PadState> get pads => _pads.values;

  PadState? pad(String id) => _pads[id];

  /// Busca mandos nuevos o desconectados (cada 2 s, no cada cuadro).
  void rescan() {
    final xi = _xinput;
    if (xi != null) {
      for (var i = 0; i < 4; i++) {
        final id = 'xi$i';
        if (xi(i, _xstate!) == 0) {
          _pads.putIfAbsent(id, () => PadState(id, 'Mando XInput ${i + 1}', 6, 16));
        } else {
          _pads.remove(id);
        }
      }
    }
    _scanDirectInput();
  }

  /// Enumera DirectInput solo si cambió la lista de dispositivos de
  /// Windows (barato: `GetRawInputDeviceList`), y abre o cierra mandos.
  void _scanDirectInput({bool force = false}) {
    final di = _di;
    if (di == null) return;
    final list = _rawList;
    if (list != null && !force) {
      _count![0] = 0;
      list(nullptr, _count!, 16);
      final n = _count![0];
      if (n == _lastRawCount) return;
      _lastRawCount = n;
    }
    final found = di.enumerate();
    final guids = {for (final (g, _) in found) g};
    for (final e in _dev.entries.toList()) {
      if (!guids.contains(e.value.guid)) _drop(e.key);
    }
    for (final (guid, name) in found) {
      if (_dev.values.any((d) => d.guid == guid)) continue;
      final d = di.openDevice(guid, name);
      if (d == null) continue;
      var j = 0;
      while (_dev.containsKey('dj$j')) {
        j++;
      }
      final id = 'dj$j';
      _dev[id] = d;
      _pads[id] = PadState(id, name.isEmpty ? 'Mando ${j + 1}' : name,
          d.axes.clamp(0, 6), d.buttons);
    }
  }

  void _drop(String id) {
    final d = _dev.remove(id);
    if (d != null) _di?.close(d);
    _pads.remove(id);
  }

  /// Lee el estado de todos los mandos. Llamar una vez por cuadro.
  void poll() {
    if (++_frames % 120 == 0) rescan();
    final xi = _xinput;
    for (final p in _pads.values) {
      if (p.id.startsWith('xi')) {
        if (xi == null) continue;
        final i = int.parse(p.id.substring(2));
        if (xi(i, _xstate!) != 0) continue;
        final b = _xstate!;
        p.buttons = b[4] | (b[5] << 8);
        double s(int lo) {
          var v = b[lo] | (b[lo + 1] << 8);
          if (v >= 0x8000) v -= 0x10000;
          return (v / 32767).clamp(-1.0, 1.0);
        }

        p.axes[0] = s(8); // LX
        p.axes[1] = -s(10); // LY (arriba = -1, como winmm)
        p.axes[2] = s(12); // RX
        p.axes[3] = -s(14); // RY
        p.axes[4] = b[6] / 255; // LT
        p.axes[5] = b[7] / 255; // RT
        p.pov = -1;
      } else {
        final di = _di, d = _dev[p.id];
        if (di == null || d == null) continue;
        if (!di.read(d, _diState)) {
          // Desconectado: se quita en la próxima vuelta.
          d.lost = true;
          continue;
        }
        // Mismo orden que winmm (X, Y, Z, R=Rz, U=Ry, V=Rx): así las
        // asignaciones guardadas siguen valiendo.
        const order = [0, 1, 2, 5, 4, 3];
        for (var a = 0; a < 6; a++) {
          p.axes[a] = (_diState.axes[order[a]] / 32767).clamp(-1.0, 1.0);
        }
        p.buttons = _diState.buttons;
        p.pov = _diState.pov;
      }
    }
    final lost = [
      for (final e in _dev.entries)
        if (e.value.lost) e.key,
    ];
    if (lost.isNotEmpty) {
      for (final id in lost) {
        _drop(id);
      }
      _lastRawCount = -1;
    }
  }

  void dispose() {
    for (final id in _dev.keys.toList()) {
      _drop(id);
    }
    final c = _xstate, n = _count;
    if (c != null) calloc.free(c);
    if (n != null) calloc.free(n);
    _xstate = null;
    _count = null;
  }
}
