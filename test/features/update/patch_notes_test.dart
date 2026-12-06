import 'dart:io';

import 'package:saga_of_tower/app/app_version.dart';
import 'package:saga_of_tower/features/update/data/patch_notes_store.dart';
import 'package:saga_of_tower/features/update/domain/patch_notes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lista las notas por versión, la más nueva primero', () {
    final e = patchNotesFrom([
      'docs/release_notes/v0.1.0.md',
      'docs/release_notes/v0.10.0.md',
      'docs/release_notes/v0.2.0.md',
      'docs/release_notes/borrador.md',
      'assets/otra/v9.9.9.md',
    ]);
    expect(e.map((x) => x.version), ['0.10.0', '0.2.0', '0.1.0']);
  });

  test('NUEVO: hay notas más nuevas que las vistas', () {
    final e = patchNotesFrom(['docs/release_notes/v0.2.0.md']);
    expect(hasUnseenPatchNotes(e, ''), isTrue);
    expect(hasUnseenPatchNotes(e, '0.1.0'), isTrue);
    expect(hasUnseenPatchNotes(e, '0.2.0'), isFalse);
    expect(hasUnseenPatchNotes(const [], ''), isFalse);
  });

  test('markdown simple: encabezados, viñetas y párrafos', () {
    final b = parsePatchNotes('# Saga of Tower v0.1.0\n\nHola **mundo**.\n\n'
        '## El mundo\n\n- Un planeta\n  entero.\n  - sub\n');
    expect(b.map((x) => x.toString()), [
      'heading(1): Saga of Tower v0.1.0',
      'paragraph(0): Hola mundo.',
      'heading(2): El mundo',
      'bullet(0): Un planeta entero.',
      'bullet(1): sub',
    ]);
  });

  test('hay notas de la versión actual y empiezan con su título', () {
    final f = File('docs/release_notes/v$appVersion.md');
    expect(f.existsSync(), isTrue,
        reason: 'Cada versión trae sus notas (distribution.md §6)');
    final first = parsePatchNotes(f.readAsStringSync()).first;
    // El título cambió a Saga of Tower; las notas viejas dicen Saga of Tower.
    expect(first.text, matches(RegExp(r'^(Saga of Tower|Saga of Tower) v')));
    expect(first.text, endsWith('v$appVersion'));
  });

  test('guarda la versión vista', () async {
    final dir = await Directory.systemTemp.createTemp('sot_notas');
    addTearDown(() => dir.delete(recursive: true));
    final store = PatchNotesStore(file: File('${dir.path}/sub/notas.json'));
    expect(store.loadSeen(), '');
    store.saveSeen('0.1.0');
    expect(store.loadSeen(), '0.1.0');
  });
}
