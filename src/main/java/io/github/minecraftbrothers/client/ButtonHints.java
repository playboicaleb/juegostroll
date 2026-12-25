package io.github.minecraftbrothers.client;

import java.util.ArrayList;
import java.util.List;
import net.minecraft.client.KeyMapping;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.player.LocalPlayer;
import net.minecraft.core.BlockPos;
import net.minecraft.core.component.DataComponents;
import net.minecraft.network.chat.Component;
import net.minecraft.tags.BlockTags;
import net.minecraft.world.InteractionHand;
import net.minecraft.world.entity.LivingEntity;
import net.minecraft.world.entity.player.Player;
import net.minecraft.world.item.BlockItem;
import net.minecraft.world.item.ItemStack;
import net.minecraft.world.item.Items;
import net.minecraft.world.level.block.ButtonBlock;
import net.minecraft.world.level.block.DoorBlock;
import net.minecraft.world.level.block.FenceGateBlock;
import net.minecraft.world.level.block.LeverBlock;
import net.minecraft.world.level.block.TrapDoorBlock;
import net.minecraft.world.level.block.state.BlockState;
import net.minecraft.world.phys.BlockHitResult;
import net.minecraft.world.phys.EntityHitResult;
import net.minecraft.world.phys.HitResult;
import org.jspecify.annotations.Nullable;

/** Dibuja que boton pulsar segun lo que se mira o se lleva en la mano. */
public final class ButtonHints {
	public static volatile boolean enabled = true;

	private static final int WIDTH = 96;
	private static final int ROW = 24;
	private static final int PANEL = 0xB0241A33;
	private static final int BODY = 0xFFF4EFE6;
	private static final int LINE = 0xFF241A33;
	private static final int ACTIVE = 0xFFFFB52E;

	private enum Button { LEFT, RIGHT, PHONE }

	private record Hint(Button button, KeyMapping key, ItemStack icon, String text) {
	}

	private ButtonHints() {
	}

	/** Claves de las ayudas visibles; tambien las usan las pruebas. */
	public static List<String> visible() {
		return hints(Minecraft.getInstance()).stream().map(Hint::text).toList();
	}

	static void draw(GuiGraphicsExtractor graphics) {
		Minecraft client = Minecraft.getInstance();
		if (!enabled || client.gui.screen() != null) {
			return;
		}
		List<Hint> hints = hints(client);
		int x = graphics.guiWidth() - WIDTH - 6;
		int y = graphics.guiHeight() - 6 - hints.size() * ROW;
		for (Hint hint : hints) {
			graphics.fill(x + 2, y, x + WIDTH - 2, y + ROW - 2, PANEL);
			graphics.fill(x, y + 2, x + 2, y + ROW - 4, PANEL);
			graphics.fill(x + WIDTH - 2, y + 2, x + WIDTH, y + ROW - 4, PANEL);
			if (hint.button != Button.PHONE && hint.key.isDefault()) {
				mouse(graphics, x + 5, y + 2, hint.button == Button.LEFT);
			} else {
				key(graphics, client, x + 3, y + 3, hint);
			}
			int textX = x + 26;
			if (!hint.icon.isEmpty()) {
				graphics.item(hint.icon, x + 24, y + 3);
				textX = x + 44;
			}
			graphics.text(client.font, Component.translatable("hint.minecraft-brothers." + hint.text), textX, y + 7, 0xFFFFFFFF, true);
			y += ROW;
		}
	}

	/** Raton de frente con el boton correspondiente en color. */
	private static void mouse(GuiGraphicsExtractor graphics, int x, int y, boolean left) {
		graphics.fill(x + 1, y, x + 13, y + 18, LINE);
		graphics.fill(x, y + 2, x + 14, y + 16, LINE);
		graphics.fill(x + 1, y + 2, x + 13, y + 16, BODY);
		graphics.fill(x + 2, y + 1, x + 12, y + 17, BODY);
		graphics.fill(x + (left ? 1 : 7), y + 2, x + (left ? 7 : 13), y + 8, ACTIVE);
		graphics.fill(x + (left ? 2 : 7), y + 1, x + (left ? 7 : 12), y + 2, ACTIVE);
		graphics.fill(x + 1, y + 8, x + 13, y + 9, LINE);
		graphics.fill(x + 6, y + 1, x + 8, y + 8, LINE);
	}

