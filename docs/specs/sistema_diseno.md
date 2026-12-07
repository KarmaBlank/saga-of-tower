# Spec: Sistema de diseño «Torre de noche»

Estado: **Borrador** (2026-12-07). Sale del pedido del dueño: «no me gusta
nada de la interfaz, ni el dibujo del escenario, ni el fondo, ni los
menús; los textos se ven raros». Adapta a un juego de pelea pixel art los
sistemas de los otros dos juegos: Ecos del Tiempo
(`docs/specs/design_system.md`, `ui_style.md`, `accessibility.md`) y
Worldloom (`docs/design/sistema_ui.md`).

Código: `lib/app/ui/pixel_ui.dart` (tokens y componentes),
`lib/app/ui/tower_night.dart` (cielo y nubes, compartidos por el
escenario y el fondo de los menús),
`lib/features/combat/presentation/match_hud.dart` (HUD de la partida) y
`match_renderer.dart` (escenario). Capturas sin abrir el juego:
`flutter test tool/ui_shots_test.dart` → `build/shots/ui_*.png`
(`--dart-define=SHOT_SUFFIX=_antes` para comparar).

**Fuera de este sistema** (le gustan al dueño, no se tocan): los
personajes de palitos, los efectos de golpe (chispas, estela, temblor,
destello del golpe fuerte), la súper (oscurecer, anillo, disparo), el
contador de combo y el cartel COUNTER. Solo heredan la fuente corregida.

## 1. Qué estaba mal

- **Subrayado doble amarillo en todo el texto**: ninguna pantalla tenía
  un `Material` arriba y Flutter pinta así el texto «sin tema». Era lo
  «raro» de los textos. Ahora `Px.appBuilder` pone `Material` y un
  `DefaultTextStyle` limpio debajo de todas las pantallas. Por la misma
  falta, el campo del código en EN LÍNEA salía como una caja gris.
- **Press Start 2P a tamaños sueltos** (7, 9, 10, 11, 14 px): esa fuente
  solo es nítida en múltiplos de 8; a otros tamaños se emborrona.
- Todo el texto del mismo color: no se distinguía título, dato y ayuda.
- Fondo de menús violeta-rosa que no tenía que ver con el escenario;
  paneles con borde violeta grueso y sombra negra en todo.
- HUD con brillos que laten (resplandor borroso de la súper) y cartel
  del medidor que crece y se achica.
- Escenario gris plano: torres rectangulares, nubes de rectángulos y un
  piso de ladrillo sin forma.
- El panel de retos del entrenamiento había perdido sus datos («RETO /»,
  pasos vacíos, «mejor: /»): ahora muestra número, pasos (✓ hecho, ▶ el
  actual) y el mejor avance.

## 2. Principios

0. **Minimalista** (manda): en la pelea solo lo que sirve ahora; en los
   menús una línea por opción; lo que es explicación va a una línea de
   ayuda chica al pie, nunca a párrafos dentro del panel.
1. **Jerarquía por color y tamaño, nunca por negrita** (las fuentes
   pixel no tienen pesos).
2. **Un componente por problema**: toda pantalla usa `PixelScreen`,
   `PixelPanel`, `MenuList`, `PixelKeyHint`; nadie arma colores ni
   tamaños a mano.
3. **Todo cuadrado** (regla de Ecos): sin esquinas redondeadas en la
   interfaz. Lo redondo solo en el arte del escenario (luna, nubes).
4. **Se lee siempre**: contraste mínimo, tamaños mínimos y panel detrás
   de todo texto que no sea un cartel grande (§ 6).
5. **Nada de destellos ni parpadeos** en la interfaz: lo que avisa se
   queda quieto (borde dorado fijo), no late ni titila (§ 6.3).
6. **Los personajes mandan en la pelea**: el escenario es oscuro, frío y
   apagado para que el naranja de P1 y el azul de P2 resalten (§ 7).
7. **Escala con la ventana** (§ 5.2): se diseña a 1280×720 y se agranda
   por pasos de ×0,5.

