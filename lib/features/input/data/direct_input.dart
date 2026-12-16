import 'dart:ffi';

import 'package:ffi/ffi.dart';

/// Un mando DirectInput abierto.
class DiDevice {
  DiDevice._(this.guid, this.name, this._dev, this.axes, this.buttons);

  /// GUID de la instancia (estable mientras siga conectado).
  final String guid;
  final String name;
  final Pointer<IntPtr> _dev;
  final int axes, buttons;
  bool lost = false;
}

/// Estado de [DIJOYSTATE] ya leído.
class DiState {
  /// lX, lY, lZ, lRx, lRy, lRz, slider 0, slider 1 (‑32768..32767).
  final List<int> axes = List.filled(8, 0);
  int buttons = 0;

  /// Primera cruceta: centésimas de grado, -1 suelta.
  int pov = -1;
}

typedef _CreateC = Int32 Function(
    IntPtr, Uint32, Pointer<Uint8>, Pointer<IntPtr>, IntPtr);
typedef _Create = int Function(int, int, Pointer<Uint8>, Pointer<IntPtr>, int);
typedef _GetModuleC = IntPtr Function(Pointer<Utf16>);
typedef _GetModule = int Function(Pointer<Utf16>);

typedef _EnumCb = Int32 Function(Pointer<Uint8>, Pointer<Void>);
typedef _EnumDevicesC = Int32 Function(IntPtr, Uint32,
    Pointer<NativeFunction<_EnumCb>>, Pointer<Void>, Uint32);
typedef _EnumDevices = int Function(
    int, int, Pointer<NativeFunction<_EnumCb>>, Pointer<Void>, int);
typedef _CreateDeviceC = Int32 Function(
    IntPtr, Pointer<Uint8>, Pointer<IntPtr>, IntPtr);
typedef _CreateDevice = int Function(int, Pointer<Uint8>, Pointer<IntPtr>, int);
typedef _ThisC = Int32 Function(IntPtr);
typedef _This = int Function(int);
typedef _ThisPtrC = Int32 Function(IntPtr, Pointer<Uint8>);
typedef _ThisPtr = int Function(int, Pointer<Uint8>);
typedef _SetPropC = Int32 Function(IntPtr, IntPtr, Pointer<Uint8>);
typedef _SetProp = int Function(int, int, Pointer<Uint8>);
typedef _GetStateC = Int32 Function(IntPtr, Uint32, Pointer<Uint8>);
typedef _GetState = int Function(int, int, Pointer<Uint8>);

/// Mandos genéricos por **DirectInput 8** (`dinput8.dll`) y FFI, sin
/// plugins (docs/specs/controles.md §3). Reemplaza a winmm
/// (`joyGetPosEx`): su hilo de avisos de Windows corrompe el heap cuando
/// se conecta un mando con el juego abierto (el Mayflash, que aparece como
/// 4 mandos de golpe, lo cerraba). Lo mismo que usan SDL y SFML.
///
/// Todo en el hilo que llama (una vez por cuadro). El nivel de
/// cooperación por defecto es «en segundo plano, no exclusivo»: no hace
/// falta ventana.
class DirectInput {
  DirectInput._(this._di);

  /// `null` si DirectInput 8 no está disponible.
  static DirectInput? open() {
    try {
      final lib = DynamicLibrary.open('dinput8.dll');
      final create =
          lib.lookupFunction<_CreateC, _Create>('DirectInput8Create');
      final k32 = DynamicLibrary.open('kernel32.dll');
      final getModule =
          k32.lookupFunction<_GetModuleC, _GetModule>('GetModuleHandleW');
      final hinst = getModule(nullptr);
      final iid = _guid(0xBF798031, 0x483A, 0x4DA2,
          [0xAA, 0x99, 0x5D, 0x64, 0xED, 0x36, 0x97, 0x00]);
      final out = calloc<IntPtr>();
      final hr = create(hinst, 0x0800, iid, out, 0);
      final di = out.value;
      calloc.free(out);
      if (hr < 0 || di == 0) return null;
      _format ??= _buildFormat();
      return DirectInput._(di);
    } on Object {
      return null;
    }
  }

  final int _di;

  /// Mandos de juego conectados: (GUID de instancia, nombre).
  List<(String, String)> enumerate() {
    _found.clear();
    final fn = Pointer<NativeFunction<_EnumDevicesC>>.fromAddress(_slot(_di, 4)).asFunction<_EnumDevices>();
    // DI8DEVCLASS_GAMECTRL = 4, DIEDFL_ATTACHEDONLY = 1.
    fn(_di, 4, Pointer.fromFunction<_EnumCb>(_onDevice, 1), nullptr, 1);
    return [..._found];
  }

