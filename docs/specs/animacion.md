# Animación procedural y arte — Borrador

## 1. Pixel art

La partida se dibuja en una imagen de **320×180** con trazos sin
suavizado y se escala por el mayor entero que entra (1080p = ×6, 720p =
×4), con filtro «nearest». Fuente: Press Start 2P (OFL).

## 2. Muñecos de palitos

Esqueleto: cadera, torso, cabeza, brazos y piernas de dos huesos con
**IK** (rodillas adelante, codos atrás). Las extremidades de atrás van
más oscuras. Accesorio por personaje: bandana de Kael, coleta de Brisa,
que se mueven según la velocidad.

## 3. Cómo se anima

Nada de clips: todo sale del estado de la simulación.

- Caminar/correr: ciclo de pasos por la distancia recorrida.
- Aire: piernas recogidas al subir, estiradas al caer; voltereta en el
  doble salto; fast fall con brazos arriba.
- Golpes recibidos: retroceso y brazos sueltos; tumble gira.
- **Ataques**: cada uno define 2 poses clave (`MovePose`: preparación y
  golpe, y vueltas opcionales). Inicio = interpolar a la preparación;
  activo = golpe seco; recuperación = volver a la guardia. Agregar un
  ataque nuevo es escribir esas 2 poses.
- Un resorte suaviza solo la vista (también disimula los saltos del
  rollback).

## 4. Efectos

Chispas de golpe según el daño, destello de parry, polvo de dash,
aterrizaje, tech y knockdown, indicador de luchador fuera de pantalla.
Todo derivado del estado (no hay partículas que guardar).

## 5. Cámara

Como en un juego de pelea clásico: cercana (los luchadores ocupan ~⅓ del
alto) y **sigue el punto medio** de los dos, suavizada. No muestra más de
30 px detrás de cada pared. Si alguien vuela alto, sube (hasta 110 px).
El fondo lejano (cielo, torres) se mueve a la mitad (paralaje); el piso y
las paredes, con el mundo. Es solo vista: si el rollback salta en el
tiempo, la cámara se reubica sin suavizado.
