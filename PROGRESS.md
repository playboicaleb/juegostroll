# Progreso

## Funciona (0.2.0, pruebas automáticas dentro del cliente real de 26.4.1, mundo plano)
- 50 cambios a 400 bloques sin perder ni duplicar objetos; muerte; cerrar y reabrir el mundo.
- Teléfono (flecha arriba): verde llama, azul cambia.
- Al cambiar, el otro se aleja caminando y se queda en su zona. No recoge objetos ni pierde hambre.
- Al llamarlo aparece cerca, sigue al humano y ataca lo que este ataca.
- Menú principal: nombre del segundo hermano y skins desde archivo.

## Decisión técnica
- ONE es el jugador de la cuenta; TWO, un jugador artificial de Carpet. No hay un tercer cuerpo.
- Cambiar = `PossessionManager` de TIS Addition 1.85.2 (API interna y beta: mantener fija la versión).
- La IA obtiene el cuerpo solo con `BrothersManager.autonomousBody()`; es null durante un cambio.
- UUID fijo de TWO por mundo; salud y posición se leen del archivo del jugador.
- Rutas: buscador de Minecraft con una criatura prestada que no entra en el mundo (`BrotherBrain`).

## No probado
- Partida manual, sonido, terreno normal (montañas, cuevas, agua), otras dimensiones, importación del `.mrpack` en Modrinth App.

## Falta
- Nombre visible del primer hermano, compartir inventario, ayudas visuales, fullbright y mods de rendimiento.
- Exploración autónoma y regreso a casa (el usuario la dejó para después). Emotes: descartados.

## Siguiente paso exacto
Llegada natural al llamarlo: aparecer fuera de la vista del humano y venir caminando. Si el humano está en una cueva cerrada, aparecer en un hueco cercano y abrir un túnel muy rápido, siendo inmortal hasta llegar a su lado.
