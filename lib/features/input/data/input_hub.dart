import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../../combat/domain/input.dart';
import '../domain/bindings.dart';
import 'windows_gamepads.dart';

/// Navegación de menús (cualquier dispositivo).
enum MenuNav { up, down, left, right, confirm, back }

/// Todas las entradas del juego en un lugar (docs/specs/controles.md):
/// teclado + mandos, perfiles de asignación por tipo de dispositivo y qué
/// dispositivo usa cada jugador. Se consulta una vez por cuadro.
class InputHub {
  InputHub({WindowsGamepads? pads, File? file})
      : pads = pads ?? WindowsGamepads(),
        _file = file ?? _defaultFile() {
    HardwareKeyboard.instance.addHandler(_onKey);
    _load();
  }

  static InputHub? _instance;
  static InputHub get instance => _instance ??= InputHub();

  final WindowsGamepads pads;
  final File? _file;

  final Set<int> _keys = {};
  final Set<int> _prevKeys = {};

  /// Dispositivo de cada jugador: 'auto', 'kb1', 'kb2' o el id de un mando.
  final List<String> device = ['auto', 'auto'];
  final Map<String, BindingSet> profiles = {};

  final Map<String, List<bool>> _padNavPrev = {};
  final List<int> _prevBits = [0, 0];
  final List<int> _bits = [0, 0];
  final List<bool> _pausePrev = [false, false];
  final List<bool> _pauseNow = [false, false];
  final List<MenuNav> _nav = [];

  /// Tecla física pulsada en el último cuadro (para reasignar).
  int? lastKeyDown;
  String lastKeyName = '';

  static File? _defaultFile() {
    final base = Platform.environment['APPDATA'];
    if (base == null) return null;
    final sep = Platform.pathSeparator;
    return File('$base${sep}saga_of_tower${sep}controles.json');
  }

  bool _onKey(KeyEvent e) {
    final usb = e.physicalKey.usbHidUsage;
    if (e is KeyDownEvent) {
      _keys.add(usb);
      lastKeyDown = usb;
      lastKeyName = e.logicalKey.keyLabel.isEmpty
          ? e.physicalKey.debugName ?? ''
          : e.logicalKey.keyLabel;
    } else if (e is KeyUpEvent) {
      _keys.remove(usb);
    }
    return false;
  }

  // ------------------------------------------------------------------
  // Perfiles
  // ------------------------------------------------------------------

  /// Clave del perfil de un dispositivo.
  String profileKey(String deviceId) {
    if (deviceId == 'kb1' || deviceId == 'kb2') return deviceId;
    if (deviceId.startsWith('xi')) return 'xinput';
    final p = pads.pad(deviceId);
    return 'pad:${p?.name ?? deviceId}';
  }

  BindingSet profile(String key) => profiles.putIfAbsent(key, () {
        if (key == 'kb1') return DefaultBindings.keyboard1();
        if (key == 'kb2') return DefaultBindings.keyboard2();
        if (key == 'xinput') return DefaultBindings.xinput();
        return DefaultBindings.generic();
      });

  void resetProfile(String key) {
    profiles.remove(key);
    profile(key);
    save();
  }

  /// Dispositivos elegibles para un jugador.
  List<(String, String)> deviceOptions() => [
        ('auto', 'Automático'),
        ('kb1', 'Teclado (izquierda)'),
        ('kb2', 'Teclado (flechas + numérico)'),
        for (final p in pads.pads) (p.id, p.name),
      ];

  String deviceLabel(String id) =>
      deviceOptions().firstWhere((o) => o.$1 == id, orElse: () => (id, id)).$2;

  /// Qué dispositivos lee realmente el jugador [player] ahora.
  List<String> activeDevices(int player) {
    final d = device[player];
    if (d != 'auto') return [d];
    final other = device[1 - player];
    if (player == 0) {
      return [
        'kb1',
        for (final p in pads.pads)
          if (p.id != other) p.id,
      ];
    }
    return ['kb2'];
  }

  // ------------------------------------------------------------------
  // Lectura por cuadro
  // ------------------------------------------------------------------

