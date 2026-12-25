# Progreso

## Fase 1: cambio de personaje y persistencia (código escrito, SIN compilar ni probar)

Motivo: el entorno donde se escribió no tiene acceso a los servidores de Mojang, Fabric ni Modrinth.

### Decisión técnica
- ONE es el jugador de la cuenta; TWO, un jugador artificial de Carpet. No hay un tercer personaje.
- Cambiar = `PossessionManager` de TIS Addition (attach o detach). Durante la posesión, TIS simula a ONE en el servidor y solo pausa el Action Pack de TWO, así que la IA puede mover a ambos con el Action Pack.
- La IA debe obtener el cuerpo solo con `BrothersManager.autonomousBody()`; es null durante un cambio.
- UUID fijo de TWO por mundo: Carpet lo resolvería por Internet y podría cambiar el inventario con y sin conexión.
- Carpet restaura a TWO con 20 de salud y en la posición indicada: el mod lee ambas del archivo del jugador.
- La muerte se intercepta (`ALLOW_DEATH`): vuelve a la cama o al punto de aparición con todo.

### Limitaciones conocidas
- TIS muestra brevemente la pantalla de carga y escribe un mensaje de chat en cada cambio. Ocultar el mensaje: fase 4.
- La posesión es una función beta de TIS y se usa su API Java interna: hay que fijar la versión 1.85.2.
- El nombre de ONE es el de la cuenta. Nombre visible y skins personalizables: pendientes.

### Pruebas
| Prueba | Tipo | Resultado |
|---|---|---|
| Sintaxis Java, JSON y YAML; generación de .mrpack con un JAR ficticio | automática, local | superada (no comprueba las API de Minecraft) |
| Compilación | automática, GitHub Actions | no ejecutada |
| `Phase1GameTest` (50 cambios a 400 bloques, autonomía, muerte, reapertura) | automática, dentro del cliente | no ejecutada |
| Partida manual | real | no ejecutada |

### Siguiente paso exacto
Revisar la ejecución de "Compilar y probar" en la rama `minecraft-brothers` y corregir hasta que `Phase1GameTest` pase. No empezar la fase 2 antes.
