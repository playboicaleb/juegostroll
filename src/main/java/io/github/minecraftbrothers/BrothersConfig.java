package io.github.minecraftbrothers;

import com.google.gson.Gson;
import com.google.gson.GsonBuilder;
import com.google.gson.JsonParseException;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.regex.Pattern;
import net.fabricmc.loader.api.FabricLoader;

/** config/minecraft-brothers.json y las skins de config/minecraft-brothers/. */
public final class BrothersConfig {
	private static final Gson GSON = new GsonBuilder().setPrettyPrinting().create();
	private static final Pattern VALID_NAME = Pattern.compile("[A-Za-z0-9_]{3,16}");
	private static final String DEFAULT_NAME = "Kareem";

	/** Solo se muestra: no cambia la cuenta. */
	public String firstBrotherName = "Malik";
	public String secondBrotherName = DEFAULT_NAME;
	public boolean firstBrotherSlimArms;
	public boolean secondBrotherSlimArms;
	/** Dibujos que indican que boton pulsar. */
	public boolean showHints = true;
	/** Ya se puso el idioma espanol una vez; despues manda lo que elija el jugador. */
	public boolean languageInitialized;

	public static boolean isValidName(String name) {
		return name != null && VALID_NAME.matcher(name).matches();
	}

	public static boolean isValidDisplayName(String name) {
		return name != null && !name.isBlank() && name.length() <= 16;
	}

	public static Path skinFile(Brother brother) {
		return FabricLoader.getInstance().getConfigDir().resolve(MinecraftBrothers.MOD_ID)
				.resolve(brother == Brother.ONE ? "skin1.png" : "skin2.png");
	}

	public boolean slimArms(Brother brother) {
		return brother == Brother.ONE ? this.firstBrotherSlimArms : this.secondBrotherSlimArms;
	}

	public void setSlimArms(Brother brother, boolean slim) {
		if (brother == Brother.ONE) {
			this.firstBrotherSlimArms = slim;
		} else {
			this.secondBrotherSlimArms = slim;
		}
	}

	private static Path file() {
		return FabricLoader.getInstance().getConfigDir().resolve(MinecraftBrothers.MOD_ID + ".json");
	}

	public static BrothersConfig load() {
		Path file = file();
		BrothersConfig config = null;
		try {
			if (Files.exists(file)) {
				config = GSON.fromJson(Files.readString(file), BrothersConfig.class);
			} else {
				config = new BrothersConfig();
				config.save();
			}
		} catch (IOException | JsonParseException e) {
			MinecraftBrothers.LOGGER.error("No se pudo leer {}; se usan los valores iniciales", file, e);
		}
		if (config == null) {
			config = new BrothersConfig();
		}
		if (!isValidDisplayName(config.firstBrotherName)) {
			config.firstBrotherName = "Malik";
		}
		if ("Hermano".equals(config.secondBrotherName)) {
			// Nombre inicial de las primeras versiones.
			config.secondBrotherName = DEFAULT_NAME;
		}
		if (!isValidName(config.secondBrotherName)) {
			MinecraftBrothers.LOGGER.warn("Nombre no valido (3 a 16 letras, numeros o _); se usa {}", DEFAULT_NAME);
			config.secondBrotherName = DEFAULT_NAME;
		}
		return config;
	}

	public void save() throws IOException {
		Files.createDirectories(file().getParent());
		Files.writeString(file(), GSON.toJson(this));
	}
}
