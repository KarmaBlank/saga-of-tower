import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saga_of_tower/features/tutorial/application/tutorial_driver.dart';
import 'package:saga_of_tower/features/tutorial/domain/tutorial.dart';
import 'package:saga_of_tower/features/tutorial/presentation/tutorial_overlay.dart';

void main() {
  testWidgets('el panel se arma sin desbordes en cada lección y al final',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final d = TutorialDriver(c0: 0, c1: 1);
    for (var i = 0; i <= Tutorial.lessons.length; i++) {
      d.startLesson(i);
      await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: TutorialOverlay(driver: d)));
      expect(tester.takeException(), isNull, reason: 'lección ${i + 1}');
    }
  });
}
