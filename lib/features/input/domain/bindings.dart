import 'dart:math' as math;

import '../../combat/domain/input.dart';

/// Acciones que se pueden asignar (docs/specs/controles.md §2).
enum GameAction {
  up('Arriba'),
  down('Abajo'),
  left('Izquierda'),
  right('Derecha'),
  weak('Ataque débil'),
  strong('Ataque fuerte'),
  special('Especial'),
  jump('Salto'),
  shield('Escudo / parry / tech'),
  dash('Dash (y dash aéreo)'),
  grab('Agarre'),
  strongUp('Fuerte ↑ (stick C)'),
  strongDown('Fuerte ↓ (stick C)'),
  strongLeft('Fuerte ← (stick C)'),
  strongRight('Fuerte → (stick C)'),
  pause('Pausa');

  const GameAction(this.label);
  final String label;

  int get bit => switch (this) {
        GameAction.up => Btn.up,
        GameAction.down => Btn.down,
        GameAction.left => Btn.left,
        GameAction.right => Btn.right,
        GameAction.weak => Btn.weak,
        GameAction.strong => Btn.strong,
        GameAction.special => Btn.special,
        GameAction.jump => Btn.jump,
        GameAction.shield => Btn.shield,
        GameAction.dash => Btn.dash,
        GameAction.grab => Btn.grab,
        _ => 0,
      };
}

/// Una tecla o un control físico de un mando.
sealed class InputSource {
  const InputSource();

  String get code;
  String get label;

