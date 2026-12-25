import '../../../core/fixed/fx.dart';
import '../../combat/domain/fighter_state.dart';
import '../../combat/domain/input.dart';
import '../../combat/domain/match_state.dart';
import '../../combat/domain/move.dart';
import '../../combat/domain/roster.dart';

/// Dirección de un paso, relativa a la mirada (docs/specs/entrenamiento.md
/// §5).
enum StepDir {
  neutral(''),
  forward('→ + '),
  back('← + '),
  up('↑ + '),
  down('↓ + ');

  const StepDir(this.prefix);
  final String prefix;

  int bits(int facing) => switch (this) {
        StepDir.neutral => 0,
        StepDir.forward => facing > 0 ? Btn.right : Btn.left,
        StepDir.back => facing > 0 ? Btn.left : Btn.right,
        StepDir.up => Btn.up,
        StepDir.down => Btn.down,
      };
}

/// Qué es un paso.
enum StepKind {
  /// Un ataque (botón + dirección).
  attack,

  /// Lanzamiento desde el agarre (solo dirección).
  throwDir,

  /// Salto corto (tocar salto): para seguir en el aire.
  shortHop,

  /// Caída rápida: tocar abajo en el aire (llega antes al suelo y
  /// aprovecha el autocancel).
  fastFall,

  /// Correr: stick al fondo hacia adelante.
  dash,

  /// Esperar unos cuadros (el rival cae / se acerca).
  wait,

  /// Pummel: débil mientras lo tenés agarrado.
  pummel,
}

/// Un paso de un reto de combo. Los combos salen por posicionamiento:
/// no hay cancels; se encadena con golpes rápidos, salto corto, caída
/// rápida y autocancel (docs/specs/entrenamiento.md §5).
class ComboStep {
  const ComboStep(this.slot, this.button, [this.dir = StepDir.neutral])
      : kind = StepKind.attack,
        frames = 0;
  const ComboStep.throwTo(this.slot, this.dir)
      : kind = StepKind.throwDir,
        button = 0,
        frames = 0;
  const ComboStep.shortHop()
      : kind = StepKind.shortHop,
        slot = null,
        button = Btn.jump,
        dir = StepDir.neutral,
        frames = 0;
  const ComboStep.fastFall()
      : kind = StepKind.fastFall,
        slot = null,
        button = 0,
        dir = StepDir.down,
        frames = 0;
  const ComboStep.dash()
      : kind = StepKind.dash,
        slot = null,
        button = 0,
        dir = StepDir.forward,
        frames = 0;
  const ComboStep.pummel()
      : kind = StepKind.pummel,
        slot = MoveSlot.grab,
        button = Btn.weak,
        dir = StepDir.neutral,
        frames = 0;
  const ComboStep.wait(this.frames)
      : kind = StepKind.wait,
        slot = null,
        button = 0,
        dir = StepDir.neutral;

  final StepKind kind;

  /// Ataque del paso (`null` en los de movimiento).
  final MoveSlot? slot;
  final int button;
  final StepDir dir;

  /// Cuadros de espera como máximo (solo [StepKind.wait]); el bot corta
  /// antes si el rival ya quedó tirado.
  final int frames;

  /// Paso de movimiento: no golpea.
  bool get isMovement => slot == null;

  /// Texto para la lista: «↑ + Fuerte (Y / K)».
  String get label => switch (kind) {
        StepKind.attack => '${dir.prefix}${buttonName(button)}',
        StepKind.throwDir => '${dir.prefix.replaceAll(' + ', '')} lanzar',
        StepKind.shortHop => 'Salto corto (tocá X / Espacio)',
        StepKind.fastFall => '↓ en el aire: caída rápida',
        StepKind.dash => '→ al fondo: correr',
        StepKind.wait => 'Esperá un instante',
        StepKind.pummel => 'Agarrado: Débil = pummel',
      };

  static String buttonName(int b) => switch (b) {
        Btn.weak => 'Débil (A / J)',
        Btn.strong => 'Fuerte (Y / K)',
        Btn.special => 'Especial (B / L)',
        Btn.grab => 'Agarre (RB·Z / O)',
        Btn.jump => 'Salto (X / Espacio)',
        _ => '?',
      };
}

