package io.github.minecraftbrothers.test;

import com.mojang.blaze3d.platform.NativeImage;
import io.github.minecraftbrothers.Brother;
import io.github.minecraftbrothers.BrothersConfig;
import io.github.minecraftbrothers.MinecraftBrothers;
import io.github.minecraftbrothers.client.BrotherSkins;
import io.github.minecraftbrothers.client.BrothersOptionsScreen;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import net.fabricmc.fabric.api.client.gametest.v1.FabricClientGameTest;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;
import net.minecraft.client.gui.screens.TitleScreen;

/** Abre las opciones desde el menu principal e instala una skin como si se soltara el archivo. */
public final class OptionsGameTest implements FabricClientGameTest {
	@Override
	public void runTest(ClientGameTestContext context) {
		try {
			this.run(context);
		} catch (IOException e) {
			throw new java.io.UncheckedIOException(e);
		}
	}

	private void run(ClientGameTestContext context) throws IOException {
		context.waitForScreen(TitleScreen.class);
		context.takeScreenshot("menu-principal");
		context.clickScreenButton("Minecraft Brothers");
		context.waitForScreen(BrothersOptionsScreen.class);
		context.<IOException>runOnClient(client -> {
			Path good = image(64, 64);
			Path bad = image(32, 32);
			BrothersOptionsScreen screen = (BrothersOptionsScreen) client.gui.screen();
			screen.onFilesDrop(List.of(good));
			check(BrotherSkins.get(Brother.TWO) != null, "No se cargo la skin");
			check(BrotherSkins.get(Brother.ONE) == null, "La skin fue al hermano equivocado");
			byte[] saved = Files.readAllBytes(BrothersConfig.skinFile(Brother.TWO));
			screen.onFilesDrop(List.of(bad));
			check(java.util.Arrays.equals(saved, Files.readAllBytes(BrothersConfig.skinFile(Brother.TWO))), "Un archivo malo borro la skin");
			screen.onFilesDrop(List.of(good));
		});
		context.waitTicks(5);
		context.takeScreenshot("menu-hermanos");
		context.clickScreenButton("Listo");
		context.waitForScreen(TitleScreen.class);
		MinecraftBrothers.LOGGER.info("[MENU SUPERADO] opciones desde el menu principal y skin desde archivo");
	}

	private static Path image(int width, int height) throws IOException {
		Path file = Files.createTempFile("skin", ".png");
		try (NativeImage image = new NativeImage(width, height, true)) {
			for (int x = 0; x < width; x++) {
				for (int y = 0; y < height; y++) {
					image.setPixel(x, y, y < 16 ? 0xFFE0A070 : (x / 4 + y / 4) % 2 == 0 ? 0xFF2060E0 : 0xFFFFC020);
				}
			}
			image.writeToFile(file);
		}
		return file;
	}

	private static void check(boolean condition, String message) {
		if (!condition) {
			throw new AssertionError(message);
		}
	}
}
