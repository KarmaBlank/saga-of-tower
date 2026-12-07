import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/input/data/input_hub.dart';
import 'tower_night.dart';

/// Sistema de diseño «Torre de noche» (docs/specs/sistema_diseno.md):
/// paleta (§3), tipografía (§4) y escala con la ventana (§5.2).
abstract final class Px {
  // Superficies (§3.1).
  static const bg = Color(0xFF0B1022);
  static const panel = Color(0xFF121936);
  static const raised = Color(0xFF1C2650);
  static const sunken = Color(0xFF0A0F24);
  static const border = Color(0xFF2E3B6B);
  static const control = Color(0xFF5B74C9);
  static const shadow = Color(0xFF05070F);
  static const scrim = Color(0xB805070F);

  // Texto (§3.2).
  static const title = Color(0xFFFFE3A8);
  static const subtitle = Color(0xFF8FD3F4);
  static const text = Color(0xFFE8ECFF);
  static const dim = Color(0xFFB3ACE6);
  static const disabled = Color(0xFF6C6894);

  // Acentos (§3.3).
  static const gold = Color(0xFFE8BE5A);
  static const red = Color(0xFFFF8A7A);
  static const green = Color(0xFF8EDB9A);
  static const p1Text = Color(0xFFFFB199);
  static const p2Text = Color(0xFF99C8FF);
  static const meter = Color(0xFF2F7BEA);
  static const meterHi = Color(0xFF7FD6FF);

  /// Viejos nombres (pantallas que aún no migraron).
  static const panelLight = raised;
  static const blue = p2Text;

  static const font = 'PressStart2P';
  static const readFont = 'VT323';

  static const fontFiles = [
    ('PressStart2P', 'assets/fonts/PressStart2P-Regular.ttf'),
    ('VT323', 'assets/fonts/VT323-Regular.ttf'),
  ];

  static TextStyle _pixel(double size, Color color) => TextStyle(
        inherit: false,
        fontFamily: font,
        fontSize: size,
        color: color,
        height: 1.25,
        letterSpacing: 0,
        decoration: TextDecoration.none,
        textBaseline: TextBaseline.alphabetic,
      );

  static TextStyle _read(double size, Color color) => TextStyle(
        inherit: false,
        fontFamily: readFont,
        // VT323 no tiene ◀ ▶ ★ ♥: salen de Press Start.
        fontFamilyFallback: const [font],
        fontSize: size,
        color: color,
        height: 1.0,
        letterSpacing: 0,
        decoration: TextDecoration.none,
        textBaseline: TextBaseline.alphabetic,
      );

  // Estilos con nombre (§4). Press Start solo en múltiplos de 8; VT323
  // en px enteros, nunca debajo de 20.
  static TextStyle display([Color c = title]) => _pixel(48, c);
  static TextStyle heading([Color c = title]) => _pixel(32, c);
  static TextStyle titleStyle([Color c = title]) => _pixel(24, c);
  static TextStyle sub([Color c = subtitle]) => _pixel(16, c);
  static TextStyle body([Color c = text]) => _read(30, c);
  static TextStyle detail([Color c = dim]) => _read(24, c);
  static TextStyle label([Color c = dim]) => _pixel(8, c);

  /// Compatibilidad: lleva un tamaño viejo a la grilla de la tipografía
  /// (§4): lo chico pasa a VT323, lo demás a múltiplos de 8.
  static TextStyle t(double size, [Color color = text]) {
    if (size <= 11) return detail(color);
    final s = size < 20
        ? 16.0
        : size < 28
            ? 24.0
            : size < 40
                ? 32.0
                : size < 56
                    ? 48.0
                    : 64.0;
    return _pixel(s, color);
  }

  /// Press Start 2P dibuja las mayúsculas con tilde como minúsculas
  /// («LíNEA»): en títulos y carteles de esa fuente van sin tilde, como en
  /// Ecos (GALERIA, TIPOGRAFIA). La Ñ sí la tiene.
  static String caps(String s) => s.toUpperCase().replaceAllMapped(
      RegExp('[ÁÉÍÓÚÜ]'),
      (m) => const {'Á': 'A', 'É': 'E', 'Í': 'I', 'Ó': 'O', 'Ú': 'U', 'Ü': 'U'}[m[0]]!);