/// Nivel de un reto. Avanzado y experto son combos largos y verdaderos
/// (el contador nunca se corta), contra DI neutro: con el DI justo hacia
/// donde el atacante no lo esperaba, el rival se escapa (piedra, papel o
/// tijera).
enum TrialLevel {
  principiante('PRINCIPIANTE'),
  avanzado('AVANZADO'),
  experto('EXPERTO');

  const TrialLevel(this.label);
  final String label;
}

class ComboTrial {
  const ComboTrial(this.name, this.tip, this.steps,
      {this.level = TrialLevel.principiante, this.against, this.startX = -13});
  final String name;

  /// Dónde empieza el P1 (px; el rival, 26 px adelante). Los de acarreo
  /// a la pared empiezan lejos de ella y la alcanzan con el combo.
  final int startX;
  final TrialLevel level;

  /// Contra qué muñecos sale (ids). `null` = los del personaje
  /// ([ComboTrials.designedAgainst]).
  final List<String>? against;

  /// Consejo de timing que se muestra arriba de la lista.
  final String tip;
  final List<ComboStep> steps;
}

/// Retos por personaje (id del roster). Cada uno está probado en
/// test/features/training/combo_trial_test.dart: el bot los completa.
abstract final class ComboTrials {
  static const Map<String, List<ComboTrial>> byCharacter = {
    'kael': [
      ComboTrial('Tilts y carrera',
          'Sin cancelar: cada golpe tiene que salir antes de que el rival se recupere. Después del tilt adelante, stick al fondo y débil.',
          [
            ComboStep(MoveSlot.dtilt, Btn.weak, StepDir.down),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep.dash(),
            ComboStep(MoveSlot.dashAttack, Btn.weak, StepDir.forward),
          ]),
      ComboTrial('Salto corto y autocancel',
          'Tocá salto (salto corto), aéreo neutral y abajo para caer rápido: aterrizás sin lag y seguís en el suelo.',
          [
            ComboStep.shortHop(),
            ComboStep(MoveSlot.nair, Btn.weak),
            ComboStep.fastFall(),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep.dash(),
            ComboStep(MoveSlot.dashAttack, Btn.weak, StepDir.forward),
          ]),
      ComboTrial('Juggle',
          'El débil arriba lo levanta: salto corto, aéreo y caída rápida para volver al suelo antes que él.',
          [
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep.shortHop(),
            ComboStep(MoveSlot.nair, Btn.weak),
            ComboStep.fastFall(),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
          ]),
      ComboTrial('Agarre abajo',
          'El agarre pasa el escudo. Lanzá abajo: queda cerca para seguir con tilts y la carrera.',
          [
            ComboStep(MoveSlot.grab, Btn.grab),
            ComboStep.throwTo(MoveSlot.dthrow, StepDir.down),
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep.dash(),
            ComboStep(MoveSlot.dashAttack, Btn.weak, StepDir.forward),
          ]),
      ComboTrial(level: TrialLevel.avanzado, 'Chaingrab',
          'Lanzá abajo y apenas te puedas mover, agarrá de nuevo sin moverte (queda aturdido ~11 cuadros). Hasta 3 agarres por combo; después aparece el candado. Contra rivales livianos: dash y agarre.',
          [
            ComboStep(MoveSlot.grab, Btn.grab),
            ComboStep.throwTo(MoveSlot.dthrow, StepDir.down),
            ComboStep(MoveSlot.grab, Btn.grab),
            ComboStep.throwTo(MoveSlot.dthrow, StepDir.down),
            ComboStep(MoveSlot.grab, Btn.grab),
            ComboStep.pummel(),
            ComboStep.throwTo(MoveSlot.uthrow, StepDir.up),
          ]),
      ComboTrial(level: TrialLevel.avanzado, 'Jab reset',
          'Si no tecnea y queda tirado, un jab lo obliga a levantarse sin protección: seguí el combo.',
          [
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep.wait(60),
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
          ]),
      ComboTrial('Cadena básica',
          'En el suelo un golpe que conecta se cancela en uno más fuerte: jab, débil adelante y especial adelante (normal → especial, nunca al revés).',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.sspecial, Btn.special, StepDir.forward),
          ]),
      ComboTrial(level: TrialLevel.avanzado, 'Agarre y serie',
          'Lanzá arriba y salto corto: neutral y abajo lo baja al piso; débil adelante, especial arriba para subir con él, arriba y arriba fuerte de remate.',
          [
            ComboStep(MoveSlot.grab, Btn.grab),
            ComboStep.throwTo(MoveSlot.uthrow, StepDir.up),
            ComboStep.shortHop(),
            ComboStep(MoveSlot.nair, Btn.weak),
            ComboStep(MoveSlot.dair, Btn.weak, StepDir.down),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.uspecial, Btn.special, StepDir.up),
            ComboStep(MoveSlot.uair, Btn.weak, StepDir.up),
            ComboStep(MoveSlot.uairStrong, Btn.strong, StepDir.up),
          ]),
      ComboTrial(level: TrialLevel.avanzado, startX: 190,
          against: ['kael', 'bruno', 'acero'], 'Acarreo a la pared (suelo)',
          'Cada golpe de suelo da un paso: jab, débil adelante y especial adelante lo llevan a la pared. Ahí no tiene a dónde ir: débil adelante y débil arriba.',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.sspecial, Btn.special, StepDir.forward),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
          ]),
      ComboTrial(level: TrialLevel.experto, 'Diez golpes',
          'Jab, débil arriba y salto corto. En el aire neutral y abajo: lo bajás al piso. Débil adelante, especial arriba para volver a subir, arriba, neutral fuerte, especial adelante y arriba fuerte de remate.',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep.shortHop(),
            ComboStep(MoveSlot.nair, Btn.weak),
            ComboStep(MoveSlot.dair, Btn.weak, StepDir.down),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.uspecial, Btn.special, StepDir.up),
            ComboStep(MoveSlot.uair, Btn.weak, StepDir.up),
            ComboStep(MoveSlot.nairStrong, Btn.strong),
            ComboStep(MoveSlot.sspecial, Btn.special, StepDir.forward),
            ComboStep(MoveSlot.uairStrong, Btn.strong, StepDir.up),
          ]),
      ComboTrial(level: TrialLevel.experto, startX: 150,
          'De punta a punta',
          'Lejos de la pared: jab y especial arriba. Neutral, abajo, adelante y adelante fuerte lo llevan volando; especial arriba otra vez, arriba, neutral fuerte, especial adelante contra la pared y arriba fuerte de remate.',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.uspecial, Btn.special, StepDir.up),
            ComboStep(MoveSlot.nair, Btn.weak),
            ComboStep(MoveSlot.dair, Btn.weak, StepDir.down),
            ComboStep(MoveSlot.fair, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.fairStrong, Btn.strong, StepDir.forward),
            ComboStep(MoveSlot.uspecial, Btn.special, StepDir.up),
            ComboStep(MoveSlot.uair, Btn.weak, StepDir.up),
            ComboStep(MoveSlot.nairStrong, Btn.strong),
            ComboStep(MoveSlot.sspecial, Btn.special, StepDir.forward),
            ComboStep(MoveSlot.uairStrong, Btn.strong, StepDir.up),
          ]),
    ],
    'brisa': [
      ComboTrial('Golpes rápidos',
          'Brisa es rápida: jab, débil abajo y enseguida stick al fondo y débil.',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.dtilt, Btn.weak, StepDir.down),
            ComboStep.dash(),
            ComboStep(MoveSlot.dashAttack, Btn.weak, StepDir.forward),
          ]),
      ComboTrial('Arriba y abajo',
          'Débil abajo, débil arriba y jab: el rival queda al alcance; cerrá con la carrera.',
          [
            ComboStep(MoveSlot.dtilt, Btn.weak, StepDir.down),
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep.dash(),
            ComboStep(MoveSlot.dashAttack, Btn.weak, StepDir.forward),
          ]),
      ComboTrial(level: TrialLevel.avanzado, 'Agarre al aire',
          'Lanzá arriba, débil arriba para levantarlo más, salto corto y aéreo arriba (juggle: en el aire casi flota).',
          [
            ComboStep(MoveSlot.grab, Btn.grab),
            ComboStep.throwTo(MoveSlot.uthrow, StepDir.up),
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep.shortHop(),
            ComboStep(MoveSlot.uair, Btn.weak, StepDir.up),
          ]),
      ComboTrial(level: TrialLevel.avanzado, 'Remolino',
          'Lanzá arriba y subí con el especial arriba: arriba, neutral, adelante y neutral fuerte de remate, sin tocar el piso.',
          [
            ComboStep(MoveSlot.grab, Btn.grab),
            ComboStep.throwTo(MoveSlot.uthrow, StepDir.up),
            ComboStep(MoveSlot.uspecial, Btn.special, StepDir.up),
            ComboStep(MoveSlot.uair, Btn.weak, StepDir.up),
            ComboStep(MoveSlot.nair, Btn.weak),
            ComboStep(MoveSlot.fair, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.nairStrong, Btn.strong),
          ]),
      ComboTrial('Cadena básica',
          'Jab, débil adelante y especial adelante: cada golpe que conecta se cancela en uno más fuerte.',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.sspecial, Btn.special, StepDir.forward),
          ]),
      ComboTrial(level: TrialLevel.avanzado, startX: 250,
          'Acarreo aéreo a la pared',
          'Débil arriba, salto corto y neutral fuerte: lo llevás hasta la pared. Al caer, fuerte adelante; especial arriba para subir, arriba y arriba fuerte de remate.',
          [
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep.shortHop(),
            ComboStep(MoveSlot.nairStrong, Btn.strong),
            ComboStep(MoveSlot.fstrong, Btn.strong, StepDir.forward),
            ComboStep(MoveSlot.uspecial, Btn.special, StepDir.up),
            ComboStep(MoveSlot.uair, Btn.weak, StepDir.up),
            ComboStep(MoveSlot.uairStrong, Btn.strong, StepDir.up),
          ]),
      ComboTrial(level: TrialLevel.experto, 'Viento arriba',
          'Jab, débil arriba y salto corto: adelante, neutral, neutral fuerte, especial adelante y adelante fuerte. Especial arriba para seguirlo, arriba y arriba fuerte de remate.',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep.shortHop(),
            ComboStep(MoveSlot.fair, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.nair, Btn.weak),
            ComboStep(MoveSlot.nairStrong, Btn.strong),
            ComboStep(MoveSlot.sspecial, Btn.special, StepDir.forward),
            ComboStep(MoveSlot.fairStrong, Btn.strong, StepDir.forward),
            ComboStep(MoveSlot.uspecial, Btn.special, StepDir.up),
            ComboStep(MoveSlot.uair, Btn.weak, StepDir.up),
            ComboStep(MoveSlot.uairStrong, Btn.strong, StepDir.up),
          ]),
    ],
    'pompa': [
      ComboTrial('Arriba al aire',
          'Agarre, lanzamiento arriba, débil arriba y, con salto corto, aéreo arriba (juggle de abajo hacia arriba).',
          [
            ComboStep(MoveSlot.grab, Btn.grab),
            ComboStep.throwTo(MoveSlot.uthrow, StepDir.up),
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep.shortHop(),
            ComboStep(MoveSlot.uair, Btn.weak, StepDir.up),
          ]),
      ComboTrial(level: TrialLevel.avanzado, 'Nana y Descanso',
          'Especial arriba (Nana) aturde: corre hasta quedar encima y Descanso (especial abajo) quita el 60 %. Si fallas, te quedas dormida.',
          [
            ComboStep(MoveSlot.uspecial, Btn.special, StepDir.up),
            ComboStep.dash(),
            ComboStep(MoveSlot.dspecial, Btn.special, StepDir.down),
          ]),
      ComboTrial(level: TrialLevel.avanzado, against: ['kael'], 'Globo',
          'Lanzá arriba, débil arriba y salto corto: neutral, arriba, adelante y arriba fuerte de remate.',
          [
            ComboStep(MoveSlot.grab, Btn.grab),
            ComboStep.throwTo(MoveSlot.uthrow, StepDir.up),
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep.shortHop(),
            ComboStep(MoveSlot.nair, Btn.weak),
            ComboStep(MoveSlot.uair, Btn.weak, StepDir.up),
            ComboStep(MoveSlot.fair, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.uairStrong, Btn.strong, StepDir.up),
          ]),
      ComboTrial(level: TrialLevel.experto, against: ['kael'], 'Diez de Pompa',
          'Lanzá arriba, débil arriba y salto corto: neutral, arriba, arriba fuerte; especial arriba para seguirlo, neutral fuerte, adelante y adelante fuerte de remate.',
          [
            ComboStep(MoveSlot.grab, Btn.grab),
            ComboStep.throwTo(MoveSlot.uthrow, StepDir.up),
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep.shortHop(),
            ComboStep(MoveSlot.nair, Btn.weak),
            ComboStep(MoveSlot.uair, Btn.weak, StepDir.up),
            ComboStep(MoveSlot.uairStrong, Btn.strong, StepDir.up),
            ComboStep(MoveSlot.uspecial, Btn.special, StepDir.up),
            ComboStep(MoveSlot.nairStrong, Btn.strong),
            ComboStep(MoveSlot.fair, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.fairStrong, Btn.strong, StepDir.forward),
          ]),
    ],
    'bruno': [
      ComboTrial('Martinete',
          'Un jab que conecta y enseguida abajo + especial: el Martinete agarra aunque se cubra. Es el golpe que más saca sin medidor.',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.dspecial, Btn.special, StepDir.down),
          ]),
      ComboTrial('Hombrazo con armadura',
          'Jab, débil adelante y fuerte adelante: el Hombrazo aguanta un golpe sin cortarse (contorno naranja).',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.fstrong, Btn.strong, StepDir.forward),
          ]),
      ComboTrial('Atrapa al vuelo',
          'Débil arriba lo levanta; especial lo atrapa y, con el stick, elegís hacia dónde tirarlo: arriba lo lanza alto.',
          [
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep(MoveSlot.nspecial, Btn.special),
            ComboStep.throwTo(MoveSlot.uthrow, StepDir.up),
          ]),
      ComboTrial('Bomba al piso',
          'Débil arriba, salto, atrapalo en el aire (especial) y tirá abajo: lo clava en el piso, rebota hasta vos y le das el Panzazo (débil). Si lo atrapás alto, cerrá con el Sentón (abajo + débil).',
          [
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep.shortHop(),
            ComboStep(MoveSlot.nspecial, Btn.special),
            ComboStep.throwTo(MoveSlot.airThrowD, StepDir.down),
            ComboStep(MoveSlot.nair, Btn.weak),
          ]),
      ComboTrial(level: TrialLevel.avanzado, 'Catapulta y persecución',
          'En el aire: atrapalo y tiralo arriba. Especial arriba para perseguirlo: neutral, adelante, arriba y arriba fuerte de remate.',
          [
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep.shortHop(),
            ComboStep(MoveSlot.nspecial, Btn.special),
            ComboStep.throwTo(MoveSlot.airThrowU, StepDir.up),
            ComboStep(MoveSlot.uspecial, Btn.special, StepDir.up),
            ComboStep(MoveSlot.nair, Btn.weak),
            ComboStep(MoveSlot.fair, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.uair, Btn.weak, StepDir.up),
            ComboStep(MoveSlot.uairStrong, Btn.strong, StepDir.up),
          ]),
      ComboTrial(level: TrialLevel.avanzado, against: ['bruno', 'acero'],
          'Oso que no suelta',
          'Agarre, lanzá abajo, agarrá de nuevo, abajo otra vez y cerrá con el Martinete (abajo + especial) antes de que se recupere.',
          [
            ComboStep(MoveSlot.grab, Btn.grab),
            ComboStep.throwTo(MoveSlot.dthrow, StepDir.down),
            ComboStep(MoveSlot.grab, Btn.grab),
            ComboStep.throwTo(MoveSlot.dthrow, StepDir.down),
            ComboStep(MoveSlot.dspecial, Btn.special, StepDir.down),
          ]),
    ],
    'hollin': [
      ComboTrial('Barrida y granada',
          'Jab, débil abajo (barrida larga) y especial: la granada sale pegada y explota encima.',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.dtilt, Btn.weak, StepDir.down),
            ComboStep(MoveSlot.nspecial, Btn.special),
          ]),
      ComboTrial('Misil de cierre',
          'Jab, débil adelante y adelante + especial: el misil arranca lento y lo busca.',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.sspecial, Btn.special, StepDir.forward),
          ]),
      ComboTrial('Misil antiaéreo',
          'Débil arriba lo levanta y el misil sube a buscarlo.',
          [
            ComboStep(MoveSlot.utilt, Btn.weak, StepDir.up),
            ComboStep(MoveSlot.sspecial, Btn.special, StepDir.forward),
          ]),
    ],
    'acero': [
      ComboTrial('Ráfaga 1-2-3',
          'Débil tres veces: jab, directo y gancho al hígado. Es la base de todos sus combos en el suelo.',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.jab2, Btn.weak),
            ComboStep(MoveSlot.jab3, Btn.weak),
          ]),
      ComboTrial('Ráfaga y directo',
          'Débil, débil, débil, débil adelante y adelante + especial: cada golpe se cancela en uno más fuerte y el Directo volador lo manda lejos.',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.jab2, Btn.weak),
            ComboStep(MoveSlot.jab3, Btn.weak),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.sspecial, Btn.special, StepDir.forward),
          ]),
      ComboTrial(level: TrialLevel.avanzado, 'Cadena completa',
          'Ráfaga 1-2-3, débil adelante, fuerte adelante (Puño taladro) y adelante + especial: jab → tilt → fuerte → especial, el combo más largo en el suelo.',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.jab2, Btn.weak),
            ComboStep(MoveSlot.jab3, Btn.weak),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.fstrong, Btn.strong, StepDir.forward),
            ComboStep(MoveSlot.sspecial, Btn.special, StepDir.forward),
          ]),
      ComboTrial('Uno-dos y directo',
          'Jab, débil adelante (directo al cuerpo) y adelante + especial: el Directo volador lo manda lejos.',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.sspecial, Btn.special, StepDir.forward),
          ]),
      ComboTrial(startX: 200, 'A la pared',
          'Cerca de la pared: jab, débil adelante y Directo volador lo estampan contra ella; corré y rematá con la carrera.',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.sspecial, Btn.special, StepDir.forward),
            ComboStep.dash(),
            ComboStep(MoveSlot.dashAttack, Btn.weak, StepDir.forward),
          ]),
      ComboTrial('Barrida y serpiente',
          'Débil abajo (barrida) y abajo + especial: la Serpiente es un lanzador bajo.',
          [
            ComboStep(MoveSlot.dtilt, Btn.weak, StepDir.down),
            ComboStep(MoveSlot.dspecial, Btn.special, StepDir.down),
          ]),
      ComboTrial(level: TrialLevel.avanzado, startX: 200,
          against: ['kael', 'brisa', 'acero'], 'Pared y serpiente',
          'Llevalo a la pared con jab, débil adelante y Directo; contra la pared, débil adelante y la Serpiente para levantarlo.',
          [
            ComboStep(MoveSlot.jab, Btn.weak),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.sspecial, Btn.special, StepDir.forward),
            ComboStep(MoveSlot.ftilt, Btn.weak, StepDir.forward),
            ComboStep(MoveSlot.dspecial, Btn.special, StepDir.down),
          ]),
    ],
  };

  /// Retos del personaje ordenados por nivel (principiante primero).
  static List<ComboTrial> of(String characterId) {
    final list = [...?byCharacter[characterId]];
    final sorted = <ComboTrial>[
      for (final l in TrialLevel.values) ...list.where((t) => t.level == l),
    ];
    return sorted;
  }

  /// Contra qué muñecos están pensados los retos de cada personaje (los
  /// combos dependen del peso y del tamaño del rival, como en cualquier
  /// juego de pelea). `null` = contra todos.
  static const Map<String, List<String>> designedAgainst = {
    'kael': ['kael', 'brisa'],
    'brisa': ['kael', 'brisa'],
    'pompa': ['kael', 'brisa'],
    'bruno': ['kael', 'brisa', 'bruno', 'acero'],
    'hollin': ['kael', 'brisa', 'bruno', 'acero'],
    'acero': ['kael', 'brisa', 'bruno', 'acero'],
  };
}

