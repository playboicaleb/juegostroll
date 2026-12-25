package io.github.minecraftbrothers.client;

import com.mojang.blaze3d.platform.NativeImage;
import io.github.minecraftbrothers.Brother;
import io.github.minecraftbrothers.BrothersConfig;
import io.github.minecraftbrothers.BrothersManager;
import io.github.minecraftbrothers.MinecraftBrothers;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.EnumMap;
import java.util.Map;
import net.minecraft.client.Minecraft;
import net.minecraft.client.player.AbstractClientPlayer;
import net.minecraft.client.renderer.texture.ExternalTextureProvider;
import net.minecraft.client.renderer.texture.TextureResources;
import net.minecraft.core.ClientAsset;
import net.minecraft.resources.Identifier;
import net.minecraft.world.entity.player.Player;
import net.minecraft.world.entity.player.PlayerModelType;
import net.minecraft.world.entity.player.PlayerSkin;
import org.jspecify.annotations.Nullable;

/** Skins guardadas en esta computadora: funcionan sin conexion. Solo se usa en el hilo del cliente. */
public final class BrotherSkins {
	private static final int SIZE = 64;
	private static final Map<Brother, PlayerSkin> SKINS = new EnumMap<>(Brother.class);
	private static final Map<Brother, TextureResources> TEXTURES = new EnumMap<>(Brother.class);

	private BrotherSkins() {
	}

	/** Copia un archivo como skin. Lanza IOException si no es un PNG de 64x64; en ese caso conserva la anterior. */
	public static void install(Brother brother, Path source) throws IOException {
		byte[] data = Files.readAllBytes(source);
		try (NativeImage image = NativeImage.read(data)) {
			checkSize(image);
		}
		Path target = BrothersConfig.skinFile(brother);
		Files.createDirectories(target.getParent());
		Files.write(target, data);
		reload(brother);
	}

	public static void remove(Brother brother) throws IOException {
		Files.deleteIfExists(BrothersConfig.skinFile(brother));
		reload(brother);
	}

	public static void reload(Brother brother) {
		Minecraft client = Minecraft.getInstance();
		Identifier texture = Identifier.fromNamespaceAndPath(MinecraftBrothers.MOD_ID, "skins/" + brother.name().toLowerCase(java.util.Locale.ROOT));
		SKINS.remove(brother);
		TextureResources old = TEXTURES.remove(brother);
		if (old != null) {
			client.getTextureManager().release(texture);
			old.close();
		}
		Path file = BrothersConfig.skinFile(brother);
		if (!Files.isRegularFile(file)) {
			return;
		}
		try (NativeImage image = NativeImage.read(Files.readAllBytes(file))) {
			checkSize(image);
			TextureResources resources = TextureResources.from2dImage(texture::toString, image);
			client.getTextureManager().registerProvider(texture, new ExternalTextureProvider(resources));
			TEXTURES.put(brother, resources);
			PlayerModelType model = BrothersConfig.load().slimArms(brother) ? PlayerModelType.SLIM : PlayerModelType.WIDE;
			SKINS.put(brother, PlayerSkin.insecure(new ClientAsset.ResourceTexture(texture, texture), null, null, model));
		} catch (IOException e) {
			MinecraftBrothers.LOGGER.error("No se pudo cargar la skin {}", file, e);
		}
	}

	private static void checkSize(NativeImage image) throws IOException {
		if (image.getWidth() != SIZE || image.getHeight() != SIZE) {
			throw new IOException("La skin debe medir 64x64 y mide " + image.getWidth() + "x" + image.getHeight());
		}
	}

	public static @Nullable PlayerSkin get(Brother brother) {
		return SKINS.get(brother);
	}

	/**
	 * Durante la posesion TIS intercambia los UUID que ve el cliente, asi que no sirven para saber quien es
	 * quien. El jugador local siempre es el hermano controlado y el otro cuerpo, el que queda.
	 */
	static @Nullable Brother brotherOf(Player player) {
		BrothersManager manager = MinecraftBrothers.manager();
		if (manager == null) {
			return null;
		}
		Brother controlled = manager.publishedControlled();
		return player == Minecraft.getInstance().player ? controlled : controlled.other();
	}

	public static @Nullable PlayerSkin forPlayer(AbstractClientPlayer player) {
		Brother brother = brotherOf(player);
		return brother == null ? null : get(brother);
	}
}
