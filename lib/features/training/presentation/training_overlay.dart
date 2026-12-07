import 'package:material_ui/material_ui.dart';

import '../../../app/ui/pixel_ui.dart';
import '../../combat/application/match_driver.dart';
import '../../combat/domain/input.dart';
import '../../combat/domain/move.dart';
import '../../combat/domain/roster.dart';
import '../domain/combo_trial.dart';
import '../domain/dummy.dart';
import '../domain/frame_data.dart';
import '../domain/frame_meter.dart';

/// Colores del medidor (iguales en la leyenda y en las celdas).
const Map<FrameKind, Color> frameColors = {
  FrameKind.neutral: Color(0xFF3A3448),
  FrameKind.movement: Color(0xFF9AA0B4),
  FrameKind.startup: Color(0xFF3CC76A),
  FrameKind.active: Color(0xFFFF3D3D),
  FrameKind.recovery: Color(0xFF3D7DFF),
  FrameKind.landing: Color(0xFF8A6BFF),
  FrameKind.hitstun: Color(0xFFFFD23D),
  FrameKind.blockstun: Color(0xFFFF9A3D),
  FrameKind.dodge: Color(0xFFE6E6FF),
  FrameKind.knockdown: Color(0xFF9A6A48),
  FrameKind.stunned: Color(0xFFFF7AD9),
};

const Map<FrameKind, String> frameNames = {
  FrameKind.startup: 'Inicio',
  FrameKind.active: 'Activo',
  FrameKind.recovery: 'Recuperación',
  FrameKind.landing: 'Lag aterrizaje',
  FrameKind.hitstun: 'Hitstun',
  FrameKind.blockstun: 'Escudo',
  FrameKind.dodge: 'Esquiva/tech',
  FrameKind.knockdown: 'En el suelo',
  FrameKind.stunned: 'Aturdido',
  FrameKind.movement: 'Movimiento',
  FrameKind.neutral: 'Libre',
};

/// Herramientas del entrenamiento sobre la partida (docs/specs/
/// entrenamiento.md): medidor de frames, datos del último ataque,
/// historial de entradas, estado del muñeco y tabla completa.
class TrainingOverlay extends StatelessWidget {
  const TrainingOverlay({super.key, required this.driver, required this.boxes,
      required this.showTable});

  final LocalDriver driver;
  final bool boxes;
  final bool showTable;

  @override
  Widget build(BuildContext context) {
    final meter = driver.meter;
    final s = driver.state;
    final ch = Roster.all[s.characters[0]];
    final last = meter.lastMoveP1;
    final fd = last == null ? null : FrameData.of(ch.move(last));
    final adv = meter.advantage;
    final d = driver.dummy;
    return Stack(children: [
      // Medidor abajo al centro (arriba van las barras de vida).
      Positioned(
        bottom: 10,
        left: 0,
        right: 0,
        child: Center(
          child: Container(
            padding: const EdgeInsets.all(8),
            color: const Color(0xCC140C1C),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              CustomPaint(
                size: Size(FrameMeter.maxCells * 7.0 + 30, 34),
                painter: _MeterPainter(meter),
              ),
              const SizedBox(height: 6),
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (final k in const [
                  FrameKind.startup, FrameKind.active, FrameKind.recovery,
                  FrameKind.landing, FrameKind.hitstun, FrameKind.blockstun,
                  FrameKind.dodge, FrameKind.knockdown,
                ]) ...[
                  Container(width: 8, height: 8, color: frameColors[k]),
                  const SizedBox(width: 4),
                  Text(frameNames[k]!, style: Px.t(7, Px.dim)),
                  const SizedBox(width: 10),
                ],
              ]),
            ]),
          ),
        ),
      ),
      // Tarjeta del último ataque.
      Positioned(
        top: 120,
        left: 12,
        child: _card([
          Text('ÚLTIMO ATAQUE (P1)', style: Px.t(9, Px.gold)),
          const SizedBox(height: 6),
          if (fd == null)
            Text('—', style: Px.t(9))
          else ...[
            Text(fd.move.name, style: Px.t(9)),
            _kv('Inicio', '${fd.startup}'),
            _kv('Activo', fd.activeText),
            _kv('Recuperación', '${fd.recovery}'),
            _kv('Total', '${fd.total}'),
            _kv('En escudo', fd.onShield == null ? '—' : _signed(fd.onShield!)),
            if (fd.move.isAerial) _kv('Aterrizaje', fd.landingText),
            _kv('Daño', '${fd.damage}'),
          ],
          const SizedBox(height: 8),
          _kv('Ventaja', adv == null ? '—' : _signed(adv),
              color: adv == null ? Px.text : (adv >= 0 ? Px.green : Px.red)),
          _kv('Combo', '${meter.lastCombo} golpes · '
              '${meter.lastComboDamage} de daño'),
        ]),
      ),
      // Historial de entradas.
      Positioned(
        top: 120,
        right: 12,
        child: _card([
          Text('ENTRADAS', style: Px.t(9, Px.gold)),
          const SizedBox(height: 6),
          for (final e in driver.history.reversed.take(14))
            Text('${e.frames.toString().padLeft(3)} ${Btn.describe(e.input)}',
                style: Px.t(8)),
        ]),
      ),
      // Muñeco y teclas.
      Positioned(
        left: 12,
        bottom: 110,
        child: _card([
          Text('MUÑECO: ${d.stance.label}${driver.recording ? ' (GRABANDO)' : ''}',
              style: Px.t(8, driver.recording ? Px.red : Px.text)),
          Text('${d.di.label} · ${d.tech.label} · vida ${driver.dummyHp}',
              style: Px.t(8)),
          if (driver.frozen) Text('CONGELADO (F7 avanza)', style: Px.t(8, Px.gold)),
          const SizedBox(height: 4),
          Text('F1 cajas  F2 muñeco  F3 DI  F4 tech  F5 grabar', style: Px.t(7, Px.dim)),
          Text('F6 congelar  F7 cuadro  F9 reiniciar  F10 tabla  RePág/AvPág vida',
              style: Px.t(7, Px.dim)),
          Text('1 / 2 RETOS DE COMBO  3 DEMOSTRACIÓN', style: Px.t(7, Px.gold)),
        ]),
      ),
      if (driver.trial != null)
        Positioned(
          top: 64,
          left: 0,
          right: 0,
          child: Center(child: _trialPanel()),
        ),
      if (driver.tracker?.complete ?? false)
        Center(
          child: Text('¡LOGRADO!', style: Px.t(48, Px.green).copyWith(
              shadows: const [Shadow(color: Color(0xFF000000), offset: Offset(4, 4))])),
        ),
      if (showTable) Center(child: _FrameTable(characterIndex: s.characters[0])),
    ]);
  }

  /// Reto de combo: nombre, consejo y pasos (hechos en verde, el actual
  /// resaltado).
  Widget _trialPanel() {
    final trial = driver.trial!;
    final tr = driver.tracker!;
    final demo = driver.demo != null;
    return Container(
      width: 430,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xDD140C1C),
        border: Border.all(color: demo ? Px.red : Px.gold, width: 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Text('RETO /  ',
              style: Px.t(9, Px.dim)),
          Expanded(
                child: Text('${trial.level.label} · ${trial.name}',
                    style: Px.t(10, switch (trial.level) {
                      TrialLevel.principiante => Px.gold,
                      TrialLevel.avanzado => const Color(0xFF6FD0FF),
                      TrialLevel.experto => const Color(0xFFFF6A7A),
                    }))),
          if (demo) Text('DEMOSTRACIÓN', style: Px.t(8, Px.red)),
        ]),
        const SizedBox(height: 6),
        Text(trial.tip, style: Px.t(8, Px.text)),
        const SizedBox(height: 8),
        for (var i = 0; i < trial.steps.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              ' '
              '. ',
              style: Px.t(9, i < tr.done
                  ? Px.green
                  : (i == tr.done ? Px.text : Px.dim)),
            ),
          ),
        const SizedBox(height: 8),
        Text('1 / 2 cambiar reto · 3 ver demostración · mando: pausa · mejor: /',
            style: Px.t(7, Px.dim)),
      ]),
    );
  }

  static String _signed(int v) => v > 0 ? '+$v' : '$v';

  Widget _card(List<Widget> children) => Container(
        padding: const EdgeInsets.all(8),
        color: const Color(0xCC140C1C),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min, children: children),
      );

  Widget _kv(String k, String v, {Color color = Px.text}) => Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 120, child: Text(k, style: Px.t(8, Px.dim))),
          Text(v, style: Px.t(8, color)),
        ]),
      );
}