/// Sigue el reto del P1 contra el P2: marca cada paso que CONECTA dentro
/// del mismo combo (los de movimiento, al hacerlos con el rival todavía
/// en el combo); si el combo se corta, vuelve a empezar.
class TrialTracker {
  TrialTracker(this.trial)
      : _lead = trial.steps.takeWhile((s) => s.isMovement).length;
  final ComboTrial trial;

  /// Pasos de movimiento antes del primer golpe (salto corto inicial...).
  final int _lead;

  int done = 0;
  bool get complete => done >= trial.steps.length;

  /// Cuadro en que se completó (para el cartel) o -1.
  int completedFrame = -1;

  /// Mejor avance logrado (para mostrar «casi»).
  int best = 0;

  bool _wasHolding = false;

  /// Último ataque contado (un multi-golpe cuenta una sola vez).
  MoveSlot? _countedSlot;
  int _countedFrame = 0;

  static bool _inCombo(FighterState d) =>
      d.act == Act.hitstun ||
      d.act == Act.tumble ||
      d.act == Act.grabbed ||
      (d.act == Act.getup && d.timer == 1) || // jab reset
      d.hitlag > 0;

  /// ¿El paso es un agarre que sujeta (el agarre o un especial que agarra
  /// sin lanzar solo, como el agarre aéreo de Bruno)?
  static bool _grabs(MatchState s, MoveSlot? slot) {
    if (slot == null) return false;
    if (slot == MoveSlot.grab) return true;
    final ch = Roster.all[s.characters[0]];
    return ch.has(slot) &&
        ch.move(slot).hitboxes.any((h) => h.grab && h.throwInto == null);
  }