  /// Contorno oscuro de 2 px para texto sobre la pelea (§6.1).
  static List<Shadow> outline([double d = 2, Color c = shadow]) => [
        Shadow(color: c, offset: Offset(d, 0)),
        Shadow(color: c, offset: Offset(-d, 0)),
        Shadow(color: c, offset: Offset(0, d)),
        Shadow(color: c, offset: Offset(0, -d)),
        Shadow(color: c, offset: Offset(d, d)),
      ];

  static ThemeData theme() => ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bg,
        fontFamily: readFont,
        colorScheme: const ColorScheme.dark(
            primary: gold, surface: panel, onSurface: text, error: red),
        textSelectionTheme: const TextSelectionThemeData(
            cursorColor: gold, selectionColor: Color(0x66E8BE5A)),
        // Widgets de Material (notas del parche, actualización): mismas
        // fuentes, colores y esquinas rectas.
        textTheme: TextTheme(
          titleLarge: titleStyle(),
          titleMedium: sub(),
          titleSmall: sub(),
          bodyLarge: body(),
          bodyMedium: detail(text),
          bodySmall: detail(),
          labelLarge: detail(gold),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: gold,
            textStyle: detail(gold),
            shape: const RoundedRectangleBorder(),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          ),
        ),
        dialogTheme: const DialogThemeData(
          backgroundColor: panel,
          shape: RoundedRectangleBorder(side: BorderSide(color: border, width: 2)),
        ),
        scrollbarTheme: const ScrollbarThemeData(radius: Radius.zero),
      );

  /// Debajo de todas las pantallas: un `Material` (sin él Flutter pinta el
  /// texto con subrayado doble amarillo), el estilo de texto base y la
  /// escala con la ventana (§5.2).
  static Widget appBuilder(BuildContext context, Widget? child) => Material(
        type: MaterialType.canvas,
        color: bg,
        child: DefaultTextStyle(
          style: body(),
          child: PixelScale(child: child ?? const SizedBox()),
        ),
      );
}

/// Espaciado (§5.1).
abstract final class PxSpace {
  static const double xs = 4, sm = 8, md = 16, lg = 24, xl = 32;
}

/// Diseña a 1280×720 y agranda por pasos de ×0,5 según el alto (§5.2).
class PixelScale extends StatelessWidget {
  const PixelScale({super.key, required this.child});
  final Widget child;

  static double factorFor(Size size) =>
      ((size.height / 720 * 2).floor() / 2).clamp(1.0, 8.0);

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (!c.hasBoundedWidth || !c.hasBoundedHeight) return child;
        final k = factorFor(c.biggest);
        if (k == 1) return child;
        return FittedBox(
          fit: BoxFit.fill,
          child: SizedBox(
            width: c.maxWidth / k,
            height: c.maxHeight / k,
            child: child,
          ),
        );
      });
}

/// Ruta sin animación (cambiar de pantalla es instantáneo y no deja dos
/// bucles de 60 Hz vivos a la vez).
Route<T> pixelRoute<T>(Widget page) => PageRouteBuilder<T>(
      pageBuilder: (_, _, _) => page,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
    );

/// Cierra el juego.
Future<void> exitGame() async {
  await ServicesBinding.instance.exitApplication(ui.AppExitType.required);
}

/// Llama a [onStep] exactamente a 60 Hz (paso fijo con acumulador),
/// sin importar los Hz del monitor (docs/specs/combate.md §1).
class FixedStepLoop extends StatefulWidget {
  const FixedStepLoop({super.key, required this.onStep, required this.child});

  final VoidCallback onStep;
  final Widget child;

  @override
  State<FixedStepLoop> createState() => _FixedStepLoopState();
}