## 3. Paleta (`Px`)

Sale del tema AZUL de Ecos (el que el dueño ya aprobó allá), llevado a la
noche de la Torre. Hex fijos; el contraste se mide en
`test/app/design_system_test.dart`.

### 3.1 Superficies

| token | hex | uso |
|---|---|---|
| `bg` | `#0B1022` | fondo de la ventana, detrás de todo |
| `panel` | `#121936` | superficie: paneles, tarjetas |
| `raised` | `#1C2650` | superficie elevada: fila con foco, caja del reloj |
| `sunken` | `#0A0F24` | superficie hundida: campos, interior de barras |
| `border` | `#2E3B6B` | borde de panel (2 px) |
| `control` | `#5B74C9` | borde de control (teclas, flechas de valor) |
| `scrim` | `#05070F` al 72 % | velo detrás de pausa y resultados |
| `shadow` | `#05070F` | sombra dura de 4 px de los paneles |

### 3.2 Texto (cuatro roles, como Ecos)

| rol | token | hex | contraste sobre `bg` / `panel` / `raised` |
|---|---|---|---|
| Título | `title` | `#FFE3A8` | 15,1 / 13,8 / 11,7 |
| Subtítulo | `subtitle` | `#8FD3F4` | 11,5 / 10,5 / 8,9 |
| Cuerpo | `text` | `#E8ECFF` | 16,1 / 14,7 / 12,4 |
| Detalle | `dim` | `#B3ACE6` | 9,0 / 8,2 / 6,9 |
| desactivado | `disabled` | `#6C6894` | 3,6 / 3,3 / 2,8 (solo lo que no se puede elegir) |

### 3.3 Acentos

| token | hex | uso |
|---|---|---|
| `gold` | `#E8BE5A` | foco, elegido, súper lista, rounds ganados |
| `red` | `#FF8A7A` | peligro, error, reloj ≤ 10 s, «K.O.» |
| `green` | `#8EDB9A` | logrado, «¡BIEN!», FPS en meta |
| `p1` / `p1Text` | `#F2603F` / `#FFB199` | jugador 1 (barra / texto) |
| `p2` / `p2Text` | `#3F8EF2` / `#99C8FF` | jugador 2 (barra / texto) |

Acentos como texto sobre `raised` (el peor caso): `gold` 8,3; `red` 6,4;
`green` 8,8; `p1Text` 8,3; `p2Text` 8,4.
| `meter` / `meterHi` | `#2F7BEA` / `#7FD6FF` | medidor de súper |

Reglas: el color nunca va solo (rojo con texto, súper lista con «LISTO»,
rounds con casillas llenas); los textos de jugador usan la versión clara
(`p1Text`, `p2Text`), los colores saturados quedan para barras y
personajes.

## 4. Tipografía (`Px.display` … `Px.label`)

Dos fuentes pixel SIL OFL 1.1, las mismas de Ecos:
**Press Start 2P** (títulos, carteles, cifras) y **VT323** (lectura:
opciones, valores, ayudas). Press Start solo en múltiplos de 8 px; VT323
en px enteros y nunca debajo de 20.

| estilo | fuente | px a 720p | color | uso |
|---|---|---|---|---|
| `display` | Press Start 2P | 48 (64 «K.O.») | Título | logo, carteles de round |
| `heading` | Press Start 2P | 32 | Título | reloj, «¡LOGRADO!» |
| `title` | Press Start 2P | 24 | Título | título de pantalla y de panel |
| `subtitle` | Press Start 2P | 16 | Subtítulo | sección, nombre del luchador |
| `body` | VT323 | 30 | Cuerpo | filas de menú, valores, estados |
| `detail` | VT323 | 24 | Detalle | ayudas, datos secundarios |
| `label` | Press Start 2P | 8 | Detalle | solo cifras cortas: FPS, versión |

