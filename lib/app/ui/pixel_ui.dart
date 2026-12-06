import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/input/data/input_hub.dart';

/// Paleta y estilos pixel (docs/specs/arte.md §4).
abstract final class Px {
  static const bg = Color(0xFF140C1C);
  static const panel = Color(0xFF241634);
  static const panelLight = Color(0xFF3A2656);
  static const border = Color(0xFF6B4A93);
  static const text = Color(0xFFF4E9D8);
  static const dim = Color(0xFFA08DB8);
  static const gold = Color(0xFFFFD34D);
  static const red = Color(0xFFF2603F);
  static const blue = Color(0xFF3F8EF2);
  static const green = Color(0xFF7BC26B);

  static const font = 'PressStart2P';

  static TextStyle t(double size, [Color color = text]) => TextStyle(
        fontFamily: font,
        fontSize: size,
        color: color,
        height: 1.5,
        letterSpacing: 0,
      );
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

/// Marco pixel.
class PixelPanel extends StatelessWidget {
  const PixelPanel({super.key, required this.child, this.padding = 16,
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
          border: Border.all(color: borderColor, width: 4),
          boxShadow: const [BoxShadow(color: Color(0xFF000000), offset: Offset(6, 6))],
        ),
        child: child,
      );
}

/// Una opción de menú. Con [onLeft]/[onRight] se ajusta un valor.
class MenuItem {
  MenuItem(this.label, {this.onSelect, this.value, this.onLeft, this.onRight,
      this.enabled = true});
  final String label;
  final VoidCallback? onSelect;
  final String? value;
  final VoidCallback? onLeft;
  final VoidCallback? onRight;
  final bool enabled;
}

/// Lista de menú controlada por [InputHub] (cualquier dispositivo) y el
/// ratón. El dueño llama a [MenuListState.handle] cada paso de 60 Hz.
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
    return SizedBox(
      width: widget.width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++)
            MouseRegion(
              onEnter: (_) => setState(() => index = i),
              child: GestureDetector(
                onTap: () {
                  setState(() => index = i);
                  final it = items[i];
                  if (it.enabled) (it.onSelect ?? it.onRight)?.call();
                },
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 3),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  color: i == index ? Px.panelLight : const Color(0x00000000),
                  child: Row(children: [
                    Text(i == index ? '▶ ' : '  ',
                        style: Px.t(widget.fontSize, Px.gold)),
                    Expanded(
                      child: Text(items[i].label,
                          style: Px.t(widget.fontSize,
                              items[i].enabled
                                  ? (i == index ? Px.gold : Px.text)
                                  : Px.dim)),
                    ),
                    if (items[i].value != null)
                      Text(
                          items[i].onLeft != null
                              ? '◀ ${items[i].value} ▶'
                              : items[i].value!,
                          style: Px.t(widget.fontSize * 0.85, Px.text)),
                  ]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Fondo común de los menús: cielo de la Torre en bandas.
class PixelBackdrop extends StatelessWidget {
  const PixelBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF2B1B4A), Color(0xFF45276A), Color(0xFF6B3480), //
              Color(0xFF9C4589), Color(0xFFCB5F7E),
            ],
            stops: [0, 0.25, 0.5, 0.75, 1],
          ),
        ),
        child: child,
      );
}
