import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

import '../application/replay_sink.dart';
import '../domain/replay.dart';
import 'replay_codec.dart';

/// Un replay de la carpeta, ya leído (o el error de leerlo).
class ReplayEntry {
  ReplayEntry(this.file, this.replay, this.error);
  final File file;
  final Replay? replay;
  final String? error;
}

/// Carpeta de replays del usuario: `Documentos\Saga of Tower\replays`
/// (docs/specs/replays.md §4). Guarda en otro isolate: re-simular y
/// comprimir una partida no traba el cuadro.
class ReplayStore implements ReplaySink {
  ReplayStore([this._dir]);

  static final ReplayStore instance = ReplayStore();

  Directory? _dir;
  Directory get dir => _dir ??= Directory(
      '${_documentsDir()}${Platform.pathSeparator}Saga of Tower'
      '${Platform.pathSeparator}replays');

  /// Último guardado en curso (las pruebas lo esperan).
  Future<File?>? lastSave;

  @override
  void save(Replay draft) {
    if (draft.frames < minReplayFrames) return;
    lastSave = saveNow(draft);
  }

  /// Recorta, calcula el checksum final, codifica y escribe. Devuelve el
  /// archivo, o `null` si no se pudo (sin carpeta, disco lleno...).
  Future<File?> saveNow(Replay draft) async {
    final folder = dir.path;
    try {
      return File(await _writeInIsolate(draft, folder));
    } on Object {
      return null; // grabar es un extra: nunca rompe la partida
    }
  }

  // Estático: el closure que viaja al isolate no tiene que llevar `this`.
  static Future<String> _writeInIsolate(Replay draft, String folder) =>
      Isolate.run(() => writeSync(draft, folder));

  /// Lo que corre en el isolate. Devuelve la ruta escrita.
  static String writeSync(Replay draft, String folder) {
    final r = draft.finalized();
    final bytes = ReplayCodec.encode(r);
    Directory(folder).createSync(recursive: true);
    final base = '$folder${Platform.pathSeparator}${fileStem(r)}';
    var path = '$base${ReplayCodec.extension}';
    for (var k = 2; File(path).existsSync(); k++) {
      path = '${base}_$k${ReplayCodec.extension}';
    }
    File(path).writeAsBytesSync(bytes, flush: true);
    return path;
  }

  /// `2026-12-06_14-30-05_Kael_vs_Brisa` (hora local).
  static String fileStem(Replay r) {
    final t = DateTime.fromMillisecondsSinceEpoch(r.recordedAt * 1000);
    String two(int v) => v.toString().padLeft(2, '0');
    String clean(String s) {
      final out = s.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '');
      return out.isEmpty ? 'X' : out;
    }

    return '${t.year}-${two(t.month)}-${two(t.day)}_'
        '${two(t.hour)}-${two(t.minute)}-${two(t.second)}_'
        '${clean(r.characterName(0))}_vs_${clean(r.characterName(1))}';
  }

  /// Todos los replays, el más nuevo primero.
  Future<List<ReplayEntry>> list() async {
    final d = dir;
    if (!d.existsSync()) return [];
    final files = d
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith(ReplayCodec.extension))
        .toList()
      ..sort((a, b) => b.path.compareTo(a.path));
    return [for (final f in files) await load(f)];
  }

  Future<ReplayEntry> load(File f) async {
    try {
      return ReplayEntry(f, ReplayCodec.decode(await f.readAsBytes()), null);
    } on FormatException catch (e) {
      return ReplayEntry(f, null, e.message);
    } on FileSystemException catch (e) {
      return ReplayEntry(f, null, e.message);
    }
  }
}

// --- Carpeta Documentos ------------------------------------------------

/// `Documentos` de verdad (puede estar movida a OneDrive u otro disco):
/// SHGetKnownFolderPath(FOLDERID_Documents). Si falla, %USERPROFILE%.
String _documentsDir() {
  if (Platform.isWindows) {
    final known = _knownDocuments();
    if (known != null && known.isNotEmpty) return known;
  }
  final home = Platform.environment['USERPROFILE'] ??
      Platform.environment['HOME'] ??
      Directory.systemTemp.path;
  return '$home${Platform.pathSeparator}Documents';
}

final class _Guid extends Struct {
  @Uint32()
  external int data1;
  @Uint16()
  external int data2;
  @Uint16()
  external int data3;
  @Array(8)
  external Array<Uint8> data4;
}

typedef _GetKnownFolderC = Int32 Function(
    Pointer<_Guid>, Uint32, IntPtr, Pointer<Pointer<Utf16>>);
typedef _GetKnownFolder = int Function(
    Pointer<_Guid>, int, int, Pointer<Pointer<Utf16>>);
typedef _CoTaskMemFreeC = Void Function(Pointer<Void>);
typedef _CoTaskMemFree = void Function(Pointer<Void>);

String? _knownDocuments() {
  try {
    final shell = DynamicLibrary.open('shell32.dll');
    final ole = DynamicLibrary.open('ole32.dll');
    final get = shell.lookupFunction<_GetKnownFolderC, _GetKnownFolder>(
        'SHGetKnownFolderPath');
    final free =
        ole.lookupFunction<_CoTaskMemFreeC, _CoTaskMemFree>('CoTaskMemFree');
    // {FDD39AD0-238F-46AF-ADB4-6C85480369C7}
    final guid = calloc<_Guid>();
    final out = calloc<Pointer<Utf16>>();
    try {
      guid.ref
        ..data1 = 0xFDD39AD0
        ..data2 = 0x238F
        ..data3 = 0x46AF;
      const tail = [0xAD, 0xB4, 0x6C, 0x85, 0x48, 0x03, 0x69, 0xC7];
      for (var i = 0; i < 8; i++) {
        guid.ref.data4[i] = tail[i];
      }
      final hr = get(guid, 0, 0, out);
      if (hr != 0) return null;
      final path = out.value.toDartString();
      free(out.value.cast());
      return path;
    } finally {
      calloc.free(guid);
      calloc.free(out);
    }
  } on Object {
    return null;
  }
}
