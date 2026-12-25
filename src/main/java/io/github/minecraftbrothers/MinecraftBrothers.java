package io.github.minecraftbrothers;

import java.util.function.Function;
import net.fabricmc.api.ModInitializer;
import net.fabricmc.fabric.api.command.v2.CommandRegistrationCallback;
import net.fabricmc.fabric.api.entity.event.v1.ServerLivingEntityEvents;
import net.fabricmc.fabric.api.event.lifecycle.v1.ServerLifecycleEvents;
import net.fabricmc.fabric.api.event.lifecycle.v1.ServerTickEvents;
import net.minecraft.commands.Commands;
import net.minecraft.network.chat.Component;
import net.minecraft.server.level.ServerPlayer;
import net.minecraft.world.entity.player.Player;
import org.jspecify.annotations.Nullable;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

public final class MinecraftBrothers implements ModInitializer {
	public static final String MOD_ID = "minecraft-brothers";
	public static final Logger LOGGER = LoggerFactory.getLogger(MOD_ID);

	private static volatile @Nullable BrothersManager manager;

	/** Lo rellena el cliente: que hermano es cada jugador que se ve en pantalla. */
	public static volatile Function<Player, @Nullable Brother> clientBrotherOf = player -> null;

	/** Nombre que se muestra, o null si no es un hermano. */
	public static @Nullable String displayName(Player player) {
		BrothersManager current = manager;
		if (current == null) {
			return null;
		}
		Brother brother = player instanceof ServerPlayer serverPlayer ? current.brotherOf(serverPlayer) : clientBrotherOf.apply(player);
		return brother == null ? null : current.nameOf(brother);
	}

	/** Gestor del mundo abierto, o null si no hay partida local. */
	public static @Nullable BrothersManager manager() {
		return manager;
	}

	@Override
	public void onInitialize() {
		ServerLifecycleEvents.SERVER_STARTED.register(server -> {
			// El modpack es para una sola computadora: no hace nada en servidores dedicados.
			if (!server.isDedicatedServer()) {
				manager = new BrothersManager(server);
			}
		});
		ServerLifecycleEvents.SERVER_STOPPED.register(server -> manager = null);

		ServerTickEvents.END_SERVER_TICK.register(server -> {
			BrothersManager current = manager;
			if (current != null) {
				current.tick();
			}
		});

		ServerLivingEntityEvents.ALLOW_DEATH.register((entity, source, amount) -> {
			BrothersManager current = manager;
			return current == null || !(entity instanceof ServerPlayer player) || !current.rescueInsteadOfDying(player);
		});

		ServerLivingEntityEvents.ALLOW_DAMAGE.register((entity, source, amount) -> {
			BrothersManager current = manager;
			if (current == null) {
				return true;
			}
			// Los hermanos no se hacen dano entre ellos, tampoco con flechas.
			boolean friendly = entity instanceof ServerPlayer target && source.getEntity() instanceof ServerPlayer attacker && target != attacker
					&& current.brotherOf(target) != null && current.brotherOf(attacker) != null;
			return !friendly && !current.isArriving(entity);
		});

		CommandRegistrationCallback.EVENT.register((dispatcher, buildContext, selection) -> dispatcher.register(
				Commands.literal("hermanos")
						.then(Commands.literal("cambiar").executes(context -> {
							BrothersManager current = manager;
							return current != null && current.requestSwitch() ? 1 : 0;
						}))
						.then(Commands.literal("estado").executes(context -> {
							BrothersManager current = manager;
							String text = current == null ? "Sin partida local" : current.describe();
							context.getSource().sendSuccess(() -> Component.literal(text), false);
							return 1;
						}))));
	}
}
