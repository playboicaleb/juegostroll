package io.github.minecraftbrothers.mixin;

import io.github.minecraftbrothers.client.BrotherSkins;
import net.minecraft.client.player.AbstractClientPlayer;
import net.minecraft.world.entity.player.PlayerSkin;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

@Mixin(AbstractClientPlayer.class)
abstract class AbstractClientPlayerMixin {
	@Inject(method = "getSkin", at = @At("HEAD"), cancellable = true)
	private void minecraftBrothers$customSkin(CallbackInfoReturnable<PlayerSkin> cir) {
		PlayerSkin skin = BrotherSkins.forPlayer((AbstractClientPlayer) (Object) this);
		if (skin != null) {
			cir.setReturnValue(skin);
		}
	}
}