Interlineado: Press Start 1,25; VT323 1,0 (la fuente ya trae aire).
Escritura: frases cortas, mayúscula solo al empezar (los títulos y
carteles en Press Start van en MAYÚSCULAS); verbo primero en las
acciones.

`Px.t(size, color)` queda por compatibilidad: lleva cualquier tamaño
viejo a la grilla (≤ 11 → `detail` en VT323; 12–19 → 16; 20–27 → 24;
28–39 → 32; 40–55 → 48; más → 64). El código nuevo usa los estilos con
nombre.

## 5. Espacio, forma y escala

### 5.1 Espaciado (`PxSpace`)

| token | px | uso |
|---|---|---|
| `xs` | 4 | entre marca y texto |
| `sm` | 8 | entre filas, padding vertical de fila |
| `md` | 16 | padding de panel y de fila, entre grupos |
| `lg` | 24 | entre secciones |
| `xl` | 32 | márgenes de pantalla |

### 5.2 Escala con la ventana

`Px.appBuilder` diseña a 1280×720 lógicos y multiplica por
`k = piso(alto / 720 × 2) / 2` (×1, ×1,5, ×2, …; mínimo ×1). A 1080p
todo crece ×1,5 (cuerpo 45 px, como el «×1,5» de Ecos) y la imagen de la
pelea sigue en múltiplos enteros de 320×180 (×4 lógico × 1,5 = ×6).

### 5.3 Forma

- Panel (`PixelPanel`): `panel`, borde `border` de 2 px, sombra dura
  `shadow` de 4 px abajo a la derecha. Nunca un panel dentro de otro.
- Esquinas rectas en todo.
- Separadores: línea de 2 px `border`.

## 6. Accesibilidad

### 6.1 Contraste mínimo (WCAG 2.x)

- Cuerpo y Detalle ≥ 4,5:1 sobre `bg`, `panel` y `raised`.
- Título, Subtítulo, carteles y cifras ≥ 3:1.
- Texto sobre la pelea (carteles, combo, «HITS»): siempre con contorno
  de 2 px oscuro o sobre una franja de `scrim`.
- Lo prueba `test/app/design_system_test.dart`.

### 6.2 Tamaños legibles

- Lectura ≥ 24 px a 720p (VT323 `detail`); Press Start ≥ 16 salvo
  cifras de `label` (8).
- Área de clic de una fila ≥ 40 px de alto.
- Ninguna pantalla desborda a 1280×720 (las capturas lo muestran).

### 6.3 Movimiento y destellos

- La interfaz no parpadea ni late. Súper lista = borde dorado fijo y el
  texto «LISTO»; el reloj en ≤ 10 s cambia de color, no titila.
- Sin desenfoques ni resplandores (`BoxShadow` con blur) en el HUD.
- El destello del golpe fuerte (efecto de golpe, fuera de este sistema)
  ya respeta el límite: poco brillo y < 3 por segundo.
- El escenario se mueve poco: nubes que derivan despacio, nada que
  titile (estrellas y ventanas fijas).

## 7. Escenario: «Azotea de la Torre»

La arena es la terraza de un piso de la Torre, de noche:

- **Fondo lejano** (paralaje ×0,5, imagen fija de 560×280): cielo de
  noche índigo con un borde de horizonte apenas más cálido, luna grande y
  pálida con dos manchas, estrellas fijas, dos cordilleras en violetas
  grises y torres lejanas con ventanas tenues.
- **Nubes**: tres o cuatro nubes de pixel redondeadas (no rectángulos)
  en violeta claro al 25 %, con borde superior un poco más claro; derivan
  despacio con la cámara.
- **Arena** (se mueve con la cámara): baranda baja detrás del piso,
  piso de losas con borde superior iluminado, juntas y una cara frontal
  más oscura; paredes como columnas con capitel, base y un estandarte
  vino apagado.
