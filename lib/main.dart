import 'package:material_ui/material_ui.dart';

import 'app/ui/pixel_ui.dart';
import 'features/input/data/input_hub.dart';
import 'features/menu/presentation/main_menu.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  InputHub.instance; // teclado y mandos desde el primer cuadro
  runApp(const SagaOfTowerApp());
}

class SagaOfTowerApp extends StatelessWidget {
  const SagaOfTowerApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Saga of Tower',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: Px.bg,
          fontFamily: Px.font,
          colorScheme: const ColorScheme.dark(primary: Px.gold, surface: Px.panel),
        ),
        home: const MainMenuScreen(),
      );
}
