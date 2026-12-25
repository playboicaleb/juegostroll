package io.github.minecraftbrothers.test;

import io.github.minecraftbrothers.MinecraftBrothers;
import net.fabricmc.api.ClientModInitializer;
import net.fabricmc.fabric.api.client.event.lifecycle.v1.ClientTickEvents;

/** Comprueba que el brillo completo se activa solo al arrancar con la configuracion del modpack. */
public final class BrightnessProbe implements ClientModInitializer {
	private static boolean reported;

	@Override
	public void onInitializeClient() {
		ClientTickEvents.END_CLIENT_TICK.register(client -> {
			if (!reported && client.options.gamma().get() > 1) {
				reported = true;
				MinecraftBrothers.LOGGER.info("[BRILLO SUPERADO] Fullbright activo al arrancar: {}", client.options.gamma().get());
			}
		});
	}
}
