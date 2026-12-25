package io.github.minecraftbrothers.client;

import com.mojang.blaze3d.platform.InputConstants;
import io.github.minecraftbrothers.Brother;
import io.github.minecraftbrothers.MinecraftBrothers;
import net.fabricmc.api.ClientModInitializer;
import net.fabricmc.fabric.api.client.event.lifecycle.v1.ClientLifecycleEvents;
import net.fabricmc.fabric.api.client.event.lifecycle.v1.ClientTickEvents;
import net.fabricmc.fabric.api.client.keymapping.v1.KeyMappingHelper;
import net.fabricmc.fabric.api.client.message.v1.ClientReceiveMessageEvents;
import net.fabricmc.fabric.api.client.screen.v1.ScreenEvents;
import net.fabricmc.fabric.api.client.screen.v1.Screens;
import net.minecraft.client.KeyMapping;
import net.minecraft.client.gui.components.Button;
import net.minecraft.client.gui.screens.TitleScreen;
import net.minecraft.network.chat.Component;
import net.minecraft.resources.Identifier;

public final class MinecraftBrothersClient implements ClientModInitializer {
	private static final KeyMapping.Category KEYS = KeyMapping.Category.register(Identifier.fromNamespaceAndPath(MinecraftBrothers.MOD_ID, "keys"));
	public static final KeyMapping PHONE = new KeyMapping("key.minecraft-brothers.phone", InputConstants.KEY_UP, KEYS);

	@Override
	public void onInitializeClient() {
		KeyMappingHelper.registerKeyMapping(PHONE);
		ClientTickEvents.END_CLIENT_TICK.register(client -> {
			PhoneSounds.tick(client);
			while (PHONE.consumeClick()) {
				if (client.player != null && client.gui.screen() == null && MinecraftBrothers.manager() != null) {
					client.gui.setScreen(new PhoneScreen());
				}
			}
		});
		// TIS Addition avisa por chat en cada cambio; los ninos no deberian tener que leerlo.
		ClientReceiveMessageEvents.ALLOW_GAME.register((message, overlay) ->
				MinecraftBrothers.manager() == null || !message.getString().startsWith("Detached from "));

		ClientLifecycleEvents.CLIENT_STARTED.register(client -> {
			for (Brother brother : Brother.values()) {
				BrotherSkins.reload(brother);
			}
		});
		ScreenEvents.AFTER_INIT.register((client, screen, width, height) -> {
			if (screen instanceof TitleScreen) {
				Screens.getWidgets(screen).add(Button.builder(Component.literal("Minecraft Brothers"),
						button -> client.gui.setScreen(new BrothersOptionsScreen(screen))).bounds(6, 6, 120, 20).build());
			}
		});
	}
}