  /// Llamar una vez por cuadro (60 Hz), antes de leer.
  void poll() {
    pads.poll();
    for (var p = 0; p < 2; p++) {
      _prevBits[p] = _bits[p];
      _pausePrev[p] = _pauseNow[p];
      var bits = 0;
      var pause = false;
      for (final dev in activeDevices(p)) {
        final set = profile(profileKey(dev));
        bits |= _bitsFrom(dev, set);
        pause |= set.of(GameAction.pause).any((s) => _active(dev, s));
      }
      _bits[p] = bits;
      _pauseNow[p] = pause;
    }
    _menuNav();
    _prevKeys
      ..clear()
      ..addAll(_keys);
  }

  /// Entrada del jugador [player] en este cuadro (bits de [Btn]).
  int read(int player) => _bits[player];

  /// ¿Se apretó pausa este cuadro?
  bool pausePressed(int player) => _pauseNow[player] && !_pausePrev[player];

  /// Eventos de menú de este cuadro (de cualquier dispositivo).
  List<MenuNav> get nav => List.unmodifiable(_nav);

  bool keyHeld(int usb) => _keys.contains(usb);
  bool keyPressed(int usb) => _keys.contains(usb) && !_prevKeys.contains(usb);

  int _bitsFrom(String dev, BindingSet set) {
    var bits = 0;
    for (final a in GameAction.values) {
      if (a.bit == 0) continue;
      if (set.of(a).any((s) => _active(dev, s))) bits |= a.bit;
    }
    // Stick C: fuerte en esa dirección (reemplaza la dirección).
    const cstick = {
      GameAction.strongUp: Btn.up,
      GameAction.strongDown: Btn.down,
      GameAction.strongLeft: Btn.left,
      GameAction.strongRight: Btn.right,
    };
    for (final e in cstick.entries) {
      if (set.of(e.key).any((s) => _active(dev, s))) {
        bits = (bits & ~Btn.dirs) | e.value | Btn.strong;
        break;
      }
    }
    // Stick al fondo en horizontal = correr (a medias = caminar).
    final p = pads.pad(dev);
    if (p != null) {
      for (final a in const [GameAction.left, GameAction.right]) {
        for (final s in set.of(a)) {
          if (s is PadAxis &&
              s.axis < p.axes.length &&
              p.axes[s.axis] * s.sign > runThreshold) {
            bits |= Btn.run;
          }
        }
      }
    }
    return bits;
  }

  static const double deadzone = 0.5;

  /// El eje X del stick camina desde aquí (más sensible que los demás).
  static const double walkDeadzone = 0.28;

  /// Inclinación desde la que el stick corre.
  static const double runThreshold = 0.82;

  bool _active(String dev, InputSource s) {
    if (dev == 'kb1' || dev == 'kb2') {
      return s is KeySource && _keys.contains(s.usb);
    }
    final p = pads.pad(dev);
    if (p == null) return false;
    return switch (s) {
      KeySource() => false,
      PadButton(:final index) => (p.buttons >> index) & 1 == 1,
      PadAxis(:final axis, :final sign) =>
        axis < p.axes.length &&
            p.axes[axis] * sign > (axis == 0 ? walkDeadzone : deadzone),
      PadPov(:final dir) => _povHas(p.pov, dir),
    };
  }

  static bool _povHas(int pov, int dir) {
    if (pov < 0) return false;
    var diff = (pov - dir).abs() % 36000;
    if (diff > 18000) diff = 36000 - diff;
    return diff <= 4500;
  }

