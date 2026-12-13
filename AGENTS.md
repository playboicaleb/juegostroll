# AGENTS.md: guía para Codex, Claude y cualquier agente

Léelo antes de tocar el repo. Caleb escribe en español: respóndele en español, simple y directo.

## Qué es esto

Juegos "troll" de Roblox para jugar con amigos. El juego actual es **Paolo Simulator**, un simulador de clics donde se farmea **Bombo** en un barrio pobre llamado **La Siesta**.

- Juego en Roblox: https://www.roblox.com/games/85317540745984 (Place ID `85317540745984`, Universe ID `10786550017`).
- Proyecto Rojo 7.4.4 en la raíz del repo (`default.project.json`). El código está en `src/`.
- Basado en la plantilla MIT Slime Factory Tycoon. Internamente la moneda se sigue llamando `goo` en el código y en los datos guardados.

## Cómo se publica (importante)

- Cada push a `main` que toque `src/**`, `default.project.json` o el workflow ejecuta `.github/workflows/publicar-roblox.yml`.
- Ese workflow hace `rojo build` → `juego.rbxl` (binario) y lo sube con Open Cloud (`POST apis.roblox.com/universes/v1/{universe}/places/{place}/versions?versionType=Published`). Reintenta hasta 4 veces si Roblox responde "Server is busy". **No vuelvas a subir `.rbxlx` (XML), porque Roblox lo rechazaba.**
- Secreto de GitHub: `ROBLOX_API_KEY` (permiso `universe-places: write`). Nunca lo pongas en el código ni en el chat.
- Para volver a publicar sin cambios: Actions → "Publicar en Roblox" → Run workflow.
- **Cada publicación reemplaza el place entero.** Todo lo que se construya a mano en Studio y no esté en el repo se pierde. El mapa y los NPCs se generan por código justamente por eso.
- `JuegosTrollSimulator.rbxlx` en la raíz es una copia vieja de Codex y **no** es lo que se publica. Para abrir la versión actual en Studio: `rojo build default.project.json -o juego.rbxlx`.

## Reglas que no se rompen

1. **Datos de jugadores**: se usa DataStoreService (`src/server/Services/DataManager.luau`). Nunca cambies el nombre ni borres las llaves del DataStore, los campos guardados (`goo`, `lifetimeGoo`, `upgrades`, etc.) ni los `id` de mejoras, zonas, mascotas o cosméticos. Para cambiar lo que ve el jugador, cambia solo los textos (`name`, `CurrencyName`, labels).
2. El servidor decide el dinero. El cliente solo avisa "hice N clics" (ver el comentario en `EconomyService`).
3. Todo tiene que funcionar en PC, celular y **PS5** (control). Para hablar con alguien usa ProximityPrompt, no clics en la pantalla, y no pongas botones grandes en el centro.
4. Antes de hacer push: `./tools/verify.sh` (incluye `rojo build`) y que todos los `.luau` compilen (`luau-compile --binary archivo.luau`).

## Mapa del código

| Archivo | Qué hace |
|---|---|
| `src/shared/GameConfig.luau` | Nombre, moneda ("Bombo"), mejoras, zonas, mascotas, productos. Casi todo el balance está aquí. |
| `src/shared/Content.luau` | Cosméticos. |
| `src/server/Bootstrap.server.luau` | Arranca los servicios. No hace falta tocarlo. |
| `src/server/Services/*.luau` | Un ModuleScript por sistema. **Para agregar uno, crea un archivo aquí** y se registra solo (`ServiceRegistry`, ciclo `init` → `start` → `onPlayerAdded`/`onPlayerRemoving`). |
| `src/server/Services/BossService.luau` | NPCs y jefe (ver abajo). |
| `src/server/MapaFavela.server.luau` | Genera el mapa al iniciar el servidor (cambia `SEED` para otra distribución). |
| `src/client/UIBuilder.luau` | Toda la interfaz. El botón de farmear (`vatButton`) está abajo a la derecha. |
| `src/client/ClientMain.client.luau` | Lógica del cliente. Para farmear: clic en el botón, barra espaciadora, R2 o A/X del control. |
| `src/shared/Net.luau` | Lista de RemoteEvents. `Notify` muestra un aviso a un jugador y `Announce` a todos. |