class _FixedStepLoopState extends State<FixedStepLoop>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  Duration? _last;
  double _acc = 0;
  static const double _dt = 1 / 60;

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final last = _last;
    _last = elapsed;
    if (last == null) return;
    _acc += ((elapsed - last).inMicroseconds / 1e6).clamp(0.0, 0.25);
    var n = 0;
    // Tolerancia: en un monitor de 60 Hz el vsync oscila un poco; sin
    // esto a veces saldrían 0 y 2 pasos en vez de 1 y 1.
    while (_acc >= _dt - 0.002 && n < 5) {
      widget.onStep();
      _acc -= _dt;
      n++;
    }
    if (n == 5) _acc = 0;
    if (_acc < -0.004) _acc = -0.004;
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Panel (§5.3): superficie, borde fino y sombra dura. Sin esquinas
/// redondeadas.
class PixelPanel extends StatelessWidget {
  const PixelPanel({super.key, required this.child, this.padding = PxSpace.md,
      this.color = Px.panel, this.borderColor = Px.border});
  final Widget child;
  final double padding;
  final Color color;
  final Color borderColor;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.all(padding),
        decoration: BoxDecoration(
          color: color,
          border: Border.all(color: borderColor, width: 2),
          boxShadow: const [BoxShadow(color: Px.shadow, offset: Offset(4, 4))],
        ),
        child: child,
      );
}

/// Título de sección: Subtítulo y una línea fina hasta el borde.
class PixelSectionHeader extends StatelessWidget {
  const PixelSectionHeader(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: PxSpace.sm),
        child: Row(children: [
          Text(Px.caps(text), style: Px.sub()),
          const SizedBox(width: PxSpace.sm),
          Expanded(child: Container(height: 2, color: Px.border)),
        ]),
      );
}

/// Tecla en caja + lo que hace: `[Enter] elegir`.
class PixelKeyHint extends StatelessWidget {
  const PixelKeyHint(this.keys, this.action, {super.key});
  final String keys;
  final String action;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(6, 0, 6, 2),
          decoration: BoxDecoration(
            color: Px.sunken,
            border: Border.all(color: Px.control, width: 2),
          ),
          child: Text(keys, style: Px.detail(Px.text)),
        ),
        const SizedBox(width: PxSpace.sm),
        Text(action, style: Px.detail()),
      ]);
}

/// Fila de teclas al pie de una pantalla.
class PixelKeyBar extends StatelessWidget {
  const PixelKeyBar(this.hints, {super.key});
  final List<(String, String)> hints;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: PxSpace.lg,
        runSpacing: PxSpace.sm,
        children: [for (final (k, a) in hints) PixelKeyHint(k, a)],
      );
}

/// Una opción de menú. Con [onLeft]/[onRight] se ajusta un valor.
/// [primary]: la acción principal de la pantalla (texto Título).
class MenuItem {
  MenuItem(this.label, {this.onSelect, this.value, this.onLeft, this.onRight,
      this.enabled = true, this.primary = false});
  final String label;
  final VoidCallback? onSelect;
  final String? value;
  final VoidCallback? onLeft;
  final VoidCallback? onRight;
  final bool enabled;
  final bool primary;
}

/// Lista de menú controlada por [InputHub] (cualquier dispositivo) y el
/// ratón. El dueño llama a [MenuListState.handle] cada paso de 60 Hz.
/// Filas de una línea sin borde; la del foco con fondo elevado, barra
/// dorada y ▶ (sistema_diseno.md §8). [fontSize] ≤ 10 = filas compactas
/// (texto Detalle).
class MenuList extends StatefulWidget {
  const MenuList({super.key, required this.items, this.onBack,
      this.fontSize = 14, this.width = 420});

  final List<MenuItem> items;
  final VoidCallback? onBack;
  final double fontSize;
  final double width;

  @override
  State<MenuList> createState() => MenuListState();
}

class MenuListState extends State<MenuList> {
  int index = 0;

