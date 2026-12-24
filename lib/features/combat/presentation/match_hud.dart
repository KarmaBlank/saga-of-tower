import 'package:material_ui/material_ui.dart';

import '../../../app/ui/pixel_ui.dart';
import '../domain/fighter_state.dart';
import '../domain/match_state.dart';
import '../domain/roster.dart';
import 'match_renderer.dart';

/// HUD de la partida (docs/specs/sistema_diseno.md §9): barras de vida,
/// nombres, rounds y reloj arriba; medidor de súper abajo. Sin latidos ni
/// brillos: lo que avisa se queda quieto.
class MatchHud extends StatelessWidget {
  const MatchHud({super.key, required this.state, required this.roundsToWin,
      required this.training, this.callouts, this.showMeter = true});

  /// Medidor de súper abajo (el video de replays lo saca).
  final bool showMeter;

  final MatchState state;
  final int roundsToWin;

  /// Entrenamiento o tutorial: reloj ∞ y sin rounds.
  final bool training;

  /// Lo que va debajo de cada nombre (combo, COUNTER): lo arma la pantalla.
  final List<Widget> Function(int player)? callouts;

  static Color textOf(int i) => i == 0 ? Px.p1Text : Px.p2Text;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final secs = (s.clock + 59) ~/ 60;
    final low = secs <= 10 && !training;
    return Stack(children: [
      Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(PxSpace.md, PxSpace.sm + 4, PxSpace.md, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _side(0)),
            const SizedBox(width: PxSpace.sm),
            // Alto fijo: dentro de la fila el reloj no se estira.
            Container(
              width: 72,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Px.raised,
                border: Border.all(color: low ? Px.red : Px.control, width: 2),
                boxShadow: const [BoxShadow(color: Px.shadow, offset: Offset(3, 3))],
              ),
              child: Text(training ? '∞' : '$secs',
                  style: Px.heading(low ? Px.red : Px.title)),
            ),
            const SizedBox(width: PxSpace.sm),
            Expanded(child: _side(1)),
          ]),
        ),
      ),
      if (showMeter) Positioned(left: PxSpace.md, bottom: PxSpace.md,
          child: MeterBar(fighter: s.fighters[0], right: false)),
      if (showMeter) Positioned(right: PxSpace.md, bottom: PxSpace.md,
          child: MeterBar(fighter: s.fighters[1], right: true)),
    ]);
  }

  Widget _side(int i) {
    final s = state;
    final f = s.fighters[i];
    final ch = Roster.all[s.characters[i]];
    final right = i == 1;
    // Temblor corto de la barra al recibir un golpe (2 px, sin brillo).
    final shake = s.frame - f.lastHitFrame < 8 && f.lastHitDamage > 0
        ? ((s.frame & 1) == 0 ? 2.0 : -2.0)
        : 0.0;
    final pips = [
      for (var k = 0; k < roundsToWin; k++)
        Container(
          width: 14,
          height: 14,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: k < f.rounds ? Px.gold : Px.sunken,
            border: Border.all(color: k < f.rounds ? Px.shadow : Px.control, width: 2),
          ),
        ),
    ];
    // La barra y el nombre van del color del personaje; el jugador (P1
    // naranja, P2 azul) se lee en el marco de la barra y en la etiqueta.
    final pal = PlayerPalette.fighter(s, i);
    final name = Text(Px.caps(ch.name),
        style: Px.sub(pal.light).copyWith(shadows: Px.outline()));
    final tag = Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      color: PlayerPalette.of[i].main,
      child: Text('P${i + 1}', style: Px.label(Px.text).copyWith(shadows: Px.outline(1))),
    );
    final extra = callouts?.call(i) ?? const <Widget>[];
    return Transform.translate(
      offset: Offset(shake, 0),
      child: Column(
        crossAxisAlignment: right ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 24,
            child: CustomPaint(
              size: Size.infinite,
              painter: HealthBarPainter(
                hp: f.hp,
                lastHit: f.lastHitDamage,
                recent: s.frame - f.lastHitFrame,
                color: pal.main,
                frame: PlayerPalette.of[i].main,
                rightToLeft: right,
              ),
            ),
          ),
          const SizedBox(height: PxSpace.sm),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: right
                ? [if (!training) ...pips, const SizedBox(width: PxSpace.md), name,
                    const SizedBox(width: PxSpace.sm), tag]
                : [tag, const SizedBox(width: PxSpace.sm), name,
                    const SizedBox(width: PxSpace.md), if (!training) ...pips],
          ),
          if (extra.isNotEmpty) const SizedBox(height: PxSpace.sm),
          ...extra,
        ],
      ),
    );
  }
}

