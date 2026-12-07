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
            Text('¡TUTORIAL COMPLETO!', style: Px.titleStyle(Px.green)),
            const SizedBox(height: PxSpace.md),
            Text('Ya sabes lo básico. Sigue en Entrenamiento con los retos '
                'de combo,', style: Px.body()),
            Text('o pelea contra la CPU.', style: Px.body()),
            const SizedBox(height: PxSpace.md),
            const PixelKeyHint('Pausa', 'menú principal'),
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
            width: 520,
            padding: const EdgeInsets.all(PxSpace.md - 4),
            decoration: BoxDecoration(
              color: const Color(0xEE121936),
              border: Border.all(color: done ? Px.green : Px.gold, width: 2),
              boxShadow: const [BoxShadow(color: Px.shadow, offset: Offset(4, 4))],
            ),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(children: [
                    Text('LECCIÓN ${p.lesson + 1}/${p.total}  ',
                        style: Px.detail()),
                    Expanded(child: Text(Px.caps(l.title),
                        style: Px.sub(Px.title))),
                    for (var i = 0; i < l.goal; i++)
                      Container(
                        width: 12,
                        height: 12,
                        margin: const EdgeInsets.only(left: 4),
                        decoration: BoxDecoration(
                          color: i < p.progress ? Px.green : const Color(0x00000000),
                          border: Border.all(
                              color: i < p.progress ? Px.green : Px.control, width: 2),
                        ),
                      ),
                  ]),
                  const SizedBox(height: PxSpace.sm),
                  Text(l.text, style: Px.body()),
                  const SizedBox(height: PxSpace.xs),
                  Text(l.why, style: Px.detail(Px.subtitle)),
                  const SizedBox(height: PxSpace.sm),
                  Text('Pausa: repetir, saltar o volver a una lección',
                      style: Px.detail()),
                ]),
          ),
        ),
      ),
      if (done)
        Center(
          child: Transform.scale(
            scale: 0.7 + 0.3 * pop,
            child: Text('¡BIEN!',
                style: Px.display(Px.green).copyWith(shadows: Px.outline(4))),
          ),
        ),
    ]);
  }
}
