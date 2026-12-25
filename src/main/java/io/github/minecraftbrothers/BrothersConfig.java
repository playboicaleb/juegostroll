package io.github.minecraftbrothers;

import com.google.gson.Gson;
import com.google.gson.GsonBuilder;
import com.google.gson.JsonParseException;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.regex.Pattern;
import net.fabricmc.loader.api.FabricLoader;

/** config/minecraft-brothers.json */
final class BrothersConfig {
	private static final Gson GSON = new GsonBuilder().setPrettyPrinting().create();
	private static final Pattern VALID_NAME = Pattern.compile("[A-Za-z0-9_]{3,16}");
	private static final String DEFAULT_NAME = "Hermano";

	String secondBrotherName = DEFAULT_NAME;

	static BrothersConfig load() {
		Path file = FabricLoader.getInstance().getConfigDir().resolve(MinecraftBrothers.MOD_ID + ".json");
		BrothersConfig config = null;
		try {
			if (Files.exists(file)) {
				config = GSON.fromJson(Files.readString(file), BrothersConfig.class);
			} else {
				config = new BrothersConfig();
				Files.writeString(file, GSON.toJson(config));
			}
		} catch (IOException | JsonParseException e) {
			MinecraftBrothers.LOGGER.error("No se pudo leer {}; se usan los valores iniciales", file, e);
		}
		if (config == null) {
			config = new BrothersConfig();
		}
		if (config.secondBrotherName == null || !VALID_NAME.matcher(config.secondBrotherName).matches()) {
			MinecraftBrothers.LOGGER.warn("Nombre no valido (3 a 16 letras, numeros o _); se usa {}", DEFAULT_NAME);
			config.secondBrotherName = DEFAULT_NAME;
		}
		return config;
	}
}
