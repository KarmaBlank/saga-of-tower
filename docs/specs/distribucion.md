# Distribución — Borrador

Copiado de Worldloom (que lo copió de Ecos del Tiempo).

## 1. Instalador

Inno Setup 6 (`installer/saga_of_tower.iss`), por usuario y sin admin,
en `%LOCALAPPDATA%\Programs\Saga of Tower`. AppId fijo (no cambiarlo
nunca): una versión nueva se instala encima. Incluye las DLL de Visual
C++.

## 2. Publicar

`.\tool\release.ps1 -Version X.Y.Z` (con `-DryRun` para probar): versión
en pubspec y `lib/app/app_version.dart`, analyze + test, build release,
instalador, SHA-256, commit, push y GitHub Release en
`KarmaBlank/saga-of-tower`.

## 3. Versión

`appVersion` debe coincidir con `version:` del pubspec (lo revisa una
prueba).

## 5. Actualización desde el juego

El menú consulta el último release de GitHub; si hay uno nuevo, baja el
instalador, verifica tamaño y SHA-256, lo corre en silencio y el juego
se vuelve a abrir solo.

## 6. Notas del parche

`docs/release_notes/vX.Y.Z.md`: van en el release y dentro del juego
(«Notas del parche»).
