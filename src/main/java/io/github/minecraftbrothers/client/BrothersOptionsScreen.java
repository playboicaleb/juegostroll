package io.github.minecraftbrothers.client;

import io.github.minecraftbrothers.Brother;
import io.github.minecraftbrothers.BrothersConfig;
import io.github.minecraftbrothers.MinecraftBrothers;
import java.io.IOException;
import java.nio.file.Path;
import java.util.List;
import java.util.function.Consumer;
import java.util.function.Predicate;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.components.Button;
import net.minecraft.client.gui.components.EditBox;
import net.minecraft.client.gui.components.PlayerSkinWidget;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.resources.DefaultPlayerSkin;
import net.minecraft.network.chat.Component;
import net.minecraft.world.entity.player.PlayerSkin;

/** Opciones del mod, abiertas desde el menu principal. */
public final class BrothersOptionsScreen extends Screen {
	private static final int PANEL = 150;
	private static final int WHITE = 0xFFFFFFFF;
	private static final int GREEN = 0xFF55FF55;
	private static final int RED = 0xFFFF5555;

	private final Screen parent;
	private final BrothersConfig config = BrothersConfig.load();
	private String firstName = this.config.firstBrotherName;
	private String name = this.config.secondBrotherName;
	private Brother selected = Brother.TWO;
	private Component status = Component.literal("Elige un hermano y arrastra aquí su skin (.png)");
	private int statusColor = WHITE;

	public BrothersOptionsScreen(Screen parent) {
		super(Component.literal("Minecraft Brothers"));
		this.parent = parent;
	}

	@Override
	protected void init() {
		for (Brother brother : Brother.values()) {
			int x = this.panelX(brother);
			PlayerSkinWidget preview = new PlayerSkinWidget(PANEL, Math.max(40, this.height - 138), this.minecraft.getEntityModels(), () -> skin(brother));
			preview.setX(x);
			preview.setY(52);
			this.addRenderableWidget(preview);

			String choose = this.selected == brother ? "▶ Arrastra su skin ◀" : "Cambiar su skin";
			this.addRenderableWidget(Button.builder(Component.literal(choose), button -> {
				this.selected = brother;
				this.rebuildWidgets();
			}).bounds(x, this.height - 80, PANEL, 20).build());

			String arms = this.config.slimArms(brother) ? "Brazos: finos" : "Brazos: anchos";
			this.addRenderableWidget(Button.builder(Component.literal(arms), button -> {
				this.config.setSlimArms(brother, !this.config.slimArms(brother));
				this.saveConfig();
				BrotherSkins.reload(brother);
				this.rebuildWidgets();
			}).bounds(x, this.height - 56, 84, 20).build());

			this.addRenderableWidget(Button.builder(Component.literal("Quitar"), button -> this.removeSkin(brother))
					.bounds(x + 88, this.height - 56, PANEL - 88, 20).build());
		}

		this.addNameBox(Brother.ONE, this.firstName, BrothersConfig::isValidDisplayName, value -> this.firstName = value);
		this.addNameBox(Brother.TWO, this.name, BrothersConfig::isValidName, value -> this.name = value);

		this.addRenderableWidget(Button.builder(Component.literal("Listo"), button -> this.onClose())
				.bounds(this.panelX(Brother.TWO), this.height - 28, PANEL, 20).build());

		this.addRenderableWidget(Button.builder(Component.literal(this.config.showHints ? "Ayudas de botones: sí" : "Ayudas de botones: no"), button -> {
			this.config.showHints = !this.config.showHints;
			this.saveConfig();
			ButtonHints.enabled = this.config.showHints;
			this.rebuildWidgets();
		}).bounds(this.panelX(Brother.ONE), this.height - 28, PANEL, 20).build());
	}

	private void addNameBox(Brother brother, String value, Predicate<String> valid, Consumer<String> save) {
		EditBox box = new EditBox(this.font, this.panelX(brother), 30, PANEL, 18, Component.literal("Nombre del hermano"));
		box.setMaxLength(16);
		box.setValue(value);
		box.setResponder(text -> {
			save.accept(text);
			box.setTextColor(valid.test(text) ? WHITE : RED);
		});
		this.addRenderableWidget(box);
	}

	private int panelX(Brother brother) {
		return this.width / 2 + (brother == Brother.ONE ? -PANEL - 5 : 5);
	}

	private static PlayerSkin skin(Brother brother) {
		PlayerSkin custom = BrotherSkins.get(brother);
		return custom != null ? custom : DefaultPlayerSkin.getDefaultSkin();
	}

	@Override
	public void onFilesDrop(List<Path> files) {
		if (files.isEmpty()) {
			return;
		}
		try {
			BrotherSkins.install(this.selected, files.getFirst());
			this.show("¡Skin guardada!", GREEN);
		} catch (IOException e) {
			MinecraftBrothers.LOGGER.warn("Skin rechazada: {}", e.getMessage());
			this.show("Ese archivo no sirve: usa una skin .png de 64x64", RED);
		}
	}

	private void removeSkin(Brother brother) {
		try {
			BrotherSkins.remove(brother);
			this.show("Skin quitada", WHITE);
		} catch (IOException e) {
			MinecraftBrothers.LOGGER.error("No se pudo quitar la skin", e);
			this.show("No se pudo quitar la skin", RED);
		}
	}

	private boolean saveConfig() {
		try {
			this.config.save();
			return true;
		} catch (IOException e) {
			MinecraftBrothers.LOGGER.error("No se pudieron guardar las opciones", e);
			this.show("No se pudieron guardar las opciones", RED);
			return false;
		}
	}

	private void show(String message, int color) {
		this.status = Component.literal(message);
		this.statusColor = color;
	}

	@Override
	public void onClose() {
		if (!BrothersConfig.isValidDisplayName(this.firstName)) {
			this.show("Falta el nombre del primer hermano", RED);
			return;
		}
		if (!BrothersConfig.isValidName(this.name)) {
			this.show("El segundo nombre lleva de 3 a 16 letras sin tilde", RED);
			return;
		}
		this.config.firstBrotherName = this.firstName.strip();
		this.config.secondBrotherName = this.name;
		if (this.saveConfig()) {
			this.minecraft.gui.setScreen(this.parent);
		}
	}

	@Override
	public void extractRenderState(GuiGraphicsExtractor graphics) {
		super.extractRenderState(graphics);
		graphics.centeredText(this.font, this.status, this.width / 2, 12, this.statusColor);
	}
}