## Lo que hay en el juego ahora

- **Moneda**: Bombo. El botón dice "FARMEAR BOMBO (R2)".
- **Mapa "La Siesta"**: una calle pobre estilo favela, con asfalto roto, huecos, charcos, casas de ladrillo apiladas en una loma, techos de zinc, tanques de agua, varillas, postes con cables enredados, basura, carros abandonados (uno quemado echando humo), grafitis ("PAOLO REY", "NO HAY AGUA"...) y el cartel "BIENVENIDO A LA SIESTA" a la entrada. El spawn está al inicio de la calle (z ≈ -148).
- **Zaira** (la nana de Paolo, al lado del spawn, con su puesto "COMIDA DE ZAIRA"): se habla con E / ⬜. Con F / △ da comida: cura y da 2x Bombo por 90 s, cada 3 min por jugador.
- **Dagamara** (la mamá de Paolo, en una silla plástica al lado del spawn): se habla con E / ⬜.
- **EL BOMBO** tiene 18.000 de vida. A los 5 renacimientos requiere un compañero cercano con 5 o más. Desde 6 se puede enfrentar en solitario y se desbloquea el Machete del Jefe de La Siesta. Desde 7 baja la dificultad. Premio completo: 75.000 × multiplicador + 180 s de farmeo máximo; cada jugador que le pegó recibe 30 % + 70 % × su parte del daño (solo = 100 %). En equipo pega mucho más fuerte: cada golpe × (1 + 0,75 por cada otro jugador que le pegó en los últimos 15 s, hasta 4). Los Aldos acreditan Bombo directamente al jugador que los derrota. Premios base por distrito: 165, 300, 600 y 1.200 × multiplicador, más 3; 3,5; 4 o 5 segundos de farmeo máximo (`AldoRules.FarmSeconds`). El distrito 1 quedó igual; 2-4 se bajaron porque los Aldos permitían llegar a 10 renacimientos demasiado rápido. **Cansancio**: hasta 6 Aldos por minuto pagan completo; desde ahí cada uno paga 6/N (N = Aldos matados en los últimos 60 s), para que matar Aldos sin parar no rompa la progresión. A los 9 renacimientos se alcanza la resistencia máxima contra Aldos y se recibe como máximo un impacto del grupo por segundo. Se retiró el puesto de canje y la barra de concentración.
- **Top Players** combina el ranking global por renacimientos con perfiles actuales al entrar y al abrir la tabla. Si la caché está vacía se muestra la lista del servidor.
- Todos los NPCs tienen ropa vieja y remendada. Los diálogos están en las tablas `ZAIRA_LINES` y `DAGAMARA_LINES` de `BossService.luau`.

## Playlist del panel de admin (🎵 Música)

- Tercera pestaña de la "Cabina de La Siesta" (owner y admins aprobados). Se guarda un código de audio de Roblox con un nombre propio (filtrado por TextService) y se ve quién lo puso.
- `src/server/Services/MusicService.luau`: la lista y la canción actual se guardan en el DataStore `StreetPlaylist_v1` (llave `playlist`). Al guardar, reproducir o parar se avisa a **todos los servidores** con MessagingService (tema `LaSiestaMusica_v1`), y cada servidor también relee cada 30 s.
- Los clientes reproducen con `AudioEngine.playMusic` (respeta el volumen de música de Ajustes) y empiezan en la misma parte que los demás.
- Los comandos y eventos de la pestaña ⚡ siguen siendo **solo para el servidor actual**, menos la música y la 🌮 Lluvia de tacos, que son globales.
- Roblox solo reproduce audios públicos o que el dueño del juego pueda usar.

## Pendiente o conocido

- No se ha probado nada dentro de Roblox desde aquí; solo que compila y que se publica.
- Para jugar en PS5 hay que marcar **Console** en Studio → Game Settings → Devices (no se puede con la API key).
- El icono del juego se cambia a mano en Studio o en create.roblox.com (la key no tiene permiso de assets).
- Los IDs de gamepasses y productos en `GameConfig` son de la plantilla (placeholders).

## Gym de St Mary y mascotas

