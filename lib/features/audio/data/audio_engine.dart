import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../domain/mixer.dart';

/// Motor de audio (docs/specs/audio.md §5): un isolate propio abre la
/// salida `waveOut` de winmm y la llena con la mezcla de [Mixer]. Reemplaza
/// a `PlaySoundW(SND_MEMORY | SND_ASYNC)`, que toca un sonido a la vez y
/// es una causa conocida de corrupción del heap al llamarlo seguido.
///
/// El hilo del juego solo manda mensajes (registrar, tocar); si el juego
/// se traba un momento, el audio sigue porque se llena en otro isolate.
class AudioEngine {
  AudioEngine._();

  static const int rate = 22050;

  /// `null` fuera de Windows o en pruebas: no suena nada.
  static final AudioEngine? instance = (!Platform.isWindows ||
          Platform.environment.containsKey('FLUTTER_TEST'))
      ? null
      : (AudioEngine._().._start());

  SendPort? _port;

  /// «abriendo», «listo» o «sin audio: …» (lo informa el isolate).
  String status = 'abriendo';
  final List<Object> _pending = [];
  int _nextId = 0;

  void _start() {
    final rx = ReceivePort();
    rx.listen((m) {
      if (m is SendPort) {
        _port = m;
        for (final p in _pending) {
          m.send(p);
        }
        _pending.clear();
      } else if (m is String) {
        status = m;
      }
    });
    Isolate.spawn(_audioMain, rx.sendPort, debugName: 'audio')
        .catchError((Object _) => Isolate.current);
  }

  void _send(Object msg) {
    final p = _port;
    if (p == null) {
      _pending.add(msg);
    } else {
      p.send(msg);
    }
  }

  /// Registra un sonido (muestras -1..1 a [rate] Hz, mono) y da su número.
  int register(Float32List samples) {
    final id = _nextId++;
    _send(['reg', id, samples]);
    return id;
  }

  void play(int id, {double gain = 1}) => _send(['play', id, gain]);

  void stopAll() => _send(const ['stop']);
}

// ------------------------------------------------------------ isolate

typedef _WaveOutOpenC = Uint32 Function(
    Pointer<IntPtr>, Uint32, Pointer<Uint8>, IntPtr, IntPtr, Uint32);
typedef _WaveOutOpen = int Function(
    Pointer<IntPtr>, int, Pointer<Uint8>, int, int, int);
typedef _WaveOutHdrC = Uint32 Function(IntPtr, Pointer<Uint8>, Uint32);
typedef _WaveOutHdr = int Function(int, Pointer<Uint8>, int);
typedef _CreateEventC = IntPtr Function(
    Pointer<Void>, Int32, Int32, Pointer<Void>);
typedef _CreateEvent = int Function(Pointer<Void>, int, int, Pointer<Void>);
typedef _WaitC = Uint32 Function(IntPtr, Uint32);
typedef _Wait = int Function(int, int);

const int _waveMapper = 0xFFFFFFFF;
const int _callbackEvent = 0x00050000;
const int _whdrDone = 0x1;
const int _hdrSize = 48; // WAVEHDR en 64 bits
const int _bufSamples = 256; // ~11,6 ms
const int _bufCount = 3; // ~35 ms de cola

Future<void> _audioMain(SendPort toMain) async {
  final mixer = Mixer();
  final rx = ReceivePort();
  rx.listen((m) {
    if (m is! List) return;
    switch (m[0]) {
      case 'reg':
        mixer.register(m[1] as int, m[2] as Float32List);
      case 'play':
        mixer.play(m[1] as int, gain: m[2] as double);
      case 'stop':
        mixer.stopAll();
    }
  });
  toMain.send(rx.sendPort);

  late final _WaveOutHdr write;
  late final _Wait wait;
  late final int hwo, event;
  final hdrs = <Pointer<Uint8>>[];
  final pcm = <Int16List>[];
  try {
    final winmm = DynamicLibrary.open('winmm.dll');
    final k32 = DynamicLibrary.open('kernel32.dll');
    final open =
        winmm.lookupFunction<_WaveOutOpenC, _WaveOutOpen>('waveOutOpen');
    final prepare = winmm
        .lookupFunction<_WaveOutHdrC, _WaveOutHdr>('waveOutPrepareHeader');
    write = winmm.lookupFunction<_WaveOutHdrC, _WaveOutHdr>('waveOutWrite');
    wait = k32.lookupFunction<_WaitC, _Wait>('WaitForSingleObject');
    event = k32
        .lookupFunction<_CreateEventC, _CreateEvent>('CreateEventW')(
            nullptr, 0, 0, nullptr);
    if (event == 0) {
      toMain.send('sin audio: CreateEvent');
      return;
    }

    // WAVEFORMATEX: PCM, mono, 22 050 Hz, 16 bits (18 bytes).
    final fmt = calloc<Uint8>(18);
    final f = ByteData(18)
      ..setUint16(0, 1, Endian.little)
      ..setUint16(2, 1, Endian.little)
      ..setUint32(4, AudioEngine.rate, Endian.little)
      ..setUint32(8, AudioEngine.rate * 2, Endian.little)
      ..setUint16(12, 2, Endian.little)
      ..setUint16(14, 16, Endian.little)
      ..setUint16(16, 0, Endian.little);
    fmt.asTypedList(18).setAll(0, f.buffer.asUint8List());
    final phwo = calloc<IntPtr>();
    final r = open(phwo, _waveMapper, fmt, event, 0, _callbackEvent);
    hwo = phwo.value;
    calloc.free(phwo);
    calloc.free(fmt);
    if (r != 0) {
      toMain.send('sin audio: waveOutOpen $r');
      return;
    }

    // Búferes y cabeceras viven mientras viva el proceso (el driver los
    // lee desde su hilo): nunca se liberan.
    for (var i = 0; i < _bufCount; i++) {
      final data = calloc<Int16>(_bufSamples);
      final h = calloc<Uint8>(_hdrSize);
      Pointer<IntPtr>.fromAddress(h.address).value = data.address;
      Pointer<Uint32>.fromAddress(h.address + 8).value = _bufSamples * 2;
      if (prepare(hwo, h, _hdrSize) != 0) {
        toMain.send('sin audio: waveOutPrepareHeader');
        return;
      }
      hdrs.add(h);
      pcm.add(data.asTypedList(_bufSamples));
    }
  } on Object catch (e) {
    toMain.send('sin audio: $e'); // el juego sigue igual
    return;
  }
  toMain.send('listo');

  final flags = [
    for (final h in hdrs) Pointer<Uint32>.fromAddress(h.address + 24),
  ];
  final fresh = List.filled(_bufCount, true);
  while (true) {
    for (var i = 0; i < _bufCount; i++) {
      if (fresh[i] || flags[i].value & _whdrDone != 0) {
        fresh[i] = false;
        mixer.render(pcm[i]);
        flags[i].value = flags[i].value & ~_whdrDone;
        write(hwo, hdrs[i], _hdrSize);
      }
    }
    // Espera el aviso de «búfer terminado» (o 4 ms) y deja pasar los
    // mensajes del juego.
    wait(event, 4);
    await Future<void>.delayed(Duration.zero);
  }
}
