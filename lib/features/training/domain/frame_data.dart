import '../../combat/domain/move.dart';
import '../../combat/domain/simulation.dart';

/// Datos de frames de un ataque, calculados de su definición
/// (docs/specs/entrenamiento.md §2). Convención estilo Smash: el cuadro en
/// que se aprieta el botón es el 1; «inicio» = primer cuadro activo.
class FrameData {
  FrameData._({
    required this.move,
    required this.startup,
    required this.activeRanges,
    required this.recovery,
    required this.total,
    required this.onShield,
    required this.damage,
  });

  factory FrameData.of(MoveDef m) {
    final ranges = <(int, int)>[];
    final sorted = [...m.hitboxes]..sort((a, b) => a.start - b.start);
    for (final hb in sorted) {
      if (ranges.isNotEmpty && hb.start <= ranges.last.$2 + 1) {
        final last = ranges.removeLast();
        ranges.add((last.$1, hb.end > last.$2 ? hb.end : last.$2));
      } else {
        ranges.add((hb.start, hb.end));
      }
    }
    final proj = m.projectile;
    if (ranges.isEmpty && proj != null) {
      final spawn = m.events
          .where((e) => e.kind == MoveEventKind.projectile)
          .map((e) => e.frame)
          .fold<int>(0, (a, b) => a == 0 ? b : a);
      ranges.add((spawn, spawn));
    }
    final startup = ranges.isEmpty ? 0 : ranges.first.$1;
    final lastActive = ranges.isEmpty ? 0 : ranges.last.$2;
    final firstHb = sorted.isEmpty ? proj?.hitbox : sorted.first;
    int? onShield;
    if (firstHb != null && startup > 0) {
      final shieldStun = 2 + firstHb.damage * 8 ~/ 100;
      // +1: el escudo sale de su aturdimiento al cuadro siguiente.
      onShield = shieldStun - (m.total - startup) - 1;
    }
    final damages = <int>{for (final hb in m.hitboxes) hb.damage};
    if (proj != null) damages.add(proj.hitbox.damage);
    var dmg = 0;
    if (m.hitboxes.isNotEmpty) {
      // Multi-hit: suma un golpe por grupo (el primero de cada uno).
      final seen = <int>{};
      for (final hb in sorted) {
        if (seen.add(hb.group)) dmg += hb.damage;
      }
    } else if (proj != null) {
      dmg = proj.hitbox.damage;
    }
    return FrameData._(
      move: m,
      startup: startup,
      activeRanges: ranges,
      recovery: m.total - lastActive,
      total: m.total,
      onShield: onShield,
      damage: dmg,
    );
  }

  final MoveDef move;
  final int startup;
  final List<(int, int)> activeRanges;
  final int recovery;
  final int total;

  /// Ventaja al chocar con el escudo (negativo = castigable). `null` si
  /// el ataque no golpea.
  final int? onShield;

  /// Daño total en décimas de %.
  final int damage;

  int get activeFrames =>
      activeRanges.fold(0, (a, r) => a + r.$2 - r.$1 + 1);

  String get activeText =>
      activeRanges.map((r) => r.$1 == r.$2 ? '${r.$1}' : '${r.$1}-${r.$2}')
          .join(', ');

  String get landingText => move.isAerial
      ? '${move.landingLag}'
          '${move.autoCancelEarly > 0 || move.autoCancelLate > 0 ? ' (AC ${_ac()})' : ''}'
      : '—';

  String _ac() {
    final parts = <String>[];
    if (move.autoCancelEarly > 0) parts.add('1-${move.autoCancelEarly}');
    if (move.autoCancelLate > 0) parts.add('${move.autoCancelLate}+');
    return parts.join(', ');
  }

  /// Cuadros de hitlag del primer golpe.
  int get hitlag {
    final hb = move.hitboxes.isEmpty
        ? move.projectile?.hitbox
        : move.hitboxes.first;
    return hb == null ? 0 : Simulation.hitlagFor(hb.damage);
  }
}