  void handle(InputHub hub) {
    final items = widget.items;
    if (items.isEmpty) return;
    for (final n in hub.nav) {
      switch (n) {
        case MenuNav.up:
          setState(() => index = (index - 1 + items.length) % items.length);
        case MenuNav.down:
          setState(() => index = (index + 1) % items.length);
        case MenuNav.left:
          items[index].onLeft?.call();
          setState(() {});
        case MenuNav.right:
          items[index].onRight?.call();
          setState(() {});
        case MenuNav.confirm:
          final it = items[index];
          if (it.enabled) (it.onSelect ?? it.onRight)?.call();
          setState(() {});
          return; // la acción puede cambiar de pantalla
        case MenuNav.back:
          widget.onBack?.call();
          return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (index >= items.length) index = items.length - 1;
    final compact = widget.fontSize <= 10;
    TextStyle style(Color c) => compact ? Px.detail(c) : Px.body(c);
    return SizedBox(
      width: widget.width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++)
            _row(items[i], i == index, compact, style, i),
        ],
      ),
    );
  }

  Widget _row(MenuItem it, bool focus, bool compact,
      TextStyle Function(Color) style, int i) {
    final color = !it.enabled
        ? Px.disabled
        : focus
            ? Px.gold
            : it.primary
                ? Px.title
                : Px.text;
    final arrow = Px.sub(focus ? Px.gold : Px.control);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => index = i),
      child: GestureDetector(
        onTap: () {
          setState(() => index = i);
          if (it.enabled) (it.onSelect ?? it.onRight)?.call();
        },
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: EdgeInsets.fromLTRB(
              PxSpace.md - 4, compact ? 4 : 6, PxSpace.md, compact ? 4 : 6),
          decoration: BoxDecoration(
            color: focus ? Px.raised : const Color(0x00000000),
            border: Border(
                left: BorderSide(
                    color: focus ? Px.gold : const Color(0x00000000), width: 4)),
          ),
          child: Row(children: [
            SizedBox(
              width: 24,
              child: Text(focus ? '▶' : '', style: Px.sub(Px.gold)),
            ),
            Expanded(
              child: Text(it.label,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: style(color)),
            ),
            if (it.value != null) ...[
              const SizedBox(width: PxSpace.md),
              if (it.onLeft != null) Text('◀', style: arrow),
              if (it.onLeft != null) const SizedBox(width: PxSpace.sm),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: widget.width * 0.6),
                child: Text(it.value!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style(it.enabled ? Px.text : Px.disabled)),
              ),
              if (it.onLeft != null) const SizedBox(width: PxSpace.sm),
              if (it.onLeft != null) Text('▶', style: arrow),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Fondo común de los menús: la noche de la Torre del escenario
/// (TowerNight), agrandada por un entero y con un velo abajo.
class PixelBackdrop extends StatelessWidget {
  const PixelBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: Px.bg),
        CustomPaint(painter: _NightPainter()),
        child,
      ]);
}

class _NightPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final img = TowerNight.far();
    final k = ((size.width / img.width).ceilToDouble())
        .clamp((size.height / img.height).ceilToDouble(), 64.0);
    final w = img.width * k, h = img.height * k;
    final dst = Rect.fromLTWH(((size.width - w) / 2).floorToDouble(),
        (size.height - h).floorToDouble(), w, h);
    canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        dst,
        Paint()..filterQuality = FilterQuality.none);
    // Velo: el panel y el texto se leen siempre encima.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height), const [
          Color(0x6605070F),
          Color(0x2205070F),
          Color(0x9905070F),
        ], const [0, 0.5, 1]),
    );
  }

  @override
  bool shouldRepaint(_NightPainter old) => false;
}

/// Pantalla de menú (§8): fondo, título arriba a la izquierda con su
/// línea, contenido centrado y las teclas al pie.
class PixelScreen extends StatelessWidget {
  const PixelScreen({super.key, required this.title, required this.child,
      this.keys = const [('Enter', 'elegir'), ('Esc', 'volver')], this.trailing});
  final String title;
  final Widget child;
  final List<(String, String)> keys;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => PixelBackdrop(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              PxSpace.xl, PxSpace.lg, PxSpace.xl, PxSpace.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text(Px.caps(title), style: Px.titleStyle()),
              const SizedBox(width: PxSpace.md),
              Expanded(child: Container(height: 2, color: Px.border)),
              if (trailing != null) ...[
                const SizedBox(width: PxSpace.md),
                trailing!,
              ],
            ]),
            const SizedBox(height: PxSpace.md),
            Expanded(child: Center(child: child)),
            const SizedBox(height: PxSpace.sm),
            PixelKeyBar(keys),
          ]),
        ),
      );
}