class _MeterPainter extends CustomPainter {
  _MeterPainter(this.meter);
  final FrameMeter meter;

  @override
  void paint(Canvas canvas, Size size) {
    const cw = 6.0, gap = 1.0, rowH = 14.0;
    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (var r = 0; r < 2; r++) {
      final y = r * (rowH + 4);
      tp.text = TextSpan(text: 'P${r + 1}', style: Px.t(8, r == 0 ? Px.red : Px.blue));
      tp.layout();
      tp.paint(canvas, Offset(0, y + 2));
      final row = meter.rows[r];
      for (var i = 0; i < row.length; i++) {
        final cell = row[i];
        final x = 26 + i * (cw + gap);
        canvas.drawRect(Rect.fromLTWH(x, y, cw, rowH),
            Paint()..color = frameColors[cell.kind]!);
        if (cell.intangible) {
          canvas.drawRect(Rect.fromLTWH(x, y, cw, 3),
              Paint()..color = const Color(0xFF7FE8FF));
        }
        if (cell.marker != null) {
          canvas.drawRect(Rect.fromLTWH(x, y + rowH - 3, cw, 3),
              Paint()..color = const Color(0xFFFFFFFF));
        }
      }
    }
  }

  @override
  bool shouldRepaint(_MeterPainter old) => true;
}

/// Tabla con todos los ataques del personaje del P1.
class _FrameTable extends StatelessWidget {
  const _FrameTable({required this.characterIndex});
  final int characterIndex;

  @override
  Widget build(BuildContext context) {
    final ch = Roster.all[characterIndex];
    const headers = ['Ataque', 'Inicio', 'Activo', 'Recup', 'Total', 'Escudo',
        'Aterriz.', 'Daño'];
    final rows = [
      for (final slot in MoveSlot.values)
        if (ch.moves.containsKey(slot)) FrameData.of(ch.move(slot)),
    ];
    TableRow row(List<String> cells, {Color color = Px.text}) => TableRow(
          children: [
            for (final c in cells)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: Text(c, style: Px.t(8, color)),
              ),
          ],
        );
    return PixelPanel(
      padding: 10,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('DATOS DE FRAMES — ${ch.name}', style: Px.t(11, Px.gold)),
        const SizedBox(height: 8),
        Table(defaultColumnWidth: const IntrinsicColumnWidth(), children: [
          row(headers, color: Px.gold),
          for (final fd in rows)
            row([
              fd.move.name,
              '${fd.startup}',
              fd.activeText,
              '${fd.recovery}',
              '${fd.total}',
              fd.onShield == null ? '—' : (fd.onShield! > 0 ? '+${fd.onShield}' : '${fd.onShield}'),
              fd.landingText,
              '${fd.damage}',
            ]),
        ]),
      ]),
    );
  }
}
