import 'character.dart';
import 'character_forge.dart';
import 'move.dart';

/// Personajes hechos con [CharacterForge] (docs/specs/personajes.md §4):
/// cada uno es un arquetipo + sus golpes firma.
abstract final class ForgedCharacters {
  // ------------------------------------------------------------------
  // BRUNO — agarrador (como la Reina de Rivals 2 o Incineroar): pesado y
  // lento, pero tres agarres de comando que pasan el escudo. Piedra,
  // papel o tijera: le gana al que se cubre; pierde contra el que salta o
  // lo mantiene lejos (el trampero).
  // ------------------------------------------------------------------
  static final CharacterDef bruno = CharacterForge.build(
    id: 'bruno',
    name: 'BRUNO',
    title: 'El oso de la plaza',
    archetype: Archetype.grappler,
    look: const CharacterLook(accessory: Accessory.mohawk, headR: 7.5,
        torso: 12, limb: 6.5, fist: 4.4),
    power: 115,
    speed: 112,
    reach: 104,
    grabRange: 22,
    throwPower: 125,
    signature: {
      // Fuerte lateral con armadura: aguanta un golpe y pega igual.
      MoveSlot.fstrong: const MoveDef(slot: MoveSlot.fstrong,
          name: 'Hombrazo (armadura)', total: 48, armorFrom: 4, armorTo: 13,
          hitboxes: [
            HitboxDef(start: 14, end: 16, x: 24, y: 30, r: 13, damage: 160,
                angle: 32, baseKb: 3100, growth: 48, hitstunBonus: 6),
          ]),
      // Abrazo de oso: se lanza y agarra (pasa el escudo). Si falla, queda
      // muy expuesto.
      MoveSlot.sspecial: const MoveDef(slot: MoveSlot.sspecial,
          name: 'Abrazo de oso (agarre de comando)', total: 46,
          landingLag: 14, oncePerAir: true, events: [
            MoveEvent(8, MoveEventKind.setVelocity, vx: 5200),
            MoveEvent(18, MoveEventKind.setVelocity, vx: 1200),
          ], hitboxes: [
            HitboxDef(start: 9, end: 18, x: 18, y: 26, r: 12, damage: 0,
                grab: true, throwInto: MoveSlot.cmdThrowA),
          ]),
      MoveSlot.cmdThrowA: const MoveDef(slot: MoveSlot.cmdThrowA,
          name: 'Suplex del oso', total: 40, hitboxes: [
            HitboxDef(start: 18, end: 18, x: 0, y: 0, r: 1, damage: 140,
                angle: 70, baseKb: 3400, growth: 24),
          ]),
      // Martinete: agarre corto con armadura al arrancar; el que más daño
      // hace del juego sin medidor. Hay que estar pegado.
      MoveSlot.dspecial: const MoveDef(slot: MoveSlot.dspecial,
          name: 'Martinete (agarre de comando)', total: 52, armorFrom: 1,
          armorTo: 8, hitboxes: [
            HitboxDef(start: 8, end: 10, x: 14, y: 22, r: 13, damage: 0,
                grab: true, throwInto: MoveSlot.cmdThrowB),
          ]),
      MoveSlot.cmdThrowB: const MoveDef(slot: MoveSlot.cmdThrowB,
          name: 'Martinete', total: 48, hitboxes: [
            HitboxDef(start: 30, end: 30, x: 0, y: 0, r: 1, damage: 220,
                angle: 80, baseKb: 2600, growth: 30),
          ]),
      // Atrapa al vuelo: agarre antiaéreo (castiga al que salta).
      MoveSlot.nspecial: const MoveDef(slot: MoveSlot.nspecial,
          name: 'Atrapa al vuelo (agarre antiaéreo)', total: 42,
          landingLag: 12, hitboxes: [
            HitboxDef(start: 7, end: 12, x: 12, y: 54, r: 18, damage: 0,
                grab: true, grabAir: true, throwInto: MoveSlot.cmdThrowC),
          ]),
      MoveSlot.cmdThrowC: const MoveDef(slot: MoveSlot.cmdThrowC,
          name: 'Bomba al suelo', total: 38, hitboxes: [
            HitboxDef(start: 16, end: 16, x: 0, y: 0, r: 1, damage: 130,
                angle: 75, baseKb: 2900, growth: 22),
          ]),
      // Lariat giratorio: sube poco, armadura al arrancar.
      MoveSlot.uspecial: MoveDef(slot: MoveSlot.uspecial,
          name: 'Lariat giratorio', total: 46, landingLag: 16,
          helplessAfter: true, armorFrom: 1, armorTo: 6,
          events: const [
            MoveEvent(6, MoveEventKind.setVelocity, vx: 1800, vy: 7200),
          ],
          hitboxes: CharacterForge.multiHit(firstFrame: 6, hits: 3, every: 4,
              x: 6, y: 30, r: 18, damageEach: 30,
              last: const HitboxDef(start: 18, end: 21, x: 6, y: 32, r: 19,
                  damage: 60, angle: 60, baseKb: 2800, growth: 38,
                  group: 3))),
      MoveSlot.dashAttack: const MoveDef(slot: MoveSlot.dashAttack,
          name: 'Embestida de hombro', total: 38, events: [
            MoveEvent(1, MoveEventKind.setVelocity, vx: 4200),
          ], hitboxes: [
            HitboxDef(start: 8, end: 14, x: 18, y: 26, r: 13, damage: 110,
                angle: 40, baseKb: 2800, growth: 30),
          ]),
    },
  );