- Colores del escenario: contraste ≥ 3:1 con el naranja (`#F2603F`) y
  el azul (`#3F8EF2`) de los luchadores en todo lo que queda detrás de
  ellos: cielo 4,3–5,9:1, baranda 4,9:1, piso 3,9:1 (solo el filo de
  1 px del borde es más claro). La luna (pálida) es chica y alta para que
  casi nunca quede detrás. Sin naranjas ni azules saturados, sin tramados
  que vibren.

## 8. Componentes

- **`PixelScreen`**: pantalla de menú: fondo (`PixelBackdrop`), título
  arriba a la izquierda (`title`) con línea, contenido centrado y la barra
  de teclas al pie (`PixelKeyHint`: `Enter elegir · Esc volver`).
- **`PixelBackdrop`**: la misma noche de la Torre del escenario (cielo,
  luna, torres), en una imagen cacheada; sin degradé rosa.
- **`PixelPanel`**: § 5.3.
- **`MenuList` / `MenuItem`**: filas de una línea en `body`, sin borde.
  Estados:

  | estado | fondo | marca | texto |
  |---|---|---|---|
  | normal | transparente | — | Cuerpo |
  | foco (mando, teclado o ratón) | `raised` | barra `gold` de 4 px a la izquierda y `▶` | `gold` |
  | desactivado | transparente | — | `disabled` |

  Valores ajustables a la derecha: `◀ valor ▶` (flechas en `control`, en
  `gold` con foco). Acción principal (`¡A PELEAR!`, `Revancha`): texto
  `title` también sin foco.
- **`PixelKeyHint`**: tecla en caja (borde `control`, texto `detail`) +
  acción en Detalle.
- **`PixelSectionHeader`**: `subtitle` + línea fina hasta el borde.

## 9. HUD de la partida (`match_hud.dart`)

```
┌──────────────────────────────────────────────────────────────┐
│ [■■■■■■■■■■■░░░░ vida P1 ]  ┌──┐  [ vida P2 ░░░░■■■■■■■■■■■] │
│  KAEL            □ ■         │60│        ■ □            BRISA  │
│  (combo / COUNTER)           └──┘           (combo / COUNTER)│
│                                                              │
│ SÚPER 60 %                                       SÚPER LISTO │
│ [■■■■■■|░░░|░░░]                               [■■■■|■■■|■■■] │
└──────────────────────────────────────────────────────────────┘
```

- Barras de vida: 24 px, marco de 2 px `control`, sombra dura, interior `sunken`,
  relleno del color del jugador con luz arriba, marcas cada 10 %; el
  último golpe queda en `red` claro y se vacía en 40 cuadros; con < 25 %
  la barra pasa a ámbar (`#FFB020`). Se vacían hacia el reloj.
- Nombre: `subtitle` en `p1Text` / `p2Text` con contorno, «P1»/«P2» en
  `label`; rounds: casillas de 14 px (llena `gold`, vacía `sunken` con
  borde `control`).
- Reloj: caja de 72×52 `raised` con borde `control`, número en `heading`
  (`title`; `red` con ≤ 10 s); `∞` en entrenamiento.
- Medidor de súper: rótulo arriba en `detail` («SÚPER 60 %»; lleno:
  «SÚPER LISTO · FUERTE + ESPECIAL (Y+B · K+L)» en `gold`), barra de
  300×18 con
  marcas de cuarto; llena: borde `gold` fijo. Sin latidos ni brillos.
- Carteles («ROUND 1», «¡PELEA!», «K.O.», «¡TIEMPO!»): franja `scrim`
  de lado a lado y texto `display` con contorno oscuro de 4 px.
- Pausa y resultados: velo `scrim` y `PixelPanel` con título y
  `MenuList`.
- FPS: `label` abajo a la derecha (`green` en meta, `red` si no).

## 10. Pendiente (no entra en este borrador)

- Opción «Tamaño del texto» (100 / 125 / 150 %) y tema de alto contraste.
- Glifos de mando en `PixelKeyHint`.
- Las notas del parche y el aviso de actualización (`update_corner.dart`)
  siguen con su estilo propio; migrarlos a estos componentes.
