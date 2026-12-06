import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Estado crudo de un mando en un instante.
class PadState {
  PadState(this.id, this.name, this.axisCount, this.buttonCount);

  /// Estable mientras siga conectado: `xi0`..`xi3` (XInput) o `dj0`..
  /// (DirectInput/winmm: Mayflash GameCube en modo PC, mandos genéricos).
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

typedef _JoyGetNumDevsC = Uint32 Function();
typedef _JoyGetNumDevs = int Function();
typedef _JoyGetPosExC = Uint32 Function(Uint32, Pointer<Uint32>);
typedef _JoyGetPosEx = int Function(int, Pointer<Uint32>);
typedef _JoyGetDevCapsC = Uint32 Function(IntPtr, Pointer<Uint8>, Uint32);
typedef _JoyGetDevCaps = int Function(int, Pointer<Uint8>, int);
typedef _XInputGetStateC = Uint32 Function(Uint32, Pointer<Uint8>);
typedef _XInputGetState = int Function(int, Pointer<Uint8>);

/// Lee TODOS los mandos de Windows sin plugins (docs/specs/controles.md
/// §3), por FFI y consultando una vez por cuadro:
///
/// - **XInput** (`xinput1_4.dll`): mandos de Xbox y compatibles.
/// - **winmm `joyGetPosEx`** (DirectInput clásico): cualquier HID de
///   juego, incluido el adaptador Mayflash de GameCube en modo «PC» (cada
///   puerto aparece como un mando), mandos de PlayStation por USB, arcade
///   sticks, etc.
///
/// Un mando de Xbox puede salir en las dos listas; el jugador elige cuál
/// usar al asignar controles, así que no molesta.
class WindowsGamepads {
  WindowsGamepads() {
    if (!Platform.isWindows) return;
    try {
      final winmm = DynamicLibrary.open('winmm.dll');
      _numDevs = winmm.lookupFunction<_JoyGetNumDevsC, _JoyGetNumDevs>(
          'joyGetNumDevs');
      _getPos = winmm
          .lookupFunction<_JoyGetPosExC, _JoyGetPosEx>('joyGetPosEx');
      _getCaps = winmm.lookupFunction<_JoyGetDevCapsC, _JoyGetDevCaps>(
          'joyGetDevCapsW');
    } on Object {
      _getPos = null;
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
    _joyInfo = calloc<Uint32>(13);
    _caps = calloc<Uint8>(_capsSize);
    _xstate = calloc<Uint8>(16);
    rescan();
  }

  static const int _capsSize = 728;
  static const int _joyReturnAll = 0xFF;

  _JoyGetNumDevs? _numDevs;
  _JoyGetPosEx? _getPos;
  _JoyGetDevCaps? _getCaps;
  _XInputGetState? _xinput;
  Pointer<Uint32>? _joyInfo;
  Pointer<Uint8>? _caps;
  Pointer<Uint8>? _xstate;

  final Map<String, PadState> _pads = {};
  final Map<int, List<(int, int)>> _ranges = {};
  int _frames = 0;

  /// Mandos conectados ahora.
  Iterable<PadState> get pads => _pads.values;

  PadState? pad(String id) => _pads[id];

  /// Busca mandos nuevos o desconectados. Consultar un mando que no está
  /// es lento en winmm, por eso se hace cada 2 s y no cada cuadro.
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
    final getPos = _getPos, getCaps = _getCaps, numDevs = _numDevs;
    if (getPos != null && getCaps != null && numDevs != null) {
      final n = numDevs().clamp(0, 16);
      for (var j = 0; j < n; j++) {
        final id = 'dj$j';
        _joyInfo![0] = 52;
        _joyInfo![1] = _joyReturnAll;
        if (getPos(j, _joyInfo!) != 0) {
          _pads.remove(id);
          continue;
        }
        if (_pads.containsKey(id)) continue;
        if (getCaps(j, _caps!, _capsSize) != 0) continue;
        final name = Pointer<Utf16>.fromAddress(_caps!.address + 4)
            .toDartString(length: 32)
            .split('\x00')
            .first
            .trim();
        final u = _caps!.cast<Uint32>();
        // Rangos de X, Y, Z, R, U, V (JOYCAPSW, offsets en DWORD).
        _ranges[j] = [
          (u[17], u[18]), (u[19], u[20]), (u[21], u[22]), //
          (u[26], u[27]), (u[28], u[29]), (u[30], u[31]),
        ];
        final axes = u[34];
        final buttons = u[23];
        _pads[id] = PadState(id, name.isEmpty ? 'Mando ${j + 1}' : name,
            axes.clamp(0, 6), buttons.clamp(0, 32));
      }
    }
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
        final j = int.parse(p.id.substring(2));
        final getPos = _getPos;
        if (getPos == null) continue;
        _joyInfo![0] = 52;
        _joyInfo![1] = _joyReturnAll;
        if (getPos(j, _joyInfo!) != 0) continue;
        final info = _joyInfo!;
        final ranges = _ranges[j]!;
        // dwXpos, dwYpos, dwZpos, dwRpos, dwUpos, dwVpos
        for (var a = 0; a < 6; a++) {
          final (lo, hi) = ranges[a];
          final raw = info[2 + a];
          p.axes[a] = hi > lo ? ((raw - lo) / (hi - lo) * 2 - 1).clamp(-1.0, 1.0) : 0;
        }
        p.buttons = info[8];
        final pov = info[10];
        p.pov = pov == 0xFFFF || pov > 36000 ? -1 : pov;
      }
    }
  }

  void dispose() {
    final a = _joyInfo, b = _caps, c = _xstate;
    if (a != null) calloc.free(a);
    if (b != null) calloc.free(b);
    if (c != null) calloc.free(c);
    _joyInfo = null;
    _caps = null;
    _xstate = null;
  }
}
