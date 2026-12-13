# Juegos Troll Simulator

Simulador de Roblox basado en Slime Factory Tycoon. Haz clic en **Dar excusa** para ganar Puntos de Excusa, compra mejoras absurdas y desbloquea nuevas zonas.

## Abrir en Studio

Descarga `JuegosTrollSimulator.rbxlx`, ábrelo en Roblox Studio y presiona **Play**.

## Editar con Claude Code

Abre la carpeta del repositorio en Claude Code. En [GameConfig.luau](src/shared/GameConfig.luau) puedes cambiar el nombre (`Title`), la moneda (`CurrencyName`), la recompensa inicial por clic (`BaseClickPower`), las mejoras (`Upgrades`), las mascotas (`Pets`) y los requisitos de las zonas (`Zones`). Los cosméticos están en [Content.luau](src/shared/Content.luau).

Después de editar el código, ejecuta `rojo build -o JuegosTrollSimulator.rbxlx` para volver a generar el archivo de Studio.

Basado en [Slime Factory Tycoon](https://github.com/DLinacre/slime-factory-tycoon), bajo la [licencia MIT](LICENSE).

## Publicar en Roblox automáticamente

Cada cambio que llega a `main` se publica solo en Roblox con [publicar-roblox.yml](.github/workflows/publicar-roblox.yml). Necesita en GitHub (Settings > Secrets and variables > Actions) el secreto `ROBLOX_API_KEY`; publica en Paolo Simulator (place 85317540745984), y el Universe ID se busca solo. Cada publicación reemplaza el place entero con lo que hay en el repo; los datos guardados de los jugadores no se tocan.
