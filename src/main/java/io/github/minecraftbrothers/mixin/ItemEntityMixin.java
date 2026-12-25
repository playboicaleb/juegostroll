package io.github.minecraftbrothers.mixin;

import io.github.minecraftbrothers.BrothersManager;
import io.github.minecraftbrothers.MinecraftBrothers;
import net.minecraft.world.entity.item.ItemEntity;
import net.minecraft.world.entity.player.Player;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/** El hermano libre no recoge objetos del suelo. */
@Mixin(ItemEntity.class)
abstract class ItemEntityMixin {
	@Inject(method = "playerTouch", at = @At("HEAD"), cancellable = true)
	private void minecraftBrothers$leaveItem(Player player, CallbackInfo ci) {
		BrothersManager manager = MinecraftBrothers.manager();
		if (manager != null && manager.isAutonomous(player)) {
			ci.cancel();
		}
	}
}