  /// El lanzamiento de un agarre de comando cuenta como el especial que
  /// agarró (el reto dice «→ + Especial», no el lanzamiento).
  static MoveSlot? _origin(MatchState s, MoveSlot? slot) {
    if (slot == null || !slot.isCommandThrow) return slot;
    final ch = Roster.all[s.characters[0]];
    for (final m in ch.moves.values) {
      for (final hb in m.hitboxes) {
        if (hb.throwInto == slot) return m.slot;
      }
    }
    return slot;
  }

  void reset() {
    done = 0;
    completedFrame = -1;
    _countedSlot = null;
    _wasHolding = false;
  }

  /// ¿El paso de movimiento `st` se está haciendo ahora?
  static bool _moving(ComboStep st, FighterState a, int frame) =>
      switch (st.kind) {
        StepKind.shortHop => a.act == Act.jumpSquat ||
            a.doubleJumpFrame == frame,
        StepKind.fastFall => a.fastFall && !a.grounded,
        StepKind.dash => a.act == Act.dash || a.act == Act.run,
        _ => false,
      };

  void record(MatchState s) {
    if (complete) return;
    final a = s.fighters[0], d = s.fighters[1];
    final steps = trial.steps;

    // Agarre: cuenta al sujetar (también un re-agarre en medio).
    final holding = d.act == Act.grabbed && a.act == Act.grabbing;
    if (holding && !_wasHolding && done < steps.length &&
        steps[done].kind == StepKind.attack &&
        _grabs(s, steps[done].slot)) {
      done++;
    }
    _wasHolding = holding;
    // Movimientos: antes del primer golpe, o con el rival en el combo.
    while (done < steps.length && steps[done].isMovement) {
      final st = steps[done];
      if (done >= _lead && !_inCombo(d) && d.act != Act.knockdown) break;
      if (st.kind == StepKind.wait) {
        // Esperar es solo el ritmo (lo marca el bot); al jugador le basta
        // con que el combo siga vivo.
        done++;
        continue;
      }
      if (!_moving(st, a, s.frame)) break;
      done++;
    }
    if (a.act != Act.attack) _countedSlot = null;
    // Golpes.
    if (done < steps.length &&
        steps[done].kind == StepKind.pummel &&
        holding &&
        d.lastHitFrame == s.frame &&
        d.lastHitDamage > 0) {
      done++;
    } else if (done < steps.length &&
        d.lastHitFrame == s.frame &&
        d.lastHitDamage > 0) {
      final slot = _origin(s, a.moveSlot);
      final afterGrab = done > 0 && _grabs(s, steps[done - 1].slot);
      // Tras una espera (p. ej. que no tecnee) la cadena sigue aunque el
      // contador de combo del juego haya vuelto a empezar.
      final afterWait = done > 0 && steps[done - 1].kind == StepKind.wait;
      if (d.combo <= 1 && !afterGrab && !afterWait) {
        done = done >= _lead ? _lead : 0;
      }
      // ¿Es otra vez el mismo ataque (otro golpe de un multi-golpe)?
      final same = slot == _countedSlot && a.actFrame >= _countedFrame;
      if (done < steps.length && steps[done].slot == slot && !same) {
        done++;
        _countedSlot = slot;
        _countedFrame = a.actFrame;
      }
    }
    // Se cortó el combo.
    if (done > _lead && !complete && !_inCombo(d) &&
        d.act != Act.knockdown && a.act != Act.grabbing &&
        a.act != Act.attack && d.act != Act.grabbed) {
      done = 0;
    }
    if (done > best) best = done;
    if (complete) completedFrame = s.frame;
  }
}

