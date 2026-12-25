# Minecraft Brothers

> Esta rama es independiente de Paolo Simulator. No la fusiones con `main`.

Dos hermanos en un mismo mundo local: el jugador controla a uno y el otro queda físicamente en el mundo.

**Estado: fase 1 de 6, sin compilar ni probar todavía.** Consulta [PROGRESS.md](PROGRESS.md).

## Instalar

1. En la pestaña **Actions**, abre una ejecución correcta de "Compilar y probar", descarga `minecraft-brothers` y descomprímelo para obtener el `.mrpack`.
2. En Modrinth App, importa ese archivo y abre la instancia.

No hace falta instalar Java ni programas de desarrollo.

## Usar (fase 1)

- `/hermanos cambiar`: controlar al otro hermano. El teléfono llega en la fase 4.
- `/hermanos estado`: ver dónde está cada uno.
- Nombre del segundo hermano: `secondBrotherName` en `config/minecraft-brothers.json` (3 a 16 letras, números o `_`).

## Licencias

Este mod es MIT. Usa Carpet (MIT), Carpet TIS Addition (LGPL-3.0) y Fabric API (Apache-2.0) como dependencias: el modpack las descarga de Modrinth y no incluye copias.
