import 'package:material_ui/material_ui.dart';

import '../../../app/ui/pixel_ui.dart';
import '../application/tutorial_driver.dart';

/// Panel de la lección en curso (docs/specs/tutorial.md §4).
class TutorialOverlay extends StatelessWidget {
  const TutorialOverlay({super.key, required this.driver});
  final TutorialDriver driver;

  @override
  Widget build(BuildContext context) {
    final p = driver.progress;
    if (driver.finished) {
      return Center(
        child: PixelPanel(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('¡TUTORIAL COMPLETO!', style: Px.t(22, Px.green)),
            const SizedBox(height: 12),
            Text('Ya sabes lo básico. Sigue en Entrenamiento con los retos '
                'de combo,', style: Px.t(9)),
            Text('o pelea contra la CPU.', style: Px.t(9)),
            const SizedBox(height: 12),
            Text('Pausa → Menú principal', style: Px.t(8, Px.dim)),
          ]),
        ),
      );
    }
    final l = p.current;
    final done = p.doneFrame >= 0;
    final s = driver.state;
    // Pulso suave del cartel (sin destellos: accesibilidad).
    final pop = done ? ((s.frame - p.doneFrame) / 8).clamp(0.0, 1.0) : 0.0;
    return Stack(children: [
      Positioned(
        top: 64,
        left: 0,
        right: 0,
        child: Center(
          child: Container(
            width: 470,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xDD140C1C),
              border: Border.all(color: done ? Px.green : Px.gold, width: 2),
            ),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(children: [
                    Text('LECCIÓN ${p.lesson + 1}/${p.total}  ',
                        style: Px.t(9, Px.dim)),
                    Expanded(child: Text(l.title.toUpperCase(),
                        style: Px.t(11, Px.gold))),
                    for (var i = 0; i < l.goal; i++)
                      Container(
                        width: 12,
                        height: 12,
                        margin: const EdgeInsets.only(left: 4),
                        decoration: BoxDecoration(
                          color: i < p.progress ? Px.green : const Color(0x00000000),
                          border: Border.all(
                              color: i < p.progress ? Px.green : Px.dim, width: 2),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 8),
                  Text(l.text, style: Px.t(9)),
                  const SizedBox(height: 6),
                  Text(l.why, style: Px.t(8, const Color(0xFF6FD0FF))),
                  const SizedBox(height: 8),
                  Text('Pausa: repetir, saltar o volver a una lección',
                      style: Px.t(7, Px.dim)),
                ]),
          ),
        ),
      ),
      if (done)
        Center(
          child: Transform.scale(
            scale: 0.7 + 0.3 * pop,
            child: Text('¡BIEN!', style: Px.t(48, Px.green).copyWith(
                shadows: const [Shadow(color: Color(0xFF000000), offset: Offset(4, 4))])),
          ),
        ),
    ]);
  }
}
