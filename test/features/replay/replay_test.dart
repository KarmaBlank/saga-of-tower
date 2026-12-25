import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:saga_of_tower/features/combat/domain/combo_physics.dart';
import 'package:saga_of_tower/features/combat/domain/match_state.dart';
import 'package:saga_of_tower/features/combat/domain/simulation.dart';
import 'package:saga_of_tower/features/cpu/domain/cpu_player.dart';
import 'package:saga_of_tower/features/online/data/match_rollback_game.dart';
import 'package:saga_of_tower/features/replay/application/replay_driver.dart';
import 'package:saga_of_tower/features/replay/data/replay_codec.dart';
import 'package:saga_of_tower/features/replay/data/replay_store.dart';
import 'package:saga_of_tower/features/replay/domain/replay.dart';
import 'package:saga_of_tower/features/training/domain/dummy.dart';
import 'package:saga_of_tower/netcode/loopback/loopback_transport.dart';
import 'package:saga_of_tower/netcode/rollback/rollback_session.dart';

/// Una partida CPU contra CPU hasta el cartel de resultados, grabada como
/// lo hace el juego. Devuelve la grabación y el checksum del estado vivo.
({Replay draft, int checksum, int frames}) playRecorded(
    {MatchRules rules = MatchRules.versus}) {
  final sim = Simulation(rules: rules);
  final s = MatchState();
  sim.reset(s, 0, 1);
  final rec = ReplayRecorder(
      gameVersion: '9.9.9',
      recordedAt: 1796558400,
      mode: ReplayMode.versusCpu,
      char0: 0,
      char1: 1,
      rules: sim.rules);
  final a = CpuPlayer(0), b = CpuPlayer(1, level: 3);
  for (var i = 0; i < 60 * 60 * 6; i++) {
    final i0 = a.input(s), i1 = b.input(s);
    rec.add(i0, i1);
    sim.step(s, i0, i1);
    if (s.phase == MatchPhase.gameOver && s.phaseFrame > Replay.resultsFrame) {
      break;
    }
  }
  return (draft: rec.build(), checksum: s.checksum(), frames: rec.frames);
}