  /// Abre el mando [guid] (de [enumerate]). `null` si falla.
  DiDevice? openDevice(String guid, String name) {
    final g = _guidFromString(guid);
    final out = calloc<IntPtr>();
    try {
      final hr = Pointer<NativeFunction<_CreateDeviceC>>.fromAddress(_slot(_di, 3)).asFunction<_CreateDevice>()(_di, g, out, 0);
      final dev = out.value;
      if (hr < 0 || dev == 0) return null;
      // SetDataFormat(c_dfDIJoystick armado a mano).
      if (Pointer<NativeFunction<_ThisPtrC>>.fromAddress(_slot(dev, 11)).asFunction<_ThisPtr>()(dev, _format!.cast()) < 0) {
        Pointer<NativeFunction<_ThisC>>.fromAddress(_slot(dev, 2)).asFunction<_This>()(dev);
        return null;
      }
      // Rango de todos los ejes: -32768..32767 (DIPROP_RANGE, DIPH_DEVICE).
      final range = calloc<Uint8>(24);
      final r = range.cast<Int32>();
      r[0] = 24;
      r[1] = 16;
      r[2] = 0;
      r[3] = 0;
      r[4] = -32768;
      r[5] = 32767;
      Pointer<NativeFunction<_SetPropC>>.fromAddress(_slot(dev, 6)).asFunction<_SetProp>()(dev, 4, range);
      calloc.free(range);
      // Capacidades (DIDEVCAPS): cuántos ejes y botones.
      final caps = calloc<Uint32>(11);
      caps[0] = 44;
      var axes = 6, buttons = 32;
      if (Pointer<NativeFunction<_ThisPtrC>>.fromAddress(_slot(dev, 3)).asFunction<_ThisPtr>()(dev, caps.cast()) >= 0) {
        axes = caps[3].clamp(0, 8);
        buttons = caps[4].clamp(0, 32);
      }
      calloc.free(caps);
      Pointer<NativeFunction<_ThisC>>.fromAddress(_slot(dev, 7)).asFunction<_This>()(dev); // Acquire
      final p = calloc<IntPtr>()..value = dev;
      return DiDevice._(guid, name, p, axes, buttons);
    } finally {
      calloc.free(out);
      calloc.free(g);
    }
  }

  /// Lee [d] en [out]. `false` si se desconectó (o no se pudo leer).
  bool read(DiDevice d, DiState out) {
    final dev = d._dev.value;
    if (dev == 0) return false;
    Pointer<NativeFunction<_ThisC>>.fromAddress(_slot(dev, 25)).asFunction<_This>()(dev); // Poll
    var hr = Pointer<NativeFunction<_GetStateC>>.fromAddress(_slot(dev, 9)).asFunction<_GetState>()(dev, 80, _state);
    if (hr < 0) {
      // Perdido o sin adquirir: reintentar una vez.
      Pointer<NativeFunction<_ThisC>>.fromAddress(_slot(dev, 7)).asFunction<_This>()(dev);
      Pointer<NativeFunction<_ThisC>>.fromAddress(_slot(dev, 25)).asFunction<_This>()(dev);
      hr = Pointer<NativeFunction<_GetStateC>>.fromAddress(_slot(dev, 9)).asFunction<_GetState>()(dev, 80, _state);
      if (hr < 0) return false;
    }
    final s = _state.cast<Int32>();
    for (var a = 0; a < 6; a++) {
      out.axes[a] = s[a];
    }
    out.axes[6] = s[6];
    out.axes[7] = s[7];
    final pov = _state.cast<Uint32>()[8];
    out.pov = (pov & 0xFFFF) == 0xFFFF || pov > 36000 ? -1 : pov;
    var b = 0;
    for (var i = 0; i < 32; i++) {
      if (_state[48 + i] & 0x80 != 0) b |= 1 << i;
    }
    out.buttons = b;
    return true;
  }

  void close(DiDevice d) {
    final dev = d._dev.value;
    if (dev != 0) {
      Pointer<NativeFunction<_ThisC>>.fromAddress(_slot(dev, 8)).asFunction<_This>()(dev); // Unacquire
      Pointer<NativeFunction<_ThisC>>.fromAddress(_slot(dev, 2)).asFunction<_This>()(dev); // Release
    }
    d._dev.value = 0;
    calloc.free(d._dev);
  }

  // ------------------------------------------------------------------

  static final Pointer<Uint8> _state = calloc<Uint8>(80);
  static Pointer<Uint8>? _format;
  static final List<(String, String)> _found = [];

