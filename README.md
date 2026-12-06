# Saga of Tower

Juego de pelea 1 contra 1 en pixel art que fusiona la jugabilidad de los
juegos de plataformas (botón de salto, débil / fuerte / especial según la
dirección) con el formato clásico: arena con paredes, barras de vida,
rounds y reloj. Muñecos de palitos animados por procedimiento y **en
línea con rollback**.

- Botón de salto (arriba es una dirección), ataque débil, fuerte y
  especial: cada dirección hace algo.
- 2 saltos, dash en el suelo y 1 dash aéreo, fast fall, escudo, parry,
  esquivas; rebote en la pared y escalado de combo.
- Hitstun, juggles, DI, tumble con tech (en el sitio / izquierda /
  derecha) o queda en el suelo, multi-hits que arrastran (drag-downs),
  autocancel de aéreos.
- Entrenamiento con medidor de frames, datos de cada ataque (inicio,
  activo, recuperación, ventaja en escudo), muñeco configurable (DI,
  tech, grabación) y cajas de golpe.
- Cualquier control: teclado, Xbox, mandos genéricos y el adaptador
  Mayflash de GameCube (modo PC). Todo reasignable.
- En línea P2P (WebRTC) con rollback estilo GGPO, y un simulador de red
  para probarlo sin otra PC.

## Instalar

Descarga `SagaOfTower-Setup-X.Y.Z.exe` desde
[Releases](https://github.com/KarmaBlank/saga-of-tower/releases). El
juego se actualiza solo desde el menú.

## Desarrollo

```powershell
flutter test
flutter analyze
flutter build windows --release
```

Specs en `docs/specs/`.