/// Barra de vida en pixel art. Se vacía hacia el reloj (P1 de derecha a
/// izquierda, P2 al revés). El último golpe queda un momento en rojo
/// claro y se vacía en 40 cuadros; con menos de un cuarto pasa a ámbar.
class HealthBarPainter extends CustomPainter {
  HealthBarPainter({
    required this.hp,
    required this.lastHit,
    required this.recent,
    required this.color,
    required this.rightToLeft,
    this.frame = Px.control,
  });

  final int hp, lastHit, recent;
  final Color color;

  /// Marco: el color del jugador (quién es P1 y P2).
  final Color frame;
  final bool rightToLeft;

  static const low = Color(0xFFFFB020);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..isAntiAlias = false;
    final w = size.width, h = size.height;
    // Sombra dura, marco y fondo hundido.
    canvas.drawRect(Rect.fromLTWH(3, 3, w, h), p..color = Px.shadow);
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), p..color = frame);
    final inner = Rect.fromLTWH(2, 2, w - 4, h - 4);
    canvas.drawRect(inner, p..color = Px.sunken);
    double frac(int v) => (v / FighterState.maxHp).clamp(0.0, 1.0);
    Rect part(double k) {
      final pw = (inner.width * k).roundToDouble();
      return rightToLeft
          ? Rect.fromLTWH(inner.left, inner.top, pw, inner.height)
          : Rect.fromLTWH(inner.right - pw, inner.top, pw, inner.height);
    }

    if (recent < 40 && lastHit > 0) {
      final ghost = hp + lastHit * (40 - recent) ~/ 40;
      canvas.drawRect(part(frac(ghost)), p..color = Px.red);
    }
    final k = frac(hp);
    final r = part(k);
    canvas.drawRect(r, p..color = k < 0.25 ? low : color);
    // Luz arriba y sombra abajo (volumen de pixel art, sin brillo).
    canvas.drawRect(Rect.fromLTWH(r.left, r.top, r.width, 3),
        p..color = const Color(0x55FFFFFF));
    canvas.drawRect(Rect.fromLTWH(r.left, r.bottom - 3, r.width, 3),
        p..color = const Color(0x33000000));
    // Marcas cada 10 % (se lee cuánto falta).
    for (var q = 1; q < 10; q++) {
      final x = (inner.left + inner.width * q / 10).roundToDouble();
      canvas.drawRect(Rect.fromLTWH(x, inner.bottom - 5, 1, 5),
          p..color = const Color(0x55000000));
    }
  }

  @override
  bool shouldRepaint(HealthBarPainter old) =>
      old.hp != hp || old.lastHit != lastHit || old.recent != recent ||
      old.color != color || old.frame != frame;
}

/// Medidor de súper (§9): rótulo arriba, barra con marcas de cuarto. Lleno:
/// borde dorado fijo y qué apretar, sin latir.
class MeterBar extends StatelessWidget {
  const MeterBar({super.key, required this.fighter, required this.right});
  final FighterState fighter;
  final bool right;

  static const double width = 300, height = 18;