  static InputSource? parse(String code) {
    final p = code.split(':');
    try {
      switch (p[0]) {
        case 'k':
          return KeySource(int.parse(p[1]), p.length > 2 ? p[2] : '');
        case 'b':
          return PadButton(int.parse(p[1]));
        case 'a':
          return PadAxis(int.parse(p[1]), int.parse(p[2]));
        case 'h':
          return PadPov(int.parse(p[1]));
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  @override
  bool operator ==(Object other) => other is InputSource && other.code == code;

  @override
  int get hashCode => code.hashCode;
}

/// Tecla física (código USB HID: no cambia con la distribución).
class KeySource extends InputSource {
  const KeySource(this.usb, [this.name = '']);
  final int usb;
  final String name;
  @override
  String get code => 'k:$usb:$name';
  @override
  String get label => name.isEmpty ? 'Tecla $usb' : name;

  @override
  bool operator ==(Object other) => other is KeySource && other.usb == usb;

  @override
  int get hashCode => usb.hashCode;
}

class PadButton extends InputSource {
  const PadButton(this.index);
  final int index;
  @override
  String get code => 'b:$index';
  @override
  String get label => 'Botón ${index + 1}';
}

/// Eje de un mando en una dirección ([sign] = 1 o -1).
class PadAxis extends InputSource {
  const PadAxis(this.axis, this.sign);
  final int axis;
  final int sign;
  @override
  String get code => 'a:$axis:$sign';
  @override
  String get label => 'Eje ${'XYZRUV'[axis.clamp(0, 5)]}${sign > 0 ? '+' : '−'}';
}

/// Cruceta POV en una dirección (0, 9000, 18000, 27000).
class PadPov extends InputSource {
  const PadPov(this.dir);
  final int dir;
  @override
  String get code => 'h:$dir';
  @override
  String get label => switch (dir) {
        0 => 'Cruceta ↑',
        9000 => 'Cruceta →',
        18000 => 'Cruceta ↓',
        _ => 'Cruceta ←',
      };
}

/// Asignaciones de un tipo de dispositivo: acción → controles.
class BindingSet {
  BindingSet(Map<GameAction, List<InputSource>> map,
      {this.deadzone = defaultDeadzone, this.sensitivity = defaultSensitivity})
      : map = {for (final a in GameAction.values) a: [...?map[a]]};

  final Map<GameAction, List<InputSource>> map;

  /// Sticks y gatillos (docs/specs/controles.md §1): lo que se inclina por
  /// debajo de la zona muerta no cuenta; la sensibilidad multiplica el
  /// resto (más alta = menos recorrido para caminar, correr o marcar una
  /// dirección).
  double deadzone, sensitivity;

  static const double defaultDeadzone = 0.25, defaultSensitivity = 1.0;
  static const double minDeadzone = 0.05, maxDeadzone = 0.5;
  static const double minSensitivity = 0.6, maxSensitivity = 1.6;

  /// Cuánto cuenta un eje inclinado [raw] (0..1) hacia su lado: 0 dentro
  /// de la zona muerta, 1 a fondo (o antes, con sensibilidad alta).
  double tilt(double raw) {
    if (raw <= deadzone) return 0;
    return math.min(1.0, (raw - deadzone) / (1 - deadzone) * sensitivity);
  }

  List<InputSource> of(GameAction a) => map[a]!;

  BindingSet copy() => BindingSet(
      {for (final e in map.entries) e.key: [...e.value]},
      deadzone: deadzone, sensitivity: sensitivity);

  Map<String, Object?> toJson() => {
        for (final e in map.entries)
          e.key.name: [for (final s in e.value) s.code],
        '_deadzone': deadzone,
        '_sensitivity': sensitivity,
      };

  static BindingSet fromJson(Map<String, Object?> json, BindingSet fallback) {
    final out = fallback.copy();
    final dz = json['_deadzone'], sens = json['_sensitivity'];
    if (dz is num) {
      out.deadzone = dz.toDouble().clamp(minDeadzone, maxDeadzone);
    }
    if (sens is num) {
      out.sensitivity = sens.toDouble().clamp(minSensitivity, maxSensitivity);
    }
    for (final a in GameAction.values) {
      final v = json[a.name];
      if (v is List) {
        out.map[a] = [
          for (final c in v)
            if (c is String) ?InputSource.parse(c),
        ];
      }
    }
    return out;
  }
}

/// Teclas físicas por defecto (códigos USB HID).
abstract final class Usb {
  static const a = 0x00070004, d = 0x00070007, s = 0x00070016, w = 0x0007001a;
  static const j = 0x0007000d, k = 0x0007000e, l = 0x0007000f;
  static const i = 0x0007000c, u = 0x00070018, o = 0x00070012;
  static const space = 0x0007002c, escape = 0x00070029, enter = 0x00070028;
  static const shiftLeft = 0x000700e1;
  static const arrowRight = 0x0007004f, arrowLeft = 0x00070050;
  static const arrowDown = 0x00070051, arrowUp = 0x00070052;
  static const numpad1 = 0x00070059, numpad2 = 0x0007005a;
  static const numpad3 = 0x0007005b, numpad4 = 0x0007005c;
  static const numpad5 = 0x0007005d, numpad0 = 0x00070062;
  static const numpad6 = 0x0007005e;
  static const numpadEnter = 0x00070058;
  static const backspace = 0x0007002a;
  static const f1 = 0x0007003a;
}

abstract final class DefaultBindings {
  static BindingSet keyboard1() => BindingSet({
        GameAction.up: [const KeySource(Usb.w, 'W')],
        GameAction.down: [const KeySource(Usb.s, 'S')],
        GameAction.left: [const KeySource(Usb.a, 'A')],
        GameAction.right: [const KeySource(Usb.d, 'D')],
        GameAction.weak: [const KeySource(Usb.j, 'J')],
        GameAction.strong: [const KeySource(Usb.k, 'K')],
        GameAction.special: [const KeySource(Usb.l, 'L')],
        GameAction.jump: [const KeySource(Usb.space, 'Espacio')],
        GameAction.shield: [const KeySource(Usb.i, 'I')],
        GameAction.dash: [const KeySource(Usb.u, 'U')],
        GameAction.grab: [const KeySource(Usb.o, 'O')],
        GameAction.pause: [const KeySource(Usb.escape, 'Esc')],
      });

  static BindingSet keyboard2() => BindingSet({
        GameAction.up: [const KeySource(Usb.arrowUp, '↑')],
        GameAction.down: [const KeySource(Usb.arrowDown, '↓')],
        GameAction.left: [const KeySource(Usb.arrowLeft, '←')],
        GameAction.right: [const KeySource(Usb.arrowRight, '→')],
        GameAction.weak: [const KeySource(Usb.numpad1, 'Num 1')],
        GameAction.strong: [const KeySource(Usb.numpad2, 'Num 2')],
        GameAction.special: [const KeySource(Usb.numpad3, 'Num 3')],
        GameAction.jump: [const KeySource(Usb.numpad0, 'Num 0')],
        GameAction.shield: [const KeySource(Usb.numpad5, 'Num 5')],
        GameAction.dash: [const KeySource(Usb.numpad4, 'Num 4')],
        GameAction.grab: [const KeySource(Usb.numpad6, 'Num 6')],
        GameAction.pause: [const KeySource(Usb.numpadEnter, 'Num Intro')],
      });

  /// Mandos XInput (bits de wButtons: A=12, B=13, X=14, Y=15, LB=8,
  /// RB=9, Start=4; ejes 0/1 stick izq., 2/3 stick der., 4/5 gatillos).
  static BindingSet xinput() => BindingSet({
        GameAction.up: [const PadAxis(1, -1), const PadButton(0)],
        GameAction.down: [const PadAxis(1, 1), const PadButton(1)],
        GameAction.left: [const PadAxis(0, -1), const PadButton(2)],
        GameAction.right: [const PadAxis(0, 1), const PadButton(3)],
        GameAction.weak: [const PadButton(12)], // A
        GameAction.special: [const PadButton(13)], // B
        GameAction.jump: [const PadButton(14)], // X
        GameAction.strong: [const PadButton(15)], // Y
        GameAction.shield: [const PadAxis(5, 1)], // RT
        GameAction.grab: [const PadButton(9)], // RB
        GameAction.dash: [const PadAxis(4, 1), const PadButton(8)], // LT / LB
        GameAction.strongUp: [const PadAxis(3, -1)],
        GameAction.strongDown: [const PadAxis(3, 1)],
        GameAction.strongLeft: [const PadAxis(2, -1)],
        GameAction.strongRight: [const PadAxis(2, 1)],
        GameAction.pause: [const PadButton(4)],
      });

  /// Mandos genéricos DirectInput (Mayflash GameCube en modo PC y otros).
  /// La distribución de botones cambia entre marcas: es un punto de
  /// partida; la pantalla de Controles permite reasignar todo.
  static BindingSet generic() => BindingSet({
        GameAction.up: [const PadAxis(1, -1), const PadPov(0)],
        GameAction.down: [const PadAxis(1, 1), const PadPov(18000)],
        GameAction.left: [const PadAxis(0, -1), const PadPov(27000)],
        GameAction.right: [const PadAxis(0, 1), const PadPov(9000)],
        // GameCube (Mayflash en modo PC): X=0, A=1, B=2, Y=3, L=4, R=5, Z=7.
        GameAction.jump: [const PadButton(0)], // X
        GameAction.weak: [const PadButton(1)], // A
        GameAction.special: [const PadButton(2)], // B
        GameAction.strong: [const PadButton(3)], // Y
        GameAction.dash: [const PadButton(4)], // L
        GameAction.shield: [const PadButton(5)], // R
        GameAction.grab: [const PadButton(7), const PadButton(6)], // Z
        GameAction.strongUp: [const PadAxis(5, -1)],
        GameAction.strongDown: [const PadAxis(5, 1)],
        GameAction.strongLeft: [const PadAxis(2, -1)],
        GameAction.strongRight: [const PadAxis(2, 1)],
        GameAction.pause: [const PadButton(9)],
      });
}