	private static void key(GuiGraphicsExtractor graphics, Minecraft client, int x, int y, Hint hint) {
		graphics.fill(x, y, x + 18, y + 17, LINE);
		graphics.fill(x + 1, y + 1, x + 17, y + 14, hint.button == Button.PHONE ? ACTIVE : BODY);
		if (hint.key.isDefault()) {
			// Flecha hacia arriba.
			for (int row = 0; row < 4; row++) {
				graphics.fill(x + 8 - row, y + 3 + row, x + 10 + row, y + 4 + row, LINE);
			}
			graphics.fill(x + 8, y + 7, x + 10, y + 12, LINE);
			return;
		}
		String name = hint.key.getTranslatedKeyMessage().getString();
		graphics.centeredText(client.font, name.substring(0, Math.min(2, name.length())), x + 9, y + 4, 0xFFFFFFFF);
	}

	private static List<Hint> hints(Minecraft client) {
		List<Hint> hints = new ArrayList<>();
		LocalPlayer player = client.player;
		if (player == null || client.level == null || player.isSpectator()) {
			return hints;
		}
		HitResult hit = client.hitResult;
		String use = null;
		ItemStack useIcon = ItemStack.EMPTY;
		if (hit instanceof EntityHitResult entityHit) {
			if (entityHit.getEntity() instanceof LivingEntity && !(entityHit.getEntity() instanceof Player)) {
				hints.add(new Hint(Button.LEFT, client.options.keyAttack, new ItemStack(Items.IRON_SWORD), "attack"));
			}
		} else if (hit instanceof BlockHitResult blockHit && hit.getType() == HitResult.Type.BLOCK) {
			BlockPos pos = blockHit.getBlockPos();
			BlockState state = client.level.getBlockState(pos);
			hints.add(new Hint(Button.LEFT, client.options.keyAttack, new ItemStack(Items.IRON_PICKAXE), "break"));
			use = player.isShiftKeyDown() ? null : interaction(client, pos, state);
			if (use != null) {
				useIcon = new ItemStack(state.getBlock());
			} else {
				ItemStack placeable = held(player, false);
				if (placeable != null) {
					use = "place";
					useIcon = placeable;
				}
			}
		}
		if (use == null) {
			ItemStack food = held(player, true);
			if (food != null && player.canEat(false)) {
				use = "eat";
				useIcon = food;
			}
		}
		if (use != null) {
			hints.add(new Hint(Button.RIGHT, client.options.keyUse, useIcon, use));
		}
		hints.add(new Hint(Button.PHONE, MinecraftBrothersClient.PHONE, ItemStack.EMPTY, "phone"));
		return hints;
	}

	private static @Nullable String interaction(Minecraft client, BlockPos pos, BlockState state) {
		if (state.is(BlockTags.BEDS)) {
			return "sleep";
		}
		if (state.getBlock() instanceof DoorBlock) {
			return state.is(BlockTags.WOODEN_DOORS) ? "open" : null;
		}
		if (state.getBlock() instanceof FenceGateBlock || state.getBlock() instanceof TrapDoorBlock) {
			return "open";
		}
		if (state.getBlock() instanceof ButtonBlock || state.getBlock() instanceof LeverBlock) {
			return "use";
		}
		return state.getMenuProvider(client.level, pos) != null ? "open" : null;
	}

	private static @Nullable ItemStack held(LocalPlayer player, boolean food) {
		for (InteractionHand hand : InteractionHand.values()) {
			ItemStack stack = player.getItemInHand(hand);
			if (food ? stack.has(DataComponents.FOOD) : stack.getItem() instanceof BlockItem) {
				return stack;
			}
		}
		return null;
	}
}