  @override
  Widget build(BuildContext context) {
    final k = (fighter.meter / FighterState.meterMax).clamp(0.0, 1.0);
    final full = fighter.meter >= FighterState.meterMax;
    final label = full
        ? Text('SÚPER LISTO · FUERTE + ESPECIAL (Y+B · K+L)',
            style: Px.detail(Px.gold).copyWith(shadows: Px.outline()))
        : Text('SÚPER ${(k * 100).floor()} %',
            style: Px.detail(Px.text).copyWith(shadows: Px.outline()));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: right ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        label,
        const SizedBox(height: 2),
        SizedBox(
          width: width,
          height: height,
          child: CustomPaint(painter: _MeterPainter(k, full, right)),
        ),
      ],
    );
  }
}

class _MeterPainter extends CustomPainter {
  _MeterPainter(this.k, this.full, this.right);
  final double k;
  final bool full, right;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..isAntiAlias = false;
    final w = size.width, h = size.height;
    canvas.drawRect(Rect.fromLTWH(3, 3, w, h), p..color = Px.shadow);
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), p..color = full ? Px.gold : Px.control);
    final inner = Rect.fromLTWH(2, 2, w - 4, h - 4);
    canvas.drawRect(inner, p..color = Px.sunken);
    final fw = (inner.width * k).roundToDouble();
    final fill = right
        ? Rect.fromLTWH(inner.right - fw, inner.top, fw, inner.height)
        : Rect.fromLTWH(inner.left, inner.top, fw, inner.height);
    canvas.drawRect(fill, p..color = full ? Px.meterHi : Px.meter);
    canvas.drawRect(Rect.fromLTWH(fill.left, fill.top, fill.width, 3),
        p..color = const Color(0x55FFFFFF));
    for (final q in [0.25, 0.5, 0.75]) {
      final x = (inner.left + inner.width * q).roundToDouble() - 1;
      canvas.drawRect(Rect.fromLTWH(x, inner.top, 2, inner.height),
          p..color = Px.shadow);
    }
  }

  @override
  bool shouldRepaint(_MeterPainter old) =>
      old.k != k || old.full != full || old.right != right;
}

/// Carteles de round (§9): «ROUND N» / «¡PELEA!» y «K.O.» / «¡TIEMPO!»
/// sobre una franja de velo de lado a lado, texto con contorno.
class RoundBanner extends StatelessWidget {
  const RoundBanner({super.key, required this.text, this.sub,
      this.color = Px.title, this.big = false});

  final String text;
  final String? sub;
  final Color color;
  final bool big;

  /// Cuenta regresiva del comienzo de round.
  factory RoundBanner.countdown({required int frame, required int total,
      required int round, bool english = false}) {
    final left = total - frame;
    return left > 40
        ? RoundBanner(text: 'ROUND $round')
        : RoundBanner(text: english ? 'FIGHT!' : '¡PELEA!', color: Px.gold, big: true);
  }

  /// Fin de round.
  /// [english]: textos en inglés (video de replays; el juego no tiene
  /// i18n).
  factory RoundBanner.roundEnd(MatchState state, {bool english = false}) {
    final ko = state.fighters.any((f) => f.hp <= 0);
    final w = state.roundWinner;
    return RoundBanner(
      text: ko ? 'K.O.' : (english ? 'TIME!' : '¡TIEMPO!'),
      color: Px.red,
      big: true,
      sub: state.phaseFrame > 30
          ? (english
              ? (w == 2 ? 'DRAW' : 'P${w + 1} WINS THE ROUND')
              : (w == 2 ? 'EMPATE' : 'GANA EL ROUND P${w + 1}'))
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = (big ? Px.t(64, color) : Px.display(color))
        .copyWith(shadows: Px.outline(4));
    return Center(
      child: Container(
        width: double.infinity,
        color: Px.scrim,
        padding: const EdgeInsets.symmetric(vertical: PxSpace.lg),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(Px.caps(text), style: style),
          if (sub != null) ...[
            const SizedBox(height: PxSpace.md),
            Text(Px.caps(sub!), style: Px.sub(Px.title).copyWith(shadows: Px.outline())),
          ],
        ]),
      ),
    );
  }
}
