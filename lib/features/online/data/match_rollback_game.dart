import '../../../netcode/rollback/rollback_session.dart';
import '../../combat/domain/match_state.dart';
import '../../combat/domain/simulation.dart';

/// Adapta la partida a lo que pide el rollback (ranuras de estado
/// preasignadas: copiar no reserva memoria en cada cuadro).
class MatchRollbackGame implements RollbackGame {
  MatchRollbackGame(this.sim, this.state, {int slots = 16})
      : _slots = List.generate(slots, (_) => MatchState());

  final Simulation sim;
  final MatchState state;
  final List<MatchState> _slots;

  /// Solo vista: se llama tras cada cuadro simulado, también los que se
  /// vuelven a simular en un rollback (la cámara del K.O. guarda copias).
  void Function(MatchState s)? onAdvance;

  @override
  void advance(int input0, int input1) {
    sim.step(state, input0, input1);
    onAdvance?.call(state);
  }

  @override
  void saveSlot(int slot) => _slots[slot].copyFrom(state);

  @override
  void loadSlot(int slot) => state.copyFrom(_slots[slot]);

  @override
  int slotChecksum(int slot) => _slots[slot].checksum();
}