- El directorio `src/server/Services/GymService` se convierte en un ModuleScript con dos hijos mediante Rojo. Gym construye el polideportivo con piezas locales. Rules concentra los tiempos, premios y desempates. La interfaz es `src/client/Gym.client.luau`.
- Cada 240 s se abre una inscripción de 30 s. Solo viajan quienes acepten. Se necesitan dos jugadores presentes. El último en pie gana. A los 120 s se desempata por eliminaciones, vida y sorteo. La vida de torneo es independiente del avatar. Al ingresar se fija un factor de progreso de 1 + 0,16 por renacimiento hasta el séptimo. Después se añade 0,72 × extra / (extra + 5). El resultado se multiplica por 1 + 0,035 por nivel de rango. La vida es 100 × factor y el daño es 22 × factor, redondeados. El equipo solo añade de 0 a 3 puntos de daño. Los bonos de ingresos no afectan al combate.
- El primer premio suma 100.000 × (participantes − 1) × multiplicador y 120 segundos de farmeo máximo más 15 segundos por cada participante adicional al segundo. Segundo y tercero reciben el 50 % y el 25 % de esa base. **El último lugar nunca cobra** (dejarse matar no paga). A cada uno se le aplica EconomyService.getMultiplier una sola vez, incluidos renacimientos. La cabina → Comandos → Iniciar Gym de St Mary (`;gym`) abre la invitación Sí/No de 30 s y reinicia el intervalo de 4 minutos. Probar con NPC (`;npc`) enfrenta a un admin con el Entrenador sin pagar premios.
- MaxPets limita la colección a 20 sin borrar perfiles antiguos. Se comprueba el lote completo antes del cobro. La ruleta ilustra el resultado decidido por el servidor. Con diez cajas muestra la mejor y el desglose del lote.
- Probar con `luau tools/test_gym.luau` y verificar en Studio con dos clientes la inscripción, la vuelta al barrio y los premios.

## La Siesta, Tauro e intercambios

- La plaza de Paolo conduce a los patios iniciales, las tiendas, el Mercado y El Bombo. Los siete modelos nuevos se cargan mediante ImportedModels. Comprobar permisos, tamaño y orientación en Studio. El Gym sigue aparte.
- SiestaRules controla la distribución del evento de 60 segundos, los premios y la evolución. Tres copias sin equipar del mismo nivel dan una del nivel siguiente. Se conserva el uid elegido. Cada nivel duplica el bono, hasta nivel 3.
- TradeService intercambia una mascota por otra, con política de Roblox, invitación y doble confirmación. DataManager guarda la propuesta en los dos perfiles antes de fijar una decisión única en SiestaTrades_v1. Conservar las decisiones para poder recuperar perfiles pendientes.
- Ejecutar luau tools/test_siesta.luau y python3 tools/test_trades.py. Probar con dos cuentas en un lugar de pruebas con datos separados antes de publicar.

## Mascotas: descartar, traits y evento Tacos