  // ------------------------------------------------------------------
  // HOLLÍN — trampero (como Snake): granadas que rebotan, misil que busca
  // y una carga que se detona a distancia. Gana manteniendo lejos al
  // agarrador; pierde contra el que se mete rápido (aéreo, presión).
  // ------------------------------------------------------------------
  static final CharacterDef hollin = CharacterForge.build(
    id: 'hollin',
    name: 'HOLLÍN',
    title: 'El artificiero',
    archetype: Archetype.trapper,
    look: const CharacterLook(accessory: Accessory.cap, torso: 8.5),
    power: 94,
    speed: 104,
    signature: {
      MoveSlot.nspecial: const MoveDef(slot: MoveSlot.nspecial,
          name: 'Granada (rebota y explota)', total: 34, landingLag: 8,
          events: [MoveEvent(12, MoveEventKind.projectile)],
          projectile: ProjectileDef(vx: 2600, vy: 3400, life: 90,
              spawnX: 18, spawnY: 32, look: ProjectileLook.grenade,
              gravity: 260, bouncePct: 45, maxActive: 2,
              hitbox: HitboxDef(start: 0, end: 0, x: 0, y: 0, r: 7,
                  damage: 0),
              explosion: HitboxDef(start: 0, end: 0, x: 0, y: 6, r: 26,
                  damage: 110, angle: 70, baseKb: 2800, growth: 30),
              explosionFrames: 10)),
      MoveSlot.sspecial: const MoveDef(slot: MoveSlot.sspecial,
          name: 'Misil (busca al rival)', total: 46, landingLag: 12,
          oncePerAir: true, gravityScale: 40,
          events: [MoveEvent(16, MoveEventKind.projectile)],
          projectile: ProjectileDef(vx: 1200, life: 140, spawnX: 18,
              spawnY: 34, look: ProjectileLook.missile, accel: 120,
              maxSpeed: 5200, homing: 1500, maxActive: 1,
              hitbox: HitboxDef(start: 0, end: 0, x: 0, y: 0, r: 6,
                  damage: 0),
              explosion: HitboxDef(start: 0, end: 0, x: 0, y: 0, r: 20,
                  damage: 120, angle: 45, baseKb: 3000, growth: 34),
              explosionFrames: 10)),
      // Carga: la primera vez la deja; la segunda, la detona.
      MoveSlot.dspecial: const MoveDef(slot: MoveSlot.dspecial,
          name: 'Carga C4 (otra vez: detonar)', total: 30, landingLag: 8,
          events: [MoveEvent(12, MoveEventKind.projectile)],
          projectile: ProjectileDef(vx: 0, life: 1800, spawnX: 10,
              spawnY: 8, look: ProjectileLook.charge, gravity: 300,
              remote: true, contactExplodes: false, maxActive: 1,
              hitbox: HitboxDef(start: 0, end: 0, x: 0, y: 0, r: 5,
                  damage: 0),
              explosion: HitboxDef(start: 0, end: 0, x: 0, y: 8, r: 30,
                  damage: 140, angle: 80, baseKb: 3600, growth: 36),
              explosionFrames: 12)),
      // Hélice: sube despacio, casi sin golpe (se recupera, no ataca).
      MoveSlot.uspecial: const MoveDef(slot: MoveSlot.uspecial,
          name: 'Hélice (recuperación)', total: 50, landingLag: 12,
          helplessAfter: true, gravityScale: 45, events: [
            MoveEvent(6, MoveEventKind.setVelocity, vx: 1200, vy: 7800),
          ], hitboxes: [
            HitboxDef(start: 6, end: 20, x: 0, y: 56, r: 12, damage: 40,
                angle: 85, baseKb: 2200, growth: 20),
          ]),
      // Patada larga de barrida: lo mantiene a distancia.
      MoveSlot.dtilt: const MoveDef(slot: MoveSlot.dtilt,
          name: 'Barrida larga', total: 24, hitboxes: [
            HitboxDef(start: 7, end: 9, x: 30, y: 5, r: 9, damage: 60,
                angle: 25, baseKb: 1900, growth: 14, hitstunBonus: 6),
          ]),
    },
  );

