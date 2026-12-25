# Progreso

## Funciona (0.3.0, pruebas automáticas dentro del cliente real de 26.4.1, mundo plano, todos los mods juntos)
- 50 cambios a 400 bloques sin perder ni duplicar objetos; muerte; cerrar y reabrir el mundo.
- Teléfono: verde llama, X roja despide, azul cambia. Malik y Kareem por defecto; nombres y skins en el menú principal.
- Llegada natural (`Arrival`, `TunnelPlanner`): aparece sin ser visto y camina; abre puertas de madera; en cueva cerrada excava roca natural. Inmortal hasta llegar.
- Acompañando: sigue, ataca lo mismo, pica si queda atrapado y vuelve a llegar si el humano se aleja más de 40 bloques.
- Creativo: vuela con el humano. Los dos comparten el modo de juego. No pueden hacerse daño.
- Ayudas de botones (`ButtonHints`), español la primera vez, dificultad fácil en mundos nuevos.

## Decisión técnica
- ONE es el jugador de la cuenta; TWO, un jugador artificial de Carpet. No hay un tercer cuerpo.
- Cambiar = `PossessionManager` de TIS Addition 1.85.2 (API interna y beta: mantener fija la versión).
- La IA obtiene el cuerpo solo con `BrothersManager.autonomousBody()`; es null durante un cambio.
- UUID fijo de TWO por mundo; salud y posición se leen del archivo del jugador.

## No probado
- Partida manual, sonido, terreno normal (montañas, agua, cuevas reales), Nether y End, importación en Modrinth App.
- Fullbright: se activa al arrancar (gamma 15), pero el marco de pruebas restablece las opciones y no se ha visto dentro de un mundo.

## Falta
- Compartir inventario, comer solo, exploración autónoma y regreso a casa. Emotes: descartados. Cosy Controls: no hizo falta.

## Siguiente paso exacto
Recoger los fallos de la partida real con 0.3.0; después, intercambio de objetos entre hermanos.