  /// Llamada por EnumDevices con cada DIDEVICEINSTANCEW (en este hilo).
  static int _onDevice(Pointer<Uint8> inst, Pointer<Void> ref) {
    final guid = _guidToString(inst + 4);
    // tszProductName: después de dwSize, 2 GUID, dwDevType y
    // tszInstanceName[260] → 4 + 16 + 16 + 4 + 520 = 560.
    final name = (inst + 560)
        .cast<Utf16>()
        .toDartString(length: 260)
        .split('\x00')
        .first
        .trim();
    _found.add((guid, name));
    return 1; // DIENUM_CONTINUE
  }

  /// Dirección de la función [slot] de la tabla virtual del objeto COM.
  static int _slot(int obj, int slot) {
    final vtbl = Pointer<IntPtr>.fromAddress(obj).value;
    return Pointer<IntPtr>.fromAddress(vtbl)[slot];
  }

  static Pointer<Uint8> _guid(int d1, int d2, int d3, List<int> d4) {
    final g = calloc<Uint8>(16);
    g.cast<Uint32>()[0] = d1;
    (g + 4).cast<Uint16>()[0] = d2;
    (g + 6).cast<Uint16>()[0] = d3;
    for (var i = 0; i < 8; i++) {
      g[8 + i] = d4[i];
    }
    return g;
  }

  static String _guidToString(Pointer<Uint8> g) =>
      [for (var i = 0; i < 16; i++) g[i].toRadixString(16).padLeft(2, '0')]
          .join();

  static Pointer<Uint8> _guidFromString(String s) {
    final g = calloc<Uint8>(16);
    for (var i = 0; i < 16; i++) {
      g[i] = int.parse(s.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return g;
  }

  /// `c_dfDIJoystick` (no está en la DLL, vive en dinput8.lib): 6 ejes,
  /// 2 sliders, 4 crucetas y 32 botones, todos opcionales, sobre un
  /// DIJOYSTATE de 80 bytes.
  static Pointer<Uint8> _buildFormat() {
    List<int> tail(int last) =>
        [0xBF, 0xC7, 0x44, 0x45, 0x53, 0x54, 0x00, 0x00]..[7] = last;
    final x = _guid(0xA36D02E0, 0xC9F3, 0x11CF, tail(0));
    final y = _guid(0xA36D02E1, 0xC9F3, 0x11CF, tail(0));
    final z = _guid(0xA36D02E2, 0xC9F3, 0x11CF, tail(0));
    final rx = _guid(0xA36D02F4, 0xC9F3, 0x11CF, tail(0));
    final ry = _guid(0xA36D02F5, 0xC9F3, 0x11CF, tail(0));
    final rz = _guid(0xA36D02E3, 0xC9F3, 0x11CF, tail(0));
    final slider = _guid(0xA36D02E4, 0xC9F3, 0x11CF, tail(0));
    final pov = _guid(0xA36D02F2, 0xC9F3, 0x11CF, tail(0));
    const axis = 0x80FFFF03, button = 0x80FFFF0C, hat = 0x80FFFF10;
    const aspect = 0x100; // DIDOI_ASPECTPOSITION
    final objs = <(Pointer<Uint8>?, int, int, int)>[
      (x, 0, axis, aspect),
      (y, 4, axis, aspect),
      (z, 8, axis, aspect),
      (rx, 12, axis, aspect),
      (ry, 16, axis, aspect),
      (rz, 20, axis, aspect),
      (slider, 24, axis, aspect),
      (slider, 28, axis, aspect),
      for (var i = 0; i < 4; i++) (pov, 32 + i * 4, hat, 0),
      for (var i = 0; i < 32; i++) (null, 48 + i, button, 0),
    ];
    // DIOBJECTDATAFORMAT en x64: pguid(8) dwOfs(4) dwType(4) dwFlags(4)
    // + relleno(4) = 24.
    final list = calloc<Uint8>(objs.length * 24);
    for (var i = 0; i < objs.length; i++) {
      final (g, ofs, type, flags) = objs[i];
      final o = list + i * 24;
      o.cast<IntPtr>()[0] = g?.address ?? 0;
      (o + 8).cast<Uint32>()[0] = ofs;
      (o + 12).cast<Uint32>()[0] = type;
      (o + 16).cast<Uint32>()[0] = flags;
    }
    // DIDATAFORMAT en x64: 5 DWORD + relleno + puntero = 32.
    final f = calloc<Uint8>(32);
    final d = f.cast<Uint32>();
    d[0] = 32; // dwSize
    d[1] = 24; // dwObjSize
    d[2] = 1; // DIDF_ABSAXIS
    d[3] = 80; // dwDataSize
    d[4] = objs.length;
    (f + 24).cast<IntPtr>()[0] = list.address;
    return f;
  }
}
