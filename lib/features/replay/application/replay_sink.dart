import '../../../app/app_version.dart';
import '../../combat/domain/match_state.dart';
import '../domain/replay.dart';

/// A dónde van las partidas grabadas. Los drivers solo conocen esto (la
/// app usa `ReplayStore`; las pruebas, una lista en memoria).
abstract interface class ReplaySink {
  /// Recibe la grabación cruda (sin recortar ni checksum): el que guarda
  /// llama a [Replay.finalized]. Las muy cortas se descartan.
  void save(Replay draft);
}

/// Partidas más cortas que esto (10 s, cuenta regresiva incluida) no se
/// guardan: son salidas al menú apenas empezar.
const int minReplayFrames = 600;

/// Empieza una grabación con la versión y la hora de ahora.
ReplayRecorder startRecording({
  required ReplayMode mode,
  required MatchRules rules,
  required int char0,
  required int char1,
}) =>
    ReplayRecorder(
      gameVersion: appVersion,
      recordedAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      mode: mode,
      char0: char0,
      char1: char1,
      rules: rules,
    );
