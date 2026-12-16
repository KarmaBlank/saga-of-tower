# Saga of Tower — contexto para Claude Code

Juego de pelea 1 contra 1, cámara fija de frente, pixel art con muñecos
de palitos animados por procedimiento, y **en línea con rollback (estilo
GGPO)**. **Fusión** (referencia: *Card Sagas Wars*): se juega como un
juego de plataformas (botón de salto, arriba es una dirección; débil /
fuerte / especial por dirección, DI, tech, juggles), pero el formato es
de juego de pelea clásico: arena con paredes, sin plataformas ni
orillas, barras de vida, rounds y reloj. No es un clon de plataformas
con zonas de KO. Nombre: «Saga of Tower»
(la idea a futuro: un ranking por pisos de una torre).

Motor: Flutter (Windows) + `CustomPainter`. SDK en `C:\tools\flutter`.
Arquitectura heredada de Ecos del Tiempo y Worldloom.

## Cómo se trabaja: SDD

- Cada sistema tiene su spec en `docs/specs/*.md`; el spec manda y se
  actualiza en el mismo cambio que el código. Specs nuevos empiezan como
  **Borrador** hasta que el dueño los apruebe.

## Decisiones de arquitectura (no reabrir sin preguntar)

- **Feature-first + Clean Architecture**: `lib/features/<feature>/
  {domain,data,application,presentation}`. `domain/` es Dart puro.
- **La simulación es determinista**: solo `int` (punto fijo, 1 px =
  1000), seno por tabla (`lib/core/fixed/fx.dart`), nada de `double`,
  `Random` ni reloj dentro de `Simulation.step`. Romper esto rompe el
  rollback: la prueba `test/netcode/rollback_session_test.dart` lo cuida.
- **Paso fijo a 60 Hz** (`FixedStepLoop`); la física nunca depende de los
  FPS. Meta: 60 FPS firmes en gama baja-media; contador en la partida.
- **Red detrás de una interfaz**: `RollbackTransport` es lo único que el
  rollback conoce. Implementaciones: `loopback` (pruebas y simulador de
  red) y `p2p_webrtc` (WebRTC + señalización Firestore REST, copiada de
  Ecos del Tiempo; Firestore nunca transporta el juego).
- **Ataques como datos** (`roster.dart`); la tabla de frames del
  entrenamiento sale de esos mismos datos.
- **Animación procedural**: poses clave + IK + fórmulas; la vista deriva
  todo del estado (el rollback puede saltar en el tiempo).
- **Mandos por FFI** (XInput + DirectInput 8; nunca winmm `joyGetPosEx`,
  que cierra el juego al conectar mandos), sin plugins: así entra cualquier
  HID, incluido el adaptador Mayflash de GameCube en modo PC.

## Comandos

- Pruebas: `flutter test` · Análisis: `flutter analyze` (limpio).
- Capturas sin abrir el juego: `flutter test tool/render_shots_test.dart`
  → `build/shots/*.png`. Tiras de animación cuadro a cuadro:
  `flutter test tool/render_strips_test.dart` → `build/shots/tira_*.png`.
- Build: `flutter build windows --release`.
- Publicar: `.\tool\release.ps1 -Version X.Y.Z` (ver
  `docs/specs/distribucion.md`).

## Idioma

Todo en español: nombres en inglés, comentarios, specs, commits y
respuestas en español.