/// Hace el reto solo (demostración y CPU): hace cada paso apenas puede
/// (mantiene la dirección y aprieta el botón cada 2 cuadros).
class TrialBot {
  TrialBot(this.trial);
  final ComboTrial trial;
  int step = 0;
  int _age = 0;
  int _from = 0;

  /// Cuadros sin poder hacer un paso antes de rendirse.
  static const int giveUp = 90;

  bool get finished => step >= trial.steps.length;

  void restart() {
    step = 0;
    _age = 0;
  }

  bool _started(ComboStep st, FighterState f, int frame) => switch (st.kind) {
        StepKind.attack || StepKind.throwDir =>
          // Un ataque NUEVO (no el anterior del mismo tipo).
          (f.act == Act.attack && f.moveSlot == st.slot && f.actFrame <= _age) ||
              (st.slot == MoveSlot.grab && f.act == Act.grabbing),
        StepKind.shortHop =>
          f.act == Act.jumpSquat || f.doubleJumpFrame > _from,
        StepKind.fastFall => f.fastFall && !f.grounded,
        StepKind.dash => f.act == Act.dash || f.act == Act.run,
        StepKind.wait => _age >= st.frames,
        StepKind.pummel => f.act == Act.grabbing && f.pummeled,
      };

  static bool _groundMove(MoveSlot? s) =>
      s != null && !s.isAerial && !s.isSpecial && s != MoveSlot.superArt;