void main() {
  test('grabar, serializar, leer y reproducir da el mismo estado final', () {
    final live = playRecorded();
    final replay = live.draft.finalized();
    expect(replay.frames, live.frames, reason: 'ya terminaba en el cartel');
    expect(replay.finalChecksum, live.checksum);

    final bytes = ReplayCodec.encode(replay);
    // Súper corto: una partida entera en pocos KB.
    expect(bytes.length, lessThan(8 * 1024),
        reason: '${replay.frames} cuadros en ${bytes.length} bytes');
    final back = ReplayCodec.decode(bytes);
    expect(back.gameVersion, '9.9.9');
    expect(back.recordedAt, 1796558400);
    expect(back.mode, ReplayMode.versusCpu);
    expect(back.characterIds, replay.characterIds);
    expect(back.rules.roundsToWin, replay.rules.roundsToWin);
    expect(back.rules.roundSeconds, replay.rules.roundSeconds);
    expect(back.finalChecksum, replay.finalChecksum);
    expect(back.inputs0, replay.inputs0);
    expect(back.inputs1, replay.inputs1);

    final player = ReplayDriver(back, currentVersion: '9.9.9');
    expect(player.versionMismatch, isFalse);
    expect(player.runToEnd(), live.checksum);
    expect(player.matches, isTrue);
    expect(player.state.phase, MatchPhase.gameOver);

    // Desde el principio da lo mismo otra vez.
    player.restart();
    expect(player.cursor, 0);
    expect(player.runToEnd(), live.checksum);
  });

  test('cada replay guarda su física; los de antes se ven con la de antes', () {
    // Nuevo: con la del juego (NIVEL 2).
    final now = playRecorded().draft.finalized();
    expect(now.rules.physics, ComboPhysics.standard);
    final back = ReplayCodec.decode(ReplayCodec.encode(now));
    expect(back.rules.physics, ComboPhysics.standard);
    expect(ReplayDriver(back, currentVersion: '9.9.9').runToEnd(), now.finalChecksum);

    // De antes: grabado con HOY en el formato 1 (sin el byte de física).
    final old = playRecorded(rules: const MatchRules(physics: 0)).draft.finalized();
    final bytes = ReplayCodec.encode(old, asFormat: 1);
    expect(bytes[4], 1);
    final read = ReplayCodec.decode(bytes);
    expect(read.rules.physics, 0);
    final player = ReplayDriver(read, currentVersion: '9.9.9');
    expect(player.runToEnd(), old.finalChecksum, reason: 'se ve como se jugó');
    expect(player.matches, isTrue);
    expect(old.finalChecksum == now.finalChecksum, isFalse,
        reason: 'la física cambia la partida');
  });

  test('sin comprimir también se lee igual', () {
    final replay = playRecorded().draft.finalized();
    final raw = ReplayCodec.encode(replay, compress: false);
    final back = ReplayCodec.decode(raw);
    expect(back.inputs0, replay.inputs0);
    expect(back.inputs1, replay.inputs1);
  });

  test('al guardar se corta lo que sigue al cartel de resultados', () {
    final live = playRecorded();
    // Cuadros de más (el menú de resultados en línea sigue mandando).
    final long = live.draft.copyWith(
      inputs0: [...live.draft.inputs0, ...List.filled(300, 0)],
      inputs1: [...live.draft.inputs1, ...List.filled(300, 0)],
    );
    final r = long.finalized();
    expect(r.frames, live.frames);
    expect(r.finalChecksum, live.checksum);
  });

  test('aviso de otra versión y checksum que no coincide', () {
    final replay = playRecorded().draft.finalized();
    final other = ReplayDriver(replay, currentVersion: '0.0.1');
    expect(other.versionMismatch, isTrue);
    expect(other.status, contains('v9.9.9'));
    // Una simulación «distinta» (aquí, un checksum alterado) se detecta.
    final broken = ReplayDriver(
        replay.copyWith(finalChecksum: replay.finalChecksum ^ 1),
        currentVersion: '9.9.9');
    broken.runToEnd();
    expect(broken.matches, isFalse);
  });

  test('controles: pausa, cuadro a cuadro y velocidad', () {
    final d = ReplayDriver(playRecorded().draft.finalized(),
        currentVersion: '9.9.9');
    d.stepFrame();
    expect(d.paused, isTrue);
    expect(d.cursor, 1);
    d.stepFrame();
    expect(d.cursor, 2);
    d.cycleSpeed(1);
    expect(ReplayDriver.speedLabels[d.speed], 'x2');
    d.cycleSpeed(1);
    expect(ReplayDriver.speedLabels[d.speed], 'x0.5');
  });

  test('archivos que no son replays dan FormatException', () {
    expect(() => ReplayCodec.decode(Uint8List.fromList([1, 2, 3])),
        throwsFormatException);
    final good = ReplayCodec.encode(playRecorded().draft.finalized());
    expect(() => ReplayCodec.decode(Uint8List.sublistView(good, 0, good.length - 5)),
        throwsFormatException);
  });

  test('en línea se graban las entradas confirmadas, no las predichas', () {
    var now = 0;
    final (ta, tb) = LoopbackTransport.pair(
        conditions:
            const NetConditions(latencyMs: 80, jitterMs: 25, lossPct: 8),
        nowMs: () => now,
        seed: 3);
    final simA = Simulation(), simB = Simulation();
    final sa = MatchState(), sb = MatchState();
    simA.reset(sa, 0, 1);
    simB.reset(sb, 0, 1);
    final a = RollbackSession(
        game: MatchRollbackGame(simA, sa), transport: ta, localPlayer: 0,
        nowMs: () => now);
    final b = RollbackSession(
        game: MatchRollbackGame(simB, sb), transport: tb, localPlayer: 1,
        nowMs: () => now);
    ReplayRecorder rec() => ReplayRecorder(
        gameVersion: '9.9.9', recordedAt: 0, mode: ReplayMode.online,
        char0: 0, char1: 1, rules: simA.rules);
    final recA = rec(), recB = rec();
    a.onConfirmed = recA.addAt;
    b.onConfirmed = recB.addAt;
    final cpuA = DummyBrain()..stance = DummyStance.cpu;
    final cpuB = DummyBrain()..stance = DummyStance.cpu;
    for (var t = 0; t < 1800; t++) {
      now = t * 1000 ~/ 60;
      a.tick(cpuA.cpuInput(sa, 0));
      b.tick(cpuB.cpuInput(sb, 1));
    }
    // Silencio final: todo queda confirmado y la predicción (repetir 0)
    // acierta, así que el estado vivo de A es el verdadero.
    for (var t = 1800; t < 1920; t++) {
      now = t * 1000 ~/ 60;
      a.tick(0);
      b.tick(0);
    }
    expect(a.stats.totalRollbackFrames, greaterThan(0));
    expect(recA.frames, greaterThan(1800));
    // Las dos PCs grabaron la misma partida.
    final n = recA.frames < recB.frames ? recA.frames : recB.frames;
    expect(recA.build().inputs0.sublist(0, n), recB.build().inputs0.sublist(0, n));
    expect(recA.build().inputs1.sublist(0, n), recB.build().inputs1.sublist(0, n));

    // Reproducir hasta el cuadro de A (lo que falta grabar es entrada 0).
    final draft = recA.build();
    final pad = a.frame - draft.frames;
    expect(pad, greaterThanOrEqualTo(0));
    final r = draft.copyWith(
        inputs0: [...draft.inputs0, ...List.filled(pad, 0)],
        inputs1: [...draft.inputs1, ...List.filled(pad, 0)]);
    final player = ReplayDriver(r, currentVersion: '9.9.9');
    expect(player.runToEnd(), sa.checksum());
  });

  test('la tienda guarda en la carpeta y la lista lo lee', () async {
    final dir = await Directory.systemTemp.createTemp('sot_replays_');
    addTearDown(() => dir.delete(recursive: true));
    final store = ReplayStore(dir);
    final live = playRecorded();
    // Muy corta: no se guarda.
    store.save(live.draft.copyWith(
        inputs0: live.draft.inputs0.sublist(0, 100),
        inputs1: live.draft.inputs1.sublist(0, 100)));
    expect(store.lastSave, isNull);

    store.save(live.draft);
    final file = await store.lastSave;
    expect(file, isNotNull);
    expect(file!.path, endsWith('_vs_'
        '${ReplayStore.fileStem(live.draft).split('_vs_').last}.sotr'));
    final list = await store.list();
    expect(list, hasLength(1));
    expect(list.single.error, isNull);
    expect(list.single.replay!.finalChecksum, live.checksum);
    // El mismo segundo y personajes no pisa el anterior.
    await store.saveNow(live.draft);
    expect(await store.list(), hasLength(2));
  });
}