- **Combinar con Dagamara**: en la tienda "Cajas de mascotas" su catálogo tiene la fila "🔀 Combinar mascotas" (`client = true` en `StreetCatalog`), que cierra la tienda y abre Mascotas en modo Evolucionar (`shopActions.combine` en `ClientMain`).
- **Descartar en conjunto**: botón "Descartar" del panel Mascotas → tocar varias mascotas sin equipar (otra vez para desmarcar) o "Todas" → "Borrar N". Servidor: remote `DiscardPets` (lista de uids) en `TradeService` → `SiestaRules.discard` por cada una (no con trade abierto ni equipadas). `PetAction "discard"` (una sola) sigue existiendo.
- **Traits**: campo opcional `trait` en la mascota guardada (`{ id, uid, stage?, trait? }`). Las viejas no lo tienen y valen x1. Multiplicadores en `SiestaRules.TraitMult` (`taco = 2`, `toro = 1.5`; emojis en `TraitEmoji`). 🐂 Toro: 35 % (`GameConfig.ToroTraitChance`) para mascotas obtenidas durante una oleada de Chacales de Tauro (`TauroUntil`); si a la vez hay Tacos, gana Taco. El multiplicador se aplica a todo el bono de la mascota. Al evolucionar, si cualquiera de las 3 tiene trait, la resultante lo conserva. Las mascotas con trait muestran su emoji (🌮 o 🐂) encima (clientes, `refreshFollowers`) y en su tarjeta.
- **Evento 🌮 Lluvia de tacos** (Cabina → ⚡ Comandos, o `;tacos`): en **todos los servidores** (MessagingService, tema `LaSiestaTacos_v1`), dura `GameConfig.TacoEvent.seconds` (95 s). Cada servidor pone `workspace.TacoEventStart/TacoEventUntil/TacoEventSong`. La canción: si en la playlist (🎵 Música) hay una canción con "taco" en el nombre, se usa esa primero (así Caleb pone un ID que funcione sin tocar código); si no, los IDs de `GameConfig.TacoEvent.songIds`; `src/client/TacoRain.client.luau` dibuja tacos con estela alrededor de cada jugador y toca "It's Raining Tacos" (`GameConfig.TacoEvent.songIds`, prueba en orden hasta que uno cargue) pausando la playlist. Mientras dura, cada mascota nueva tiene `traitChance` (60 %) de salir con trait Taco (`PetService.newPet`).
- **Armas** (solo nombres, el índice guardado no cambió): Navaja de la Esquina, Machete del Callejón, Machetón de la Favela, Machete del Jefe de La Siesta.
- **Chacales de Tauro**: cada oleada dura 1:45 (`TAURO_SECONDS`). Salen 5 (`TAURO_GROUP`, tez morena; 900 de vida, 6 de daño base cada 2 s, velocidad 14: pensados para que con 3 renacimientos y el Machete del Callejón se maten en ~4 golpes) a 14-22 studs de los jugadores y persiguen al jugador más cercano por todo el mapa (no a los que están en el Gym). Cuando mueren los 5, llegan 5 más hasta que se acaba el tiempo. Cada uno paga `SiestaRules.raidReward` (3.600 × multiplicador + 12 s de farmeo, igual que el Aldo más difícil). Se llaman solos (ciclo de ~10 min) o desde la Cabina → ⚡ Comandos → 🐺 Chacales de Tauro (`;tauro`, `BossService.callTauro`, solo servidor actual).
- **Mascotas de los demás**: `PetService.publishEquipped` pone el atributo `EquippedPets` (JSON con id, stage y trait de las equipadas) en cada jugador; cada cliente dibuja las mascotas de todos siguiendo a su dueño (`followersOf` en `ClientMain`).
- **Música que no carga**: si un audio no carga en 10 s, `AudioEngine.playMusic` llama `onFail` y a los admins les sale un aviso (casi siempre es un audio privado).
- **🗺️ Mapas**: botón del menú izquierdo que abre el panel "Mapas". La lista está en `GameConfig.Maps` (`open = false` muestra PRÓXIMAMENTE y el servidor lo rechaza). `MapService` teletransporta al part `spawn` del mapa (no durante el Gym). Por ahora: La Siesta (abierto) y St Mary (próximamente).
- **Salida de La Siesta** (portón al final): pide 10 renacimientos, 3 victorias contra El Bombo y el rango Leyenda del Barrio. Meta de Caleb: ~3 h de juego activo para 10 renacimientos, **amarrada** (2026-12-13):
  - Renacimiento: `baseCost = 1e5`, `growth = 4.9`.
  - Mascotas: el multiplicador total de las equipadas tiene tope `GameConfig.PetMultCap = 3` (en `EconomyService.getMultiplier`).
  - Cajas: cuestan `GameConfig.eggCost(rebirths)` = máx(75.000, 2 % del próximo renacimiento), para que no se puedan spamear.
  - Extras (Aldos, Chacales, Gym, El Bombo) pasan por `EconomyService.addExtra`: pagan completo hasta 35 % del costo del próximo renacimiento por cada renacimiento (`stats.extrasEarned`, se borra al renacer); lo que pase de ahí paga 10 % (`SiestaRules.extraPay`). Todo premio nuevo de este tipo debe usar `addExtra`.
  - Estimación (8 toques/s): con mascotas al tope y extras al máximo ~2,4 h; con mascotas x2 ~3,7 h; a 3 toques/s ~9 h. `tools/balance_sim.py` ahora asume mascotas x2 desde `BoxRebirths`.
