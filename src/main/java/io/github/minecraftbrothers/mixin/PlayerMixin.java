package io.github.minecraftbrothers.mixin;

import io.github.minecraftbrothers.BrothersManager;
import io.github.minecraftbrothers.MinecraftBrothers;
import net.minecraft.network.chat.Component;
import net.minecraft.world.entity.player.Player;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

/** Nombres de los hermanos; y el libre, que todavia no sabe comer, no pierde hambre. */
@Mixin(Player.class)
abstract class PlayerMixin {
	@Inject(method = "causeFoodExhaustion", at = @At("HEAD"), cancellable = true)
	private void minecraftBrothers$noHunger(float amount, CallbackInfo ci) {
		BrothersManager manager = MinecraftBrothers.manager();
		if (manager != null && manager.isAutonomous(this)) {
			ci.cancel();
		}
	}

	@Inject(method = "getName", at = @At("HEAD"), cancellable = true)
	private void minecraftBrothers$brotherName(CallbackInfoReturnable<Component> cir) {
		String name = MinecraftBrothers.displayName((Player) (Object) this);
		if (name != null) {
			cir.setReturnValue(Component.literal(name));
		}
	}
}