  int input(MatchState s, int me) {
    if (finished) return 0;
    final f = s.fighters[me];
    final st = trial.steps[step];
    final foeDown = s.fighters[1 - me].act == Act.knockdown;
    if (_age > 0 && (_started(st, f, s.frame) ||
        (st.kind == StepKind.wait && foeDown))) {
      step++;
      _age = 0;
      if (finished) return 0;
      return input(s, me);
    }
    if (_age == 0) _from = s.frame;
    _age++;
    if (_age > giveUp) {
      step = trial.steps.length; // no salió: se rinde
      return 0;
    }
    final odd = (_age & 1) == 1;
    return switch (st.kind) {
      StepKind.wait => 0,
      StepKind.dash => st.dir.bits(f.facing) | Btn.run,
      StepKind.fastFall => odd && f.vy <= 0 ? Btn.down : 0,
      // Salta hacia el rival (como haría una persona: adelante + salto).
      StepKind.shortHop =>
        StepDir.forward.bits(f.facing) | (odd ? Btn.jump : 0),
      // Un golpe de suelo se aprieta al tocar el piso (en el aire
      // encadenaría un aéreo).
      StepKind.attack when !f.grounded && f.y > 8 * fx && _groundMove(st.slot) => 0,
      // Con el medidor lleno, fuerte y especial casi juntos son el súper:
      // espera a que pase la ventana (3 cuadros) antes del especial.
      // (también si el fuerte quedó en el búfer).
      StepKind.attack when f.meter >= FighterState.meterMax &&
          (st.button == Btn.special || st.button == Btn.strong) &&
          ((f.act == Act.attack && f.actFrame <= 3) ||
              f.buffer & (Btn.strong | Btn.special) & ~st.button != 0) =>
        st.dir.bits(f.facing),
      _ => st.dir.bits(f.facing) | (odd ? st.button : 0),
    };
  }
}
