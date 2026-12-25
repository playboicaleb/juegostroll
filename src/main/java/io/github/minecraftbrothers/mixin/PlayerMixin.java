package io.github.minecraftbrothers.mixin;

import io.github.minecraftbrothers.BrothersManager;
import io.github.minecraftbrothers.MinecraftBrothers;
import net.minecraft.world.entity.player.Player;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/** El hermano libre todavia no sabe comer: que pasear no le quite el hambre. */
@Mixin(Player.class)
abstract class PlayerMixin {
	@Inject(method = "causeFoodExhaustion", at = @At("HEAD"), cancellable = true)
	private void minecraftBrothers$noHunger(float amount, CallbackInfo ci) {
		BrothersManager manager = MinecraftBrothers.manager();
		if (manager != null && manager.isAutonomous(this)) {
			ci.cancel();
		}
	}
}
