package io.github.minecraftbrothers.client;

import io.github.minecraftbrothers.BrothersManager;
import io.github.minecraftbrothers.MinecraftBrothers;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.components.AbstractWidget;
import net.minecraft.client.gui.narration.NarrationElementOutput;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.input.KeyEvent;
import net.minecraft.client.input.MouseButtonEvent;
import net.minecraft.network.chat.Component;

/** Telefono con dos botones y ningun texto. */
public final class PhoneScreen extends Screen {
	private static final int WIDTH = 104;
	private static final int HEIGHT = 178;

	private static final String[] HANDSET = {
			"..............",
			".###..........",
			"#####.........",
			"#####.........",
			"####..........",
			".###..........",
			".####.........",
			"..####........",
			"...#####..##..",
			"....##########",
			"......########",
			"........#####.",
			".........###..",
	};
	private static final String[] GOODBYE = {
			"##........##",
			"###......###",
			".###....###.",
			"..###..###..",
			"...######...",
			"....####....",
			"....####....",
			"...######...",
			"..###..###..",
			".###....###.",
			"###......###",
			"##........##",
	};
	private static final String[] SWAP = {
			"..........#...",
			"..........##..",
			"#############.",
			"##############",
			"#############.",
			"..........##..",
			"..........#...",
			"...#..........",
			"..##..........",
			".#############",
			"##############",
			".#############",
			"..##..........",
			"...#..........",
	};

	/** Si el hermano ya acompana, el boton de llamar pasa a despedirlo. */
	private final boolean together = MinecraftBrothers.manager() != null && MinecraftBrothers.manager().isCompanion();

	public PhoneScreen() {
		super(Component.translatable("screen.minecraft-brothers.phone"));
	}

	@Override
	protected void init() {
		int x = this.left() + 12;
		int y = this.top();
		this.addRenderableWidget(this.together
				? new PhoneButton(x, y + 24, 0xFFE0453A, GOODBYE, "screen.minecraft-brothers.goodbye", this::call)
				: new PhoneButton(x, y + 24, 0xFF35B558, HANDSET, "screen.minecraft-brothers.call", this::call));
		this.addRenderableWidget(new PhoneButton(x, y + 94, 0xFF2F7DE1, SWAP, "screen.minecraft-brothers.switch", this::switchBrother));
	}

	public boolean offersGoodbye() {
		return this.together;
	}

	private int left() {
		return this.width - WIDTH - 24;
	}

	private int top() {
		return this.height - HEIGHT - 12;
	}

	public void call() {
		this.onClose();
		if (this.together) {
			PhoneSounds.hangUp();
		} else {
			PhoneSounds.ring();
		}
		BrothersManager manager = MinecraftBrothers.manager();
		if (manager != null) {
			manager.server().execute(manager::toggleCall);
		}
	}

	public void switchBrother() {
		this.onClose();
		BrothersManager manager = MinecraftBrothers.manager();
		if (manager != null) {
			manager.server().execute(manager::requestSwitch);
		}
	}

	@Override
	public boolean keyPressed(KeyEvent event) {
		if (MinecraftBrothersClient.PHONE.matches(event)) {
			this.onClose();
			return true;
		}
		return super.keyPressed(event);
	}

	@Override
	public boolean isPauseScreen() {
		return false;
	}

	/** Sin fondo oscuro: el juego sigue a la vista mientras el telefono esta abierto. */
	@Override
	public void extractBackground(GuiGraphicsExtractor graphics) {
		int x = this.left();
		int y = this.top();
		block(graphics, x, y, WIDTH, HEIGHT, 0xFF3A2A4D);
		block(graphics, x + 3, y + 3, WIDTH - 6, HEIGHT - 6, 0xFFFFE9B8);
		graphics.fill(x + WIDTH / 2 - 12, y + 11, x + WIDTH / 2 + 12, y + 14, 0xFF3A2A4D);
		graphics.fill(x + WIDTH / 2 - 5, y + HEIGHT - 13, x + WIDTH / 2 + 5, y + HEIGHT - 9, 0xFFE0705A);
	}

	/** Rectangulo con las esquinas recortadas. */
	private static void block(GuiGraphicsExtractor graphics, int x, int y, int width, int height, int color) {
		graphics.fill(x + 3, y, x + width - 3, y + height, color);
		graphics.fill(x, y + 3, x + 3, y + height - 3, color);
		graphics.fill(x + width - 3, y + 3, x + width, y + height - 3, color);
	}

	private static final class PhoneButton extends AbstractWidget {
		private static final int PIXEL = 3;
		private final int color;
		private final String[] icon;
		private final Runnable action;

		PhoneButton(int x, int y, int color, String[] icon, String narration, Runnable action) {
			super(x, y, WIDTH - 24, 62, Component.translatable(narration));
			this.color = color;
			this.icon = icon;
			this.action = action;
		}

		@Override
		protected void extractWidgetRenderState(GuiGraphicsExtractor graphics) {
			int border = this.isHovered || this.isFocused() ? 0xFFFFFFFF : 0xFF3A2A4D;
			block(graphics, this.getX(), this.getY(), this.getWidth(), this.getHeight(), border);
			block(graphics, this.getX() + 3, this.getY() + 3, this.getWidth() - 6, this.getHeight() - 6, this.color);
			int left = this.getX() + (this.getWidth() - this.icon[0].length() * PIXEL) / 2;
			int top = this.getY() + (this.getHeight() - this.icon.length * PIXEL) / 2;
			for (int row = 0; row < this.icon.length; row++) {
				for (int column = 0; column < this.icon[row].length(); column++) {
					if (this.icon[row].charAt(column) == '#') {
						int x = left + column * PIXEL;
						int y = top + row * PIXEL;
						graphics.fill(x, y, x + PIXEL, y + PIXEL, 0xFFFFFFFF);
					}
				}
			}
		}

		@Override
		public void onClick(MouseButtonEvent event, boolean doubleClick) {
			this.action.run();
		}

		@Override
		protected void updateWidgetNarration(NarrationElementOutput output) {
			this.defaultButtonNarrationText(output);
		}
	}
}