  void _menuNav() {
    _nav.clear();
    bool kp(int usb) => keyPressed(usb);
    if (kp(Usb.arrowUp) || kp(Usb.w)) _nav.add(MenuNav.up);
    if (kp(Usb.arrowDown) || kp(Usb.s)) _nav.add(MenuNav.down);
    if (kp(Usb.arrowLeft) || kp(Usb.a)) _nav.add(MenuNav.left);
    if (kp(Usb.arrowRight) || kp(Usb.d)) _nav.add(MenuNav.right);
    if (kp(Usb.enter) || kp(Usb.space) || kp(Usb.j) || kp(Usb.numpadEnter)) {
      _nav.add(MenuNav.confirm);
    }
    if (kp(Usb.escape) || kp(Usb.backspace) || kp(Usb.k)) _nav.add(MenuNav.back);
    for (final p in pads.pads) {
      final set = profile(profileKey(p.id));
      final now = [
        set.of(GameAction.up).any((s) => _active(p.id, s)),
        set.of(GameAction.down).any((s) => _active(p.id, s)),
        set.of(GameAction.left).any((s) => _active(p.id, s)),
        set.of(GameAction.right).any((s) => _active(p.id, s)),
        set.of(GameAction.weak).any((s) => _active(p.id, s)) ||
            set.of(GameAction.pause).any((s) => _active(p.id, s)),
        set.of(GameAction.special).any((s) => _active(p.id, s)),
      ];
      final prev = _padNavPrev[p.id] ?? List.filled(6, true);
      for (var i = 0; i < 6; i++) {
        if (now[i] && !prev[i]) _nav.add(MenuNav.values[i]);
      }
      _padNavPrev[p.id] = now;
    }
  }

  // ------------------------------------------------------------------
  // Reasignar: «aprieta lo que quieras usar»
  // ------------------------------------------------------------------

  /// Captura de base (lo que ya estaba apretado no cuenta).
  Map<String, (int, List<double>, int)> snapshotPads() => {
        for (final p in pads.pads) p.id: (p.buttons, [...p.axes], p.pov),
      };

  /// Lo primero que se apretó en [dev] respecto de [base], o `null`.
  InputSource? detect(String dev, Map<String, (int, List<double>, int)> base) {
    if (dev == 'kb1' || dev == 'kb2') {
      final k = lastKeyDown;
      if (k != null && keyPressed(k)) return KeySource(k, lastKeyName);
      return null;
    }
    final p = pads.pad(dev);
    final b = base[dev];
    if (p == null || b == null) return null;
    final newButtons = p.buttons & ~b.$1;
    if (newButtons != 0) {
      for (var i = 0; i < 32; i++) {
        if ((newButtons >> i) & 1 == 1) return PadButton(i);
      }
    }
    for (var a = 0; a < p.axes.length; a++) {
      final v = p.axes[a], v0 = b.$2[a];
      if ((v - v0).abs() > 0.6 && v.abs() > 0.6) {
        return PadAxis(a, v > 0 ? 1 : -1);
      }
    }
    if (p.pov >= 0 && b.$3 < 0) return PadPov((p.pov + 4500) ~/ 9000 * 9000 % 36000);
    return null;
  }

  // ------------------------------------------------------------------
  // Guardado
  // ------------------------------------------------------------------

  /// Sube cuando cambian los controles por defecto.
  static const int layoutVersion = 2;

  void _load() {
    final f = _file;
    if (f == null || !f.existsSync()) return;
    try {
      final json = jsonDecode(f.readAsStringSync());
      if (json is! Map) return;
      final dev = json['device'];
      if (dev is List && dev.length == 2) {
        device[0] = '${dev[0]}';
        device[1] = '${dev[1]}';
      }
      // Perfiles de una distribución vieja: se descartan (layout nuevo
      // por defecto: X salto, A débil, Y fuerte, B especial, RT escudo,
      // RB/Z agarre).
      final prof = json['layout'] == layoutVersion ? json['profiles'] : null;
      if (prof is Map) {
        for (final e in prof.entries) {
          final key = '${e.key}';
          final v = e.value;
          if (v is Map) {
            profiles[key] = BindingSet.fromJson(
                v.cast<String, Object?>(), profile(key));
          }
        }
      }
    } on Object {
      // archivo roto: se usan los valores por defecto
    }
  }

  void save() {
    final f = _file;
    if (f == null) return;
    try {
      f.parent.createSync(recursive: true);
      f.writeAsStringSync(const JsonEncoder.withIndent('  ').convert({
        'layout': layoutVersion,
        'device': device,
        'profiles': {for (final e in profiles.entries) e.key: e.value.toJson()},
      }));
    } on Object {
      // sin permiso de escritura: sigue con lo que hay en memoria
    }
  }
}