  // ------------------------------------------------------------------
  // ACERO — presión en el suelo (como Bryan o Dragunov de Tekken 7):
  // golpes rápidos, cadenas largas en el suelo, un puñetazo con
  // armadura y uno que estampa contra la pared. En el aire es flojo.
  // ------------------------------------------------------------------
  static final CharacterDef acero = CharacterForge.build(
    id: 'acero',
    name: 'ACERO',
    title: 'El que no perdona',
    archetype: Archetype.pressure,
    look: const CharacterLook(accessory: Accessory.cropped, torso: 9,
        limb: 5.5, fist: 3.9),
    power: 108,
    speed: 92,
    signature: {
      MoveSlot.jab: const MoveDef(slot: MoveSlot.jab, name: 'Jab', total: 15,
          hitboxes: [
            HitboxDef(start: 3, end: 5, x: 20, y: 32, r: 9, damage: 30,
                angle: 0, baseKb: 1500, growth: 6, hitstunBonus: 7),
          ]),
      MoveSlot.ftilt: const MoveDef(slot: MoveSlot.ftilt,
          name: 'Directo al cuerpo', total: 22, hitboxes: [
            HitboxDef(start: 6, end: 8, x: 26, y: 28, r: 9, damage: 80,
                angle: 0, baseKb: 2100, growth: 10, hitstunBonus: 9),
          ]),
      // Barrida baja que lo tira.
      MoveSlot.dtilt: const MoveDef(slot: MoveSlot.dtilt,
          name: 'Barrida', total: 24, hitboxes: [
            HitboxDef(start: 7, end: 9, x: 26, y: 4, r: 9, damage: 70,
                angle: 85, baseKb: 2600, growth: 16),
          ]),
      // Puño de piedra: armadura larga (como un power crush).
      MoveSlot.nspecial: const MoveDef(slot: MoveSlot.nspecial,
          name: 'Puño de piedra (armadura)', total: 46, armorFrom: 1,
          armorTo: 13, events: [
            MoveEvent(10, MoveEventKind.setVelocity, vx: 2600),
          ], hitboxes: [
            HitboxDef(start: 14, end: 16, x: 24, y: 30, r: 12, damage: 150,
                angle: 30, baseKb: 3200, growth: 40),
          ]),
      // Directo volador: rebota en la pared y sigue el combo en el suelo.
      MoveSlot.sspecial: const MoveDef(slot: MoveSlot.sspecial,
          name: 'Directo volador (pared)', total: 44, landingLag: 14,
          oncePerAir: true, events: [
            MoveEvent(6, MoveEventKind.setVelocity, vx: 6600),
            MoveEvent(14, MoveEventKind.setVelocity, vx: 2000),
          ], hitboxes: [
            HitboxDef(start: 8, end: 13, x: 20, y: 30, r: 11, damage: 120,
                angle: 12, baseKb: 4400, growth: 30, hitstunBonus: 8),
          ]),
      // Serpiente: patada baja que levanta (lanzador para seguir).
      MoveSlot.dspecial: const MoveDef(slot: MoveSlot.dspecial,
          name: 'Serpiente (lanzador bajo)', total: 40, hitboxes: [
            HitboxDef(start: 14, end: 16, x: 24, y: 4, r: 10, damage: 90,
                angle: 86, baseKb: 3800, growth: 8, hitstunBonus: 6),
          ]),
      MoveSlot.uspecial: MoveDef(slot: MoveSlot.uspecial,
          name: 'Gancho al cielo', total: 42, landingLag: 14,
          helplessAfter: true, intangibleFrom: 1, intangibleTo: 4,
          events: const [
            MoveEvent(5, MoveEventKind.setVelocity, vx: 1400, vy: 8600),
          ],
          hitboxes: CharacterForge.multiHit(firstFrame: 5, hits: 2, every: 4,
              x: 10, y: 40, r: 12, damageEach: 35,
              last: const HitboxDef(start: 13, end: 16, x: 10, y: 48, r: 13,
                  damage: 55, angle: 85, baseKb: 2700, growth: 40,
                  group: 2))),
      MoveSlot.dashAttack: const MoveDef(slot: MoveSlot.dashAttack,
          name: 'Rodillazo volador', total: 34, events: [
            MoveEvent(1, MoveEventKind.setVelocity, vx: 4200),
          ], hitboxes: [
            HitboxDef(start: 6, end: 10, x: 18, y: 26, r: 11, damage: 100,
                angle: 35, baseKb: 2800, growth: 30),
          ]),
    },
  );
}
